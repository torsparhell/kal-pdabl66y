// Skjermbilder av Møter med OPPDIKTEDE data (Tor 22.12.2026). Se Motor.swift i samme mappe.
// Fila er ikke en del av appen: workflowen skjermbilder-ios.yml kopierer den inn på byggemaskinen.
// Alt her er funnet på. Bruk aldri ekte møter, saker, navn eller notater.

import Felles
import SwiftUI

@main
struct SkjermbildeApp: App {
    init() { SBMote.forbered() }
    var body: some Scene {
        WindowGroup { SkjermbildeRot(app: "mote", scener: SBMote.scener) }
    }
}

@MainActor
enum SBMote {
    static let store = Store()
    static func tid(_ dager: Int, _ time: Int, _ min: Int = 0) -> String {
        let d = Calendar.current.date(bySettingHour: time, minute: min, second: 0, of: Date().addingTimeInterval(Double(dager) * 86400)) ?? Date()
        return ISO8601DateFormatter().string(from: d)
    }
    static let lang = "Styret viser til forslaget fra arbeidsutvalget og til høringsrunden i avdelingene. Fire av seks avdelinger støtter forslaget slik det står, én vil utsette saken til neste årsmøte, og én har ikke svart.\n\n**Bakgrunn**\n\nOrdningen har stått uendret siden den ble innført. Kostnadene har økt mer enn inntektene tre år på rad, og reservefondet er nå under grensen landsmøtet satte.\n\n**Vurdering**\n\nArbeidsutvalget mener en gradvis økning over to år er lettere å bære for medlemmene enn én stor økning. Samtidig bør de som er under utdanning skjermes.\n\n- Økning i to trinn\n- Egen sats for de som er under utdanning\n- Evaluering etter ett år"

    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        Keychain.saveAll([Session(access_token: "oppdiktet-ikke-en-nokkel", refresh_token: "oppdiktet",
                                  expires_at: Date().timeIntervalSince1970 + 86_400 * 365, email: "oppdiktet@eksempel.invalid")])
        SBNett.svarer = SBTabeller.svar
        tabeller()
    }

    static func tabeller() {
        func mote(_ id: String, _ tittel: String, _ organ: String, _ start: String, status: String = "kommende", _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var m: [String: Any] = ["id": id, "tittel": tittel, "organ": organ, "start": start, "status": status, "mine_notater": "", "forberedt": false, "sted": "Eksempelgata 1, møterom Fjord"]
            for (k, v) in ekstra { m[k] = v }
            return m
        }
        let program: [[String: Any]] = [
            ["tid": tid(0, 0, 5), "tekst": "Åpning og konstituering", "type": "sak", "saker": ["1/27"]],
            ["tid": tid(0, 9, 30), "tekst": "Regnskap og budsjett", "type": "sak", "saker": ["2/27", "3/27"]],
            ["tid": tid(0, 11), "tekst": "Pause", "type": "pause"],
            ["tid": tid(0, 11, 15), "tekst": "Kontingent og vedtekter – innledning ved arbeidsutvalgets leder og åpen debatt", "type": "sak", "saker": ["4/27", "5/27"]],
            ["tid": tid(0, 12, 30), "tekst": "Lunsj", "type": "maltid"],
            ["tid": tid(0, 13, 15), "tekst": "Valg", "type": "sak", "saker": ["6/27"]],
            ["tid": tid(0, 23, 50), "tekst": "Slutt for dagen", "type": "slutt"],
            ["tid": tid(1, 9), "tekst": "Handlingsplan", "type": "sak", "saker": ["7/27"]],
            ["tid": tid(1, 12), "tekst": "Avslutning", "type": "slutt"],
        ]
        let punkter: [String: Any] = ["punkter": [["tekst": "Spør om reservefondet", "sak": "2/27"], ["tekst": "Støtter trinnvis økning med skjerming for de under utdanning", "sak": "4/27"], ["tekst": "Hent tallene fra Eksempelvik hos Ola"]], "fra": "x", "laget": tid(0, 8)]
        SBTabeller.rader["mote_moter"] = [
            mote("m1", "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "Eksempelforeningen, årsmøtet", tid(0, 0, 5),
                 ["tidsplan": program, "nummer": "1/27", "forberedt": true, "sammendrag": "Sju saker. Kontingenten og vedtektene er de store. Valgkomiteen har delt innstilling på kasserer.",
                  "mine_notater": "Husk å spørre om reservefondet.\n\nKari Oppdiktet tar ordet først i sak 4. Jeg støtter trinnvis økning, men vil ha med skjerming for de under utdanning.\n\nSpør Ola om tallene fra Eksempelvik.",
                  "notat_punkter": punkter]),
            mote("m2", "Styremøte", "Eksempelforeningen, styret", tid(3, 16, 30), ["nummer": "2/27"]),
            mote("m3", "Faglig utvalg (digitalt)", "LO Eksempelvik", tid(9, 10), ["sted": "Teams"]),
            mote("m4", "Landsstyremøte over to dager med middag", "Eksempelforbundet, landsstyret", tid(20, 12), ["heldag": true]),
            mote("m5", "Komitémøte om høstkonferansen", "Annet utvalg", tid(-200, 12), status: "utsatt"),
            mote("m6", "Styremøte", "Eksempelforeningen, styret", tid(-12, 16), status: "avholdt", ["sammendrag": "Budsjettet ble vedtatt mot én stemme. Saken om lokaler ble utsatt."]),
            mote("m7", "Medlemsmøte om ny turnusavtale", "Eksempelforeningen", tid(-30, 18), status: "avholdt"),
            mote("m8", "Representantskapsmøte", "LO Eksempelvik", tid(-45, 9), status: "avholdt"),
            mote("m9", "Gammelt arkivert møte", "Eksempelforeningen, styret", tid(-300, 9), status: "avholdt", ["arkivert": tid(-100, 9)]),
        ]
        // «Ta stilling» henter sakene med møtet innebygd (mote_moter)
        let moteKort: [String: [String: Any]] = [
            "m1": ["tittel": "Årsmøte i Eksempelforeningen med valg og behandling av ny handlingsplan", "start": tid(0, 0, 5), "status": "kommende"],
            "m2": ["tittel": "Styremøte", "start": tid(3, 16, 30), "status": "kommende"],
            "m6": ["tittel": "Styremøte", "start": tid(-12, 16), "status": "avholdt"],
        ]
        func sak(_ id: String, _ nr: String, _ r: Int, _ tittel: String, _ type: String, mote: String = "m1", _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var s: [String: Any] = ["id": id, "mote_id": mote, "nr": nr, "rekkefolge": r, "tittel": tittel, "type": type, "tekst_md": lang,
                                    "status": "ny", "endringer": [[String: Any]](), "mine_notater": "", "lest": false]
            if let k = moteKort[mote] { s["mote_moter"] = k }
            for (k, v) in ekstra { s[k] = v }
            return s
        }
        let oversikt: [[String: Any]] = [
            ["tema": "Satsen", "forslag": [
                ["nr": "F1", "hvem": "Arbeidsutvalget", "tittel": "Økning i to trinn over to år", "innstilling": "vedtas", "begrunnelse": "Lettere å bære for medlemmene enn én stor økning."],
                ["nr": "F2", "hvem": "Avdeling Eksempelvik", "tittel": "Utsett saken til neste årsmøte og sett ned et utvalg som ser på hele økonomien samlet", "innstilling": "avvises", "begrunnelse": "Reservefondet er allerede under grensen."]]],
            ["tema": "Skjerming", "forslag": [
                ["nr": "F3", "hvem": "Kari Oppdiktet", "tittel": "Egen sats for de som er under utdanning", "innstilling": "apent", "ny_tekst": "Medlemmer under utdanning betaler halv sats."]]],
        ]
        let referat: [String: Any] = ["overskrift": "Fra opptaket", "opptak_id": "op1", "punkter": [["t": 62.0, "tekst": "Leder innledet og viste til høringsrunden."], ["t": 340.0, "tekst": "Eksempelvik ba om utsettelse og fikk støtte fra to delegater."]]]
        let endringer: [[String: Any]] = [["dato": tid(-1, 12), "hva": "Nytt forslag F3 fra Kari Oppdiktet"]]
        SBTabeller.rader["mote_saker"] = [
            sak("s1", "1/27", 1, "Åpning, godkjenning av innkalling og saksliste", "orientering", ["lest": true]),
            sak("s2", "2/27", 2, "Regnskap for 2026", "vedtak", ["forslag": "Regnskapet godkjennes.", "sammendrag": "Overskudd, men lavere enn budsjettert. Reservefondet er under grensen.", "mitt_standpunkt": "for", "lest": true]),
            sak("s3", "3/27", 3, "Budsjett for 2027", "vedtak", ["forslag": "Budsjettet vedtas slik det er lagt fram.", "mitt_standpunkt": "usikker"]),
            sak("s4", "4/27", 4, "Endring av kontingenten for alle medlemmer fra og med neste år, med egen sats for medlemmer under utdanning", "vedtak",
                ["forslag": "Kontingenten økes i to trinn. Medlemmer under utdanning betaler halv sats.", "sammendrag": "Arbeidsutvalget foreslår trinnvis økning. Fire av seks avdelinger støtter forslaget. Én vil utsette.",
                 "mitt_standpunkt": "endring", "mine_notater": "Vil foreslå at evalueringen skjer etter ett år, ikke to.\n\nSjekk hva Eksempelvik egentlig mener.",
                 "oversikt": oversikt, "endringer": endringer, "referat": referat]),
            sak("s5", "5/27", 5, "Vedtektsendringer", "vedtak", ["forslag": "Paragraf 4 og 7 endres som foreslått."]),
            sak("s6", "6/27", 6, "Valg av styre, kasserer og valgkomité", "valg", ["mitt_standpunkt": "avstår"]),
            sak("s7", "7/27", 7, "Handlingsplan 2027–2028", "drofting"),
            sak("s8", "8/27", 8, "Sak som er trukket", "vedtak", ["status": "trukket"]),
            sak("t1", "10/27", 1, "Lokaler", "vedtak", mote: "m2", ["forslag": "Leieavtalen fornyes i tre år."]),
            sak("t2", "11/27", 2, "Høstkonferansen", "orientering", mote: "m2"),
            sak("g1", "40/26", 1, "Budsjett", "vedtak", mote: "m6", ["vedtak": "Budsjettet ble vedtatt mot én stemme.", "utfall": "vedtatt", "status": "behandlet"]),
            sak("g2", "41/26", 2, "Lokaler", "vedtak", mote: "m6", ["vedtak": "Saken ble utsatt til neste møte.", "utfall": "utsatt", "status": "behandlet"]),
        ]
        func dok(_ id: String, _ navn: String, _ rolle: String, sak: String? = nil, status: String = "ferdig") -> [String: Any] {
            var d: [String: Any] = ["id": id, "mote_id": "m1", "filnavn": navn, "mime": "application/pdf", "rolle": rolle, "mottatt": tid(-3, 10), "status": status,
                                    "avsender": "Sekretariatet i Eksempelforeningen", "sammendrag": "Oppdiktet sammendrag av dokumentet, to linjer langt, så vi ser hvordan det brytes."]
            if let sak { d["sak_id"] = sak }
            return d
        }
        SBTabeller.rader["mote_dokumenter"] = [
            dok("d1", "Innkalling til årsmøte i Eksempelforeningen 2027.pdf", "innkalling"),
            dok("d2", "Saksliste.pdf", "saksliste"),
            dok("d3", "Sak 4-27 Kontingent – saksframlegg med vedlegg og høringssvar fra avdelingene.pdf", "sakspapir", sak: "s4"),
            dok("d4", "Høringssvar Eksempelvik.docx", "vedlegg", sak: "s4"),
            dok("d5", "Tilleggspapir som leses nå.pdf", "tillegg", status: "leser"),
        ]
        SBTabeller.rader["mote_samtaler"] = [
            ["id": "c1", "sporsmal": "Hva vedtok vi om lokaler sist?", "svar": "På styremøtet ble saken om lokaler **utsatt** til neste møte.\n\n- Leieavtalen går ut til sommeren\n- Styret ville ha et tilbud til før det bestemmer seg", "opprettet": tid(-1, 9)],
            ["id": "c2", "sporsmal": "Hvem har ansvaret for høstkonferansen, og når er fristen for programmet?", "svar": "Komiteen for høstkonferansen har ansvaret. Fristen for programmet er ikke satt i noen av sakspapirene jeg har.", "opprettet": tid(0, 8)],
        ]
        let spm: [[String: Any]] = [["sporsmal": "Skal arbeidsgiver kunne bruke KI til å sette opp vaktlister uten drøfting?", "fra": "Claude", "svar": "Nei, det skal drøftes."],
                                    ["sporsmal": "Hva mener du om krav til åpenhet om algoritmer som brukes i ansettelser og oppsigelser?", "fra": "Claude"]]
        let ingen = [[String: Any]]()
        SBTabeller.rader["politikk_standpunkter"] = [
            ["tema": "Kunstig intelligens i arbeidslivet", "beskrivelse": "Hvem eier gevinsten når maskinene tar over oppgaver?", "min_linje": "Teknologien skal avlaste, ikke overvåke. Gevinsten deles.",
             "sporsmal": spm, "symbol": "cpu", "rekkefolge": 1],
            ["tema": "Kjernekraft", "beskrivelse": "Oppdiktet tema", "sporsmal": ingen, "symbol": "atom", "rekkefolge": 2],
            ["tema": "Et tema med et veldig langt navn som går over flere linjer på den smale skjermen", "sporsmal": ingen, "rekkefolge": 3],
        ]
        func kilde(_ id: String, _ tittel: String, _ tema: [String], _ ekstra: [String: Any] = [:]) -> [String: Any] {
            var k: [String: Any] = ["id": id, "tema": tema, "tittel": tittel, "forfatter": "Navn Navnesen", "medium": "Eksempelavisa", "publisert": "2026-12-01",
                                    "punkter": ingen, "fakta": ingen, "status": "ferdig", "opprettet": tid(-2, 9)]
            for (a, b) in ekstra { k[a] = b }
            return k
        }
        let kpunkter: [[String: Any]] = [["punkt": "Arbeidsgiver har ansvaret uansett verktøy", "tor": "enig"], ["punkt": "Tillitsvalgte bør få innsyn i reglene programmet følger"]]
        let kfakta: [[String: Any]] = [["fakta": "Oppdiktet tall: 4 av 10 virksomheter bruker slike verktøy", "kilde": "Eksempelbyrået"]]
        SBTabeller.rader["politikk_kilder"] = [
            kilde("k1", "Når algoritmen setter opp vaktlista: hvem har egentlig ansvaret for at folk får hvile?", ["Kunstig intelligens i arbeidslivet"],
                  ["ingress": "En oppdiktet artikkel om vaktlister og maskiner.", "sammendrag": "Artikkelen mener at ansvaret alltid ligger hos arbeidsgiver, også når et program lager lista.",
                   "min_holdning": "enig", "mine_ord": "Dette er kjernen. Ansvar kan ikke settes bort til et program.",
                   "punkter": kpunkter, "fakta": kfakta, "lenke": "https:/" + "/eksempel.invalid/artikkel"]),
            kilde("k2", "Kort artikkel", ["Kjernekraft"]),
            kilde("k3", "Artikkel som leses nå", ["Kjernekraft"], ["status": "leser"]),
        ]
    }

    static func last() async { await store.lastMoter(stille: true); await store.lastMote("m1"); await store.lastMote("m2"); await store.lastMote("m6") }
    static func fane(_ f: String) -> (@MainActor () async -> Void) { { NotificationCenter.default.post(name: .visFane, object: f) } }
    static func hoved() -> AnyView { AnyView(Hovedvisning().environment(store)) }
    static func side<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView {
        AnyView(NavigationStack { innhold() }.environment(store).overlay(alignment: .bottom) { AngreBoble().environment(store) }.feilbanner())
    }
    static func ark<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView { AnyView(SBArk { innhold().environment(store) }) }

    static var scener: [SBScene] {
        [
            SBScene("moteliste", sider: 3, etter: { await last(); NotificationCenter.default.post(name: .visFane, object: "moter") }) { hoved() },
            SBScene("mote-arsmote", sider: 6) { side { MoteView(moteId: "m1") } },
            SBScene("mote-magasin", sider: 5, for_: { UserDefaults.standard.set(true, forKey: "moteIphoneMagasin") }) { side { MoteView(moteId: "m1") } },
            SBScene("mote-avholdt", sider: 3, for_: { UserDefaults.standard.set(false, forKey: "moteIphoneMagasin") }) { side { MoteView(moteId: "m6") } },
            SBScene("sak-lang", sider: 7) { side { SakView(sakId: "s4") } },
            SBScene("sak-kort", sider: 2) { side { SakView(sakId: "s1") } },
            SBScene("ta-stilling", sider: 3, etter: fane("stilling")) { hoved() },
            SBScene("politikk", sider: 3, etter: fane("politikk")) { hoved() },
            SBScene("politikk-tema", sider: 4) { side { TemaView(temaNavn: "Kunstig intelligens i arbeidslivet") } },
            SBScene("politikk-kilde", sider: 4) { side { KildeView(kildeId: "k1") } },
            SBScene("spor", sider: 2, etter: fane("spor")) { hoved() },
            SBScene("sok", sider: 1, etter: fane("sok")) { hoved() },
            SBScene("opptak", sider: 2) { side { OpptakView(moteId: "m1") } },
            SBScene("nytt-mote", sider: 2) { ark { NyttMoteArk() } },
            SBScene("endre-mote", sider: 2) { ark { NyttMoteArk(endre: "m1") } },
            SBScene("import", sider: 1) { ark { ImportArk(fil: URL(fileURLWithPath: "/tmp/Sakspapirer styremotet.pdf")) } },
            SBScene("topp", sider: 1, etter: { await last() }) { side { SBTopp() } },
            SBScene("program", sider: 3) { ark { NavigationStack { ProgramRedigering(moteId: "m1") } } },
            SBScene("innstillinger", sider: 3) { ark { NavigationStack { Innstillinger() } } },
            SBScene("logg-inn", sider: 1) { AnyView(LoginView {}) },
            SBScene("moteliste-feil", sider: 1, for_: { store.feil = "Fikk ikke hentet sakene: Supabase svarte ikke (503)." }, etter: fane("moter")) { hoved() },
        ]
    }
}

private struct SBTopp: View {
    @Environment(Store.self) private var store
    var body: some View {
        List {
            if let m = store.mote("m1") {
                Section { MagasinToppTelefon(mote: m, uten: 3, totalt: 7, nye: 2).listRowInsets(EdgeInsets()) }
            }
        }
    }
}
