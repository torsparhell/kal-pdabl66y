
// ---- MIDLERTIDIG TEST (ko4) ----
final class MaalView: NSView { var kortId = "" }
struct KortMaal: NSViewRepresentable {
    let id: String
    @MainActor static var alle: [String: MaalView] = [:]
    func makeNSView(context: Context) -> MaalView { let v = MaalView(); v.kortId = id; KortMaal.alle[id] = v; return v }
    func updateNSView(_ v: MaalView, context: Context) { v.kortId = id; KortMaal.alle[id] = v }
}
@MainActor enum KortTest {
    static var avvik: [String] = [], antall = 0, bilder = 0, startet = false, bredder = Set<Int>()
    static let mappe = ProcessInfo.processInfo.environment["UT"] ?? "/tmp/ut"
    static func oppg(_ n: Int, _ tittel: String, klar: Bool, w: String? = nil, dager: Int = 24, kjede: String? = nil) -> TaskRow {
        let dato = Day.add(Store.shared.today, -dager)
        var d: [String: Any] = ["id": "t\(n)", "t": tittel, "p": "inn", "i": 3, "m": n, "done": false, "dropped": false, "created_at": dato + "T08:00:00+00:00", "imp": 3, "origin": "claude", "hast": 20 - n % 20]
        if let w { d["w"] = w }
        if klar { d["forslag"] = [["id": "f\(n)a", "type": "epost", "tittel": "Skriv e-post", "knapp": "Skriv e-posten til medlemmene", "status": "ny", "hvorfor": "Bygger på e-posten fra november og lista over saker som skulle tas opp før jul. Teksten er ment å brytes over flere linjer."], ["id": "f\(n)b", "type": "annet", "tittel": "Annet", "knapp": "Lag en liste over brukerne", "status": "ny"]] }
        if let kjede { d["kjede_id"] = kjede; d["steg"] = 1; d["steg_av"] = 3 }
        return try! JSONDecoder().decode(TaskRow.self, from: JSONSerialization.data(withJSONObject: d))
    }
    static func liste(_ klar: Bool, ekstra: Int = 0) -> [TaskRow] {
        var r: [TaskRow] = []
        let k = ["Send medlemsmailen for desember", "Sett Workspace-brukerne til Starter", "Send protokollene til Henning for signering", "Finn ut hvem som skal ha tilgang til de gamle mappene og rydd i dem før nyttår, slik at regnskapet kan avsluttes"]
        for (i, t) in k.enumerated() { r.append(oppg(100 + i, t, klar: klar, dager: 25 - i)) }
        for i in 0..<(24 + ekstra) { r.append(oppg(i, i % 3 == 0 ? "Kontroller banksaldo januar–april" : "Betal tilbake 31 376 kr til Felleskontoen for innkjøpene i oktober og november \(i)", klar: false, dager: 3)) }
        return r
    }
    static func vent(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    static func vindu() -> NSWindow? { NSApp.windows.first { $0.isVisible && $0.contentView != nil && $0.frame.width > 500 } }
    static func skriv(_ s: String) { print(s); fflush(stdout); let h = FileHandle(forWritingAtPath: mappe + "/logg.txt"); h?.seekToEndOfFile(); h?.write((s + "\n").data(using: .utf8)!); h?.closeFile() }
    static func bilde(_ navn: String) {
        guard bilder < 40, let w = vindu(), let v = w.contentView, let b = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: b); bilder += 1
        try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(mappe)/\(String(format: "%02d", bilder))-\(navn.replacingOccurrences(of: " ", with: "_")).png"))
    }
    @discardableResult static func maal(_ navn: String, bildeUansett: Bool = false) -> Bool {
        var feil = false
        for (id, m) in KortMaal.alle {
            guard m.window != nil else { continue }
            var v: NSView? = m; while v != nil, !(v is NSTableRowView) { v = v?.superview }
            guard let rad = v, let tab = rad.superview as? NSTableView else { continue }
            let r = tab.row(for: rad); guard r >= 0 else { continue }
            let f = m.convert(m.bounds, to: rad), h = rad.bounds.height, rh = tab.rect(ofRow: r).height
            antall += 1; bredder.insert(Int(f.width))
            let synlig = rad.convert(rad.bounds, to: nil).intersects(tab.enclosingScrollView?.convert(tab.enclosingScrollView!.bounds, to: nil) ?? .zero)
            if f.maxY > h + 0.5 || f.minY < -0.5 || abs(h - rh) > 0.5 {
                feil = true
                avvik.append("\(navn): \(id) kort \(Int(f.minY))…\(Int(f.maxY)) (h \(Int(f.height)), b \(Int(f.width))) i rad \(Int(h))/\(Int(rh)) synlig=\(synlig)")
                skriv("AVVIK " + avvik.last!)
            }
        }
        if false { bilde((feil ? "AVVIK-" : "") + navn) }
        return feil
    }
    static func rull(_ y: CGFloat) {
        for m in KortMaal.alle.values { if let s = m.enclosingScrollView, m.window != nil { s.contentView.scroll(to: NSPoint(x: 0, y: y)); s.reflectScrolledClipView(s.contentView); return } }
        func f(_ v: NSView) { if let t = v as? NSTableView, t.numberOfRows > 15, let s = t.enclosingScrollView { s.contentView.scroll(to: NSPoint(x: 0, y: y)); s.reflectScrolledClipView(s.contentView) }; v.subviews.forEach(f) }
        if let c = vindu()?.contentView { f(c) }
    }
    static func delere(_ v: NSView, _ ut: inout [NSSplitView]) { if let s = v as? NSSplitView { ut.append(s) }; v.subviews.forEach { delere($0, &ut) } }
    static func midt(_ b: CGFloat) { var a: [NSSplitView] = []; if let c = vindu()?.contentView { delere(c, &a) }; if let s = a.first, s.arrangedSubviews.count >= 3 { s.setPosition(s.arrangedSubviews[0].frame.maxX + 1 + b, ofDividerAt: 1) } }
    static func veksle(_ id: String) { NotificationCenter.default.post(name: .init("ko4-veksle"), object: id) }
    /// Bildet rett i loggen (artefakter kan ikke lastes ned): midtkolonnen, liten JPEG
    static func loggBilde(_ navn: String) {
        guard bilder < 6, let w = vindu(), let v = w.contentView, let b = v.bitmapImageRepForCachingDisplay(in: v.bounds) else { return }
        v.cacheDisplay(in: v.bounds, to: b); bilder += 1
        guard let cg = b.cgImage, let c = CGContext(data: nil, width: Int(v.bounds.width * 0.8), height: Int(v.bounds.height * 0.8), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        c.setFillColor(.white); c.fill(CGRect(x: 0, y: 0, width: c.width, height: c.height)); c.interpolationQuality = .high
        c.draw(cg, in: CGRect(x: 0, y: 0, width: c.width, height: c.height))
        guard let ut = c.makeImage(), let j = NSBitmapImageRep(cgImage: ut).representation(using: .jpeg, properties: [.compressionFactor: 0.45]) else { return }
        let t = j.base64EncodedString(), navn = navn.replacingOccurrences(of: " ", with: "_"); var a = t.startIndex, n = 0
        while a < t.endIndex { let e = t.index(a, offsetBy: 3000, limitedBy: t.endIndex) ?? t.endIndex; skriv("BILDE \(navn) \(n) \(t[a..<e])"); a = e; n += 1 }
    }
    static var steg: [String] = []
    static func kjor(_ s: Store, _ ui: MacUI) async {
        guard !startet else { return }; startet = true
        let env = ProcessInfo.processInfo.environment, runde = Int(env["RUNDE"] ?? "0") ?? 0
        try? FileManager.default.createDirectory(atPath: mappe, withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: mappe + "/logg.txt") { FileManager.default.createFile(atPath: mappe + "/logg.txt", contents: nil) }
        NSApp.activate(ignoringOtherApps: true)
        if env["START"] != nil {
            // Oppstart med lista fra disken: kortene er der fra første tegning
            for t in [0.3, 0.7, 2.0] { await vent(t); maal("oppstart \(runde) +\(t)") }
            if runde == 1 || runde == 4 { loggBilde("oppstart-v\(ko4V)-r\(runde)") }; let c = KortMaal.alle["t101"]?.bounds.width ?? 0; skriv("bredde på kortet \(Int(c))")
            skriv("start V\(ko4V) \(runde): \(s.tasks.count) oppgaver, kort \(KortMaal.alle.count), vindu \(Int(vindu()?.frame.width ?? 0)), målt \(antall), avvik \(avvik.count)")
            s.tasks = liste(true); s.saveCache()
            vindu()?.setContentSize(NSSize(width: [860.0, 1500, 1000, 1700, 900, 1250][runde % 6], height: [520.0, 900, 640][runde % 3])); await vent(0.5); midt([470.0, 800, 560][runde % 3]); await vent(1.2)
            maal("oppstart \(runde) etter bredde"); UserDefaults.standard.synchronize(); NSApp.terminate(nil); await vent(3); exit(0)
        }
        ui.liste = .idag; s.tasks = liste(true); await vent(2); loggBilde("normal")
        var rng = SystemRandomNumberGenerator()
        let slutt = Date().addingTimeInterval(Double(env["SEK"] ?? "420") ?? 420)
        var varig = 0, runder = 0
        while Date() < slutt {
            runder += 1; steg = []
            for _ in 0..<Int.random(in: 1...7, using: &rng) {
                let v = Int.random(in: 0..<15, using: &rng)
                switch v {
                case 0: s.tasks = liste(false); steg.append("uten forslag")
                case 1: s.tasks = liste(true).shuffled().filter { _ in Int.random(in: 0..<6) > 0 }; steg.append("stokket")
                case 2: var l = liste(true); for i in 0..<4 { l[i].m = Int.random(in: 0..<30); l[i].hast = Int.random(in: 0...20); l[i].imp = [1, 3, 5].randomElement()! }; for i in 4..<l.count { l[i].hast = Int.random(in: 0...20) }; s.tasks = l; steg.append("ny rekkefølge")
                case 3: var l = liste(true); l[1].t = Bool.random() ? "Kort" : "Sett Workspace-brukerne til Starter og sjekk at alle har riktig lisens før fakturaen kommer ved månedsskiftet"; s.tasks = l; steg.append("tittel")
                case 4: let id = "t\(100 + Int.random(in: 0..<4))"; veksle(id); steg.append("veksle \(id)")
                case 5: let y = Double.random(in: 0...1500); rull(y); steg.append("rull \(Int(y))")
                case 6: rull(0); steg.append("rull 0")
                case 7: ui.selectedId = Bool.random() ? nil : "t\(Int.random(in: 0..<12))"; steg.append("velg")
                case 8: let b = Double.random(in: 860...1700); vindu()?.setContentSize(NSSize(width: b, height: .random(in: 520...900))); steg.append("bredde \(Int(b))")
                case 9: let b = Double.random(in: 470...800); midt(b); steg.append("midt \(Int(b))")
                case 10: ui.liste = .gjoremal; await vent(.random(in: 0...0.5)); ui.liste = .idag; steg.append("bytt liste")
                case 11: ui.search = "a"; await vent(.random(in: 0...0.5)); ui.search = ""; steg.append("søk")
                case 12: vindu()?.orderOut(nil); s.tasks = liste(Bool.random()); await vent(.random(in: 0...0.6)); s.tasks = liste(true).shuffled(); NSApp.windows.first { $0.frame.width > 500 }?.makeKeyAndOrderFront(nil); steg.append("gjemt")
                case 13: s.tasks.removeAll { $0.id == "t\(Int.random(in: 0..<20))" }; steg.append("fjern rad")
                default: s.settings.antall = Int.random(in: 3...14); steg.append("antall")
                }
                await vent(Bool.random() ? .random(in: 0...0.12) : .random(in: 0...0.8))
            }
            await vent(1.3)
            if maal("VARIG [\(steg.joined(separator: ", "))]") { varig += 1; if varig <= 3 { loggBilde("varig\(varig)") }
                await vent(3); if maal("FORTSATT etter 3 s") {} else { skriv("rettet seg selv etter 3 s") } }
        }
        skriv("FERDIG V\(ko4V): \(varig) varige avvik i \(runder) runder, \(antall) målinger, \(ko4Hel) dytt. Bredder på kortet: \(bredder.min() ?? 0)–\(bredder.max() ?? 0)")
        exit(0)
    }
}

let ko4V = Int(ProcessInfo.processInfo.environment["V"] ?? "0") ?? 0   
@MainActor var ko4Hel = 0
struct Ko4Liste: ViewModifier { func body(content: Content) -> some View { content } }
@MainActor final class RadVakt: ObservableObject {
    static let shared = RadVakt()
    @Published var n: [String: Int] = [:]
    @Published var h: [String: CGFloat] = [:]
}
struct Ko4Rad: ViewModifier {
    let id: String
    var n = 0
    var h: CGFloat? = nil
    func body(content: Content) -> some View {
        let m = content.background(KortMaal(id: id))
        if ko4V == 7 { m.background(RadMaaler(id: id)).id("\(id)#\(n)") }
        else if ko4V == 8 { m.background(RadMaaler(id: id)).frame(minHeight: h) }
        else { m.padding(.bottom, ko4V == 6 && n % 2 == 1 ? 0.5 : 0).background(RadMaaler(id: id)) }
    }
}
struct RadMaaler: NSViewRepresentable {
    let id: String
    func makeNSView(context: Context) -> Maaler { let v = Maaler(); v.id = id; return v }
    func updateNSView(_ v: Maaler, context: Context) { v.id = id }
    final class Maaler: NSView {
        var id = ""
        private var planlagt = false, forsok = 0
        override func setFrameSize(_ s: NSSize) { let ny = s != frame.size; super.setFrameSize(s); if ny { forsok = 0; sjekkSnart(); if ko4V == 8, let h = RadVakt.shared.h[id], abs(h - s.height) > 0.6 { DispatchQueue.main.async { RadVakt.shared.h[self.id] = nil } } } }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); forsok = 0; sjekkSnart() }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        private func sjekkSnart() {
            guard !planlagt, window != nil, ko4V > 0 else { return }
            planlagt = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.planlagt = false; self?.sjekk() }
        }
        private func sjekk() {
            var v: NSView? = superview; while v != nil, !(v is NSTableRowView) { v = v?.superview }
            guard let rad = v, let tabell = rad.superview as? NSTableView, forsok < 6 else { return }
            let f = convert(bounds, to: rad)
            guard f.maxY > rad.bounds.height + 0.6 || f.minY < -0.6 else { return }
            forsok += 1; ko4Hel += 1
            if ko4V == 6 || ko4V == 7 { RadVakt.shared.n[id, default: 0] += 1 }
            if ko4V == 8 { RadVakt.shared.h[id] = f.height + CGFloat(forsok - 1) * 0.1 }
            if ko4V == 9 { let r = tabell.row(for: rad); if r >= 0 { tabell.reloadData(forRowIndexes: [r], columnIndexes: [0]); tabell.noteHeightOfRows(withIndexesChanged: [r]) } }
            sjekkSnart()
        }
    }
}
