import Foundation
import SwiftUI

// Felles for Regnskap og Brev (felles/Regnskap, 7.12.2026). Det som bare finnes i Regnskap-appen står bak #if REGNSKAP
// (satt i Regnskap-målets byggeinnstillinger).

@MainActor
final class Store: ObservableObject {
    @Published var data = RegnskapData.tom {
        didSet { Bilagsnavn.kjente = Dictionary(data.innboks.compactMap { b in (b.lokaltNavn ?? b.navn).map { (b.document_id, $0) } }, uniquingKeysWith: { a, _ in a }) }
    }
    @Published var laster = false
    @Published var feil: String?
    /// Kort beskjed etter noe som er gjort (f.eks. «Bokført»)
    @Published var melding: String?
    @Published var innlogget = API.innlogging.les() != nil
    @Published var angre: Angre?
    @Published var sistHentet: Date?
    /// Fanen som vises (så Oversikt kan sende Tor rett til Superføring)
    @Published var fane: Fane = .superforing
    enum Fane: Hashable { case fiken, superforing, innboks, salg, oversikt }
    /// Søknader om utgiftsdekning Brev har sendt til Fiken (0.25, Soknad.swift)
    @Published var soknader: [Soknad] = []
    /// Leverandørgjett per rad i Innboksen (regnes ut én gang per datasett)
    var gjettLager: [String: String] = [:]

    struct Angre: Identifiable {
        let id = UUID()
        let tekst: String
        let handling: () async -> Void
        /// Kjøres når fristen er over: boblen går ut eller erstattes av en ny – aldri ved Angre (feiljakt 12.12, K5).
        /// Står etter handling, så `Angre(tekst:) { … }` med etterstilt closure fortsatt er Angre-handlingen.
        var utfor: (() async -> Void)? = nil
    }

    init() {
        if let lagret = Mellomlager.les() { data = lagret.0; sistHentet = lagret.1 }
    }

    /// Ble last() kalt mens en henting pågikk? Da hentes det én gang til når den er ferdig.
    private var lastIgjen = false

