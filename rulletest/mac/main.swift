import SwiftUI
import AppKit
struct Side: View { let ekstra: Bool
    var body: some View { VStack(spacing: 0) { ScrollView { VStack { Color.indigo.frame(height: 220); ForEach(0..<60) { i in Text(String(repeating: "Rad \(i) med tekst ", count: 1 + (i * 7) % 11)).frame(maxWidth: .infinity, alignment: .leading) } } }.scrollContentBackground(.hidden).huskerRullested("m1") } } }
struct Rot: View { @ObservedObject var p: P; var body: some View { NavigationStack { if p.vis { Side(ekstra: false).ignoresSafeArea(edges: .top) } else { Text("tom") } } } }
@MainActor final class P: ObservableObject { @Published var vis = false }
@MainActor func finn(_ v: NSView) -> NSScrollView? { if let s = v as? NSScrollView { return s }; for u in v.subviews { if let s = finn(u) { return s } }; return nil }
@MainActor func kjor() async {
    let p = P(); let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    w.toolbar = NSToolbar(); w.contentView = NSHostingView(rootView: Rot(p: p)); w.makeKeyAndOrderFront(nil)
    func y() -> String { w.contentView.flatMap { finn($0) }.map { "y=\(Int($0.contentView.bounds.minY)) hoyde=\(Int($0.documentView?.frame.height ?? 0))" } ?? "ingen" }
    func vent(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
    UserDefaults.standard.removeObject(forKey: "moteRulletTil")
    await vent(500); p.vis = true; await vent(800); print("MAC forst", y())
    let s = finn(w.contentView!)!; s.contentView.scroll(to: NSPoint(x: 0, y: 700)); s.reflectScrolledClipView(s.contentView); await vent(900)
    print("MAC rullet", y(), UserDefaults.standard.data(forKey: "moteRulletTil").map { String(data: $0, encoding: .utf8)! } ?? "ikke lagret")
    p.vis = false; await vent(500); Rullested.brukt = false
    p.vis = true; for i in 0..<30 { await vent(8); print("MAC etter \(i):", y()) }
    await vent(500); print("MAC til slutt", y())
    p.vis = false; await vent(300); p.vis = true; await vent(600); print("MAC andre gang", y())
    exit(0)
}
let app = NSApplication.shared; app.setActivationPolicy(.regular)
Task { @MainActor in await kjor() }
app.run()
