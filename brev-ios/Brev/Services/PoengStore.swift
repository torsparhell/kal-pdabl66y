import Foundation
import SwiftUI
import Felles
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Poeng i Brev, i samme system som Gjøreliste (Tor 3.12.2026):
/// - Arkiverer du en e-post med gjøremål, er gjøremålet gjort: full poeng, og det teller i dagsmålet.
///   Unntak (22.12.2026): har gjøremålet dato fram i tid, står det igjen – «Huk av og arkiver» huker det av.
/// - Arkiverer du en e-post uten gjøremål: 2 poeng (ikke dagsmålet). Regler som arkiverer gir ingenting.
/// - Svar uten gjøremål: 10 poeng, og teller som «ut» i dagsmålet «mer ut enn inn».
/// - Tom innboks: +25 første gang hver dag, og en egen rekke.
/// Poengene vises med en gang (i angre-boblen og i poengene), og lagres når angre-tiden er over.
@MainActor
final class PoengStore: ObservableObject {
    static let shared = PoengStore()

    @Published private(set) var status: GjorelisteAPI.PoengStatus?
    /// «+30» som spretter opp ved poengene en liten stund
    @Published private(set) var gevinst: (id: UUID, poeng: Int)?
    /// Tom innboks i dag: vises i den tomme lista
    @Published private(set) var tomFeiring: (poeng: Int, rekke: Int)?

    /// Gjøremålene (settes av appen), så Brev vet hvilke e-poster som er gjøremål
    weak var tasks: TaskStore?

    private var sisteHenting: Date?

    func oppdater(tving: Bool = false) async {
        if !tving, let s = sisteHenting, Date().timeIntervalSince(s) < 20 { return }
        sisteHenting = Date()
        if let s = try? await GjorelisteAPI.poengStatus() { status = s }
    }

    /// Gjøremålet til en e-post som hukes av når den arkiveres (åpent og ikke gjentakende)
    func gjoremal(for item: MailItem) -> GjorelisteAPI.LinkedTask? {
        guard !beholdGjoremal.contains(item.id) else { return nil }
        guard let t = tasks?.task(for: item), t.kanHukesAv else { return nil }
        // Dato fram i tid: bare «Huk av og arkiver» huker av, ikke vanlig arkivering (22.12.2026)
        if t.fram == true, !hukAvLikevel.contains(item.id) { return nil }
        return t
    }

    /// «Huk av og arkiver»: gjøremålet hukes av selv om datoen er fram i tid. Tas bort når arkiveringen er lagret eller angret.
    private(set) var hukAvLikevel: Set<String> = []
    func hukAvVedArkivering(_ items: [MailItem]) { hukAvLikevel.formUnion(items.map(\.id)) }

    /// «Arkiver, behold gjøremålet» (ønskeliste 18.12.2026): disse e-postene arkiveres uten at gjøremålet
    /// hukes av – de gir 2 poeng som vanlig arkivering. Tas bort når arkiveringen er lagret eller angret.
    private(set) var beholdGjoremal: Set<String> = []

    func behold(_ items: [MailItem], feil: @escaping @MainActor (String) -> Void = { _ in }) {
        beholdGjoremal.formUnion(items.map(\.id))
        let mids = items.compactMap(TaskStore.messageID)
        // Arkiveringen venter i angre-tiden (5 s), så databasen rekker å få beskjed før e-posten flyttes.
        // Feiler kallet, krysses gjøremålet av likevel: ett forsøk til, så får Tor vite det (feiljakt 20.12.2026)
        Task {
            do {
                try await GjorelisteAPI.behold(messageIDs: mids)
            } catch {
                try? await Task.sleep(for: .seconds(1))
                do {
                    try await GjorelisteAPI.behold(messageIDs: mids)
                } catch {
                    Feillogg.logg("behold-gjoremal", "Fikk ikke sagt fra om at gjøremålet skal beholdes", feil: error)
                    feil("Fikk ikke sagt fra til Gjøreliste. Gjøremålet kan bli krysset av – angre arkiveringen og prøv igjen.")
                }
            }
        }
    }

    /// Poengene arkiveringen gir, til angre-boblen
    func forArkiv(_ item: MailItem) -> Int { gjoremal(for: item).map { $0.pts ?? 10 } ?? 2 }

