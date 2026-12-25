import Felles
import SwiftUI
import UIKit

// BARE i grenen skjermbilder/budsjett (Tor 25.12.2026). Viser appens ekte skjermer med OPPDIKTEDE data, uten
// innlogging og uten nett. Appen startes med -skjermbilde <navn>[_<side>]. Alt av kontoer, beløp og butikker er funnet på.

typealias J = [String: Any]

@MainActor
enum Skjerm {
    nonisolated static let raa = UserDefaults.standard.string(forKey: "skjermbilde") ?? ""
    nonisolated static var paa: Bool { !raa.isEmpty }
    nonisolated static let deler = raa.split(separator: "_").map(String.init)
    nonisolated static var navn: String { deler.first ?? "" }
    nonisolated static var side: Int { deler.count > 1 ? Int(deler[1]) ?? 1 : 1 }
    nonisolated static func er(_ n: String) -> Bool { navn == n }
    nonisolated static var tom: Bool { navn.hasSuffix("-tom") }
    nonisolated static var fane: String {
        if navn.hasPrefix("kontoer") { return "k" }
        if navn.hasPrefix("plan") && !navn.hasPrefix("planl") { return "p" }
        return "b"
    }

    static func forbered() {
        guard paa else { return }
        UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
        UserDefaults.standard.set(["nb-NO"], forKey: "AppleLanguages")
        UserDefaults.standard.set("nb_NO", forKey: "AppleLocale")
        Mellomlager.slettAlt(); BudsjettKo.slett()
        if er("budsjett-utennett") {
            Mellomlager.lagre(data("oversikt", [:]), "oversikt", ["maned": Fmt.iso(Date().forsteIManed)])
            Mellomlager.lagre(data("kategorier", [:]), "kategorier", [:])
            let b = try! JSONSerialization.data(withJSONObject: ["kategori_id": "k2", "maned": mnd(0), "belop": 2500.0] as J)
            BudsjettKo.skriv([BudsjettOp(handling: "fordel", body: b, maned: mnd(0)), BudsjettOp(handling: "fordel", body: b, maned: mnd(0))])
        }
    }

    // MARK: Svar i stedet for nett

    nonisolated static func svar(_ handling: String, _ body: J) async throws -> Data {
        if navn == "budsjett-utennett" { throw URLError(.notConnectedToInternet) }
        if navn == "budsjett-laster" { try await Task.sleep(for: .seconds(600)) }
        if navn == "framover-feil", handling == "prognose" { throw APIError.http(503, "{}") }
        if navn == "inntekter-feil", handling == "inntekter" { throw APIError.http(503, "{}") }
        if navn == "framtid-feil", handling == "prognose" { throw APIError.http(503, "{}") }
        if navn == "plan-feil", handling == "plan" || handling == "historikk" { throw APIError.http(503, "{}") }
        return data(handling, body)
    }

    nonisolated static func mnd(_ n: Int) -> String { Fmt.iso(Date().forsteIManed.leggTilManeder(n)) }
    nonisolated static func dag(_ n: Int) -> String { Fmt.iso(Date().addingTimeInterval(Double(n) * 86400)) }

