import Foundation
import UserNotifications
import SwiftMail

/// «Påminn meg hvis ingen svarer» (Tor 2.12.2026), som «Follow-up» i Spark og «Nudge» i Gmail.
/// Når du sender, kan du be Brev si fra om noen dager hvis ingen har svart. Kommer det et svar
/// (en e-post som viser til den du sendte), tas påminnelsen bort av seg selv.
struct Oppfolging: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// Message-ID-en til e-posten du sendte
    var messageID: String
    var accountID: UUID
    var subject: String
    /// Mottakeren (navn eller adresse), til teksten i påminnelsen
    var to: String
    var toAddress: String
    var sent = Date()
    var due: Date

    var isDue: Bool { due <= Date() }
}

@MainActor
final class OppfolgingStore: ObservableObject {
    static let shared = OppfolgingStore()
    @Published var all: [Oppfolging] = []
    private static let key = "brev.oppfolging"
    private static let lastetOppKey = "brev.oppfolging.lastetOpp"
    private static let ferdigKøKey = "brev.oppfolging.ferdigKo"
    /// Påminnelser som er lastet opp (eller sett i serverlista). Mangler en slik i serverlista senere, er den
    /// gjort ferdig et annet sted og skal bort her – ikke lastes opp igjen (feiljakt 20.12.2026).
    private var lastetOpp: Set<UUID> = []
    /// «Ferdig» som ikke nådde serveren. Sendes først i neste synk, så raden ikke kommer tilbake.
    private var ferdigKø: Set<UUID> = []
    /// Fjernet her siden appen startet: en liste som ble hentet rett før, skal ikke legge dem tilbake
    private var fjernetHer: Set<UUID> = []

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let list = try? JSONDecoder().decode([Oppfolging].self, from: data) { all = list }
        lastetOpp = Self.lesIDer(Self.lastetOppKey)
        ferdigKø = Self.lesIDer(Self.ferdigKøKey)
    }

    private static func lesIDer(_ nøkkel: String) -> Set<UUID> {
        Set((UserDefaults.standard.stringArray(forKey: nøkkel) ?? []).compactMap { UUID(uuidString: $0) })
    }

    private func lagreIDer() {
        UserDefaults.standard.set(lastetOpp.map(\.uuidString), forKey: Self.lastetOppKey)
        UserDefaults.standard.set(ferdigKø.map(\.uuidString), forKey: Self.ferdigKøKey)
    }

    /// Laster opp én påminnelse og husker at den ligger på serveren
    private func lastOpp(_ o: Oppfolging) async {
        guard !fjernetHer.contains(o.id), await Self.lagreServer(o) else { return }
        lastetOpp.insert(o.id)
        lagreIDer()
    }

    /// Melder «ferdig» for alt i køen. Det som feiler, blir liggende til neste synk.
    private func sendFerdigKø() async {
        for id in ferdigKø {
            guard (try? await PushAPI.rpc("brev_oppfolging_ferdig", ["p_token": NSNull(), "p_id": id.uuidString])) != nil else { continue }
            ferdigKø.remove(id)
            lagreIDer()
        }
    }

    /// Påminnelser som har gått ut uten svar
    var due: [Oppfolging] { all.filter(\.isDue).sorted { $0.due < $1.due } }

    /// Valgene i skrivevinduet
    static func choices(now: Date = Date()) -> [(title: String, date: Date)] {
        let cal = Calendar.current
        func morgen(_ days: Int) -> Date {
            let d = cal.date(byAdding: .day, value: days, to: now) ?? now
            return cal.date(bySettingHour: 9, minute: 0, second: 0, of: d) ?? d
        }
        return [("Om 1 dag", morgen(1)), ("Om 3 dager", morgen(3)), ("Om 1 uke", morgen(7))]
    }

    func add(_ o: Oppfolging) {
        all.append(o)
        save()
        Task { await Self.schedule(o) }
        Task { await lastOpp(o) }
    }

    /// «Ferdig» med angre-boble (gk-brev-2-14, 4-19): raden går ut av lista med en gang, men fjernes for godt
    /// (og meldes til serveren) først når angrefristen er ute. Angre setter den tilbake.
    func ferdigMedAngre(_ id: UUID) -> Angring? {
        guard let i = all.firstIndex(where: { $0.id == id }) else { return nil }
        let o = all.remove(at: i)
        venterFerdig[id] = (o, i)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(7))   // boblen står i 6 sekunder
            guard let self, self.venterFerdig.removeValue(forKey: id) != nil else { return }
            self.remove(id)
        }
        return Angring(tekst: "Påminnelsen er ferdig", fjernet: [], tilbake: { [weak self] in
            guard let self, let (o, i) = self.venterFerdig.removeValue(forKey: id) else { return }
            // Kom raden tilbake fra serveren mens boblen sto, skal den ikke stå to ganger
            guard !self.all.contains(where: { $0.id == id }) else { return }
            self.all.insert(o, at: min(i, self.all.count))
        })
    }
    private var venterFerdig: [UUID: (Oppfolging, Int)] = [:]

    func remove(_ id: UUID) {
        all.removeAll { $0.id == id }
        save()
        // I køen til serveren har svart: feiler kallet, sendes det igjen i neste synk (før kom raden tilbake)
        fjernetHer.insert(id)
        lastetOpp.remove(id)
        ferdigKø.insert(id)
        lagreIDer()
        Task { await sendFerdigKø() }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["oppfolging-" + id.uuidString])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["oppfolging-" + id.uuidString])
    }

    /// Utsett påminnelsen
    func snooze(_ id: UUID, until date: Date) {
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        all[i].due = date
        save()
        let o = all[i]
        Task { await Self.schedule(o) }
        Task { await lastOpp(o) }
    }

    // MARK: Synk med serveren (Tor 17.12.2026): Mac og iPhone viser de samme, og Claude kan sette dem

    private struct Rad: Decodable {
        let id: UUID
        let message_id: String
        let konto: UUID
        let emne: String
        let til: String
        let til_adresse: String
        let sendt: String
        let frist: String
    }

    private static func dato(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }

    private static func lagreServer(_ o: Oppfolging) async -> Bool {
        let f = ISO8601DateFormatter()
        return (try? await PushAPI.rpc("brev_oppfolging_lagre", [
            "p_token": NSNull(), "p_id": o.id.uuidString, "p_message_id": o.messageID,
            "p_konto": o.accountID.uuidString, "p_emne": o.subject, "p_til": o.to,
            "p_til_adresse": o.toAddress, "p_sendt": f.string(from: o.sent), "p_frist": f.string(from: o.due),
        ])) != nil
    }

    /// Henter lista fra serveren. Den er fasit når den kan hentes; påminnelser som bare finnes her
    /// (laget før synken fantes, eller uten nett), lastes opp. En påminnelse som har vært lastet opp,
    /// men ikke står i lista lenger, er gjort ferdig på en annen enhet og tas bort her.
    private var synker = false
    private var sistSynk: Date?
    func synk(tving: Bool = false) async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        guard !synker else { return }
        if !tving, let sistSynk, Date().timeIntervalSince(sistSynk) < 60 { return }
        sistSynk = Date()
        synker = true
        defer { synker = false }
        await sendFerdigKø()
        // Det som lastes opp mens lista hentes, står ikke i den – derfor kopien fra før kallet
        let lastetOppFør = lastetOpp
        guard let data = try? await PushAPI.rpc("brev_oppfolging_liste", ["p_token": NSNull()]),
              let rader = try? JSONDecoder().decode([Rad].self, from: data) else { return }
        let påServer = Set(rader.map(\.id))
        let bareHer = all.filter {
            !påServer.contains($0.id) && !lastetOppFør.contains($0.id) && $0.sent > Date().addingTimeInterval(-60 * 86400)
        }
        for o in bareHer { await lastOpp(o) }
        lastetOpp.formUnion(påServer)
        lastetOpp.subtract(fjernetHer)
        var ny = rader.compactMap { r -> Oppfolging? in
            // Gjort ferdig her mens lista ble hentet, eller «ferdig» som ennå ikke har nådd serveren
            guard !fjernetHer.contains(r.id), !ferdigKø.contains(r.id) else { return nil }
            // «Ferdig» som venter på angrefristen: raden skal ikke komme tilbake fra serveren imens (ga dobbel rad ved Angre)
            guard venterFerdig[r.id] == nil else { return nil }
            guard let frist = Self.dato(r.frist) else { return nil }
            return Oppfolging(id: r.id, messageID: r.message_id, accountID: r.konto, subject: r.emne, to: r.til,
                              toAddress: r.til_adresse, sent: Self.dato(r.sendt) ?? Date(), due: frist)
        }
        ny += bareHer.filter { !fjernetHer.contains($0.id) && venterFerdig[$0.id] == nil }
        // Bare de som fortsatt finnes trenger å huskes
        lastetOpp.formIntersection(ny.map(\.id))
        lagreIDer()
        guard ny != all else { return }
        let fjernet = Set(all.map(\.id)).subtracting(ny.map(\.id))
        all = ny
        save()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: fjernet.map { "oppfolging-" + $0.uuidString })
        for o in ny where !o.isDue { await Self.schedule(o) }
    }

    /// Tar bort påminnelser der det har kommet svar (en e-post som viser til den du sendte)
    func check(against items: [MailItem]) {
        guard !all.isEmpty else { return }
        var svar = Set<String>()
        // Et autosvar (fraværsmelding) er ikke et svar (Tor 6.12.2026)
        // Heller ikke din egen e-post i samme tråd (kopi til deg selv) – før forsvant påminnelsen da
        for item in items where !item.erAutosvar && !item.fraMeg {
            for r in item.info.references ?? [] { svar.insert(r.description) }
            if let r = item.info.inReplyTo?.description { svar.insert(r) }
        }
        for o in all where svar.contains(o.messageID) { remove(o.id) }
    }

    private func save() {
        if let data = try? JSONEncoder().encode(all) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    private static func schedule(_ o: Oppfolging) async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        let content = UNMutableNotificationContent()
        content.title = "Ingen svar fra \(o.to)"
        content.body = "«\(o.subject.isEmpty ? "(uten emne)" : o.subject)» – vil du følge opp?"
        content.sound = .default
        content.threadIdentifier = "brev"   // én stabel for alle Brev-varsler (Tor 14.12.2026)
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: o.due)
        let request = UNNotificationRequest(identifier: "oppfolging-" + o.id.uuidString, content: content,
                                            trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        try? await UNUserNotificationCenter.current().add(request)
    }
}

extension Oppfolging {
    /// Ny e-post som følger opp den du sendte (svar i samme samtale)
    var composeContext: ComposeContext {
        var c = ComposeContext(accountID: accountID)
        c.to = toAddress
        c.subject = Emne.svar(subject)
        let rå = messageID.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
        if let mid = MessageID(messageID) ?? MessageID(rå) ?? MessageID("<" + rå + ">") {
            c.inReplyTo = mid
            c.references = [mid]
        }
        return c
    }
}
