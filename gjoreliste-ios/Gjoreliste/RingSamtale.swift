import Felles
import Foundation

// «Ring meg»-samtalen i Gjøreliste, skilt ut fra Ring.swift (kontrollrunden 26.12.2026) så den kan prøves uten
// telefon: Ring.swift har CallKit, anropspush og posisjon, her ligger bare hva som sies, hva svaret betyr og hva som
// lagres. Samtalen snakker med telefonen gjennom `RingPrat` (den ekte er `Ringer` i felles/Ring).

/// Det samtalen trenger av telefonen: si noe, og høre svaret.
@MainActor
protocol RingPrat: AnyObject {
    var kanLytte: Bool { get }
    func si(_ tekst: String) async
    /// Det han svarte, i egne ord. nil = hørte ingenting.
    func vent() async -> String?
}

/// Reglene som ikke trenger telefonen.
enum RingRegler {
    private static let tarDetNokkel = "ringTarDet"
    private static let hjemNokkel = "ringNaarHjemme"

    /// Oppgavene han har svart «jeg tar det» på: de ringer igjen neste gang, og da spørres det om de ble gjort.
    static var tarDet: Set<String> { Set(UserDefaults.standard.stringArray(forKey: tarDetNokkel) ?? []) }
    static func husk(_ id: String, tarDet paa: Bool) {
        var s = tarDet
        if paa { s.insert(id) } else { s.remove(id) }
        UserDefaults.standard.set(Array(s), forKey: tarDetNokkel)
    }

    /// Oppgavene han har sagt han tar i kveld eller når han kommer hjem.
    static var naarHjemme: Set<String> { Set(UserDefaults.standard.stringArray(forKey: hjemNokkel) ?? []) }
    static func husk(_ id: String, naarHjemme paa: Bool) {
        var s = naarHjemme
        if paa { s.insert(id) } else { s.remove(id) }
        UserDefaults.standard.set(Array(s), forKey: hjemNokkel)
    }

    /// Kan stedet ringe nå? Én samtale per sted i halvtimen. Har han sagt «jeg tar det» om noe av det DENNE samtalen
    /// gjelder, ringer det igjen etter to minutter (Tor 24.12.2026). Før gjaldt de to minuttene alle steder så lenge én
    /// oppgave var lovet, så en pakke ved en butikk kunne ringe flere ganger på få minutter (kontroll 26.12.2026).
    static func kanRinge(sekunderSidenSist: TimeInterval, oppgaver: [String], lovet: Set<String>) -> Bool {
        sekunderSidenSist > (oppgaver.contains(where: lovet.contains) ? 2 * 60 : 30 * 60)
    }
}

@MainActor
struct RingSamtale {
    let store: Store
    /// Ordlyden (config «ring_tekster»)
    var tekst: @MainActor (_ id: String, _ verdier: [String: String]) -> String
    /// Svaret tolket på telefonen når nettet ikke svarer: «gjort», «tar_det», «ikke_naa» eller nil
    var utenNett: @MainActor (String) -> String?
    /// Holder appen våken til det han svarte er lagret og sendt, også etter at han har lagt på. Svaret kalles til slutt.
    var holdVaaken: @MainActor () -> (@MainActor () -> Void) = { {} }
    /// Nytt sted å passe på når han skal ha det når han kommer hjem
    var nyttSted: @MainActor () async -> Void = {}
    /// Så lenge ventes det på tolkingen før stemmen sier «et øyeblikk», og så lenge ventes det på sendingen til slutt
    var tregTolking: Double = 2
    var fristForSending: Double = 12

    struct Tolkning: Decodable { let handling: String; var til: String?; var svar: String? }

    private func t(_ id: String, _ verdier: [String: String] = [:]) -> String { tekst(id, verdier) }

    private func opplest(_ o: TaskRow) -> String {
        var s = o.t
        if !s.hasSuffix(".") { s += "." }
        if let hvem = o.src?.compactMap({ $0.who }).first?.split(separator: " ").first {
            s += t("bedt_av", ["hvem": String(hvem)])
        }
        return s
    }

    /// Haiku tolker det han sa (gjoreliste-ring). Uten nett gjelder «gjort», «jeg tar det» og «ikke nå».
    private func tolk(_ o: TaskRow, _ sagt: String) async -> Tolkning {
        do {
            let data = try await API.shared.funksjon("gjoreliste-ring", ["task_id": o.id, "tekst": sagt], timeout: 10)
            return try JSONDecoder().decode(Tolkning.self, from: data)
        } catch {
            Feillogg.logg("ring", "Fikk ikke tolket svaret: \(error.localizedDescription)", feil: error)
            return Tolkning(handling: utenNett(sagt) ?? "uklart")
        }
    }