    nonisolated static func data(_ handling: String, _ body: J) -> Data {
        let j: J
        switch handling {
        case "stempel": j = ["s": "1"]
        case "oversikt": j = oversikt(body["maned"] as? String ?? mnd(0))
        case "kategorier": j = kategorier()
        case "transaksjoner": j = ["transaksjoner": filtrer(body)]
        case "plan": j = plan()
        case "historikk": j = historikk()
        case "pengealder_historikk": j = ["alder": tom ? [J]() : (0..<18).map { ["maned": mnd($0 - 17), "dager": 12 + $0 * 2] as J }]
        case "planlagte": j = ["planlagte": tom ? [J]() : planlagte]
        case "planlagte_kjor": j = ["fort": 0]
        case "undergrupper": j = ["undergrupper": tom ? [J]() : undergrupper]
        case "regler": j = ["regler": tom ? [J]() : [
            ["id": "r1", "monster": "EKSEMPELBUTIKKEN", "kategori": "Dagligvarer"],
            ["id": "r2", "monster": "OPPDIKTET KAFFEBAR OG BAKERI AVDELING JERNBANETORGET", "kategori": "Kafé/restaurant"],
            ["id": "r3", "monster": "VIPPS*NAVN NAVNESEN", "kategori": "Gaver, bursdager og jul til hele familien"]] as [J]]
        case "skjulte_kontoer": j = ["kontoer": tom ? [J]() : [
            ["id": "a9", "navn": "Gammel konto", "type": "brukskonto", "pa_budsjett": false, "bank": "Eksempelbanken"],
            ["id": "a8", "navn": "Sparekonto med et veldig langt navn fra banken", "type": "sparekonto", "pa_budsjett": false, "bank": "Sparebanken Eksempelvik og Omegn"]] as [J]]
        case "banker": j = ["banker": [["navn": "Eksempelbanken", "land": "NO"], ["navn": "Oppdiktet Kort", "land": "NO", "beta": true, "maks_dager": 90],
                                       ["navn": "Sparebanken Eksempelvik, Omegn og Nabokommunene", "land": "NO", "maks_dager": 180]] as [J]]
        case "inntekter": j = inntekter()
        case "prognose": j = prognose(body["til"] as? String ?? mnd(12))
        case "prognose_historikk": j = ["rader": (1...12).map { ["id": "h\($0)", "navn": body["kategori_id"] == nil ? "Eksempelarbeidsgiver AS" as Any : NSNull(), "dato": mnd(-$0), "belop": 40000.0 + Double($0 * 317)] as J }]
        case "flytt_forslag": j = ["forslag": ["x0": "k7", "x3": "k9"]]
        default: j = ["ok": true, "id": "ny", "nye": 0, "koblinger": 0]
        }
        return try! JSONSerialization.data(withJSONObject: j)
    }

