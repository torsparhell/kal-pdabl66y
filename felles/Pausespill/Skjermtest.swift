// Bare i grenen skjermbilder/spill: legger oppdiktede spill i lageret før de ekte skjermene vises.
import Foundation
import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

enum Skjermtest {
    private static let arg: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return "" }
        return a[i + 1]
    }()
    /// «-liten»: Mac-vinduet settes til minste størrelse
    static let liten = arg.hasSuffix("-liten")
    static let navn: String = liten ? String(arg.dropLast(6)) : arg

    static var aktiv: Notification.Name {
        #if os(iOS)
        UIApplication.didBecomeActiveNotification
        #else
        NSApplication.didBecomeActiveNotification
        #endif
    }
    static func vent(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    static func lagre<T: Encodable>(_ n: String, _ v: T) {
        UserDefaults.standard.set(try! JSONEncoder().encode(v), forKey: PausespillLager.nokkel(n))
    }

    static func start() {
        let d = UserDefaults.standard
        for s in PausespillType.allCases { d.removeObject(forKey: PausespillLager.nokkel(s.lagernavn)) }
        d.removeObject(forKey: SpillForside.valgtNokkel)
        let forst = String(navn.split(separator: "-").first ?? "")
        if let s = PausespillType.allCases.first(where: { $0.lagernavn == forst }) { d.set(s.rawValue, forKey: SpillForside.valgtNokkel) }
        ordet(); sudoku(); brikker(); tall(); miner()
    }

    static func ordet() {
        var t = OrdetTilstand(ord: "stein", dag: PausespillDag.iso, dagens: true)
        switch navn {
        case "ordet-midt", "ordet-beskjed", "ordet-nydag-aktiv": t.gjetninger = ["skrev", "tiden", "enten"]; t.utkast = navn == "ordet-midt" ? "ste" : "stexx"
        case "ordet-vunnet": t.gjetninger = ["skrev", "tiden", "enten", "stein"]; t.vunnetPaRad = 4
        case "ordet-nydag": t.gjetninger = ["skrev", "tiden", "enten", "stein"]; t.dag = "2026-12-24"; t.vunnetPaRad = 4
        case "ordet-tapt": t.gjetninger = ["skrev", "tiden", "enten", "sette", "stort", "stemt"]
        default: return
        }
        lagre("ordet", t)
    }

    static let losning: [Int] = (0..<81).map { i in (i / 9 * 3 + i / 27 + i % 9) % 9 + 1 }
    static func sudokuBrett(_ fylt: Bool) -> SudokuTilstand {
        let start = (0..<81).map { ($0 * 7) % 11 < 5 ? losning[$0] : 0 }
        return SudokuTilstand(losning: losning, start: start, tall: fylt ? losning : start, notater: Array(repeating: [], count: 81), niva: 0, tid: 754)
    }
    static func sudoku() {
        var t = sudokuBrett(navn == "sudoku-ferdig")
        if navn != "sudoku-ferdig" {
            let tomme = (0..<81).filter { t.start[$0] == 0 }
            for i in tomme.prefix(14) { t.tall[i] = losning[i] }
            t.tall[tomme[20]] = losning[tomme[20]] % 9 + 1
            for i in tomme.suffix(8) { t.notater[i] = [1, 4, 5, 9] }
            t.notater[tomme[25]] = [1, 2, 3, 4, 5, 6, 7, 8, 9]
        }
        lagre("sudoku", t)
    }

    static func brikker() {
        func b(_ s: String, _ fra: Int) -> [Brikke] { s.enumerated().map { Brikke(id: fra + $0.offset, b: String($0.element)) } }
        var t = BrikkeTilstand(pose: BrikkeRegler.nyPose(), hylle: b("stremnå", 1))
        switch navn {
        case "brikker-sju": t.hylle = []; t.ord = b("mønstre", 1); t.poeng = 87; t.runde = 5; t.beste = 143; t.lagdeOrd = ["hest", "gjøre", "våken", "bra"]
        case "brikker-beskjed": t.hylle = b("wø", 20); t.ord = b("rmtse", 1); t.poeng = 12; t.runde = 2; t.lagdeOrd = ["hest"]
        case "brikker-siste", "brikker-bytt": t.poeng = 87; t.runde = 5; t.beste = 143; t.lagdeOrd = ["hest", "gjøre", "våken", "bra"]
        case "brikker-rekord": t.poeng = 180; t.beste = 143; t.runde = 11; t.lagdeOrd = ["mønstre", "gjøre"]
        case "brikker-ferdig": t.poeng = 143; t.beste = 143; t.runde = 11; t.lagdeOrd = ["mønstre", "gjøre", "våkne", "bra", "fjellet", "hytte", "skrive", "øyene", "kjøpte", "bygde"]
        default: break
        }
        lagre("brikker", t)
    }

    static func tall() {
        func l(_ v: [Int]) -> [TallBrikke] { v.enumerated().filter { $0.element > 0 }.map { TallBrikke(id: $0.offset, v: $0.element, r: $0.offset / 4, k: $0.offset % 4) } }
        var t = TallTilstand(neste: 50)
        switch navn {
        case "2048-midt", "2048-nytt": t.brikker = l([2, 4, 8, 16, 256, 128, 64, 32, 512, 1024, 0, 2, 0, 0, 4, 0]); t.poeng = 12436; t.beste = 23180; t.forrige = l([2])
        case "2048-naadd": t.brikker = l([2, 4, 8, 16, 256, 128, 64, 32, 2048, 4096, 0, 2, 0, 0, 4, 0]); t.poeng = 72436; t.beste = 72436; t.naddMaal = true; t.forrige = l([2])
        case "2048-fullt": t.brikker = l([2, 4, 8, 16, 256, 128, 64, 32, 2048, 4, 128, 2, 2, 8, 4, 16]); t.poeng = 32436; t.beste = 72436; t.naddMaal = true; t.forrige = l([2])
        default: return
        }
        lagre("2048", t)
    }

    static func miner() {
        var t = MineTilstand()
        guard navn != "miner-start", navn.hasPrefix("miner") else { return }
        t.miner = [3, 12, 14, 27, 35, 40, 50, 66, 71, 74]; t.startet = true
        t.apne(80); t.apne(9); t.apne(45); t.apne(53); t.apne(13); t.apne(4); t.apne(39)
        t.flagg = [27, 40, 74]
        if navn == "miner-tapt" { t.apne(50) }
        if navn == "miner-vunnet" { t.apnet = Set(0..<81).subtracting(t.miner); t.vunnetIRad = 3 }
        lagre("miner", t)
    }
}