    /// Henter alt på nytt. Pågår en henting alt, venter kallet til en ny henting etter den er ferdig – før avbrøt det
    /// stille, så et nettopp ført bilag kunne bli stående i listene (gjennomgang 21.12.2026, gk-felles-3-09).
    func last() async {
        guard innlogget else { return }
        if laster {
            lastIgjen = true
            // Avbrytes oppgaven, gir sleep seg med en gang – uten sjekken gikk løkka i tomgang (feiljakt 2026-12-22-ko-regnskap-10)
            while laster, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(150)) }
            return
        }
        laster = true
        defer { laster = false }
        repeat {
            lastIgjen = false
            await lastEn()
        } while lastIgjen && innlogget
    }

    private func lastEn() async {
        do {
            let ny = try await API.hentData()
            // Logget ut mens hentingen gikk: ellers la svaret regnskapet tilbake på enheten (feiljakt 2026-12-22-ko-regnskap-31)
            guard innlogget else { return }
            data = ny
            #if REGNSKAP
            await hentSoknader()
            #endif
            gjettLager = [:]
            sistHentet = Date()
            Mellomlager.lagre(ny)
        } catch let e as URLError where e.code == .notConnectedToInternet || e.code == .networkConnectionLost {
            // Uten nett: vis det som sist ble hentet
        } catch where erAvbrutt(error) {
            // Avbrutt av en nyere henting – ingen feil
        } catch {
            innlogget = API.innlogging.les() != nil
            if innlogget { feil = norskFeil(error) }
        }
    }

    /// Ber Supabase hente Fiken på nytt nå, og laster etter et lite øyeblikk.
    /// Venter til dataene er nye – for steder som trenger svaret (nytt bilag i innboksen).
    func oppdaterFraFiken() async {
        // Feilen svelges ikke lenger (gjennomgang 21.12.2026): den lagres i app_feil. Ventetiden står igjen – Fiken-synken
        // (fiken.start) sender kallene og svarene kommer inn i løpet av noen sekunder; runden merkes ferdig først etter 1–2 min.
        do { try await API.funksjon("oppdater", timeout: 30) }
        catch { API.loggFeil("Fikk ikke bedt Fiken-synken hente nytt: \(norskFeil(error))", sted: "oppdater") }
        try? await Task.sleep(for: .seconds(8))
        await last()
    }

    /// Dra-for-å-oppdatere og «Hent fra Fiken nå»: viser det som ligger i Supabase med en gang, ber Fiken-synken
    /// kjøre og laster på nytt i bakgrunnen når den er ferdig. Før hang snurren minst 8 s hver gang, og en feilet
    /// oppdatering ble svelget (feiljakt gj-b35-03).
    func oppdaterNa() async {
        await last()
        Task {
            do {
                try await API.funksjon("oppdater", timeout: 30)
            } catch {
                feil = "Fikk ikke hentet nytt fra Fiken: \(norskFeil(error))"
                return
            }
            try? await Task.sleep(for: .seconds(8))
            await last()
        }
    }

    func loggUt() {
        API.innlogging.loggUt()
        innlogget = false
        data = .tom
        Mellomlager.slett()
        // Bilagsfiler, lest bilagstekst, autolagrede føringer og lokale bilagsnavn skal ikke bli liggende etter
        // utlogging (gjennomgang 21.12.2026, gk-felles-3-15)
        FilHenter.slettAlt()
        BilagTekstLager.slettAlt()
        Autolagring.slettAlt()
    }

    func vis(_ a: Angre) {
        // En erstattet boble kan ikke angres lenger: fristen er over nå, så handlingen dens utføres
        if let forrige = angre, let u = forrige.utfor { Task { await u() } }
        withAnimation(.spring) { angre = a }
        let id = a.id
        Task {
            try? await Task.sleep(for: .seconds(6))
            if angre?.id == id {
                withAnimation(.spring) { angre = nil }
                await a.utfor?()
            }
        }
    }

    // MARK: Læring (lærer av titlene og kontoene i hele kjøpshistorikken, og av det Tor velger og retter i appen)

    /// Fiken-tekst kommer av og til feiltolket («mÃ¸te»): gjør den om til vanlig tekst
    static func reparerTekst(_ s: String) -> String {
        guard s.contains("Ã"), let d = s.data(using: .isoLatin1), let r = String(data: d, encoding: .utf8) else { return s }
        return r
    }

    private static let stoppord: Set<String> = ["oppgave", "betaling", "overføring", "kvittering", "faktura", "image", "jpeg", "varekjøp", "kortkjøp",
                                                "epost", "emne", "bilag", "vedlegg", "skjermbilde", "invoice", "receipt", "utlegg", "ikke"]

    static func ordnokler(_ tekst: String?) -> [String] {
        var sett = Set<String>()
        return reparerTekst(tekst ?? "").lowercased().split { !$0.isLetter }.map(String.init)
            .filter { $0.count >= 4 && !stoppord.contains($0) && sett.insert($0).inserted }.map { "ord:\($0)" }
    }

    /// Nøkler for et bilag/en linje: org.nr., mottaker og ord fra teksten.
    /// Ordene i `tekster` tas i rekkefølge – legg tittelen (beskrivelsen) først, så den alltid kommer med.
    static func laeringsnokler(orgnr: String?, navn: String?, tekster: [String?]) -> [String] {
        var n: [String] = []
        if let o = orgnr?.filter(\.isNumber), o.count == 9 { n.append("org:\(o)") }
        // «Ukjent» er Fikens tekst når avsenderen ikke er gjenkjent – ikke et navn å lære av
        if let m = navn.map(reparerTekst)?.trimmingCharacters(in: .whitespaces).lowercased(), m.count >= 3, m != "ukjent" { n.append("navn:\(m)") }
        var ord: [String] = []
        for t in tekster { for o in ordnokler(t) where !ord.contains(o) && ord.count < 8 { ord.append(o) } }
        return n + ord
    }

    /// Hver nøkkel har en telling per konto (historikken i Fiken + valgene i appen)
    private var laeringPerNokkel: [String: [Laering]] { Dictionary(grouping: data.laering ?? [], by: \.nokkel) }

    /// Beste konto ut fra alt appen har lært. Alle sporene stemmer sammen: org.nr., mottaker og hvert ord i tittelen.
    /// Et spor som alltid har gått til samme konto veier tungt; en mottaker eller et ord som har gått til mange
    /// ulike kontoer veier nesten ingenting – da er det tittelen som avgjør, ikke hva forrige kjøp ble ført på.
    /// `tittelord`: ord Tor selv har skrevet i beskrivelsen – de veier mest.
    func laertKonto(_ nokler: [String], tittelord: Set<String> = [], tillatt: (String) -> Bool = { _ in true })
        -> (konto: String, tekst: String?, hvorfor: String)? {
        let alle = laeringPerNokkel
        var sum: [String: Double] = [:]
        var best: [String: (vekt: Double, l: Laering, av: Int)] = [:]
        for n in Set(nokler) {
            let rader = (alle[n] ?? []).filter { tillatt($0.konto) }
            let total = rader.reduce(0) { $0 + $1.antall }
            guard total > 0 else { continue }
            let grunn: Double = n.hasPrefix("org:") ? 3 : n.hasPrefix("navn:") ? 2.5 : tittelord.contains(n) ? 3 : 1.5
            for r in rader {
                let andel = Double(r.antall) / Double(total)
                let v = grunn * andel * andel * Double(total) / Double(total + 1)
                sum[r.konto, default: 0] += v
                if v > (best[r.konto]?.vekt ?? 0) { best[r.konto] = (v, r, total) }
            }
        }
        guard let vinner = sum.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), vinner.value >= 0.4,
              let b = best[vinner.key] else { return nil }
        let n = b.l.nokkel
        let ganger = b.av == b.l.antall ? (b.av == 1 ? "én gang før" : "alle \(b.av) gangene") : "\(b.l.antall) av \(b.av) ganger"
        let hvorfor: String
        if n.hasPrefix("org:") { hvorfor = "Samme org.nr. som før – ført her \(ganger)" }
        else if n.hasPrefix("navn:") { hvorfor = "Samme mottaker som før – ført her \(ganger)" }
        else { hvorfor = "«\(n.dropFirst(4))» har gått til \(b.l.konto) \(ganger)" }
        return (vinner.key, b.l.tekst, hvorfor)
    }

    /// Hvor sannsynlig hver konto er ut fra det appen har lært (samme vekting som laertKonto).
    /// Brukes til å sortere kontovelgeren med de mest sannsynlige kontoene først.
    func kontoVekter(_ nokler: [String], tittelord: Set<String> = []) -> [String: Double] {
        let alle = laeringPerNokkel
        var sum: [String: Double] = [:]
        for n in Set(nokler) {
            let rader = alle[n] ?? []
            let total = rader.reduce(0) { $0 + $1.antall }
            guard total > 0 else { continue }
            let grunn: Double = n.hasPrefix("org:") ? 3 : n.hasPrefix("navn:") ? 2.5 : tittelord.contains(n) ? 3 : 1.5
            for r in rader {
                let andel = Double(r.antall) / Double(total)
                sum[r.konto, default: 0] += grunn * andel * andel * Double(total) / Double(total + 1)
            }
        }
        return sum
    }

    func laer(_ nokler: [String], konto: String, tekst: String?) {
        Task { _ = try? await API.rpc("regnskap_laer", ["p_nokler": nokler, "p_konto": konto, "p_tekst": tekst ?? ""]) }
        for n in Set(nokler.map { $0.lowercased() }) {
            // Valg i appen teller dobbelt (som i databasen)
            if let i = data.laering?.firstIndex(where: { $0.nokkel == n && $0.konto == konto }) {
                data.laering![i].antall += 2
                data.laering![i].tekst = tekst ?? data.laering![i].tekst
            } else {
                data.laering = (data.laering ?? []) + [Laering(nokkel: n, konto: konto, tekst: tekst, antall: 2)]
            }
        }
    }

    // MARK: Oppslag

    func konto(_ kode: String?) -> Konto? { data.kontoer.first { $0.kode == kode } }
    func kontaktnavn(_ id: Int?) -> String? { data.kontakter.first { $0.id == id }?.navn }
    var leverandorer: [Kontakt] { data.kontakter.filter(\.leverandor) }
    var kunder: [Kontakt] { data.kontakter.filter(\.kunde) }
    /// Kontoer som brukes til kjøp (4000–7999) først
    var kostnadskontoer: [Konto] { data.kontoer.filter { ("4000"..."7999").contains($0.kode) } }
    var inntektskontoer: [Konto] { data.kontoer.filter { ("3000"..."3999").contains($0.kode) } }
    var bankkontoer: [Bankkonto] { data.bank }

    #if REGNSKAP
    /// Antall ting som venter i Innboksen (Fiken + e-post som ikke er sendt videre)
    /// Samme tall som radene i Innboks: bilag i Fiken-innboksen + hvert ubehandlet e-postvedlegg (ikke antall e-poster)
    /// En søknad om utgiftsdekning teller som én rad, filene i den teller ikke (0.25)
    var innboksAntall: Int {
        soknader.count + data.innboks.filter { !iSoknad($0) }.count
            + data.epost.filter { !iSoknad(epost: $0) }.reduce(0) { $0 + $1.ubehandlede.count }
    }
    #endif
}