    nonisolated static func kat(_ id: String, _ navn: String, _ f: Double, _ a: Double, _ t: Double, _ e: J = [:]) -> J {
        (["id": id, "navn": navn, "fordelt": f, "aktivitet": a, "tilgjengelig": t] as J).merging(e) { $1 }
    }
    nonisolated static var grupper: [(String, String, [J])] {
        [("g1", "Faste kostnader", [
            kat("k1", "Husleie og felleskostnader til borettslaget", 11111, -11111, 0, ["mal_type": "manedlig", "mal_belop": 11111.0, "mal_behov": 0.0, "snitt12": 11111.0]),
            kat("k2", "Strøm", 2222, -1987, 235, ["mal_type": "manedlig", "mal_belop": 2500.0, "mal_behov": 278.0, "snitt12": 2104.0]),
            kat("k3", "Forsikring", 1234, 0, 4321, ["mal_type": "innen_dato", "mal_belop": 9999.0, "mal_dato": mnd(5), "mal_behov": 1135.0]),
            kat("k4", "Mobil og internett", 999, -1099, -100, ["snitt12": 1050.0]),
            kat("k13", "Studielån", 2345, 0, 2345)]),
         ("g2", "Variable kostnader", [
            kat("k5", "Dagligvarer", 7777, -8123, -346, ["snitt12": 7650.0, "notat": "Oppdiktet notat om at vi skal handle sjeldnere og større."]),
            kat("k6", "Reise og kollektiv", 1500, -432, 1068),
            kat("k7", "Kafé/restaurant", 800, -1234, -434, ["kreditt_over": 434.0]),
            kat("k8", "Klær", 0, 0, 0),
            kat("k14", "Diverse", 5000, -4321, 679, ["snitt12": 5432.0]),
            kat("k9", "Gaver, bursdager og jul til hele familien", 500, -250, 1750)]),
         ("g3", "Sparemål", [
            kat("k10", "Buffer", 3000, 0, 1234567, ["mal_type": "saldo", "mal_belop": 1500000.0, "mal_behov": 265433.0]),
            kat("k11", "Ferie", 2000, 0, 12345),
            kat("k15", "Trening", 499, -499, 0, ["mal_type": "manedlig", "mal_belop": 499.0, "mal_behov": 0.0])]),
         ("g4", "Kredittkortbetalinger", [
            kat("k12", "Eksempelkortet", 0, -3456, 3456, ["spesial": "kortbetaling", "kort_konto_id": "a3"])])]
    }
    nonisolated static func oversikt(_ m: String) -> J {
        if tom { return ["maned": m, "klar_til_fordeling": 0.0, "inntekt_maned": 0.0, "ukategorisert": 0, "ikke_godkjent": 0, "grupper": [J](), "kontoer": [J](), "koblinger": [J]()] }
        return ["maned": m, "klar_til_fordeling": er("budsjett-overfordelt") ? -12345.0 : 23456.0, "inntekt_maned": 45678.0, "ukategorisert": 3, "ikke_godkjent": 25, "til_gjennomgang": 26, "pengealder": 23,
                "grupper": grupper.enumerated().map { i, g in ["id": g.0, "navn": g.1, "sortering": i, "kategorier": g.2] as J },
                "kontoer": kontoer, "koblinger": koblinger] as J
    }
    nonisolated static var kontoer: [J] {
        let t = dag(0) + "T00:05:00.123456+00:00"   // seks desimaler, som databasen gir
        return [
            ["id": "a1", "navn": "Brukskonto", "type": "brukskonto", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 23456.78, "saldo_bank": 23456.78, "saldo_tid": t, "koblet": true],
            ["id": "a2", "navn": "Sparekonto med et langt navn fra banken – Høyrente Pluss", "type": "sparekonto", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 1234567.0, "saldo_bank": 1234500.0, "saldo_tid": t, "koblet": true],
            ["id": "a3", "navn": "Eksempelkortet", "type": "kredittkort", "pa_budsjett": true, "bank": "Oppdiktet Kort", "saldo": -3706.5, "koblet": true],
            ["id": "a4", "navn": "Boliglån", "type": "lan", "pa_budsjett": false, "bank": "Eksempelbanken", "saldo": -2345678.0],
            ["id": "a5", "navn": "Aksjefond", "type": "annet", "pa_budsjett": false, "saldo": 98765.0],
        ] as [J]
    }
    nonisolated static var koblinger: [J] {
        [["id": "b1", "aspsp": "Eksempelbanken", "status": "aktiv", "gyldig_til": dag(60) + "T10:00:00Z", "sist_synk": dag(0) + "T01:00:00Z"],
         ["id": "b2", "aspsp": "Oppdiktet Kort", "status": "aktiv", "gyldig_til": dag(3) + "T10:00:00Z", "sist_synk": dag(-4) + "T07:00:00Z", "feil": "503"],
         ["id": "b3", "aspsp": "Sparebanken Eksempelvik, Omegn og Nabokommunene", "status": "utlopt", "gyldig_til": dag(-3) + "T10:00:00Z", "sist_synk": dag(-4) + "T07:00:00Z"]] as [J]
    }
    nonisolated static func kategorier() -> J {
        if tom { return ["kategorier": [J](), "grupper": [J]()] }
        var k: [J] = [["id": "inn", "navn": "Inntekt", "gruppe_id": "g0", "gruppe": "Inntekt", "spesial": "inntekt", "skjult": false, "sortering": 0]]
        for g in grupper {
            for (i, r) in g.2.enumerated() {
                var n: J = ["id": r["id"]!, "navn": r["navn"]!, "gruppe_id": g.0, "gruppe": g.1, "skjult": false, "sortering": i]
                for f in ["spesial", "mal_type", "mal_belop", "mal_dato", "notat"] { if let v = r[f] { n[f] = v } }
                k.append(n)
            }
        }
        k.append(["id": "k20", "navn": "Sommerferie i Eksempelland", "gruppe_id": "g3", "gruppe": "Sparemål", "skjult": true, "sortering": 9])
        let g0: J = ["id": "g0", "navn": "Inntekt", "sortering": -1, "skjult": false]
        return ["kategorier": k, "grupper": [g0] + grupper.enumerated().map { i, g in ["id": g.0, "navn": g.1, "sortering": i, "skjult": false] as J }]
    }
    nonisolated static func tr(_ id: String, _ d: Int, _ belop: Double, _ motpart: String?, _ k: (String, String)?, _ godkjent: Bool = true, _ e: J = [:]) -> J {
        var t: J = ["id": id, "konto_id": "a1", "konto": "Brukskonto", "dato": dag(d), "belop": belop, "godkjent": godkjent, "kilde": "bank"]
        if let motpart { t["motpart"] = motpart }
        if let k { t["kategori_id"] = k.0; t["kategori"] = k.1 }
        return t.merging(e) { $1 }
    }
    nonisolated static var transaksjoner: [J] {
        let alt: [J] = [["id": "k5", "navn": "Dagligvarer"], ["id": "k9", "navn": "Gaver, bursdager og jul til hele familien"]]
        let lang = "Sparekonto med et langt navn fra banken – Høyrente Pluss"
        var t: [J] = [
            tr("t1", 0, -456.7, "Eksempelbutikken Sentrum", ("k14", "Diverse"), false, ["forslag": ["kilde": "regel", "alternativer": alt] as J, "detalj": "Kiosk og automat"]),
            tr("t2", 0, -89, "Oppdiktet Kaffebar og Bakeri Avdeling Jernbanetorget", ("k7", "Kafé/restaurant"), false, ["forslag": ["kilde": "ki", "ny_kategori": "Kaffe ute", "alternativer": alt] as J, "tekst": "KORTKJØP 24.12 OPPDIKTET KAFFEBAR OG BAKERI AVD JERNBANETORGET OSLO NOK 89,00"]),
            tr("t3", -1, -1234.5, "VIPPS*NAVN NAVNESEN", nil, false, ["tekst": "Vipps-betaling uten kategori, med en lang banktekst som forklarer lite"]),
            tr("t9", -1, -123456.7, nil, nil, false, ["tekst": "GIRO 1234567890 REF 00012345678901234567890"]),
            tr("t10", -2, -250, "Oppdiktet Bokhandel", ("k9", "Gaver, bursdager og jul til hele familien"), false, ["forslag": ["kilde": "ki", "alternativer": alt] as J, "detalj": "Bøker og leker til tantebarn"]),
            tr("t4", -1, 45678, "Eksempelarbeidsgiver AS", ("inn", "Inntekt"), true, ["notat": "Lønn"]),
            tr("t5", -2, -11111, "Eksempelvik Borettslag", ("k1", "Husleie og felleskostnader til borettslaget"), true, ["avstemt": true]),
            tr("t6", -3, -3000, nil, nil, true, ["overforing_konto_id": "a2", "overforing_konto": lang]),
            tr("t7", -3, -2345, "Oppdiktet Varehus", nil, true, ["deler": [["id": "d1", "kategori_id": "k8", "belop": -1345.0, "notat": "Jakke"], ["id": "d2", "kategori_id": "k9", "belop": -1000.0]] as [J]]),
            tr("t8", -4, -199, "Strømmetjeneste Eksempel", ("k4", "Mobil og internett"), true, ["konto_id": "a3", "konto": "Eksempelkortet", "kilde": "manuell"]),
        ]
        let b = ["Eksempelbutikken", "Oppdiktet Bensin og Bilvask Eksempelvik Nord Avdeling 1234", "Kiosk Eksempel", "Apotek Oppdiktet"]
        for i in 0..<40 { t.append(tr("x\(i)", -1 - i * 2, i % 9 == 8 ? 120 : -Double(100 + i * 337), b[i % 4], ("k5", "Dagligvarer"), i % 3 != 1)) }
        return t
    }
    nonisolated static func filtrer(_ f: J) -> [J] {
        if tom { return [] }
        var l = transaksjoner
        if let k = f["konto_id"] as? String { l = l.filter { $0["konto_id"] as? String == k } }
        if let k = f["kategori_id"] as? String { l = l.filter { t in t["kategori_id"] as? String == k || (t["deler"] as? [J] ?? []).contains { $0["kategori_id"] as? String == k } } }
        if let m = f["maned"] as? String { l = l.filter { ($0["dato"] as! String).hasPrefix(m.prefix(7)) } }
        if let d = f["for_dato"] as? String { l = l.filter { ($0["dato"] as! String) < d } }
        if f["ikke_godkjent"] as? Bool == true { l = l.filter { $0["godkjent"] as? Bool == false } }
        if f["ukategorisert"] as? Bool == true { l = l.filter { $0["kategori_id"] == nil && $0["overforing_konto_id"] == nil && $0["deler"] == nil } }
        return l.sorted { ($0["dato"] as! String) > ($1["dato"] as! String) }
    }
    nonisolated static func plan() -> J {
        if tom { return ["snitt": [J](), "gjeld": [J](), "mal": [J]()] }
        var s: [J] = [["id": "inn", "navn": "Inntekt", "spesial": "inntekt", "snitt_mnd": -45678.0]]
        for g in grupper { for k in g.2 { if let v = k["snitt12"] as? Double { s.append(["id": k["id"]!, "navn": k["navn"]!, "gruppe": g.1, "snitt_mnd": v]) } } }
        return ["snitt": s,
                "gjeld": [["id": "a4", "navn": "Boliglån", "type": "lan", "rente": 5.5, "saldo": -2345678.0], ["id": "a3", "navn": "Eksempelkortet", "type": "kredittkort", "saldo": -3706.5],
                          ["id": "a6", "navn": "Forbrukslån hos Oppdiktet Kredittbank Norge", "type": "lan", "rente": 14.25, "saldo": -87654.0]] as [J],
                "mal": [["id": "l1", "navn": "Ny bil om tre år, brukt elbil med hengerfeste", "type": "sparing", "malbelop": 2500000.0, "dato": mnd(36), "konto_id": "a2", "notat": "Oppdiktet mål", "ferdig": false],
                        ["id": "l3", "navn": "Oppussing", "type": "sparing", "malbelop": 80000.0, "ferdig": false],
                        ["id": "l2", "navn": "Buffer", "type": "sparing", "malbelop": 60000.0, "kategori_id": "k10", "ferdig": true]] as [J]]
    }
    nonisolated static func historikk() -> J {
        if tom { return ["maneder": [String](), "utgifter": [J](), "inntekt": [J](), "nettoformue": [J]()] }
        var u: [J] = [], n: [J] = [], f: [J] = [], m: [String] = []
        for i in 0..<18 {
            let d = mnd(i - 17); m.append(d)
            var j = 0
            for g in grupper where g.0 != "g4" { for k in g.2 { j += 1; u.append(["maned": d, "kategori_id": k["id"]!, "kategori": k["navn"]!, "gruppe": g.1, "sum": Double(400 * j + (i * 317 * j) % 1500)]) } }
            n.append(["maned": d, "hvem": "Person A", "sum": 45678.0]); n.append(["maned": d, "hvem": "Annet", "sum": Double((i % 4) * 1500)])
            f.append(["maned": d, "sum": Double(-1200000 + i * 15000)])
        }
        return ["maneder": m, "utgifter": u, "inntekt": n, "nettoformue": f]
    }
    nonisolated static var planlagte: [J] {
        [["id": "p1", "konto_id": "a1", "belop": -11111.0, "motpart": "Eksempelvik Borettslag", "kategori_id": "k1", "neste": dag(12), "gjentakelse": "manedlig"],
         ["id": "p2", "konto_id": "a1", "belop": -9999.0, "motpart": "Oppdiktet Forsikring – årlig premie for hus, bil og reise samlet", "kategori_id": "k3", "notat": "Sjekk prisen før fornyelse", "neste": dag(400), "gjentakelse": "arlig"],
         ["id": "p3", "konto_id": "a1", "belop": 45678.0, "motpart": "Eksempelarbeidsgiver AS", "kategori_id": "inn", "neste": dag(18), "gjentakelse": "manedlig"]] as [J]
    }
    nonisolated static var undergrupper: [J] {
        [["detalj": "Kiosk og automat", "antall": 41, "sum": 7650.0, "snitt_mnd": 750.0], ["detalj": "Husholdningsartikler, vaskemidler og småting til kjøkkenet", "antall": 6, "sum": 123543.0, "snitt_mnd": 10295.0], ["detalj": "Annet", "antall": 1, "sum": 99.0]] as [J]
    }
    nonisolated static func inntekter() -> J {
        if tom { return ["mottatt": [J](), "ikke_med": [J](), "ventes": [J]()] }
        return ["mottatt": [["id": "i1", "navn": "Eksempelarbeidsgiver AS", "dato": dag(-13), "belop": 45678.0, "fast": true], ["id": "i2", "navn": "Oppdiktet Skatteetat", "dato": dag(-15), "belop": 1234.0, "fast": false]] as [J],
                "ikke_med": [["id": "i3", "navn": "Tilbakebetaling fra Oppdiktet Treningssenter Avdeling Sentrum", "dato": dag(-5), "belop": 449.0, "fast": false]] as [J],
                "ventes": er("budsjett-venter") ? [["navn": "Eksempelarbeidsgiver Kommunale Tjenester AS", "dag": 28, "belop": 31234.0] as J] : [J]()]
    }
    nonisolated static func prognose(_ til: String) -> J {
        var r: [J] = [], samlet = 23456.0
        for i in 1...12 {
            let m = mnd(i); if m > til { break }
            let ut = i == 6 ? 52345.0 : 38123.0; samlet += 45678 - ut
            var p: [J] = []
            for g in grupper where g.0 != "g4" { for (n, k) in g.2.enumerated() {
                p.append(["kan_angres": er("framtid-angre") && g.0 == "g1" && n == 1, "id": k["id"]!, "navn": k["navn"]!, "gruppe": g.1, "belop": (k["snitt12"] as? Double) ?? (k["fordelt"] as! Double), "kilde": ["snitt", "mal", "endret", "videre"][n % 4],
                          "mal_belop": g.0 == "g3" ? 1500000.0 as Any : NSNull(), "spart": g.0 == "g3" ? 1237567.0 as Any : NSNull()])
            } }
            r.append(["inn_kan_angres": er("framtid-angre"), "maned": m, "inn": 45678.0, "inn_endret": i == 1 && !er("framtid-angre"), "inn_videre": i > 1, "ut": ut, "til_overs": 45678 - ut, "samlet": samlet, "poster": p])
        }
        return ["maneder": r]
    }
}

