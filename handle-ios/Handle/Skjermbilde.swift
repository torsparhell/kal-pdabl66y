#if DEBUG
import Felles
import SwiftUI

/// Bare grenen skjermbilder/handle: viser appens ekte skjermer med oppdiktede data, uten innlogging og nett.
@MainActor
enum Skjermbilde {
    static let navn: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()

    private static func iso(_ dagerSiden: Double) -> String { HandleLager.iso(Date().addingTimeInterval(-dagerSiden * 86400)) }

    private static func vare(_ nr: Int, _ tekst: String, av: String = "Tor", ferdig: Double? = nil) -> HandleVare {
        HandleVare(id: "test-\(nr)", tekst: tekst, done: ferdig != nil, done_at: ferdig.map { iso($0) }, laget_av: av,
                   created_at: iso(40 - Double(nr) / 100))
    }

    static let vanlige = ["Melk", "Egg", "Kaffe", "Kattemat", "Brød", "Bananer", "Tacolefser"]
    static let lange = [
        "Laktosefri lettmelk 1 liter, den med blå kork fra Testmeieriet, to stykker",
        "Rødvinseddik",
        "Glutenfri havregryn uten tilsatt sukker, stor pakke (ikke den lille)",
        "Kjøkkenpapirholderreservedelsskrue",
        "Batterier AAA",
    ]
    static let mange = ["Melk", "Egg", "Kaffe", "Kattemat", "Brød", "Bananer", "Tacolefser", "Smør", "Gulost", "Skinke", "Agurk", "Tomater",
                        "Paprika", "Løk", "Hvitløk", "Poteter", "Gulrøtter", "Ris", "Pasta", "Oppvasktabletter", "Tannkrem", "Såpe", "Avfallsposer", "Druer", "Yoghurt"]

    static func forbered() {
        guard let navn else { return }
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        let d = UserDefaults.standard
        URLProtocol.registerClass(FalskServer.self)   // ingen kall ut
        HandleOppsett.tilgang = nil
        if navn == "sendeprove" || navn == "liste-avvist" { HandleOppsett.tilgang = { "prove" } }
        HandleOppsett.loggUt = {}
        HandleOppsett.ringValg = true
        d.set("Tor", forKey: "hvem")

        var tekster = vanlige
        var kjente = ["Smør", "Juice", "Appelsiner", "Knekkebrød", "Melk", "Mel", "Medisterkaker", "Karamellsaus"]
        var ferdige = [vare(101, "Pålegg", ferdig: 0.01), vare(102, "Juice", ferdig: 1), vare(103, "Melk", ferdig: 2), vare(104, "Knekkebrød", av: "Kristoffer", ferdig: 9),
                       vare(105, "Smør", ferdig: 12), vare(106, "Vaskemiddel", ferdig: 20)]
        var ko: [VentendeOp] = []
        switch navn {
        case let n where n.contains("mange"): tekster = mange
        case let n where n.contains("lange"):
            tekster = lange
            kjente = ["Laktosefri helmelk 1 liter med rød kork fra Testmeieriet", "Smør", "Grovt knekkebrød med sesam og havsalt, stor pakke"]
            ferdige = lange.enumerated().map { vare(100 + $0.offset, $0.element + " x", ferdig: Double($0.offset)) }
        case let n where n.contains("forkort"): tekster = ["Melk", "OLW-chips", "AAA-batterier", "TV-pute"]
        case let n where n.contains("middels"):
            tekster = ["Melk", "Egg"]
            kjente = ["Laktosefri lettmelk 1 liter", "Smør", "Grovt knekkebrød med sesam"]
        case let n where n.contains("tom") || n == "liste-henter": tekster = []
        default: break
        }
        if navn == "sendeprove" { tekster = []; kjente = []; ferdige = [] }
        if navn.contains("helt-tom") || navn == "liste-henter" { kjente = []; ferdige = [] }
        if navn.contains("venter") { ko = [.slett("hjem_liste", "test-900"), .slett("hjem_liste", "test-901")] }
        let varer = tekster.enumerated().map { vare($0.offset, $0.element, av: $0.offset % 3 == 1 ? "Kristoffer" : "Tor") }

        struct Fil: Encodable { var varer: [HandleVare]; var kjente: [HandleKjent]; var handlet: [HandleVare]; var ko: [VentendeOp] }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("skjermprove-handle", isDirectory: true)   // samme mappe som HandleLager leser i grenen
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = Fil(varer: varer, kjente: kjente.map { HandleKjent(tekst: $0, ganger: 3) }, handlet: ferdige, ko: ko)
        try? JSONEncoder().encode(f).write(to: dir.appendingPathComponent("handle-lager.json"), options: .atomic)
        if navn != "liste-henter" { d.set(Date().addingTimeInterval(-90), forKey: "handle.oppdatert") }
        if navn == "liste-lange-bunn" { d.set("test-4", forKey: "handle.rullTil") }
        if navn == "liste-mange-bunn" { d.set("test-\(mange.count - 1)", forKey: "handle.rullTil") }

        switch navn {
        case "ny-vare-skriver": d.set("me", forKey: "test.tekst")
        case "ny-vare-lagt-til": d.set(["Ris", "Pasta", "Tomater", "Løk"], forKey: "test.lagtTil")
        case "ny-vare-fantes": d.set("Melk", forKey: "test.fantes")
        case "ny-vare-forkort": d.set(tekster, forKey: "test.lagtTil")
        case "ny-vare-lange": d.set(lange, forKey: "test.lagtTil")
        default: break
        }
    }

