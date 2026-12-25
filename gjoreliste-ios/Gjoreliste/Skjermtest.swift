// SKJERMBILDERUNDE 25.12.2026 – bare i grenen skjermbilder/gjoreliste, aldri i main.
// Alt her er funnet på: ingen ekte oppgaver, navn, e-poster eller tall. Ingen nettkall går ut (SBNett).
import Felles
import SwiftUI
import UIKit
import WidgetKit

nonisolated(unsafe) var skjermtestApen = false

struct SBScene {
    var foer: @MainActor () -> Void = { SBGjoreliste.fyll() }
    var etter: @MainActor () async -> Void = {}
    let visning: @MainActor () -> AnyView
}

@main
struct SkjermtestApp: App {
    let navn: String, side: Int, scene: SBScene
    init() {
        let a = UserDefaults.standard.string(forKey: "skjermbilde") ?? "forside"
        let d = a.split(separator: "-").map(String.init)
        if let n = Int(d.last ?? "") { side = n; navn = d.dropLast().joined(separator: "-") } else { side = 1; navn = a }
        SBGjoreliste.forbered()
        let s = SBGjoreliste.scener[navn] ?? SBScene { AnyView(Text("UKJENT SKJERM")) }
        scene = s
        s.foer()
    }
    var body: some Scene {
        WindowGroup {
            scene.visning().task { try? await Task.sleep(for: .seconds(3.6)); SBRull.tegn() }.task {
                try? await Task.sleep(for: .seconds(0.6))
                await scene.etter()
                try? await Task.sleep(for: .seconds(0.8))
                guard side > 1 else { return }
                for _ in 1..<side {
                    guard let f = SBRull.rulleflate() else { return }
                    let inn = f.adjustedContentInset
                    let maks = f.contentSize.height + inn.bottom - f.bounds.height
                    let steg = max(120, f.bounds.height - inn.top - inn.bottom - 70)
                    f.setContentOffset(CGPoint(x: f.contentOffset.x, y: min(f.contentOffset.y + steg, max(maks, 0))), animated: false)
                    try? await Task.sleep(for: .seconds(0.25))
                }
            }
        }
    }
}

@MainActor enum SBRull {
    /// Reserve når simctl ikke gir et bilde: appen tegner vinduene sine selv.
    static func tegn() {
        let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { !$0.isHidden }
        guard let v = vinduer.first else { return }
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let b = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in vinduer.forEach { $0.drawHierarchy(in: $0.bounds, afterScreenUpdates: true) } }
        let dok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? b.jpegData(compressionQuality: 0.8)?.write(to: dok.appendingPathComponent("app.jpg"), options: .atomic)
    }
    static var hovedvindu: UIWindow? {
        let v = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        return v.first { $0.isKeyWindow } ?? v.first
    }
    static func finn<T: UIView>(_ t: T.Type, _ v: UIView?) -> T? {
        guard let v else { return nil }
        if let x = v as? T { return x }
        for u in v.subviews { if let x = finn(t, u) { return x } }
        return nil
    }
    /// Den største rullbare flata i det som ligger øverst (arket hvis et ark er åpent).
    static func rulleflate() -> UIScrollView? {
        guard let v = hovedvindu, var vc = v.rootViewController else { return nil }
        while let p = vc.presentedViewController, !p.isBeingDismissed { vc = p }
        var best: UIScrollView?
        func let_(_ view: UIView) {
            if let s = view as? UIScrollView, !s.isHidden, s.window != nil,
               s.contentSize.height > s.bounds.height + 40, s.bounds.width > 200, s.bounds.height > 200 {
                if best == nil || s.bounds.width * s.bounds.height > best!.bounds.width * best!.bounds.height { best = s }
            }
            view.subviews.forEach(let_)
        }
        let_(vc.view)
        return best
    }

}

@MainActor
enum SBGjoreliste {
    static var store: Store { Store.shared }
    static var idag: String { Day.today }
    static func dag(_ n: Int) -> String { Day.add(Day.today, n) }
    static func tid(_ n: Int, _ kl: String = "09:30:00") -> String { dag(n) + "T" + kl + "Z" }

    static func les<T: Decodable>(_ o: Any) -> T {
        do { return try JSONDecoder().decode(T.self, from: JSONSerialization.data(withJSONObject: o)) }
        catch { fatalError("Oppdiktede data kan ikke leses: \(error)") }
    }