/// Siste svar lagres på telefonen, så appen åpner med innhold også uten nett
enum Mellomlager {
    private static var fil: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("regnskap.json")
    }
    private struct Lagret: Codable { let tid: Date; let data: Data }

    /// Løpenummer for lagringene, så en eldre lagring som blir ferdig sent ikke skriver over en nyere
    private static let rekke = Rekke()
    private final class Rekke: @unchecked Sendable {
        private let las = NSLock()
        private var siste = 0
        func ny() -> Int { las.lock(); defer { las.unlock() }; siste += 1; return siste }
        /// Kjører `skriv` bare når `nr` fortsatt er den nyeste lagringen (låsen holdes, så to skrivinger aldri krysser)
        func hvisNyest(_ nr: Int, _ skriv: () -> Void) { las.lock(); defer { las.unlock() }; if nr == siste { skriv() } }
    }

    /// Koder og skriver i bakgrunnen (ytelse 2026-12-22-yt-regnskap-02): før ble hele datasettet kodet til JSON to ganger
    /// og skrevet på hovedtråden rett før appen tegnes om etter hver henting. Filformatet er uendret. Siste utgave vinner.
    static func lagre(_ d: RegnskapData) {
        let nr = rekke.ny()
        let tid = Date()
        Task.detached(priority: .utility) {
            guard let rå = try? JSONEncoder().encode(d), let ut = try? JSONEncoder().encode(Lagret(tid: tid, data: rå)) else { return }
            rekke.hvisNyest(nr) { try? ut.write(to: fil, options: .completeFileProtection) }
        }
    }
    static func les() -> (RegnskapData, Date)? {
        guard let d = try? Data(contentsOf: fil), let l = try? JSONDecoder().decode(Lagret.self, from: d),
              let r = try? JSONDecoder().decode(RegnskapData.self, from: l.data) else { return nil }
        return (r, l.tid)
    }
    /// Slettingen teller som nyeste «lagring», så en skriving som ennå er underveis ikke legger fila tilbake etter utlogging
    static func slett() {
        let nr = rekke.ny()
        rekke.hvisNyest(nr) { try? FileManager.default.removeItem(at: fil) }
    }
}