    /// Tolkingen går i en egen jobb som ikke avbrytes når han legger på – ellers ble nettkallet avbrutt og svaret borte.
    /// Tar den tid (dårlig nett idet han går ut døra), sier stemmen «et øyeblikk» i stedet for å være stille.
    private func tolkOgSiFra(_ o: TaskRow, _ sagt: String, _ r: RingPrat) async -> Tolkning {
        let jobb = Task { @MainActor in await tolk(o, sagt) }
        let iTide = await Frist.vent(sekunder: tregTolking) { _ = await jobb.value }
        if !iTide { await r.si(t("vent")) }
        return await jobb.value
    }

    /// Lagrer det han svarte, og sier det så. Lagringen ligger på telefonen med en gang; sendingen ventes det ikke på her.
    private func utfor(_ v: Tolkning, _ o: TaskRow, _ r: RingPrat) async {
        if v.handling != "uklart" {
            RingRegler.husk(o.id, tarDet: v.handling == "tar_det")
            RingRegler.husk(o.id, naarHjemme: v.handling == "hjemme")
        }
        let reserve: String
        switch v.handling {
        case "gjort":
            await store.complete(o)
            reserve = "gjort"
        case "tar_det", "hjemme":
            reserve = "tar_det"
        case "utsett":
            if let til = v.til { await store.utsett(o, til: til) }
            reserve = "ikke_naa"
        case "ikke_naa":
            await store.ikkeNaa(o)
            reserve = "ikke_naa"
        case "ikke_viktig", "feil":
            await store.settRing(o.id, false)
            reserve = "ikke_naa"
        default:
            reserve = "uklart"
        }
        await r.si(v.svar.flatMap { $0.isEmpty ? nil : $0 } ?? t(reserve))
        if v.handling == "hjemme" { await nyttSted() }
    }

    /// Prøveanropet fra Innstillinger: ingen oppgaver, bare «hører du meg».
    private func prove(_ r: RingPrat, _ sporsmal: String) async {
        await r.si(t("prove") + sporsmal)
        guard r.kanLytte else { return }
        let hort = await r.vent()
        switch hort.flatMap({ utenNett($0) }) {
        case "gjort": await r.si(t("prove_gjort"))
        case "ikke_naa": await r.si(t("prove_ikke_naa"))
        case "tar_det": await r.si(t("prove_tar_det"))
        default: await r.si(t("prove_uten_svar"))
        }
    }

    /// Selve samtalen: les en oppgave, hør svaret, lagre, neste.
    /// Legger han på, avbrytes jobben dette går i. Et svar som alt er hørt, tolkes og lagres likevel (kontroll 26.12.2026:
    /// «gjort» og rett på gikk tapt, og oppgaven ringte igjen).
    func manus(_ r: RingPrat, _ oppgaver: [TaskRow]) async {
        let sporsmal = r.kanLytte ? t("sporsmal") : ""
        if oppgaver.isEmpty { await prove(r, sporsmal); return }
        let slipp = holdVaaken()
        // Si hva samtalen er før gjøremålet (Tor 23.12.2026: rakk ikke å forstå hva som skjer)
        // Innledningen leses i samme setning som det første gjøremålet, uten egen pause
        var innledning = t("innledning")
        for o in oppgaver {
            if Task.isCancelled { break }
            let start = RingRegler.tarDet.contains(o.id) ? t("innledning_igjen") : innledning
            await r.si(start + opplest(o) + sporsmal)
            innledning = ""
            guard r.kanLytte else { continue }
            guard let sagt = await r.vent() else {
                if Task.isCancelled { break }
                await r.si(t("uten_svar"))
                continue
            }
            await utfor(await tolkOgSiFra(o, sagt, r), o, r)
        }
        if !Task.isCancelled { await r.si(t("avslutning")) }
        // Sendingen til slutt, med frist: før ventet stemmen på køen før hvert svar, og med dårlig nett ble det stille
        // i ti sekunder eller mer (kontroll 26.12.2026). Det som ikke rekker fram, ligger i køen og sendes senere.
        await Frist.vent(sekunder: fristForSending) { await store.ventPaKo() }
        slipp()
    }
}