    // MARK: Oppstart: ingen nett, ingen ekte innlogging

    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        let d = UserDefaults.standard
        if let b = Bundle.main.bundleIdentifier { d.removePersistentDomain(forName: b) }
        handleliste()
        d.set(false, forKey: "syncReminders")   // ellers spør iOS om tilgang til Påminnelser midt i bildet
        LocalCache.clear()
        // En liksom-innlogging uten verdi, så appen viser lista. Nøkkelen er ikke ekte og sendes aldri ut (SBNett).
        Keychain.saveAll([Session(access_token: "oppdiktet-ikke-en-nokkel", refresh_token: "oppdiktet",
                                  expires_at: Date().timeIntervalSince1970 + 86_400 * 365, email: "oppdiktet@eksempel.invalid")])
        SBNett.svar += [("rpc/gjoreliste_uke", uke()), ("gjoreliste-utkast", utkast())]
    }

    // MARK: Oppdiktede data

    static func uke() -> String {
        let man = store.ukeStart(dag(9))
        func h(_ n: Int, _ kl: String?, _ t: String, _ k: String = "Oppdiktet kalender") -> [String: Any] {
            ["tittel": t, "start_tekst": Day.add(man, n) + (kl.map { "T\($0):00" } ?? ""), "slutt_tekst": Day.add(man, n) + "T16:00:00", "kalender": k]
        }
        let rader: [[String: Any]] = [
            h(0, "08:00", "Planleggingsmøte med hele eksempelutvalget"), h(0, "12:30", "Lunsj med Kari Oppdiktet"), h(0, "18:00", "Korpsøvelse"),
            h(1, nil, "Fridag"), h(1, "10:00", "Tannlege"),
            h(2, "09:00", "Styremøte i Eksempelforeningen"), h(2, "09:00", "Kurs i oppdiktet regnskap, dag 1 av 2"), h(2, "19:30", "Foreldremøte"),
            h(3, "07:15", "Tidlig vakt"), h(4, "14:00", "Komitémøte med alle"), h(5, nil, "Hyttetur med gjengen fra Eksempelvik"), h(6, "11:00", "Søndagsmiddag"),
        ]
        return String(data: try! JSONSerialization.data(withJSONObject: rader), encoding: .utf8)!
    }
    static func utkast() -> String {
        "{\"utkast\":{\"id\":\"u1\",\"konto\":\"oppdiktet@eksempel.invalid\",\"til\":\"Kari Oppdiktet <kari@eksempel.invalid>\",\"kopi\":\"Ola Eksempel <ola@eksempel.invalid>\",\"emne\":\"Flytting av komitémøtet til uka etter – forslag til ny dato og sted\",\"tekst\":\"Hei Kari\\n\\nJeg ser at komitémøtet kolliderer med kurset. Kan vi flytte det til fredagen uka etter, samme tid og sted?\\n\\nDa rekker vi også å få inn tallene fra Eksempelvik først, og Ola kan være med fra start.\\n\\nSi fra hvis det ikke passer, så finner vi en annen dag.\\n\\nHilsen Oppdiktet Person\"}}"
    }

    static func oppgaver() -> [TaskRow] {
        var r: [[String: Any]] = []
        func ny(_ id: String, _ t: String, alder: Int = 3, _ ekstra: [String: Any] = [:]) {
            var o: [String: Any] = ["id": id, "t": t, "created_at": tid(-alder), "c": "a", "origin": "claude"]
            for (k, v) in ekstra { o[k] = v }
            r.append(o)
        }
        let epost: [[String: Any]] = [["k": "E-post", "who": "Kari Oppdiktet", "t": "Spørsmål om årsmøtet", "at": tid(-4)]]
        // Vanlige gjøremål – korte og lange titler
        ny("o1", "Svar Kari Oppdiktet om lokalet til årsmøtet", ["imp": 5, "frist": dag(1), "hast": 16, "src": epost,
            "w": "Hun spør om vi vil ha storsalen eller peisestua. Storsalen koster mer, men har plass til alle 80. Peisestua har bare 45 plasser, og sist ble det for trangt."])
        ny("o2", "Ring banken", alder: 1, ["origin": "ios", "ring": true])
        ny("o3", "Send inn refusjonskravet for reisen til Eksempelvik med alle kvitteringene, kjørelista og forklaringen på hvorfor hotellet ble en natt lenger enn planlagt", alder: 9,
           ["frist": dag(5), "hast": 9, "src": epost, "w": "Kvitteringene ligger i den blå mappa."])
        ny("o4", "Bestill time hos tannlegen", alder: 6, ["imp": 1])
        ny("o5", "Les gjennom utkastet til vedtekter og merk det du er uenig i før møtet", alder: 12, ["hast": 12, "src": [["k": "Dokument", "t": "Vedtekter utkast 3"]]])
        ny("o6", "Kjøp gave til Ola Eksempel", alder: 2, ["origin": "ios", "frist": dag(3)])
        ny("o7", "Oppdater medlemslista", alder: 5)
        ny("o8", "Finn ut hvorfor fakturaen fra Oppdiktet Trykkeri AS er dobbelt så høy som tilbudet og be om en forklaring", alder: 4, ["hast": 14, "imp": 5, "src": epost])
        ny("o9", "Rydd i boden", alder: 20, ["imp": 1, "origin": "ios"])
        ny("o10", "Meld deg på høstkonferansen", alder: 3, ["frist": dag(8), "ring": true, "star": 1])
        ny("o11", "Skriv innlegg til medlemsbladet om den nye ordningen", alder: 8)
        ny("o12", "Sjekk forsikringen på bilen", alder: 7, ["origin": "ios"])
        ny("o13", "Lag saksliste til neste komitémøte", alder: 2)
        ny("o14", "Returner pakken", alder: 1, ["origin": "ios"])
        ny("o15", "Svar på spørreundersøkelsen fra Eksempelforbundet", alder: 6, ["imp": 1])
        ny("o16", "Bytt dekk", alder: 10, ["origin": "ios"])
        // Klar til å trykke: ligget lenge, med forslag fra Claude
        ny("k1", "Avklar med Ola Eksempel hvem som holder innledningen på konferansen", alder: 22, ["hast": 10, "forslag": [
            ["id": "f1", "type": "epost", "tittel": "Send e-post til Ola og spør om han kan ta innledningen", "knapp": "Spør Ola på e-post",
             "hvorfor": "Han tilbød seg i fjor, og programmet skal ut neste uke. Da må navnet være klart.", "til": "ola@eksempel.invalid",
             "emne": "Innledningen på konferansen", "utkast": "Hei Ola\n\nKan du holde innledningen i år også? Programmet skal ut neste uke.\n\nHilsen Oppdiktet Person"],
            ["id": "f2", "type": "ring", "tittel": "Ring Ola", "knapp": "Ring Ola Eksempel", "tlf": "+47 000 00 000", "navn": "Ola Eksempel", "hvorfor": "Raskere enn e-post."],
        ]])
        ny("k2", "Få orden på arkivet etter flyttingen", alder: 31, ["forslag": [
            ["id": "f3", "type": "del_opp", "tittel": "Del opp i fire steg", "hvorfor": "Oppgaven er for stor til å begynne på.", "steg": [
                ["t": "Finn ut hvor eskene står", "m": 10], ["t": "Sorter eskene etter år", "m": 45],
                ["t": "Kast det som er eldre enn ti år og ikke skal bevares", "m": 30], ["t": "Skriv en kort oversikt over hva som ligger hvor", "m": 20]]],
            ["id": "f4", "type": "lenke", "tittel": "Åpne arkivnøkkelen", "knapp": "Åpne arkivnøkkelen", "lenke": "https:/" + "/eksempel.invalid/arkiv"],
        ]])
        // Steg i en oppdelt oppgave
        ny("mor1", "Planlegg sommerfesten for hele foreningen", alder: 15, ["dropped": true, "done_at": tid(-2)])
        ny("s1", "Spør Kari om vi kan låne grillen", alder: 2, ["kjede_id": "mor1", "steg": 1, "steg_av": 3])
        ny("s2", "Send invitasjon", alder: 2, ["kjede_id": "mor1", "steg": 2, "steg_av": 3])
        ny("s3", "Kjøp inn mat og drikke", alder: 2, ["kjede_id": "mor1", "steg": 3, "steg_av": 3])
        // Avtale og kollisjon med ukevisning
        ny("a1", "Styremøtet kolliderer med kurset – velg hvilket du beholder", alder: 1, ["imp": 5, "hast": 18, "avtale": [
            "dato": dag(9), "forslag_dato": dag(11), "forslag_tekst": "Komitémøte med alle, flyttet fra onsdagen før",
            "valg": [["id": "v1", "tittel": "Styremøte i Eksempelforeningen", "tid": "09:00–12:00"],
                     ["id": "v2", "tittel": "Kurs i oppdiktet regnskap, dag 1 av 2", "tid": "09:00–15:30"]]]])
        // «Claude foreslår» åpen, og en der Claude jobber
        ny("c1", "Finn ny kasserer til Eksempelvik idrettslag", alder: 5, ["hast": 11])
        ny("c2", "Skaff tilbud på ny kopimaskin", alder: 4)
        // Trinnvis hjelp og vedlegg
        ny("h1", "Send utkastet til Kari Oppdiktet: innkalling til årsmøtet", alder: 2, ["hjelp": [
            "status": "klar", "knapp": "Lag utkastet", "gi_til": "Kari Oppdiktet", "opprinnelig": "Innkalling til årsmøtet",
            "steg": [["id": "t1", "tittel": "Skriv utkast til innkallingen", "tekst": "Med dato, sted og saksliste fra i fjor som mal.", "pa": true],
                     ["id": "t2", "tittel": "Velg mottakere", "flere": true, "valg": [["id": "m1", "tittel": "Alle medlemmer", "valgt": true], ["id": "m2", "tittel": "Bare styret"], ["id": "m3", "tittel": "Styret og valgkomiteen i Eksempelvik og omegn"]]],
                     ["id": "t3", "tittel": "Legg ved årsberetningen", "pa": false]]],
            "vedlegg": [["n": "Årsberetning oppdiktet 2026.pdf", "sti": "oppdiktet/arsberetning.pdf", "type": "pdf"], ["n": "Bilde av lokalet.jpg", "sti": "oppdiktet/lokale.jpg", "type": "bilde"]]])
        // Senere i dag, lagt bort, gitt bort, sorteres
        ny("sen1", "Ta ut av oppvaskmaskinen når den er ferdig", alder: 0, ["kl": "23:59", "origin": "ios"])
        ny("b1", "Fornye passet", alder: 30, ["snooze": dag(6), "snooze_grunn": "Venter på at det nye bildet er klart hos fotografen", "lang_til": dag(6)])
        ny("b2", "Planlegg ferien", alder: 40, ["snooze": dag(25), "lang_bort": dag(-3), "lang_til": dag(25)])
        ny("b3", "Male gjerdet når det blir varmt nok ute og det har vært tørt i minst tre dager på rad", alder: 60, ["snooze": "9999-12-31", "lang_til": "9999-12-31", "snooze_grunn": "På ubestemt tid"])
        ny("g1", "Hente nøklene til forsamlingshuset", alder: 6, ["deleg": "Ola Eksempel", "deleg_at": dag(-4), "deleg_purr": dag(-1)])
        for i in 1...4 { ny("x\(i)", ["Følg opp e-posten fra Eksempelkommunen om tilskudd", "Vurder nytt medlemssystem", "Les referatet", "Send takkekort til alle som hjalp til på dugnaden i Eksempelvik i høst"][i - 1], alder: 0, ["sorteres": true]) }
        // Husarbeid
        let hus = ["Støvsug · stue (Tody)", "Vask toalettet · bad nede (Tody)", "Bytt sengetøy · soverom (Tody)", "Tørk støv av hyllene og vinduskarmene · arbeidsrom (Tody)", "Vask gulvet · kjøkken (Tody)", "Rens sluket · bad oppe (Tody)"]
        for (i, t) in hus.enumerated() { ny("tody-oppdiktet-\(i)", t, alder: 4 + i, ["m": 10 + i * 5, "e": 7, "next": dag(-i)]) }
        // Gjort i dag og tidligere
        for i in 1...6 { ny("d\(i)", ["Betal kontingenten", "Svar på invitasjonen", "Send referatet fra forrige møte til alle som var der og til de som meldte forfall", "Vann blomstene", "Bestill togbilletter", "Oppdater kalenderen"][i - 1], alder: 5, ["done": true, "done_at": tid(0, "0\(i):10:00"), "c": "a"]) }
        for i in 1...9 { ny("e\(i)", "Oppdiktet oppgave gjort tidligere nummer \(i)", alder: 12, ["done": true, "done_at": tid(-((i + 1) / 2), "10:0\(i):00")]) }
        ny("str1", "Kjøp ny printer", alder: 9, ["dropped": true, "done_at": tid(-1), "stryk_grunn": "uviktig"])
        return les(r)
    }

    static func venter() -> [WaitRow] {
        les([
            ["id": "w1", "who": "Kari Oppdiktet", "what": "Svar på om storsalen er ledig den uka. Hun skulle sjekke med vaktmesteren. Han er på ferie til mandag. Etterpå må vi bekrefte innen tre dager, ellers går lokalet til noen andre.", "purr": dag(-2)],
            ["id": "w2", "who": "Oppdiktet Trykkeri AS", "what": "Ny faktura med riktig beløp.", "purr": dag(0)],
            ["id": "w3", "who": "Ola Eksempel", "what": "Lista over hvem som kommer på dugnaden", "purr": dag(4)],
            ["id": "w4", "who": "Eksempelkommunen, avdeling for tilskudd til frivillige lag og foreninger", "what": "Vedtak om tilskudd. Saksbehandleren sa seks uker. Søknaden ble sendt for åtte uker siden. Ring hvis det ikke har kommet noe før månedsskiftet.", "purr": dag(11)],
            ["id": "w5", "who": "Kari Oppdiktet", "what": "Signert protokoll", "purr": dag(-9), "answered": true, "answered_at": dag(-1)],
        ] as [[String: Any]])
    }

    static func fyll() {
        let s = store
        s.loggedIn = true
        s.error = nil; s.errorKode = nil
        s.undoItem = nil; s.sporsmal = nil; s.siSkriv = nil; s.openTaskId = nil
        var inn = ListSettings(); inn.innbokser = true; inn.plakat.av = PlakatDag.alle.map(\.nokkel)
        s.settings = inn
        s.tasks = oppgaver()
        s.waiting = venter()
        s.projects = ["arsmote": "Årsmøtet", "konferanse": "Høstkonferansen i Eksempelvik", "hjemme": "Hjemme"]
        for (i, id) in ["o1", "o5", "o13", "h1"].enumerated() { if let j = s.tasks.firstIndex(where: { $0.id == id }) { s.tasks[j].p = i < 3 ? "arsmote" : "konferanse" } }
        s.wins = les([
            ["id": "regnskap-oppdiktet-1", "d": idag, "pts": 20, "t": "Førte 4 bilag", "src": "regnskap", "at": tid(0, "07:00:00")],
            ["id": "brev-arkiv-oppdiktet", "d": idag, "pts": 12, "t": "Arkiverte 37 e-poster", "src": "brev", "at": tid(0, "07:30:00")],
            ["id": "brev-svar-oppdiktet", "d": idag, "pts": 15, "t": "Svarte Kari Oppdiktet", "src": "brev", "at": tid(0, "08:00:00")],
            ["id": "regnskap-oppdiktet-2", "d": dag(-1), "pts": 30, "t": "Sendte faktura til Eksempelvik idrettslag", "src": "regnskap", "at": tid(-1)],
        ] as [[String: Any]])
        s.chores = les([
            ["id": "c1", "chore": "oppvask", "at": tid(0, "06:40:00"), "log_day": idag, "kind": "done", "pts": 15],
            ["id": "c2", "chore": "vask", "at": tid(0, "06:50:00"), "log_day": idag, "kind": "done", "pts": 10, "run": "r1"],
            ["id": "c3", "chore": "soppel", "at": tid(-1), "log_day": dag(-1), "kind": "done", "pts": 15],
        ] as [[String: Any]])
        s.tellere = les([
            ["id": "t1", "navn": "E-post i innboksen", "enhet": "e-post", "enheter": "e-poster", "kilde": "brev", "poeng_per": 0, "poeng_tom": 0, "igjen": 143, "tatt": 12, "mal": 30, "igjen_i_dag": 18, "hele": false, "poeng_i_dag": 12],
            ["id": "t2", "navn": "Bilag som venter i Fiken-innboksen", "enhet": "bilag", "enheter": "bilag", "kilde": "fiken", "knapp": "Åpne Regnskap", "poeng_per": 5, "poeng_tom": 25, "igjen": 7, "tatt": 0, "mal": 7, "igjen_i_dag": 7, "hele": true, "poeng_i_dag": 0],
        ] as [[String: Any]])
        s.dagsmalPlan = les(["dag": idag, "ned": 4, "min": 8, "maks": 25, "ajour": dag(40), "ajour_fart": 1.4, "lose": 3, "poeng_per_oppgave": 18] as [String: Any])
        s.hjemmeMalCfg = HjemmeMal(standard: 3, dager: nil)
        s.personer = ["Kari Oppdiktet", "Ola Eksempel", "Navn Navnesen med et veldig langt etternavn"]
        s.laert = les([["id": "l1", "tekst": "Lag ikke gjøremål av nyhetsbrev fra Oppdiktet Trykkeri AS", "dato": dag(-3)],
                       ["id": "l2", "tekst": "Kvitteringer under hundre kroner trenger ikke egen oppgave, de føres samlet i slutten av måneden", "dato": dag(-10)]] as [[String: Any]])
        s.hendelser = les([
            ["id": "h1", "tid": tid(0, "08:10:00"), "task_id": "o7", "tekst": "La bort «Oppdater medlemslista» en ukes tid", "symbol": "moon"],
            ["id": "h2", "tid": tid(-1), "task_id": "k2", "tekst": "Delte opp «Planlegg sommerfesten for hele foreningen» i tre steg", "symbol": "square.split.2x1"],
        ] as [[String: Any]])
        s.sidenSist = SidenSist(dag: idag, fra: 60, til: 107, kilder: ["Regnskap", "Brev"], ny: false)
        // «Claude foreslår»: én boks åpen med fire valg, én oppgave der Claude jobber
        s.siRader = les([
            ["id": "si1", "task_id": "c1", "tekst": "vet ikke hvem jeg skal spørre", "status": "klar", "laget": tid(0, "08:00:00"), "valgte": [1], "bortsveipet": [], "lukket": false, "valg": [
                ["type": "forslag", "tittel": "Spør valgkomiteen om de har noen navn", "beskrivelse": "Kari Oppdiktet leder valgkomiteen og har lista fra i fjor. Jeg lager et utkast til e-post du kan sende henne."],
                ["type": "del_opp", "tittel": "Del opp i tre steg", "beskrivelse": "Lag kravliste, spør tre kandidater, legg fram for styret.", "steg": [["t": "Lag kravliste"], ["t": "Spør tre kandidater"], ["t": "Legg fram for styret"]]],
                ["type": "omskriv", "tittel": "Kall den «Be valgkomiteen finne kasserer til Eksempelvik idrettslag før årsmøtet»", "t": "Be valgkomiteen finne kasserer til Eksempelvik idrettslag før årsmøtet"],
                ["type": "legg_bort", "tittel": "Legg bort til etter årsmøtet", "til": dag(20), "grunn": "Etter årsmøtet"],
                ["type": "stryk", "tittel": "Stryk – ikke ditt ansvar"],
            ]],
            ["id": "si2", "task_id": "c2", "tekst": "hva bør jeg se etter", "status": "jobber", "laget": tid(0, "08:20:00"), "lukket": false],
        ] as [[String: Any]])
        s.siApen = ["c1"]
    }

    static func handleliste() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let varer = ["Melk", "Grovt brød med solsikkekjerner", "Kaffe", "Egg", "Tomater på boks", "Oppvaskmiddel", "Bananer", "Havregryn"]
        func rad(_ i: Int, _ t: String, _ f: Bool) -> [String: Any] {
            var r: [String: Any] = ["id": "v\(i)\(f)", "tekst": t, "done": f, "laget_av": "Tor", "created_at": tid(-1, "1\(i):00:00")]
            if f { r["done_at"] = tid(-2) }
            return r
        }
        let o: [String: Any] = ["varer": varer.enumerated().map { rad($0.offset, $0.element, false) }, "ko": [] as [Any],
                                "kjente": [["tekst": "Smør", "ganger": 9], ["tekst": "Yoghurt naturell", "ganger": 6], ["tekst": "Knekkebrød", "ganger": 4]],
                                "handlet": [rad(1, "Ost", true), rad(2, "Juice", true)]]
        try? JSONSerialization.data(withJSONObject: o).write(to: dir.appendingPathComponent("handle-lager.json"))
        func json(_ k: String) -> String { String(data: try! JSONSerialization.data(withJSONObject: o[k]!), encoding: .utf8)! }
        SBNett.svar += [("done=eq.true", json("handlet")), ("hjem_liste", json("varer")), ("handle_varer", json("kjente"))]
        HandleOppsett.tilgang = { "oppdiktet" }
        UserDefaults.standard.set(Date(), forKey: "handle.oppdatert")
    }

    static func hoved() -> AnyView { AnyView(MainView().environmentObject(store).gjoreFeilBanner(store).feiring()) }
    static func side<V: View>(_ tittel: String, @ViewBuilder _ innhold: @escaping () -> V) -> AnyView {
        AnyView(NavigationStack { List { innhold() }.navigationTitle(tittel) }.tint(accent).environmentObject(store))
    }
    static func ark<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView {
        AnyView(SBArk { innhold().environmentObject(store) }.tint(accent))
    }
    static func apne(_ id: String) -> SBScene { SBScene(etter: { store.openTaskId = id }) { hoved() } }
    static func alleGjort() {
        fyll()
        for i in store.tasks.indices where store.tasks[i].done != true && store.tasks[i].dropped != true && !store.tasks[i].id.hasPrefix("tody-") && i % 5 != 0 {
            store.tasks[i].done = true; store.tasks[i].done_at = tid(0, "08:30:00")
        }
    }
    static func tom() {
        fyll(); store.tasks = []; store.waiting = []; store.wins = []; store.chores = []; store.tellere = []; store.siRader = []
        store.sidenSist = nil; store.hendelser = []; store.laert = []
    }
    static func plakat(_ f: @escaping (inout PlakatValg) -> Void) -> () -> Void { { fyll(); var v = PlakatValg(); f(&v); store.settings.plakat = v } }

    static func widget(_ langt: Bool, _ nadd: Bool = false, tomt: Bool = false) -> WidgetSnapshot {
        let t = langt ? ["Send inn refusjonskravet for reisen til Eksempelvik med alle kvitteringene, kjørelista og forklaringen", "Les gjennom utkastet til vedtekter og merk det du er uenig i før møtet", "Finn ut hvorfor fakturaen er dobbelt så høy som tilbudet", "Ring banken"]
            : ["Ring banken", "Rydd i boden", "Bytt dekk", "Kjøp gave til Ola", "Returner pakken", "Bestill tannlege"]
        var p = PlakatValg(); p.av = PlakatDag.alle.map(\.nokkel)
        return WidgetSnapshot(points: nadd ? 1284 : 107, goal: 100, doneToday: nadd ? 31 : 9, urgentLeft: tomt ? 0 : 24,
            items: tomt ? [] : t.enumerated().map { WidgetItem(id: "w\($0.offset)", t: $0.element, dueDate: dag($0.offset - 1), star: $0.offset == 1, minutes: 15, context: ["PC", "Telefon", "Hjemme", "Ute"][$0.offset % 4], pts: 35) },
            day: idag, loggedIn: true, lukket: nadd ? 25 : 9, mal: 23, ajour: langt ? "Ajour: 4 til om dagen" : "Ajour 21. jan", plakat: p,
            spesial: [WidgetItem(id: "s1", t: "Ta med nøklene til forsamlingshuset i Eksempelvik", dueDate: idag, star: false, minutes: 5, context: "Ute", pts: 20)])
    }
    static func ramme<V: View>(_ v: V, _ f: WidgetFamily, _ b: CGFloat, _ h: CGFloat, _ bg: AnyShapeStyle = AnyShapeStyle(Color(uiColor: .systemBackground))) -> some View {
        v.environment(\.sbFamilie, f).padding(16).frame(width: b, height: h).background(bg).clipShape(.rect(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.gray, lineWidth: 0.5))
    }
    static func widgeter(_ s: WidgetSnapshot, stor: Bool) -> AnyView {
        let e = Entry(date: .now, snap: s)
        let bg = s.plakaten(.now) != nil ? AnyShapeStyle(plakatGronn.gradient) : AnyShapeStyle(Color(uiColor: .systemBackground))
        return AnyView(ScrollView { VStack(spacing: 10) {
            if stor {
                ramme(HomeView(entry: e), .systemLarge, 364, 382, bg)
                HStack {
                    ramme(NextView(entry: e), .accessoryRectangular, 190, 92)
                    ramme(DagsmalView(entry: e), .accessoryRectangular, 190, 92)
                }
            } else {
                HStack(spacing: 10) { ramme(HomeView(entry: e), .systemSmall, 170, 170, bg); ramme(DagsmalView(entry: e), .systemSmall, 170, 170) }
                ramme(HomeView(entry: e), .systemMedium, 364, 170, bg)
            }
        }.padding(8).frame(maxWidth: .infinity) }.background(Color(uiColor: .secondarySystemBackground)))
    }
    static func plakatWidget() -> WidgetSnapshot { var s = widget(false); s.plakat = PlakatValg(); s.plakat?.feriemodus = true; return s }

    static func kjede(_ g: String, _ loddrett: Bool) -> SBScene {
        SBScene { AnyView(SBPop { VStack(alignment: .leading, spacing: 8) {
            Text(Chains.groups.first { $0.id == g }?.name ?? "").font(.headline)
            ChainMeny(chains: Chains.chains(in: g), loddrett: loddrett)
        }.padding(12).fixedSize().environmentObject(store).presentationCompactAdaptation(.popover).presentationBackground(.thickMaterial) }) }
    }
    static func varsel() -> VarselRad {
        les(["id": 1, "sendt": tid(0, "06:05:00"), "tittel": "Kreditt-vakta fant to problemer", "tekst": "To kjøringer ble bare delvis ferdige i natt. Ingenting er mistet, og de prøves igjen av seg selv.",
             "kilde": "kreditt_vakt", "detaljer": ["problemer": [["jobb": "oppdiktet-jobb", "type": "kjoring-delvis", "tid": "25.12 kl. 03:10", "hva": "Leste 12 av 14 kilder"], ["jobb": "annen-jobb", "type": "nektet", "feil": "[{\"grunn\": \"Ingen tilgang\", \"kilde\": \"Eksempelarkivet\"}]"]], "tall": ["brukt_usd": 12.5, "kreditt_usd": 100, "periode": "desember"]]] as [String: Any])
    }

    static var scener: [String: SBScene] {
        var d: [String: SBScene] = [:]
        d["forside"] = SBScene { hoved() }
        d["rad-trykket"] = SBScene(foer: { fyll(); store.siApen = [] }, etter: { store.siSkriv = "o1" }) { hoved() }
        d["rad-ring"] = SBScene(foer: { fyll(); store.siApen = []; let i = store.tasks.firstIndex { $0.id == "o1" }!
                store.tasks[i].forslag = les([["id": "r1", "tittel": "Ring", "type": "ring", "tlf": "+47 000 00 000", "navn": "Navn Navnesen med langt etternavn"], ["id": "r2", "tittel": "Åpne påmeldingen", "type": "lenke", "knapp": "Åpne påmeldingen", "lenke": "https:/" + "/eksempel.invalid"]] as [[String: Any]]) }, etter: { store.siSkriv = "o1" }) { hoved() }
        d["kort-apent"] = SBScene(foer: { fyll(); store.siApen = []; store.klarApen = ["k1", "s1", "k2"]
                if let i = store.tasks.firstIndex(where: { $0.id == "s1" }) { store.tasks[i].w = "Hun har to griller. Den største står i boden på Eksempelvik. Spør om gassflaska er full." } }) { hoved() }
        d["si-valg-lukket"] = SBScene(foer: { fyll(); store.siApen = [] }) { hoved() }
        d["strekning"] = SBScene(foer: { fyll(); store.settings.topp = "strekning"; store.settings.forste_stor = true; store.settings.tody_samlet = true }) { hoved() }
        d["ajour-til"] = SBScene(foer: { fyll(); store.dagsmalPlan = les(["dag": idag, "ned": 4, "min": 8, "maks": 25, "ajour_fart": -4.2, "lose": 3, "poeng_per_oppgave": 18] as [String: Any]) }) { hoved() }
        d["maal-nadd"] = SBScene(foer: alleGjort) { hoved() }
        d["tom"] = SBScene(foer: tom) { hoved() }
        d["feil"] = SBScene(foer: { fyll(); store.error = "Fikk ikke lagret endringen. Supabase svarte ikke. Prøver igjen når nettet er tilbake."; store.errorKode = "Supabase 503" }) { hoved() }
        d["angre"] = SBScene(etter: { store.undoItem = UndoItem(text: "Lagt bort «Send inn refusjonskravet for reisen til Eksempelvik med alle kvitteringene» noen uker", prev: nil) }) { hoved() }
        d["sporsmal"] = SBScene(etter: { store.sporsmal = Sporsmal(eks: .sortering, tekst: "Hjalp sorteringsrunden deg i gang i dag?") }) { hoved() }
        d["sidensist"] = SBScene(etter: { store.sidenSist = SidenSist(dag: idag, fra: 20, til: 107, kilder: ["Regnskap", "Brev", "husarbeid"], ny: true, rader: [
                SidenSistRad(id: "a", tittel: "Send faktura til Eksempelvik idrettslag for leie av lokalet i hele november og desember", pts: 45, kilde: "Regnskap", oppgave: "o7"),
                SidenSistRad(id: "b", tittel: "Arkiverte 37 e-poster", pts: 12, kilde: "Brev", oppgave: nil),
                SidenSistRad(id: "c", tittel: "Tørk støv av hyllene", pts: 15, kilde: "Påminnelser", oppgave: nil),
                SidenSistRad(id: "d", tittel: "Sett på en klesvask", pts: 15, kilde: "husarbeid", oppgave: nil)]) }) { hoved() }
        d["sok"] = SBScene(etter: { if let f = SBRull.finn(UISearchTextField.self, SBRull.hovedvindu) { f.becomeFirstResponder(); f.text = "oppdiktet"; f.sendActions(for: .editingChanged) } }) { hoved() }
        d["plakat"] = SBScene(foer: plakat { _ in }) { hoved() }
        d["plakat-ferie"] = SBScene(foer: { plakat { $0.av = PlakatDag.alle.map(\.nokkel); $0.feriemodus = true }(); for i in store.tasks.indices { store.tasks[i].ring = nil } }) { hoved() }
        d["plakat-nede"] = SBScene(foer: plakat { $0.nede = idag }) { hoved() }
        d["oppgave-notat"] = apne("o1")
        d["oppgave-lang"] = apne("o3")
        d["oppgave-forslag"] = apne("k1")
        d["oppgave-avtale"] = apne("a1")
        d["oppgave-hjelp"] = SBScene(foer: { fyll(); let i = store.tasks.firstIndex { $0.id == "h1" }!; store.tasks[i].hjelp?.status = "ny"; store.tasks[i].hjelp?.gi_til = nil }, etter: { store.openTaskId = "h1" }) { hoved() }
        d["oppgave-utkast"] = apne("h1")
        d["oppgave-husarbeid"] = apne("tody-oppdiktet-3")
        d["oppgave-lagtbort"] = apne("b1")
        d["oppgave-gjort"] = apne("d3")
        d["oppgave-si"] = apne("c1")
        d["leggbort-dato"] = SBScene { ark { LeggBortDatoVelger(task: store.tasks.first { $0.id == "o3" }!) } }
        d["venter"] = SBScene { side("Venter") { VenterSeksjon() } }
        d["venter-tom"] = SBScene(foer: tom) { side("Venter") { VenterSeksjon() } }
        d["gjort"] = SBScene { side("Gjort") { GjortSeksjoner(apne: { _ in }) } }
        d["gjort-tom"] = SBScene(foer: tom) { side("Gjort") { GjortSeksjoner(apne: { _ in }) } }
        d["lagtbort"] = SBScene { side("Lagt bort") { Section { ForEach(store.lagtBortList()) { t in TaskRowView(task: t, lead: false, bred: false) {} } } } }
        d["husarbeid"] = SBScene { side("Husarbeid") { Section("Husarbeid") { ForEach(store.choreList()) { t in TaskRowView(task: t, lead: false, bred: false) {} } } } }
        d["historikk"] = SBScene { side("Historikk") { HistorikkListe() } }
        d["ny"] = SBScene { ark { NewTaskSheet() } }
        d["ny-tekst"] = SBScene(foer: { fyll(); NyKladd.lagre("Spør Kari om hun kan ta med prosjektoren og skjøteledningen til møtet på torsdag") }) { ark { NewTaskSheet() } }
        d["sortering"] = SBScene { ark { SorteringView() } }
        d["sortering-tom"] = SBScene(foer: tom) { ark { SorteringView() } }
        d["innstillinger"] = SBScene(foer: { fyll(); UkeValg.husk(["Oppdiktet kalender", "Felles kalender for hele Eksempelforeningen"]) }) { ark { SettingsView() } }
        d["innlogging"] = SBScene(foer: { store.loggedIn = false }) { AnyView(LoginView().environmentObject(store)) }
        d["varsel"] = SBScene { ark { VarselDetaljView(rad: varsel()) } }
        d["handle"] = SBScene { ark { HandleArk() } }
        d["pausespill"] = SBScene { ark { PausespillView(farge: accent) } }
        d["del"] = SBScene { let m = DelModell(); m.tittel = "En lang overskrift fra en nettside som noen har delt, med mer tekst enn det er plass til på én linje"; m.settLenke(URL(string: "https:/" + "/www.eksempel.invalid/sak")); m.bilder = ["Skjermbilde 2026-12-24 kl. 10.15.22.png"]
                return ark { DelSkjerm(m: m, avbryt: {}, leggTil: {}) } }
        d["kjede-oppvask"] = kjede("oppvask", false)
        d["kjede-soppel"] = kjede("soppel", false)
        d["kjede-klesvask"] = kjede("klesvask", true)
        d["kjede-soppelned"] = kjede("soppel", true)
        d["widget-vanlig"] = SBScene { widgeter(widget(false), stor: false) }
        d["widget-lang"] = SBScene { widgeter(widget(true), stor: false) }
        d["widget-stor"] = SBScene { widgeter(widget(false), stor: true) }
        d["widget-storlang"] = SBScene { widgeter(widget(true), stor: true) }
        d["widget-nadd"] = SBScene { widgeter(widget(true, true), stor: false) }
        d["widget-stornadd"] = SBScene { widgeter(widget(true, true), stor: true) }
        d["widget-tom"] = SBScene { widgeter(widget(false, tomt: true), stor: false) }
        d["widget-plakat"] = SBScene { widgeter(plakatWidget(), stor: false) }
        d["widget-storplakat"] = SBScene { widgeter(plakatWidget(), stor: true) }
        d["indre"] = SBScene { AnyView(SBIndre { hoved() }) }
        d["indre-oppgave"] = SBScene(etter: { store.openTaskId = "o1" }) { AnyView(SBIndre { hoved() }) }
        d["apen-oppgave"] = SBScene(foer: { skjermtestApen = true; fyll() }, etter: { store.openTaskId = "o1" }) { hoved() }
        d["apen-venter"] = SBScene(foer: { skjermtestApen = true; fyll() }) { side("Venter") { VenterSeksjon() } }
        d["apen-uke"] = SBScene(foer: { skjermtestApen = true; fyll(); store.tasks = store.tasks.filter { ["a1", "o1", "o2"].contains($0.id) } }) { hoved() }
        d["apen-innstillinger"] = SBScene(foer: { skjermtestApen = true; fyll() }) { ark { SettingsView() } }
        d["oppgave-ring"] = SBScene(foer: { fyll(); let i = store.tasks.firstIndex { $0.id == "o1" }!
                store.tasks[i].forslag = les([["id": "r1", "tittel": "Ring", "type": "ring", "tlf": "+47 000 00 000", "navn": "Navn Navnesen med langt etternavn"], ["id": "r2", "tittel": "Åpne påmeldingen", "type": "lenke", "knapp": "Åpne påmeldingen", "lenke": "https:/" + "/eksempel.invalid"]] as [[String: Any]]) }, etter: { store.openTaskId = "o1" }) { hoved() }
        d["kjede-fontene"] = kjede("fontene", false)
        d["angre-stryk"] = SBScene(etter: { store.undoItem = UndoItem(text: "Strøket «Kjøp ny printer»", prev: nil) }) { hoved() }
        return d
    }
}

