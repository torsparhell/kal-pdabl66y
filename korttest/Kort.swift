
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
        if feil || bildeUansett { bilde((feil ? "AVVIK-" : "") + navn) }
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
    static func kjor(_ s: Store, _ ui: MacUI) async {
        guard !startet else { return }; startet = true
        try? FileManager.default.createDirectory(atPath: mappe, withIntermediateDirectories: true); FileManager.default.createFile(atPath: mappe + "/logg.txt", contents: nil)
        NSApp.activate(ignoringOtherApps: true)
        ui.liste = .idag
        // 1. Kopien fra disken først (uten forslag), så kommer forslagene
        s.tasks = liste(false); await vent(1.5); maal("uten kort", bildeUansett: true)
        s.tasks = liste(true); await vent(0.1); maal("kort kommer 0.1"); await vent(0.4); maal("kort kommer 0.5"); await vent(1.5); maal("kort kommer", bildeUansett: true)
        skriv("kort synlige: \(KortMaal.alle.keys.sorted())")
        for (n, b) in [860.0, 1000, 1180, 1400, 900, 1700, 860].enumerated() {
            vindu()?.setContentSize(NSSize(width: b, height: n % 2 == 0 ? 760 : 520)); await vent(0.05); maal("bredde \(Int(b)) straks"); await vent(0.9); maal("bredde \(Int(b))", bildeUansett: n < 3)
            for m in [470.0, 760, 470, 600] { midt(m); await vent(0.6); maal("bredde \(Int(b)) midt \(Int(m))") }
        }
        for runde in 0..<4 {
            for id in ["t100", "t101", "t102", "t103"] {
                veksle(id); await vent(0.1); maal("utvid \(id) midt i"); await vent(0.9); maal("utvid \(id) r\(runde)", bildeUansett: runde == 0 && id == "t101")
                veksle(id); await vent(0.1); maal("slå sammen \(id) midt i"); await vent(0.9); maal("slå sammen \(id) r\(runde)", bildeUansett: runde == 0 && id == "t101")
            }
            // Utvid, rull bort, slå sammen utenfor skjermen, rull tilbake
            veksle("t100"); await vent(0.7); rull(4000); await vent(0.5); veksle("t100"); await vent(0.5); rull(0); await vent(0.7); maal("slått sammen utenfor skjermen r\(runde)")
            for y in stride(from: 0.0, through: 1600, by: 160) { rull(y); await vent(0.12); maal("rull \(Int(y)) r\(runde)") }
            rull(0); await vent(0.5); maal("rullet tilbake r\(runde)")
            // Valgt naborad
            for id in ["t2", "t3", "t5", "t6", nil] as [String?] { ui.selectedId = id; await vent(0.5); maal("valgt \(id ?? "ingen") r\(runde)", bildeUansett: runde == 0 && id == "t2") }
            // Bytte av oppgave i samme kortplass, og rader som forsvinner over kortet
            var l = liste(true); l.remove(at: runde % 4); s.tasks = l; await vent(0.15); maal("kort \(runde) borte 0.15"); await vent(1); maal("kort \(runde) borte")
            s.tasks = liste(true); await vent(1); maal("kort \(runde) tilbake")
            l = liste(true); l.removeAll { ["t0", "t1", "t\(runde + 2)"].contains($0.id) }; s.tasks = l; await vent(0.15); maal("rader borte 0.15"); await vent(1); maal("rader borte r\(runde)")
            // Lengre og kortere tittel på samme oppgave
            l = liste(true); l[1].t = "Sett Workspace-brukerne til Starter og sjekk at alle har riktig lisens før fakturaen kommer ved månedsskiftet"; l[0].t = "Kort"; s.tasks = l; await vent(1); maal("tittel byttet r\(runde)")
            s.tasks = liste(true); await vent(1); maal("tittel tilbake r\(runde)")
            // Forslag og «Claude jobber» som kommer etterpå
            func si(_ st: String) -> SiRad { try! JSONDecoder().decode(SiRad.self, from: JSONSerialization.data(withJSONObject: ["id": "s1", "task_id": "t101", "tekst": "x", "status": st, "valgte": [], "bortsveipet": [], "lukket": false, "laget": "2026-12-22T08:00:00Z", "valg": [["type": "legg_bort", "tittel": "Legg bort til over nyttår", "tekst": "Alle er på ferie i romjula", "til": "2027-01-10"], ["type": "stryk", "tittel": "Stryk den", "tekst": "Ikke lenger aktuelt"]]])) }
            s.siRader = [si("jobber")]; await vent(0.8); maal("jobber r\(runde)"); s.siRader = [si("klar")]; await vent(1); maal("klar r\(runde)", bildeUansett: runde == 0); s.siRader = []; await vent(0.15); maal("lukket 0.15"); await vent(1); maal("lukket r\(runde)", bildeUansett: runde == 0)
            // Annen liste og tilbake, søk og tilbake
            ui.liste = .gjoremal; await vent(0.8); ui.liste = .idag; await vent(0.15); maal("tilbake til I dag 0.15"); await vent(1); maal("tilbake til I dag r\(runde)")
            ui.search = "work"; await vent(0.6); ui.search = ""; await vent(0.15); maal("etter søk 0.15"); await vent(1); maal("etter søk r\(runde)")
            // Vinduet gjemt mens data kommer
            vindu()?.orderOut(nil); s.tasks = liste(false); await vent(0.5); s.tasks = liste(true); await vent(0.5); NSApp.windows.first { $0.frame.width > 500 }?.makeKeyAndOrderFront(nil); await vent(1); maal("vindu vist igjen r\(runde)")
            vindu()?.setContentSize(NSSize(width: runde % 2 == 0 ? 1180 : 900, height: 640)); await vent(0.8); maal("ny bredde r\(runde)")
        }
        // Få oppgaver: kortene havner nederst, siste før slutten
        s.tasks = Array(liste(true).prefix(9)); await vent(1.2); maal("få oppgaver", bildeUansett: true)
        skriv("FERDIG: \(avvik.count) avvik av \(antall) målinger. Bredder på kortet: \(bredder.sorted())")
        exit(0)
    }
}
