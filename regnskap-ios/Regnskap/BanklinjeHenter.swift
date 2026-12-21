import Foundation
import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif

/// Henter banklinjene fra Fiken og lagrer dem i Supabase (regnskap_banklinjer) uten at Tor ser noe (Tor 19.12.2026).
/// Før skjedde det bare når Tor åpnet appen, så serveren så ikke nye linjer før da. JBF leverer nye linjer én gang
/// i døgnet, til ukjent tid. To veier prøves en uke og evalueres 26.12.2026:
///   A (her): iOS vekker appen omtrent én gang i døgnet (bakgrunnsoppdatering) – kilde «app-bakgrunn».
///            Når Tor åpner appen selv, kjøres det samme med kilde «app-forgrunn», så vi ser forskjellen.
///   B: døgnjobben på PC-en «visning» (visning/banklinjer/) – kilde «visning-pc».
/// Hvert forsøk gir én rad i regnskap_hent_logg. Raden skrives FØR hentingen og fullføres etterpå, så et forsøk
/// iOS avbryter står igjen uten «ferdig» (avbrutt i regnskap_hent_status). Mislykket = innlogget false + Fikens tekst.
/// Fikens offisielle API har ikke banklinjene – kallene er nettside-kallene i ctx dok-fiken-web.
@MainActor
enum BanklinjeHenter {
    nonisolated static let oppgave = "no.sparhell.regnskap.banklinjer"

    enum Kilde: String { case bakgrunn = "app-bakgrunn", forgrunn = "app-forgrunn" }

    private static var pagar = false
    /// Forgrunn: høyst én logget henting per halvtime, så det ikke blir en rad hver gang Tor bytter app
    private static var sistForgrunn: Date?

    static func forgrunn() async {
        #if os(iOS)
        // Vekket iOS appen i bakgrunnen, er det ikke Tor som åpnet den
        guard UIApplication.shared.applicationState == .active else { return }
        #endif
        if let s = sistForgrunn, Date().timeIntervalSince(s) < 30 * 60 { return }
        // Ikke logget inn i Supabase ennå (rett etter oppstart): prøv igjen neste gang appen blir aktiv
        if await kjor(.forgrunn) { sistForgrunn = Date() }
    }

