import Foundation
import SwiftUI
import Felles

/// Utkast Claude har laget til Tor (Tor 6.12.2026): en blå KI-knapp i søylen (Mac: verktøylinja)
/// som åpner det eldste utkastet i skrivevinduet. Er det ingen, er knappen borte.
///
/// Claude lager utkastet i Kladd-mappen til en konto (Gmail-koblingen eller IMAP) og legger en rad i
/// Supabase-tabellen `brev_claude_utkast` (konto, til, emne). Brev finner utkastet i Kladd ut fra
/// konto + emne + mottaker. Når utkastet ikke lenger ligger der (sendt eller slettet), merkes raden
/// ferdig (`brev_claude_utkast_ferdig`), så knappen forsvinner av seg selv. Ingen KI-kreditter brukes.
///
/// Utkast i databasen (Tor 22.12.2026): Claude har bare tilgang til Kladd på kasserer-kontoen. For de andre kontoene
/// ligger hele utkastet i raden (`tekst`), og Brev legger det i Kladd hos kontoen første gang appen åpnes. Etterpå er
/// det en vanlig kladd som synkes til Gmail/IMAP. Kladden får radens id som nøkkel (X-Brev-Kladd), så den aldri blir dobbel.
@MainActor
final class ClaudeUtkastStore: ObservableObject {
    static let shared = ClaudeUtkastStore()

    struct Rad: Decodable, Sendable {
        let id: UUID
        let konto: String
        let til: String
        let emne: String
        let grunn: String?
        let laget: String
        /// Åpent gjøremål utkastet ble bestilt fra (nil: ikke bestilt fra et gjøremål, eller det er alt gjort)
        var task_id: String? = nil
        var task_tittel: String? = nil

        /// Hele utkastet, når det ikke er lagt i Kladd ennå (nil: kladden ligger der alt)
        var tekst: String? = nil
        var kopi: String? = nil
        var blindkopi: String? = nil
        /// Når utkastet ble lagt i Kladd av Brev
        var synket: String? = nil

        /// Ligger bare i databasen, og skal legges i Kladd
        var skalSynkes: Bool { synket == nil && !(tekst ?? "").isEmpty }

        /// Mottakerne (kan være flere, med komma mellom)
        var mottakere: Set<String> {
            Set(til.lowercased().split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<>")) }.filter { $0.contains("@") })
        }

        /// Er dette kladden raden gjelder? Nøkkelen holder også når Tor har endret emne eller mottaker.
        func passer(_ i: MailItem) -> Bool {
            if let n = i.info.additionalFields?["x-brev-kladd"]?.trimmingCharacters(in: .whitespacesAndNewlines),
               UUID(uuidString: n) == id { return true }
            return (i.info.subject ?? "").trimmingCharacters(in: .whitespaces).lowercased()
                    == emne.trimmingCharacters(in: .whitespaces).lowercased()
                && MailItem.all(i.info.toAddresses).contains { mottakere.contains($0.address.lowercased()) }
        }

        /// Utkastet slik det legges i Kladd
        func kontekst(konto: UUID) -> ComposeContext {
            var c = ComposeContext(accountID: konto)
            c.draftKey = id
            c.to = til; c.cc = kopi ?? ""; c.bcc = blindkopi ?? ""
            c.subject = emne; c.body = tekst ?? ""
            c.accountResolved = true
            c.insertedSignature = ""
            return c
        }

        var gjoremal: UtkastGjoremal? {
            guard let task_id, let task_tittel, !task_id.isEmpty else { return nil }
            return UtkastGjoremal(id: task_id, tittel: task_tittel)
        }
    }

    struct Treff: Identifiable {
        let rad: Rad
        let item: MailItem
        var id: UUID { rad.id }
    }

    /// Utkastene som faktisk ligger i Kladd, eldste først
    @Published var treff: [Treff] = []
    var forste: Treff? { treff.first }
    /// Alle radene som ikke er ferdige på serveren. nil = ikke hentet ennå i denne økta
    var apneRader: Set<UUID>?

