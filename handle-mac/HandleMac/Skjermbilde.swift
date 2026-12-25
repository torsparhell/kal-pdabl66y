#if DEBUG
import AppKit
import Felles
import SwiftUI

/// Bare grenen skjermbilder-mac/handle: appens ekte vindu med oppdiktede data, uten innlogging og nett.
@MainActor
enum Skjermbilde {
    static let navn: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()

    private static func iso(_ d: Double) -> String { HandleLager.iso(Date().addingTimeInterval(-d * 86400)) }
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
        if let b = Bundle.main.bundleIdentifier {
            guard b.hasSuffix(".skjermprove") else { exit(2) }
            UserDefaults.standard.removePersistentDomain(forName: b)
        }
        let d = UserDefaults.standard
        HandleOppsett.tilgang = nil
        HandleOppsett.loggUt = {}
        d.set("Tor", forKey: "hvem")

        var tekster = vanlige
        var kjente = ["Smør", "Juice", "Appelsiner", "Knekkebrød", "Melk", "Mel", "Medisterkaker", "Karamellsaus", "Yoghurt naturell"]
        var ferdige = [vare(101, "Pålegg", ferdig: 0.01), vare(102, "Juice", ferdig: 1), vare(103, "Melk", ferdig: 2), vare(104, "Knekkebrød", av: "Kristoffer", ferdig: 9),
                       vare(105, "Smør", ferdig: 12), vare(106, "Vaskemiddel", ferdig: 20)]
        if navn.contains("mange") { tekster = mange }
        if navn.contains("lange") {
            tekster = lange
            kjente = ["Laktosefri helmelk 1 liter med rød kork fra Testmeieriet", "Smør", "Grovt knekkebrød med sesam og havsalt, stor pakke"]
            ferdige = lange.enumerated().map { vare(100 + $0.offset, $0.element + " x", ferdig: Double($0.offset)) }
        }
        if navn.contains("tom") { tekster = [] }
        if navn.contains("helt-tom") { kjente = []; ferdige = [] }
        let varer = tekster.enumerated().map { vare($0.offset, $0.element, av: $0.offset % 3 == 1 ? "Kristoffer" : "Tor") }

        struct Fil: Encodable { var varer: [HandleVare]; var kjente: [HandleKjent]; var handlet: [HandleVare]; var ko: [VentendeOp] }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("skjermprove-handle", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let f = Fil(varer: varer, kjente: kjente.map { HandleKjent(tekst: $0, ganger: 3) }, handlet: ferdige, ko: [])
        try? JSONEncoder().encode(f).write(to: dir.appendingPathComponent("handle-lager.json"), options: .atomic)
        d.set(Date().addingTimeInterval(-90), forKey: "handle.oppdatert")
    }

    static func kjor() async {
        guard let navn else { return }
        NSApp.setActivationPolicy(.accessory)
        try? await Task.sleep(for: .milliseconds(300))
        if ProcessInfo.processInfo.arguments.contains("Dark") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        let l = HandleLager.felles
        let vindu = HandleMacTilstand.felles
        let bred = navn.hasPrefix("bred") || navn.hasSuffix("-bred")
        for v in NSApp.windows where v.isVisible { v.setContentSize(NSSize(width: bred ? 1000 : 420, height: bred ? 680 : 660)) }
        try? await Task.sleep(for: .milliseconds(600))
        switch navn {
        case "forslag": vindu.tekst = "me"; vindu.fokuserFelt += 1
        case "angre": l.angre = HandleAngre(art: .handlet, vare: vare(200, "Pålegg"))
        case "angre-lange": l.angre = HandleAngre(art: .slettet, vare: vare(200, lange[0]))
        case "uten-nett": l.settTest(frakoblet: "Uten nett")
        case "feil-avvist":
            l.feil = HandleFeil(tjeneste: "Lagring på serveren", kode: "HTTP 403", tekst: "Serveren avviste endringen av «Pålegg».")
        case "handlet", "handlet-lange": vindu.visHandlet = true
        case "innstillinger": vindu.visInnstillinger = true
        case "utlogget", "utlogget-bred", "utlogget-tom": l.utlogget = true
        case "logg-inn": l.tomAlt(); l.utlogget = true
        case "logg-inn-ark": l.utlogget = true; vindu.visLoggInn = true
        case "valgt": vindu.valgt = "test-1"
        default: break
        }
        SkjermProve.tegn(etter: 2.5)
    }
}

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
#endif