    /// Henter nye linjer fra banken (samleNye) og alle ikke-førte linjer på alle aktive kontoer, og lagrer dem.
    /// Svarer false når ingenting ble forsøkt (henting pågår, eller ingen Supabase-innlogging til loggen).
    @discardableResult
    static func kjor(_ kilde: Kilde) async -> Bool {
        guard !pagar else { return false }
        pagar = true
        defer { pagar = false }
        #if os(iOS)
        let plattform = "iphone"
        #else
        let plattform = "mac"
        #endif
        var detaljer: [String: Any] = ["plattform": plattform, "versjon": Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""]
        // Uten Supabase-innlogging kan verken loggen eller lagringen skrives – da finnes det ingenting å gjøre
        guard let id = try? await loggStart(kilde, detaljer) else { return false }

        let web = FikenWeb.delt
        await web.sjekk(forny: true)
        guard web.innlogget == true else {
            await loggFerdig(id, innlogget: false, nye: nil, totalt: nil,
                             feil: web.innlogget == nil
                                ? "Fiken svarte ikke (uten nett eller feil hos Fiken) – innloggingen ble ikke sjekket."
                                : "Fiken-innloggingen i appen har gått ut (bank/bkbf/kontoer svarte ikke innlogget).",
                             detaljer: detaljer)
            return true
        }
        var nye = 0
        var totalt = 0
        var feil: [String] = []
        var perKonto: [[String: Any]] = []
        do {
            let k = try await web.get("bank/bkbf/kontoer")
            let kontoer = k.a.filter { $0["bankkontoId"].i != nil && !$0["bankkontoInfo"]["inaktiv"].b }
            for j in kontoer {
                guard let kid = j["bankkontoId"].i else { continue }
                let kode = j["kontokode"].s ?? j["bankkontoInfo"]["kontokode"].s ?? ""
                var info: [String: Any] = ["konto": kode]
                do {
                    _ = try await web.post("bank/bkbf/samleNyeKontoutskriftlinjer?bankkonto=\(kid)")
                } catch {
                    // Linjene som alt ligger i Fiken, hentes likevel
                    info["samle_feil"] = norskFeil(error)
                }
                var alle: [[String: Any]] = []
                var side = 0
                var antall = 0
                // Oppgir ikke Fiken antallet, er lista «ukjent», ikke komplett – da merkes ingen linjer som behandlet (feiljakt 2026-12-22-fe-visning-1)
                var antallKjent = false
                while side < 20 {
                    let s = try await web.get("bank/bkbf/linjer?bankkonto=\(kid)&inkluderBehandlet=false&inkluderIgnorert=true&nyesteForst=false&pageNumber=\(side)")
                    let data = s["data"].a
                    antallKjent = s["totalResults"].i != nil
                    antall = s["totalResults"].i ?? 0
                    for d in data {
                        let l = Banklinje(d)
                        alle.append(["id": l.id, "dato": l.dato, "belop": l.kroner, "tittel": l.tittel,
                                     "tekst": l.tekst, "mottaker": l.mottaker ?? "", "ignorert": l.ignorert])
                    }
                    if data.isEmpty || (antallKjent && alle.count >= antall) { break }
                    side += 1
                }
                let komplett = antallKjent && alle.count >= antall
                let svar = try await API.rpc("regnskap_banklinjer_lagre", ["p_konto": kode, "p_linjer": alle, "p_komplett": komplett])
                let n = Int(String(data: svar, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0
                nye += n
                totalt += alle.count
                info["linjer"] = alle.count
                info["nye"] = n
                info["komplett"] = komplett
                perKonto.append(info)
            }
        } catch {
            feil.append(norskFeil(error))
        }
        detaljer["kontoer"] = perKonto
        let samleFeil = perKonto.compactMap { $0["samle_feil"] as? String }
        if !samleFeil.isEmpty { feil.append("samleNye: " + samleFeil.joined(separator: "; ")) }
        await loggFerdig(id, innlogget: web.innlogget ?? false, nye: nye, totalt: totalt,
                         feil: feil.isEmpty ? nil : feil.joined(separator: " | "), detaljer: detaljer)
        return true
    }

    private static func loggStart(_ kilde: Kilde, _ detaljer: [String: Any]) async throws -> Int {
        let d = try await API.rpc("regnskap_hent_logg_start", ["p_kilde": kilde.rawValue, "p_detaljer": detaljer])
        guard let id = Int(String(data: d, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") else {
            throw FikenWeb.Feil(errorDescription: "Loggen svarte uten id")
        }
        return id
    }

    private static func loggFerdig(_ id: Int, innlogget: Bool, nye: Int?, totalt: Int?, feil: String?, detaljer: [String: Any]) async {
        var b: [String: Any] = ["p_id": id, "p_innlogget": innlogget, "p_detaljer": detaljer]
        if let nye { b["p_nye_linjer"] = nye }
        if let totalt { b["p_totalt_linjer"] = totalt }
        if let feil { b["p_feil"] = feil }
        _ = try? await API.rpc("regnskap_hent_logg_ferdig", b)
    }

    #if os(iOS)
    /// Ber iOS om å vekke appen tidligst neste morgen kl. 05. iOS bestemmer selv det faktiske tidspunktet
    /// (ut fra når Tor pleier å bruke appen, strøm og nett), så klokkeslettet i loggen er det iOS valgte.
    static func planlegg() {
        let r = BGAppRefreshTaskRequest(identifier: oppgave)
        let kal = Calendar.current
        var neste = kal.date(bySettingHour: 5, minute: 0, second: 0, of: Date()) ?? Date()
        if neste <= Date().addingTimeInterval(60 * 60) { neste = kal.date(byAdding: .day, value: 1, to: neste) ?? neste }
        r.earliestBeginDate = neste
        try? BGTaskScheduler.shared.submit(r)
    }

    /// Kjøres når iOS vekker appen i bakgrunnen
    static func bakgrunn() async {
        planlegg()
        await kjor(.bakgrunn)
    }
    #endif
}