    private var sist: Date?
    /// Så mange kladder hentes per konto
    private static let kladdGrense = 200
    private var jobber = false

    private init() {}

    /// Henter lista og finner utkastene i Kladd. Høyst hvert 60. sekund uten `tving`.
    func oppdater(mail: MailStore, kontoer: [Account], tving: Bool = false) async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        if jobber { return }
        if !tving, let sist, Date().timeIntervalSince(sist) < 60 { return }
        jobber = true
        defer { jobber = false; sist = Date() }

        guard let data = try? await PushAPI.rpc("brev_claude_utkast_liste", ["p_token": NSNull()]),
              let rader = try? JSONDecoder().decode([Rad].self, from: data) else { return }
        apneRader = Set(rader.map(\.id))
        if rader.isEmpty { treff = []; return }

        // Utkast som bare ligger i databasen, legges i Kladd først, så de finnes der når lista leses under
        var nettoppSynket: Set<UUID> = []
        for rad in rader where rad.skalSynkes {
            guard let konto = kontoer.first(where: { $0.email.lowercased() == rad.konto.lowercased() }) else { continue }
            if await leggIKladd(rad, konto: konto, mail: mail) { nettoppSynket.insert(rad.id) }
        }

        var kladd: [UUID: [MailItem]] = [:]
        /// Kontoer der Kladd hadde flere utkast enn vi hentet: der kan et utkast finnes uten at vi så det
        var full: Set<UUID> = []
        var funnet: [Treff] = []
        for rad in rader {
            guard let konto = kontoer.first(where: { $0.email.lowercased() == rad.konto.lowercased() }) else { continue }
            if kladd[konto.id] == nil {
                // Klarer vi ikke å hente Kladd (nett), beholder vi det vi hadde
                guard let items = try? await mail.service(for: konto).fetchFolder(.drafts, limit: Self.kladdGrense) else {
                    if let gammel = treff.first(where: { $0.rad.id == rad.id }) { funnet.append(gammel) }
                    continue
                }
                kladd[konto.id] = items
                if items.count >= Self.kladdGrense { full.insert(konto.id) }
            }
            let item = kladd[konto.id]?.first { rad.passer($0) }
            if let item {
                funnet.append(Treff(rad: rad, item: item))
            } else if rad.skalSynkes || nettoppSynket.contains(rad.id) {
                continue   // ikke lagt i Kladd ennå, eller så nytt at serveren ikke viser det før neste gang
            } else if Self.alder(rad.synket ?? rad.laget) > 300, !full.contains(konto.id) {
                // Ikke i Kladd lenger: sendt eller slettet. (Nye rader får fem minutter på å dukke opp.)
                // Var lista full, kan utkastet ligge lenger ned – da merkes det ikke ferdig (feiljakt 6.12.2026).
                _ = try? await PushAPI.rpc("brev_claude_utkast_ferdig", ["p_token": NSNull(), "p_id": rad.id.uuidString])
            }
        }
        // Forkastede som venter på angre-fristen, og utkast som er sendt fra Brev, skal ikke komme tilbake i lista
        withAnimation(.easeInOut(duration: 0.2)) {
            treff = funnet.filter {
                venter[$0.id] == nil && sendte[Self.nokkel($0.item.accountID, $0.item.uid, $0.item.folder)] == nil
                    && sendte["rad|" + $0.id.uuidString] == nil
            }
        }
    }

    /// Lagt i Kladd fra denne enheten, men serveren fikk kanskje ikke beskjed (nettbrudd). Huskes over omstart, så et
    /// utkast som alt er sendt eller forkastet, aldri legges i Kladd en gang til.
    private static let lagtNokkel = "brev.claudeUtkastLagt"
    /// Feil logges én gang per utkast i hver økt, ikke hvert minutt
    private var loggetFeil: Set<UUID> = []