#if os(macOS)
extension Skjermtest {
    /// Appen tegner sine egne vinduer; skjermen fotograferes aldri (SkjermProve).
    @MainActor static func tegnMac() {
        guard !navn.isEmpty else { return }
        NSApp.setActivationPolicy(.accessory)
        if UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark" || ProcessInfo.processInfo.arguments.contains("-AppleInterfaceStyle") { NSApp.appearance = NSAppearance(named: .darkAqua) }
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            if liten { for v in NSApp.windows { v.setContentSize(NSSize(width: 680, height: 640)) } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            for v in NSApp.windows where v.isVisible {
                let mappe = URL(fileURLWithPath: ut).deletingLastPathComponent()
                let linje = "\(URL(fileURLWithPath: ut).lastPathComponent): vindu \(Int(v.frame.width))x\(Int(v.frame.height)), minste \(Int(v.contentMinSize.width))x\(Int(v.contentMinSize.height))\n"
                if let h = try? FileHandle(forWritingTo: mappe.appendingPathComponent("maal.txt")) { h.seekToEndOfFile(); h.write(Data(linje.utf8)); try? h.close() }
                else { try? linje.write(to: mappe.appendingPathComponent("maal.txt"), atomically: true, encoding: .utf8) }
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

#if os(iOS)
extension Skjermtest {
    /// Reserve når simctl ikke gir et bilde: appen tegner vinduet sitt selv.
    @MainActor static func tegn() async {
        guard !navn.isEmpty else { return }
        try? await Task.sleep(for: .seconds(4))
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let b = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
        let dok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? b.jpegData(compressionQuality: 0.8)?.write(to: dok.appendingPathComponent("app.jpg"), options: .atomic)
    }
}
#endif