/// Åpner innholdet som et ark over en tom side, slik appen gjør
struct TestArk<I: View>: View {
    var medium = false
    @ViewBuilder var innhold: () -> I
    @State private var vis = false
    var body: some View {
        Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            .sheet(isPresented: $vis) { innhold().presentationDetents(medium ? [.medium, .large] : [.large]).presentationDragIndicator(medium ? .visible : .automatic) }
            .onAppear { vis = true }
    }
}

struct Skjermtest: View {
    @EnvironmentObject var store: Store
    @State private var klar = false

    private func trans(_ id: String) -> Transaksjon {
        let d = try! JSONSerialization.data(withJSONObject: Skjerm.transaksjoner.first { $0["id"] as? String == id }!)
        return try! JSONDecoder().decode(Transaksjon.self, from: d)
    }
    private func hent<T: Decodable>(_ t: T.Type, _ h: String) -> T { try! JSONDecoder().decode(T.self, from: Skjerm.data(h, [:])) }

    var body: some View {
        Group {
            if klar { skjerm } else { Color(uiColor: .systemBackground) }
        }
        .environment(\.locale, Locale(identifier: "nb_NO"))
        .task {
            if Skjerm.navn.hasPrefix("framtid") { store.maned = Date().forsteIManed.leggTilManeder(1) }
            // Hovedskjermene henter selv; undersidene trenger tallene først
            let selv = Skjerm.navn.hasPrefix("budsjett") || Skjerm.fane != "b" || Skjerm.navn == "logg-inn"
            if !selv { await store.last() }
            klar = true
            if Skjerm.er("budsjett-angre") || Skjerm.er("innst-kategorier") || Skjerm.er("kontoer-angre") {
                try? await Task.sleep(for: .seconds(1.2))
                store.tilbyAngre(Skjerm.er("budsjett-angre") ? "Fordelingen for \(Fmt.manedNavn(store.maned)) er nullstilt" : "Sparekonto med et langt navn fra banken – Høyrente Pluss skjult")
            }
            if Skjerm.er("budsjett-feil") { store.feilKode = "Banken (Enable Banking) · kode 400"; store.feil = "Banken svarte med en feil. Prøv igjen senere, eller koble til banken på nytt." }
            if Skjerm.side > 1 { try? await Task.sleep(for: .seconds(1.3)); rull() }
        }
    }

