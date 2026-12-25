// SKJERMBILDERUNDE (etterkontroll 25.12.2026) – bare i grenen skjermbilder-mac/gjoreliste, aldri i main.
// Alt er funnet på. Ingen nettkall går ut (SBNett), ingen nøkkelring, ingen varsler.
import AppKit
import Felles
import SwiftUI

nonisolated(unsafe) var skjermtestApen = false


@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-\(nr).png"))
                nr += 1
            }
            exit(0)
        }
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
        UserDefaults.standard.set(false, forKey: "syncReminders")
        LocalCache.clear()
        handleliste()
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



struct SBScene {
    var foer: @MainActor () -> Void = { SBGjoreliste.fyll() }
    var etter: @MainActor () -> Void = {}
    var bredde: CGFloat = 1180
    var hoyde: CGFloat = 760
    let visning: @MainActor () -> AnyView
}

@MainActor enum SBMac {
    static var store: Store { Store.shared }
    static var ui: MacUI { MacUI.shared }
    static func hoved() -> AnyView { AnyView(MacMainView().environmentObject(store).environmentObject(ui).gjoreFeilBanner(store).feiring()) }
    static func alene<V: View>(_ v: V) -> AnyView { AnyView(v.environmentObject(store).environmentObject(ui).tint(accent)) }
    static func liste(_ l: MacListe, valgt: String? = nil, foer: (@MainActor () -> Void)? = nil) -> SBScene {
        SBScene(foer: { SBGjoreliste.fyll(); ui.liste = l; ui.selectedId = valgt; ui.search = ""; ui.showNew = false; ui.showSort = false; foer?() }) { hoved() }
    }
    static var scener: [String: SBScene] {
        var d: [String: SBScene] = [:]
        d["idag"] = liste(.idag)
        d["gjoremal"] = liste(.gjoremal)
        d["husarbeid"] = liste(.husarbeid)
        d["lagtbort"] = liste(.lagtBort)
        d["lagtbort-valgt"] = liste(.lagtBort, valgt: "b1")
        d["gjort"] = liste(.gjort)
        d["venter"] = liste(.venter)
        d["venter-apen"] = liste(.venter, foer: { skjermtestApen = true })
        d["oppgave"] = liste(.gjoremal, valgt: "o1")
        d["oppgave-ring"] = liste(.gjoremal, valgt: "o1", foer: { let i = store.tasks.firstIndex { $0.id == "o1" }!
            store.tasks[i].forslag = SBGjoreliste.les([["id": "r1", "tittel": "Ring", "type": "ring", "tlf": "+47 000 00 000", "navn": "Navn Navnesen med langt etternavn"], ["id": "r2", "tittel": "Åpne påmeldingen", "type": "lenke", "knapp": "Åpne påmeldingen", "lenke": "https:/" + "/eksempel.invalid"]] as [[String: Any]]) })
        d["oppgave-forslag"] = liste(.gjoremal, valgt: "k1")
        d["oppgave-avtale"] = liste(.gjoremal, valgt: "a1")
        d["oppgave-hjelp"] = liste(.gjoremal, valgt: "h1")
        d["oppgave-gjort"] = liste(.gjort, valgt: "d3")
        d["sok"] = liste(.gjoremal, foer: { ui.search = "oppdiktet" })
        d["plakat"] = SBScene(foer: { SBGjoreliste.fyll(); store.settings.plakat = PlakatValg() }) { hoved() }
        d["plakat-lenke"] = SBScene(foer: { SBGjoreliste.fyll(); store.settings.plakat = PlakatValg() }, etter: { store.openTaskId = "o1" }) { hoved() }
        d["tom"] = SBScene(foer: { SBGjoreliste.fyll(); store.tasks = []; store.waiting = []; store.wins = []; store.chores = []; store.tellere = []; store.siRader = []; store.sidenSist = nil; ui.liste = .idag; ui.selectedId = nil }) { hoved() }
        d["feil"] = liste(.idag, foer: { store.error = "Fikk ikke lagret endringen. Supabase svarte ikke. Prøver igjen når nettet er tilbake."; store.errorKode = "Supabase 503" })
        d["angre"] = SBScene(etter: { store.undoItem = UndoItem(text: "Lagt bort «Send inn refusjonskravet for reisen til Eksempelvik med alle kvitteringene» noen uker", prev: nil) }) { hoved() }
        d["angre-stryk"] = SBScene(etter: { store.undoItem = UndoItem(text: "Strøket «Kjøp ny printer»", prev: nil) }) { hoved() }
        d["ny"] = SBScene(bredde: 560, hoyde: 220) { alene(MacNewTaskSheet()) }
        d["sortering"] = SBScene(bredde: 620, hoyde: 640) { alene(SorteringView()) }
        d["innst-lista"] = SBScene(bredde: 560, hoyde: 900) { alene(MacListSettings()) }
        d["innst-spill"] = SBScene(bredde: 560, hoyde: 900) { alene(Form { EksperimentSections() }.formStyle(.grouped)) }
        // Ordet i minste vindu (860 x 520): detaljsøylen er omtrent 400 bred
        d["spill-minste"] = SBScene(bredde: 400, hoyde: 520) { alene(NavigationStack { OrdetView().navigationTitle("Ordet") }) }
        d["innlogging"] = SBScene(foer: { store.loggedIn = false }, bredde: 860, hoyde: 560) { alene(MacLoginView()) }
        return d
    }
}

@main
struct SkjermtestApp: App {
    let scene: SBScene
    init() {
        let navn = UserDefaults.standard.string(forKey: "skjermbilde") ?? "idag"
        SBGjoreliste.forbered()
        SBGjoreliste.store.loggedIn = true
        let s = SBMac.scener[navn] ?? SBScene { AnyView(Text("UKJENT SKJERM")) }
        scene = s
        s.foer()
    }
    var body: some Scene {
        WindowGroup {
            scene.visning()
                .frame(width: scene.bredde, height: scene.hoyde)
                .task {
                    SkjermProve.tegn(etter: 3.5)
                    try? await Task.sleep(for: .seconds(0.8))
                    scene.etter()
                }
        }
        .windowResizability(.contentSize)
    }
}
