// Skjermbilder av Budsjett med OPPDIKTEDE data (Tor 22.12.2026). Se Motor.swift i samme mappe.
// Fila er ikke en del av appen: workflowen skjermbilder-ios.yml kopierer den inn på byggemaskinen.
// Alle kontoer, beløp, butikker og banker her er funnet på. Bruk aldri ekte tall.

import Felles
import SwiftUI

@main
struct SkjermbildeApp: App {
    init() { SBBudsjett.forbered() }
    var body: some Scene {
        WindowGroup { SkjermbildeRot(app: "budsjett", scener: SBBudsjett.scener) }
    }
}

@MainActor
enum SBBudsjett {
    static let store = Store()
    static func mnd(_ n: Int) -> String {
        let d = Calendar.current.date(byAdding: .month, value: n, to: Date().forsteIManed) ?? Date()
        return Fmt.iso(d)
    }
    static func dag(_ n: Int) -> String { Fmt.iso(Date().addingTimeInterval(Double(n) * 86400)) }

    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        Keychain.save(Session(access_token: "oppdiktet-ikke-en-nokkel", refresh_token: "oppdiktet",
                              expires_at: Date().timeIntervalSince1970 + 86_400 * 365, email: "oppdiktet@eksempel.invalid"))
        SBNett.svarer = SBTabeller.svar
        data()
    }

    static func data() {
        func kat(_ id: String, _ navn: String, _ fordelt: Double, _ aktivitet: Double, _ tilgj: Double, _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var k: [String: Any] = ["id": id, "navn": navn, "fordelt": fordelt, "aktivitet": aktivitet, "tilgjengelig": tilgj]
            for (a, b) in ekstra { k[a] = b }
            return k
        }
        let grupper: [[String: Any]] = [
            ["id": "g1", "navn": "Faste utgifter", "sortering": 1, "kategorier": [
                kat("k1", "Husleie og felleskostnader til borettslaget", 11111, -11111, 0, ["mal_type": "manedlig", "mal_belop": 11111.0, "mal_behov": 0.0]),
                kat("k2", "Strøm", 2222, -1987, 235, ["mal_type": "manedlig", "mal_belop": 2500.0, "mal_behov": 278.0, "snitt12": 2104.0]),
                kat("k3", "Forsikring", 1234, 0, 4321, ["mal_type": "dato", "mal_belop": 9999.0, "mal_dato": mnd(5), "mal_behov": 1135.0]),
                kat("k4", "Mobil og internett", 999, -1099, -100)]],
            ["id": "g2", "navn": "Hverdag", "sortering": 2, "kategorier": [
                kat("k5", "Dagligvarer", 7777, -8123, -346, ["snitt12": 7650.0, "notat": "Oppdiktet notat om at vi skal handle sjeldnere og større."]),
                kat("k6", "Transport", 1500, -432, 1068),
                kat("k7", "Ute og kafé", 800, -1234, -434),
                kat("k8", "Klær", 0, 0, 0),
                kat("k9", "Gaver, bursdager og julegaver til hele familien på begge sider", 500, -250, 1750)]],
            ["id": "g3", "navn": "Sparing og gjeld", "sortering": 3, "kategorier": [
                kat("k10", "Buffer", 3000, 0, 45678, ["mal_type": "saldo", "mal_belop": 60000.0, "mal_behov": 14322.0]),
                kat("k11", "Ferie", 2000, 0, 12345),
                kat("k12", "Eksempelkortet", 0, -3456, 3456, ["spesial": "kredittkort", "kort_konto_id": "a3", "kreditt_over": 250.0])]],
        ]
        let kontoer: [[String: Any]] = [
            ["id": "a1", "navn": "Brukskonto", "type": "bruk", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 23456.78, "saldo_bank": 23456.78, "saldo_tid": dag(0) + "T07:00:00Z", "koblet": true, "kobling_gyldig_til": dag(60)],
            ["id": "a2", "navn": "Sparekonto med et langt navn fra banken – Høyrente Pluss Ung", "type": "spar", "pa_budsjett": true, "bank": "Eksempelbanken", "saldo": 123456.0, "saldo_bank": 123400.0, "koblet": true],
            ["id": "a3", "navn": "Eksempelkortet", "type": "kreditt", "pa_budsjett": true, "bank": "Oppdiktet Kort", "saldo": -3706.5, "koblet": true, "kobling_gyldig_til": dag(3)],
            ["id": "a4", "navn": "Boliglån", "type": "lan", "pa_budsjett": false, "bank": "Eksempelbanken", "saldo": -2345678.0],
            ["id": "a5", "navn": "Aksjefond", "type": "invest", "pa_budsjett": false, "saldo": 98765.0],
        ]
        let koblinger: [[String: Any]] = [
            ["id": "b1", "aspsp": "Eksempelbanken", "status": "aktiv", "gyldig_til": dag(60), "sist_synk": dag(0) + "T07:00:00Z"],
            ["id": "b2", "aspsp": "Oppdiktet Kort", "status": "feil", "gyldig_til": dag(3), "sist_synk": dag(-4) + "T07:00:00Z", "feil": "Banken svarte ikke (503). Oppdiktet feil for skjermbildet."],
        ]
        SBTabeller.objekter["oversikt"] = ["maned": mnd(0), "klar_til_fordeling": 1234.0, "inntekt_maned": 45678.0, "ukategorisert": 3, "ikke_godkjent": 5,
                                           "grupper": grupper, "kontoer": kontoer, "pengealder": 23, "koblinger": koblinger] as [String: Any]
        var kategorier: [[String: Any]] = [], gi: [[String: Any]] = []
        for g in grupper {
            gi.append(["id": g["id"]!, "navn": g["navn"]!, "sortering": g["sortering"]!, "skjult": false])
            for (i, k) in (g["kategorier"] as! [[String: Any]]).enumerated() {
                var n: [String: Any] = ["id": k["id"]!, "navn": k["navn"]!, "gruppe_id": g["id"]!, "gruppe": g["navn"]!, "skjult": false, "sortering": i]
                for f in ["spesial", "mal_type", "mal_belop", "mal_dato", "notat"] { if let v = k[f] { n[f] = v } }
                kategorier.append(n)
            }
        }
        SBTabeller.objekter["kategorier"] = ["kategorier": kategorier, "grupper": gi]
        func tr(_ id: String, _ d: Int, _ belop: Double, _ motpart: String?, _ kat: (String, String)?, konto: String = "a1", godkjent: Bool = true, _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var t: [String: Any] = ["id": id, "konto_id": konto, "konto": konto == "a1" ? "Brukskonto" : "Eksempelkortet", "dato": dag(d), "belop": belop, "godkjent": godkjent, "kilde": "bank"]
            if let motpart { t["motpart"] = motpart }
            if let kat { t["kategori_id"] = kat.0; t["kategori"] = kat.1 }
            for (a, b) in ekstra { t[a] = b }
            return t
        }
        let alt: [[String: Any]] = [["id": "k5", "navn": "Dagligvarer"], ["id": "k7", "navn": "Ute og kafé"]]
        var trans: [[String: Any]] = [
            tr("t1", 0, -456.7, "Eksempelbutikken Sentrum", ("k5", "Dagligvarer"), godkjent: false, ["forslag": ["kilde": "regel", "alternativer": alt] as [String: Any], "detalj": "Mat"]),
            tr("t2", 0, -89.0, "Oppdiktet Kaffebar og Bakeri Avdeling Jernbanetorget", ("k7", "Ute og kafé"), godkjent: false, ["forslag": ["kilde": "ki", "ny_kategori": "Kaffe ute", "alternativer": alt] as [String: Any]]),
            tr("t3", -1, -1234.5, "VIPPS*NAVN NAVNESEN", nil, godkjent: false, ["tekst": "Vipps-betaling uten kategori, med en lang banktekst som forklarer lite"]),
            tr("t4", -1, 45678.0, "Eksempelarbeidsgiver AS", ("inn", "Inntekt"), ["notat": "Lønn"]),
            tr("t5", -2, -11111.0, "Eksempelvik Borettslag", ("k1", "Husleie og felleskostnader til borettslaget"), ["avstemt": true]),
            tr("t6", -3, -3000.0, nil, nil, ["overforing_konto_id": "a2", "overforing_konto": "Sparekonto med et langt navn fra banken – Høyrente Pluss Ung"]),
            tr("t7", -3, -2345.0, "Oppdiktet Varehus", nil, ["deler": [["kategori_id": "k8", "belop": -1345.0, "notat": "Jakke"], ["kategori_id": "k9", "belop": -1000.0]], "flagg": "rod"]),
            tr("t8", -4, -199.0, "Strømmetjeneste Eksempel", ("k4", "Mobil og internett"), konto: "a3"),
        ]
        for i in 0..<25 { trans.append(tr("x\(i)", -5 - i, -Double(100 + i * 37), ["Eksempelbutikken", "Oppdiktet Bensin", "Kiosk Eksempel", "Apotek Oppdiktet"][i % 4], ("k5", "Dagligvarer"))) }
        SBTabeller.objekter["transaksjoner"] = ["transaksjoner": trans]
        SBTabeller.objekter["plan"] = [
            "snitt": [["id": "k5", "navn": "Dagligvarer", "gruppe": "Hverdag", "snitt_mnd": 7650.0], ["id": "k2", "navn": "Strøm", "gruppe": "Faste utgifter", "snitt_mnd": 2104.0],
                      ["id": "k9", "navn": "Gaver, bursdager og julegaver til hele familien på begge sider", "gruppe": "Hverdag", "snitt_mnd": 890.0]],
            "gjeld": [["id": "a4", "navn": "Boliglån", "type": "lan", "rente": 5.5, "saldo": -2345678.0], ["id": "a3", "navn": "Eksempelkortet", "type": "kreditt", "saldo": -3706.5]],
            "mal": [["id": "l1", "navn": "Ny bil om tre år, brukt elbil med hengerfeste", "type": "spar", "malbelop": 250000.0, "dato": mnd(36), "konto_id": "a2", "manedlig": 5500.0, "notat": "Oppdiktet mål", "ferdig": false],
                    ["id": "l2", "navn": "Buffer", "type": "buffer", "malbelop": 60000.0, "kategori_id": "k10", "ferdig": true]],
        ] as [String: Any]
        var utg: [[String: Any]] = [], inn: [[String: Any]] = [], netto: [[String: Any]] = [], alder: [[String: Any]] = [], mndr: [String] = []
        for i in (0..<18).reversed() {
            let m = mnd(-i); mndr.append(m)
            utg.append(["maned": m, "kategori_id": "k5", "kategori": "Dagligvarer", "gruppe": "Hverdag", "sum": Double(7000 + (i * 317) % 1500)])
            utg.append(["maned": m, "kategori_id": "k1", "kategori": "Husleie og felleskostnader til borettslaget", "gruppe": "Faste utgifter", "sum": 11111.0])
            utg.append(["maned": m, "kategori_id": "k2", "kategori": "Strøm", "gruppe": "Faste utgifter", "sum": Double(1500 + (i * 211) % 1800)])
            for (n, navn) in ["Transport", "Ute og kafé", "Klær", "Buffer", "Ferie", "Mobil og internett"].enumerated() {
                utg.append(["maned": m, "kategori_id": "u\(n)", "kategori": navn, "gruppe": "Hverdag", "sum": Double(400 + n * 450 + (i * (131 + n * 37)) % 900)])
            }
            inn.append(["maned": m, "hvem": "Person A", "sum": 45678.0]); inn.append(["maned": m, "hvem": "Person B", "sum": Double(30000 + (i % 3) * 1000)])
            netto.append(["maned": m, "sum": Double(-2100000 + (18 - i) * 15000)])
            alder.append(["maned": m, "dager": 10 + (18 - i)])
        }
        SBTabeller.objekter["historikk"] = ["maneder": mndr, "utgifter": utg, "inntekt": inn, "nettoformue": netto] as [String: Any]
        SBTabeller.objekter["pengealder_historikk"] = ["alder": alder]
        SBTabeller.objekter["planlagte"] = ["planlagte": [
            ["id": "p1", "konto_id": "a1", "belop": -11111.0, "motpart": "Eksempelvik Borettslag", "kategori_id": "k1", "neste": dag(12), "gjentakelse": "manedlig"],
            ["id": "p2", "konto_id": "a1", "belop": -9999.0, "motpart": "Oppdiktet Forsikring – årlig premie for hus, bil og reise samlet", "kategori_id": "k3", "notat": "Sjekk prisen før fornyelse", "neste": dag(150), "gjentakelse": "arlig"]]]
        // «Framover»: egne beløp for strøm, støtte som samler seg, og gjeld som betales tilbake
        SBTabeller.objekter["prognose"] = [
            "maneder": [["maned": mnd(2), "inn": 45678.0, "inn_endret": false, "ut": 21500.0, "til_overs": 24178.0, "samlet": 31000.0, "inn_grunn": "Snittet av de siste lønningene.",
                         "poster": [["id": "k2", "navn": "Strøm", "gruppe": "Faste utgifter", "belop": 2250.0, "kilde": "beregnet", "grunn": "Regnet av strømregningene for samme måned i fjor, med dagens pris."],
                                    ["id": "k1", "navn": "Husleie og felleskostnader til borettslaget", "gruppe": "Faste utgifter", "belop": 21750.0, "kilde": "mal", "grunn": "Månedsmålet du har satt."],
                                    ["id": "k8", "navn": "Klær", "gruppe": "Hverdag", "belop": 0.0, "kilde": "inn", "fast_inn": 1500.0, "spart": 14828.0],
                                    ["id": "k10", "navn": "Tilbakebetaling", "gruppe": "Sparing og gjeld", "belop": -2500.0, "kilde": "videre", "som_inntekt": true, "gjeld_rest": 10892.0]]] as [String: Any]],
            "egne": ["k2": (0..<12).map { ["maned": mnd($0), "belop": Double(2000 + ($0 * 731) % 2700)] as [String: Any] }]] as [String: Any]
        SBTabeller.objekter["planlagte_kjor"] = ["fort": 0, "planlagte": [[String: Any]]()] as [String: Any]
        SBTabeller.objekter["undergrupper"] = ["undergrupper": [["detalj": "Mat", "antall": 41, "sum": -7650.0, "snitt_mnd": 7650.0], ["detalj": "Husholdningsartikler og vaskemidler", "antall": 6, "sum": -543.0]]]
        SBTabeller.objekter["regler"] = ["regler": [["id": "r1", "monster": "EKSEMPELBUTIKKEN", "kategori": "Dagligvarer"], ["id": "r2", "monster": "OPPDIKTET KAFFEBAR OG BAKERI AVDELING JERNBANETORGET", "kategori": "Ute og kafé"]]]
        SBTabeller.objekter["skjulte_kontoer"] = ["kontoer": [["id": "a9", "navn": "Gammel konto", "type": "bruk", "pa_budsjett": false, "bank": "Eksempelbanken"]]]
        SBTabeller.objekter["banker"] = ["banker": [["navn": "Eksempelbanken", "land": "NO"], ["navn": "Oppdiktet Kort", "land": "NO", "beta": true], ["navn": "Sparebanken Eksempelvik og Omegn", "land": "NO", "maks_dager": 90]]]
    }

    static func side<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView {
        AnyView(NavigationStack { innhold() }.angreBoble().environmentObject(store).feilBanner(store))
    }
    static func fane<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView { AnyView(innhold().angreBoble().environmentObject(store).feilBanner(store)) }
    static func ark<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView { AnyView(SBArk { innhold().environmentObject(store) }) }
    static var konto: Konto? { store.oversikt?.kontoer.first }
    static var kategorier: [BudsjettKategori] { store.oversikt?.grupper.flatMap { $0.kategorier ?? [] } ?? [] }

    static var scener: [SBScene] {
        [
            SBScene("budsjett", sider: 4, etter: { await store.last(); await PlanlagteLager.shared.kjorForfalte(store) }) {
                AnyView(Hovedvisning().environmentObject(store).feilBanner(store))
            },
            // Stor skrift (Tilgjengelighet stor), og tall som hentes etter at siden står (merket på innboksen)
            SBScene("budsjett-stor", sider: 3) { AnyView(Hovedvisning().environmentObject(store).feilBanner(store).dynamicTypeSize(.accessibility2)) },
            SBScene("budsjett-sent-a", sider: 1, for_: { store.oversikt = nil }, etter: { await store.last() }) { AnyView(Hovedvisning().environmentObject(store).feilBanner(store)) },
            SBScene("budsjett-sent-b", sider: 1, for_: { store.oversikt = nil }, etter: { await store.last() }) { AnyView(Hovedvisning().environmentObject(store).feilBanner(store)) },
            SBScene("budsjett-sent-c", sider: 1, for_: { store.oversikt = nil }, etter: { await store.last() }) { AnyView(Hovedvisning().environmentObject(store).feilBanner(store)) },
            SBScene("kategori-med-mal", sider: 3) { side { KategoriDetalj(kategoriId: "k2") } },
            SBScene("kategori-overtrukket", sider: 3) { side { KategoriDetalj(kategoriId: "k5") } },
            SBScene("flytt-penger", sider: 2) { ark { if let k = kategorier.first(where: { $0.id == "k5" }) { FlyttPenger(kategori: k) } } },
            SBScene("mal", sider: 2) { ark { MalEditor(kategoriId: "k3") } },
            SBScene("framover-maned", sider: 2) { side { PrognoseListe(maned: Fmt.dag(mnd(2)) ?? Date()) { EmptyView() } } },
            SBScene("framover-valg", sider: 1) { ark { EndringsvalgArk(valg: Endringsvalg(nokkel: "k2", navn: "Strøm", gammel: 2250, ny: 2600, egne: (0..<12).map { EgetBelop(maned: String(format: "2027-%02d-01", $0 + 1), belop: Double(2000 + ($0 * 731) % 2700)) }), maned: Fmt.dag("2027-07-01") ?? Date()) { _ in } } },
            SBScene("innboks", sider: 3) { side { InnboksView() } },
            SBScene("kontoer", sider: 3) { fane { KontoerView() } },
            SBScene("konto", sider: 4) { side { if let k = konto { KontoView(konto: k) } } },
            SBScene("ny-transaksjon", sider: 2) { ark { TransaksjonEditor(eksisterende: nil, kontoId: "a1") } },
            SBScene("koble-bank", sider: 2) { ark { KobleBankView() } },
            SBScene("ny-konto", sider: 2) { ark { NyKontoView() } },
            SBScene("plan", sider: 4) { fane { PlanView() } },
            SBScene("over-tid", sider: 3, for_: { UserDefaults.standard.set(false, forKey: "overTidFemStorste") }) { side { List { OverTidView() } } },
            SBScene("over-tid-fem", sider: 3, for_: { UserDefaults.standard.set(true, forKey: "overTidFemStorste") }) { side { List { OverTidView() } } },
            SBScene("over-tid-stor", sider: 3) { AnyView(NavigationStack { List { OverTidView() } }.environmentObject(store).dynamicTypeSize(.accessibility2)) },
            SBScene("inntekt-mot-utgift", sider: 2) { side { InntektMotUtgiftView() } },
            SBScene("pengealder", sider: 2) { side { PengealderView() } },
            SBScene("planlagte", sider: 2) { side { PlanlagteView() } },
            SBScene("innstillinger", sider: 4) { side { InnstillingerView() } },
            SBScene("kategorier-admin", sider: 3) { side { KategoriAdmin() } },
            SBScene("logg-inn", sider: 1) { AnyView(LoginView().environmentObject(store)) },
            SBScene("budsjett-feil", sider: 1, for_: { store.feil = "Fikk ikke hentet budsjettet. Banken svarte ikke."; store.feilKode = "Supabase 503" }) { fane { BudsjettView() } },
        ]
    }
}