    /// Legger et utkast fra databasen i Kladd hos kontoen. Svarer true når det ligger der.
    private func leggIKladd(_ rad: Rad, konto: Account, mail: MailStore) async -> Bool {
        let id = rad.id.uuidString
        let params: [String: Any] = ["p_token": NSNull(), "p_id": id]
        var lagt = UserDefaults.standard.stringArray(forKey: Self.lagtNokkel) ?? []
        do {
            if !lagt.contains(id) {
                // Bare én enhet om gangen, så iPhone og Mac ikke lager hver sin kladd
                let svar = try await PushAPI.rpc("brev_claude_utkast_ta", params)
                guard (try? JSONDecoder().decode(Bool.self, from: svar)) == true else { return false }
                let tjeneste = mail.service(for: konto)
                // En annen enhet kan ha lagt den der uten å rekke å si fra. Da skal den ikke skrives over.
                if try await !tjeneste.liveKladdStatus(nøkkel: id, rev: id).finnes {
                    try await tjeneste.erstattLiveKladd(LocalDraft(rad.kontekst(konto: konto.id)).email(from: konto), nøkkel: id)
                }
                lagt = Array((lagt + [id]).suffix(100))
                UserDefaults.standard.set(lagt, forKey: Self.lagtNokkel)
            }
            try await PushAPI.rpcMedNyttForsøk("brev_claude_utkast_synket", params)
            return true
        } catch {
            // Prøves igjen neste gang lista hentes. Nettbrudd er ingen feil å melde.
            if !PushAPI.erForbigaende(error), loggetFeil.insert(rad.id).inserted {
                Feillogg.logg("Fra Claude: legg i Kladd", "Utkastet ble ikke lagt i Kladd på \(rad.konto).",
                              detaljer: ["feil": String(describing: error)])
            }
            return false
        }
    }

    /// Utkast som er sendt fra Brev (Tor 18.12.2026: «når jeg sender en KI-epost … reduser badge med 1 med en gang»).
    /// Nøkkel konto|uid|mappe → treffet og plassen det hadde, så Angre sending kan legge det tilbake.
    private var sendte: [String: (treff: Treff, plass: Int)] = [:]

    private static func nokkel(_ konto: UUID, _ uid: UInt32, _ mappe: String) -> String {
        "\(konto.uuidString)|\(uid)|\(mappe)"
    }