    @ViewBuilder private var skjerm: some View {
        switch Skjerm.navn {
        case "logg-inn": LoginView()
        case let n where n.hasPrefix("budsjett") || n.hasPrefix("framtid") || Skjerm.fane != "b": Hovedvisning()
        case "inntekter", "inntekter-tom", "inntekter-feil": NavigationStack { InntekterView(maned: store.maned) }
        case "framover", "framover-feil": NavigationStack { FramoverView() }
        case "kategori-mal": TestArk { KategoriDetalj(kategoriId: "k2").feilBannerIArk() }
        case "kategori-over", "kategori-skriv": TestArk { KategoriDetalj(kategoriId: "k5").feilBannerIArk() }
        case "kategori-ingen": TestArk { KategoriDetalj(kategoriId: "k8").feilBannerIArk() }
        case "kategori-langt": TestArk { KategoriDetalj(kategoriId: "k9").feilBannerIArk() }
        case "flytt-penger": TestArk { NavigationStack { FlyttPenger(kategori: store.alleKategorierIBudsjett.first { $0.id == "k5" }!) } }
        case "mal": TestArk { NavigationStack { MalEditor(kategoriId: "k3") } }
        case "undergrupper": TestArk { NavigationStack { UndergrupperView() } }
        case "innboks", "innboks-tom": TestArk { NavigationStack { InnboksView().angreBoble().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") {} } } } }
        case "forslag": TestArk(medium: true) { ForslagKort(t: trans("t2"), vedValg: { _, _ in }) }
        case "velg-kategori": TestArk { NavigationStack { KategoriVelger(valg: .constant(.kategori("k5")), kontoId: "a1", forslag: "k9") } }
        case "konto": NavigationStack { KontoView(konto: store.oversikt?.kontoer[0]) }
        case "konto-lang": NavigationStack { KontoView(konto: store.oversikt?.kontoer[1]) }
        case "konto-avstem": NavigationStack { KontoView(konto: store.oversikt?.kontoer[0], visAvstem: true, avstemTekst: "23456,78") }
        case "alle-transaksjoner": NavigationStack { KontoView(konto: nil) }
        case "ny-transaksjon": TestArk { TransaksjonEditor(eksisterende: nil, kontoId: "a1") }
        case "transaksjon": TestArk { TransaksjonEditor(eksisterende: trans("t2"), kontoId: "a1") }
        case "transaksjon-delt": TestArk { TransaksjonEditor(eksisterende: trans("t7"), kontoId: "a1") }
        case "transaksjon-delt-mangler": TestArk { TransaksjonEditor(eksisterende: { var t = trans("t7"); t.deler?[1].kategori_id = nil; return t }(), kontoId: "a1") }
        case "koble-bank": TestArk { KobleBankView() }
        case "ny-konto": TestArk { NyKontoView(type: "lan") }
        case "skjulte": NavigationStack { SkjulteKontoerView() }
        case "snitt": NavigationStack { SnittView(snitt: hent(Plan.self, "plan").snitt.filter { $0.spesial == nil }) }
        case "gjeld": NavigationStack { GjeldView(gjeld: hent(Plan.self, "plan").gjeld[2]) }
        case "gjeld-bolig": NavigationStack { GjeldView(gjeld: hent(Plan.self, "plan").gjeld[0]) }
        case "nytt-mal": TestArk { LangtidsmalEditor(mal: nil) }
        case "endre-mal": TestArk { LangtidsmalEditor(mal: hent(Plan.self, "plan").mal[0]) }
        case "over-tid-inntekt": NavigationStack { List { OverTidView(visning: .inntekt) }.navigationTitle("Plan") }
        case "over-tid-netto": NavigationStack { List { OverTidView(visning: .netto) }.navigationTitle("Plan") }
        case "inn-ut", "inn-ut-tom": NavigationStack { InntektMotUtgiftView() }
        case "pengealder": NavigationStack { PengealderView() }
        case "planlagte", "planlagte-tom": NavigationStack { PlanlagteView() }
        case "planlagt": TestArk { PlanlagtEditor(planlagt: hent(PlanlagtListe.self, "planlagte").planlagte[1]) }
        case "innstillinger": TestArk { NavigationStack { InnstillingerView() } }
        case "innst-kategorier": TestArk { NavigationStack { InnstillingerView().navigationDestination(isPresented: .constant(true)) { KategoriAdmin() } } }
        case "kategorier": NavigationStack { KategoriAdmin() }
        case "kategorier-ny": NavigationStack { KategoriAdmin(visNyGruppe: true) }
        case "regler", "regler-tom": NavigationStack { RegelView() }
        case "metoden": TestArk { OmMetoden() }
        default: Text("Ukjent skjerm: \(Skjerm.navn)")
        }
    }

    /// Ruller den største rullbare flata `side - 1` skjermhøyder ned
    private func rull() {
        guard let w = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              var vc = w.rootViewController else { return }
        while let p = vc.presentedViewController { vc = p }
        var best: UIScrollView?
        func let_(_ v: UIView) {
            if let s = v as? UIScrollView, s.window != nil, s.bounds.height > 200, s.bounds.width > 200, best == nil || s.bounds.height > best!.bounds.height { best = s }
            v.subviews.forEach(let_)
        }
        let_(vc.view)
        guard let s = best else { return }
        for _ in 1..<Skjerm.side {
            s.layoutIfNeeded()
            let i = s.adjustedContentInset
            let maks = s.contentSize.height + i.bottom - s.bounds.height
            s.setContentOffset(CGPoint(x: 0, y: max(-i.top, min(maks, s.contentOffset.y + s.bounds.height - i.top - i.bottom - 60))), animated: false)
        }
    }
}