/// Kjedemenyen i en ekte popover, som fra søylen
struct SBPop<I: View>: View {
    @ViewBuilder var innhold: () -> I
    @State private var vis = false
    var body: some View {
        HStack { Spacer(); Image(systemName: "fork.knife").font(.title2).padding(24).popover(isPresented: $vis, arrowEdge: .trailing) { innhold() } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task { try? await Task.sleep(for: .seconds(0.4)); vis = true }
    }
}

/// Den indre skjermen (669 × 951 pt, regular) krympet ned i den ytre. Bare en tilnærming.
struct SBIndre: UIViewControllerRepresentable {
    let innhold: () -> AnyView
    func makeUIViewController(context: Context) -> UIViewController {
        let p = UIViewController(), b = UIHostingController(rootView: innhold())
        p.view.backgroundColor = .black
        p.addChild(b)
        p.setOverrideTraitCollection(UITraitCollection(traitsFrom: [UITraitCollection(horizontalSizeClass: .regular), UITraitCollection(verticalSizeClass: .regular)]), forChild: b)
        b.view.bounds = CGRect(x: 0, y: 0, width: 669, height: 951)
        p.view.addSubview(b.view)
        b.view.transform = CGAffineTransform(scaleX: 0.62, y: 0.62)
        b.view.center = CGPoint(x: 669 * 0.31, y: 951 * 0.31 + 40)
        b.didMove(toParent: p)
        return p
    }
    func updateUIViewController(_ c: UIViewController, context: Context) {}
}

/// Viser innholdet som et ark over en tom side, slik appen selv åpner det.
struct SBArk<Innhold: View>: View {
    @ViewBuilder var innhold: () -> Innhold
    @State private var vis = false
    var body: some View {
        Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            .sheet(isPresented: $vis) { innhold() }
            .onAppear { vis = true }
    }
}

/// Svarer på alle nettkall lokalt. Ingenting går ut av simulatoren.
final class SBNett: URLProtocol {
    /// (del av adressen, JSON-svaret). Første treff vinner. Uten treff: en tom liste.
    nonisolated(unsafe) static var svar: [(String, String)] = []
    /// Svar med feil 503 på alt (feil-tilstanden)
    nonisolated(unsafe) static var feil = false
    nonisolated(unsafe) static var logg: [String] = []
    private static let las = NSLock()

    override class func canInit(with request: URLRequest) -> Bool {
        let s = request.url?.scheme ?? ""
        return s == "http" || s == "https" || s == "ws" || s == "wss"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let adr = request.url?.absoluteString ?? ""
        let sti = (request.url?.path ?? "") + ((request.url?.query).map { "?" + $0.prefix(80) } ?? "")
        Self.las.lock(); Self.logg.append("\(request.httpMethod ?? "GET") \(sti)"); Self.las.unlock()
        let tekst = Self.svar.first { adr.contains($0.0) }?.1 ?? "[]"
        let kode = Self.feil ? 503 : 200
        let resp = HTTPURLResponse(url: request.url!, statusCode: kode, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((Self.feil ? "{\"message\":\"oppdiktet feil\"}" : tekst).utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