    /// Kalles når en e-post legges i utboksen: var den et utkast fra Claude, går det ut av lista med en gang.
    /// Raden merkes ferdig av `oppdater` når kladden er borte fra Kladd.
    /// Svarer om e-posten var et utkast fra Claude (gir poeng når den er levert).
    @discardableResult
    func sendes(konto: UUID, uid: UInt32?, mappe: String?) -> Bool {
        guard let uid, let mappe else { return false }
        let n = Self.nokkel(konto, uid, mappe)
        guard let plass = treff.firstIndex(where: { $0.item.accountID == konto && $0.item.uid == uid && $0.item.folder == mappe })
        else { return false }
        sendte[n] = (treff[plass], plass)
        withAnimation(.easeInOut(duration: 0.3)) { _ = treff.remove(at: plass) }
        // Etter en stund er kladden slettet av sendingen; da trengs ikke huskelappen lenger
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(600))
            self?.sendte[n] = nil
        }
        return true
    }

    /// Raden i «Fra Claude» som ligger i denne kladden (brukes før kladden byttes ut av synken mens du skriver)
    func rad(konto: UUID, uid: UInt32, mappe: String) -> UUID? {
        treff.first { $0.item.accountID == konto && $0.item.uid == uid && $0.item.folder == mappe }?.id
    }

    /// Som `sendes(konto:uid:mappe:)`, men ut fra raden – virker også etter at kladden har fått ny UID (fe-brev-05)
    func sendes(rad: UUID) {
        guard let plass = treff.firstIndex(where: { $0.id == rad }) else { return }
        let n = "rad|" + rad.uuidString
        sendte[n] = (treff[plass], plass)
        withAnimation(.easeInOut(duration: 0.3)) { _ = treff.remove(at: plass) }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(600))
            self?.sendte[n] = nil
        }
    }

    func angretSending(rad: UUID) {
        guard let s = sendte.removeValue(forKey: "rad|" + rad.uuidString) else { return }
        settTilbake(s.treff, plass: s.plass)
    }

    /// «Angre sending»: utkastet kommer tilbake i lista
    func angretSending(konto: UUID, uid: UInt32?, mappe: String?) {
        guard let uid, let mappe, let s = sendte.removeValue(forKey: Self.nokkel(konto, uid, mappe)) else { return }
        settTilbake(s.treff, plass: s.plass)
    }

    /// Sekunder siden raden ble laget (tidsstempel fra Postgres)
    private static func alder(_ tekst: String) -> TimeInterval {
        dato(tekst).map { Date().timeIntervalSince($0) } ?? .infinity
    }

    /// Når raden ble laget (tidsstempel fra Postgres)
    static func dato(_ tekst: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let t = tekst.replacingOccurrences(of: " ", with: "T")
        return f.date(from: t) ?? ISO8601DateFormatter().date(from: t)
    }

    /// Angre-boblen etter Forkast (samme boble som for regler og filtre)
    @Published var angre: Angring?
    /// Kort norsk melding når kladden ikke kunne slettes
    @Published var forkastFeil: String?
    /// Utkastet som ikke ble forkastet, til «Prøv igjen» i feilbanneret (gk-brev-3-07)
    var forkastFeiletTreff: Treff?
    /// Forkastede utkast som venter på at angre-fristen går ut, før kladden slettes
    private var venter: [UUID: Task<Void, Never>] = [:]

    /// Forkast et forslag (sveip i «Fra Claude», Tor 15.12.2026). Raden forsvinner med en gang, med angre-boble;
    /// kladden slettes for godt først når angre-fristen er ute (feiljakt 16.12.2026: før ble den slettet med en
    /// gang uten angre, og feil ble skjult). Feiler slettingen, kommer raden tilbake med en kort melding.
    func forkast(_ t: Treff, mail: MailStore) {
        let plass = treff.firstIndex { $0.id == t.id } ?? treff.count
        withAnimation(.easeInOut(duration: 0.3)) { treff.removeAll { $0.id == t.id } }
        venter[t.id]?.cancel()
        venter[t.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(7))   // boblen står i 6 sekunder
            guard !Task.isCancelled, let self else { return }
            self.venter[t.id] = nil
            do {
                try await mail.slettKladd(DraftRef(accountID: t.item.accountID, uid: t.item.uid, folder: t.item.folder))
                // Raden merkes ellers ferdig av `oppdater` når kladden er borte fra Kladd
                _ = try? await PushAPI.rpc("brev_claude_utkast_ferdig", ["p_token": NSNull(), "p_id": t.rad.id.uuidString])
            } catch {
                let melding = "Fikk ikke slettet utkastet. Det ligger fortsatt i Kladd – prøv igjen om litt."
                Feillogg.logg("Fra Claude: forkast", melding, detaljer: ["feil": String(describing: error)])
                self.settTilbake(t, plass: plass)
                self.forkastFeiletTreff = t
                self.forkastFeil = melding
            }
        }
        angre = Angring(tekst: "Utkastet er forkastet", fjernet: [], tilbake: { [weak self] in
            guard let self else { return }
            self.venter[t.id]?.cancel()
            self.venter[t.id] = nil
            self.settTilbake(t, plass: plass)
        })
    }

    private func settTilbake(_ t: Treff, plass: Int) {
        guard !treff.contains(where: { $0.id == t.id }) else { return }
        withAnimation(.easeInOut(duration: 0.3)) { treff.insert(t, at: min(plass, treff.count)) }
    }

    /// Teksten på knappen (VoiceOver og «…»-menyen)
    var tittel: String {
        treff.count > 1 ? "Utkast fra Claude (\(treff.count))" : "Utkast fra Claude"
    }
}