    /// Vis poengene med en gang (lagres først når angre-tiden er over)
    func vis(_ poeng: Int, lukket: Int = 0) {
        guard poeng > 0 else { return }
        if var s = status { s.poeng += poeng; s.lukket += lukket; status = s }
        let id = UUID()
        withAnimation(.spring(duration: 0.35, bounce: 0.45)) { gevinst = (id, poeng) }
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            if gevinst?.id == id { withAnimation(.easeOut(duration: 0.3)) { gevinst = nil } }
        }
    }

    /// Angret før angre-tiden var over: ta poengene bort igjen
    func angreVist(_ item: MailItem) {
        let g = gjoremal(for: item)
        if var s = status { s.poeng -= forArkiv(item); s.lukket -= g == nil ? 0 : 1; status = s }
        beholdGjoremal.remove(item.id)
        hukAvLikevel.remove(item.id)
    }

    /// Arkiveringen er gjort (angre-tiden er over): huk av gjøremålet, eller gi 2 poeng
    func arkivert(_ item: MailItem) async {
        await hukAvKøen()
        defer { beholdGjoremal.remove(item.id); hukAvLikevel.remove(item.id) }
        if let t = gjoremal(for: item) {
            do {
                if let done = try await GjorelisteAPI.complete(taskID: t.id, done: true) {
                    NotificationCenter.default.post(name: .brevGjoremalFullfortStille, object: nil, userInfo: ["id": done.id])
                }
            } catch {
                // Uten nett: huskes og hukes av neste gang, i stedet for å bli borte (feiljakt b09-07)
                leggIKøen(t.id)
            }
        } else {
            await poengMedKø("arkiv")
        }
        await oppdater(tving: true)
    }

    private static let køNøkkel = "brev.avhukingKo"

    /// Gjøremål som ikke kunne hukes av nå (uten nett) – hukes av ved neste oppdatering
    func leggIKøen(_ id: String) {
        var kø = UserDefaults.standard.stringArray(forKey: Self.køNøkkel) ?? []
        if !kø.contains(id) { kø.append(id) }
        UserDefaults.standard.set(kø, forKey: Self.køNøkkel)
    }

    private static let poengKøNøkkel = "brev.poengKo"

    /// Poeng som ikke nådde serveren (uten nett) legges i kø og sendes neste gang, som avhukingene – så boblen
    /// aldri viser poeng som aldri blir lagret (gk-brev-1-14)
    private func poengMedKø(_ hendelse: String, id: String? = nil, tekst: String? = nil) async {
        // Fast nøkkel per hendelse: sendes den på nytt etter et tidsavbrudd der serveren likevel tok imot, teller
        // den ikke to ganger. Bare nett- og tidsfeil legges i køen – feil som aldri går over (utlogget, avvist av
        // serveren) ble prøvd på nytt i det uendelige (fe-brev-10).
        let nokkel = UUID().uuidString
        do {
            try await GjorelisteAPI.poeng(hendelse, id: id, tekst: tekst, nokkel: nokkel)
            return
        } catch is URLError {
            // legges i køen under
        } catch {
            Feillogg.logg("brev-poeng", "Poengene ble ikke lagret (\(hendelse))", feil: error)
            return
        }
        var kø = UserDefaults.standard.array(forKey: Self.poengKøNøkkel) as? [[String: String]] ?? []
        var p = ["h": hendelse, "n": nokkel]
        if let id { p["id"] = id }
        if let tekst { p["t"] = String(tekst.prefix(200)) }
        kø.append(p)
        UserDefaults.standard.set(Array(kø.suffix(200)), forKey: Self.poengKøNøkkel)
    }

    private var senderPoengKø = false
    private func sendPoengKøen() async {
        guard !senderPoengKø else { return }
        senderPoengKø = true
        defer { senderPoengKø = false }
        let kø = UserDefaults.standard.array(forKey: Self.poengKøNøkkel) as? [[String: String]] ?? []
        guard !kø.isEmpty else { return }
        var igjen: [[String: String]] = []
        for p in kø {
            guard let h = p["h"] else { continue }
            do {
                try await GjorelisteAPI.poeng(h, id: p["id"], tekst: p["t"], nokkel: p["n"])
            } catch is URLError {
                igjen.append(p)   // fortsatt uten nett: prøves neste gang
            } catch {
                // Avvist av serveren eller utlogget: går aldri over, så den tas ut av køen
                Feillogg.logg("brev-poeng", "Poeng i kø ble avvist (\(h))", feil: error)
            }
        }
        // Det som ble lagt i køen mens den ble sendt, beholdes (kontroll 22.12.2026)
        let nå = UserDefaults.standard.array(forKey: Self.poengKøNøkkel) as? [[String: String]] ?? []
        let nye = nå.filter { p in !kø.contains { $0["n"] == p["n"] } }
        UserDefaults.standard.set(igjen + nye, forKey: Self.poengKøNøkkel)
    }

    /// Gjøremål som skulle vært huket av da e-posten ble arkivert uten nett
    func hukAvKøen() async {
        await sendPoengKøen()
        let kø = UserDefaults.standard.stringArray(forKey: Self.køNøkkel) ?? []
        guard !kø.isEmpty else { return }
        var igjen: [String] = []
        for id in kø {
            do {
                if let done = try await GjorelisteAPI.complete(taskID: id, done: true) {
                    NotificationCenter.default.post(name: .brevGjoremalFullfortStille, object: nil, userInfo: ["id": done.id])
                }
            } catch {
                igjen.append(id)
            }
        }
        UserDefaults.standard.set(igjen, forKey: Self.køNøkkel)
    }

    /// Svar levert uten gjøremål: 10 poeng og én «ut» i dagsmålet
    func svar(messageID: String?, tekst: String) async {
        vis(10, lukket: 1)
        await poengMedKø("svar", id: messageID ?? UUID().uuidString, tekst: tekst)
        await oppdater(tving: true)
    }

    /// Innboksen er tom: +25 første gang i dag
    func tomInnboks() async {
        guard status?.tom_i_dag != true else {
            if let s = status { tomFeiring = (0, s.tom_rekke) }
            return
        }
        guard let s = try? await GjorelisteAPI.poeng("tom") else { return }
        status = s
        if s.ny == true {
            tomFeiring = (25, s.tom_rekke)
            vis(25)
            #if os(iOS)
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            #else
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            #endif
        } else {
            tomFeiring = (0, s.tom_rekke)
        }
    }

    /// Innboksen har fått e-post igjen
    func ikkeTom() { tomFeiring = nil }
}

extension Notification.Name {
    /// Gjøremålet er huket av fra Brev uten egen boble (arkivering viser poengene i angre-boblen)
    static let brevGjoremalFullfortStille = Notification.Name("brevGjoremalFullfortStille")
}