    /// Det som ikke ligger i fila: banner, uten nett og angre-boblen.
    static func etterpaa() {
        let l = HandleLager.felles
        switch navn {
        case "liste-uten-nett": l.settTest(frakoblet: "Uten nett")
        case "liste-uten-nett-venter": l.settTest(frakoblet: "Uten nett")
        case "liste-feil":
            l.feil = HandleFeil(tjeneste: "Lagring på serveren", kode: "HTTP 403", tekst: "En endring i handlelista ble avvist.")
        case "liste-avvist":
            FalskServer.skrivKode = 403
            l.leggTil("Pålegg")
        case "liste-posisjon":
            l.feil = HandleFeil(tjeneste: "Ring meg", kode: "posisjon", tekst: "Handle får ikke bruke posisjonen når appen er lukket. Velg «Alltid» under Sted.")
        case let n? where n.hasPrefix("liste-utlogget") || n == "logg-inn-ark": l.utlogget = true
        case "liste-angre", "liste-mange-angre": l.angre = HandleAngre(art: .handlet, vare: vare(200, "Pålegg"))
        case "liste-lange-angre": l.angre = HandleAngre(art: .slettet, vare: vare(200, lange[0]))
        default: break
        }
    }
}

struct SkjermbildeVisning: View {
    let navn: String
    @State private var ark = false

    var body: some View {
        innhold
            .onAppear { Skjermbilde.etterpaa(); ark = navn == "logg-inn-ark" || (!navn.hasPrefix("liste") && !navn.hasPrefix("rad") && !navn.hasPrefix("logg-inn")) }
            .task { if navn == "sendeprove" { await SendeProve.start() } }
    }

    @ViewBuilder private var innhold: some View {
        if navn == "sendeprove" {
            Text("Sendeprøve")
        } else if navn.hasPrefix("logg-inn") && navn != "logg-inn-ark" {
            HandleInnlogging()
        } else if navn.hasPrefix("rad") {
            NavigationStack {
                List {
                    HandleGjoremalRad(poeng: 15, farge: .green)
                    HandleGjoremalRad(poeng: nil, farge: .green, visTom: true)
                }
                .navigationTitle("Raden i Gjøreliste og Hjem")
            }
        } else if navn.hasPrefix("ark") {
            Color.clear.sheet(isPresented: $ark) { HandleArk() }
        } else if navn == "logg-inn-ark" {
            NavigationStack { HandleListeView() }
                .sheet(isPresented: $ark) { HandleInnlogging(iArk: true) }
        } else {
            NavigationStack { HandleListeView() }
                .sheet(isPresented: $ark) { arket }
        }
    }

    @ViewBuilder private var arket: some View {
        if navn.hasPrefix("ny-vare") { HandleNyVare() }
        else if navn.hasPrefix("handlet") { HandleHandletView() }
        else if navn.hasPrefix("innstillinger") { HandleInnstillinger() }
    }
}
#endif
