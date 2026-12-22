import SwiftUI
import AppKit

let accent = Color(red: 0.12, green: 0.42, blue: 0.33)
final class Mal: ObservableObject {
    @Published var utvidet: Set<Int> = []
    @Published var borte: Set<String> = []
    @Published var ekstra = false          // «Claude foreslår»-boksen
    @Published var hoyder: [Int: CGFloat] = [:]
    @Published var titler: [Int: String] = [0: "Send medlemsmailen for desember", 1: "Sett Workspace-brukerne til Starter og sjekk at alle har riktig lisens før fakturaen kommer ved månedsskiftet"]
}
struct Etikett: View { let t: String
    var body: some View { HStack(spacing: 6) { Image(systemName: "envelope"); Text(t) }.fixedSize().frame(height: 32) } }

struct Kort: View {
    @ObservedObject var m: Mal
    let id: Int, fast: Bool
    @State private var tekst = ""
    var body: some View {
        let ut = m.utvidet.contains(id)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("Klar til å trykke · \(id == 0 ? "ligget 24 dager" : "Gå gjennom Workspace-oppsettet og lisensene for hele foreningen")", systemImage: "sparkles")
                    .font(.caption.weight(.semibold)).foregroundStyle(accent)
                    .fixedSize(horizontal: false, vertical: fast)
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.subheadline.weight(.semibold))
                Menu { Button("x") {} } label: { Image(systemName: "ellipsis.circle").font(.title3) }
            }
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "circle").font(.title3)
                Button { } label: {
                    Text(m.titler[id] ?? "").font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.plain)
                Text("+50").font(.caption.weight(.semibold)).padding(.horizontal, 7).padding(.vertical, 2)
            }
            if ut {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { Button {} label: { Etikett(t: "Skriv medlemsmailen") }.buttonStyle(.bordered); Button {} label: { Etikett(t: "Åpne siste medlemsmail") }.buttonStyle(.bordered); Spacer(minLength: 0) }
                    VStack(alignment: .leading, spacing: 8) { Button {} label: { Etikett(t: "Skriv medlemsmailen") }.buttonStyle(.bordered); Button {} label: { Etikett(t: "Åpne siste medlemsmail") }.buttonStyle(.bordered) }
                }.transition(.move(edge: .top).combined(with: .opacity))
                Text("Claude bygger på e-posten fra november, møtet 4. desember og lista over saker som skulle tas opp før jul. Teksten er ment å brytes over flere linjer.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: fast).transition(.opacity)
                TextField("", text: $tekst, prompt: Text("Si noe om denne"), axis: .vertical).labelsHidden().textFieldStyle(.plain).lineLimit(1...4)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
            Group { if m.ekstra {
                VStack(alignment: .leading, spacing: 7) { ForEach(0..<3, id: \.self) { n in Divider(); VStack(alignment: .leading) { Text("Forslag \(n): legg den bort til over nyttår").font(.subheadline.weight(.semibold)); Text("Fordi alle er på ferie i romjula og ingen leser e-posten før i januar uansett hva vi gjør.").font(.caption) } } }
                    .transition(.scale(scale: 0.6, anchor: .top).combined(with: .opacity))
            } }.animation(.spring(duration: 0.45, bounce: 0.3), value: m.ekstra)
        }
        .padding(12)
        .background(accent.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(accent, lineWidth: 1.5))
        .background(GeometryReader { g in Color.clear.onChange(of: g.size.height, initial: true) { _, h in DispatchQueue.main.async { m.hoyder[id] = h } } })
    }
}
struct Liste: View {
    @ObservedObject var m: Mal; let fast: Bool
    var rader: [String] { (0..<12).map { "o\($0)" }.filter { !m.borte.contains($0) } }
    @State private var valgt: String?
    var elementer: [String] { var u: [String] = []; for (i, r) in rader.enumerated() { u.append(r); if (i + 1) % 3 == 0, (i + 1) / 3 - 1 < 2 { u.append("k\((i + 1) / 3 - 1)") } }; return u }
    var body: some View {
        List(selection: $valgt) {
            Section {
                ForEach(elementer, id: \.self) { e in
                    if e.hasPrefix("k") { Kort(m: m, id: Int(e.dropFirst())!, fast: fast).selectionDisabled() }
                    else { Text("Oppgave \(e) med en litt lengre tittel som brytes over to linjer når ruta er smal nok").fixedSize(horizontal: false, vertical: true).tag(e) }
                }
            } header: { Text("Gjøremål") }
            .animation(.spring(duration: 0.45), value: elementer)
        }.listStyle(.inset)
    }
}
// Brikkene under poengtallet på Mac (MacHero.chips), i smaleste og vanlig bredde på sidepanelet
struct Brikke: View { let s: String, t: String
    var body: some View { HStack(spacing: 4) { Image(systemName: s); Text(t).fixedSize() }.font(.callout.weight(.semibold)).padding(.horizontal, 9).padding(.vertical, 4) } }

func finnTabell(_ v: NSView) -> NSTableView? { if let t = v as? NSTableView { return t }; for s in v.subviews { if let t = finnTabell(s) { return t } }; return nil }
func vent(_ s: Double) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

MainActor.assumeIsolated {
    let app = NSApplication.shared; app.setActivationPolicy(.accessory)
    let sett: [(String, [(String, String)])] = [
        ("alle tre", [("checkmark.circle.fill", "+12 andre"), ("target", "Ajour 21. des"), ("sparkles", "Siden sist +214")]),
        ("to", [("checkmark.circle.fill", "+12 andre"), ("target", "Ajour 21. des")])]
    var br: [String] = []
    for (n, l) in sett { let v = NSHostingView(rootView: HStack(spacing: 6) { ForEach(l, id: \.1) { Brikke(s: $0.0, t: $0.1) } }); br.append("\(n) \(Int(v.fittingSize.width))") }
    print("::notice::Brikker, bredde i punkter: \(br.joined(separator: ", "))")
    for fast in [false, true] {
        let m = Mal(); var avvik: [String] = [], antall = 0
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 420), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: NavigationSplitView { Text("side") } content: { Liste(m: m, fast: fast).navigationSplitViewColumnWidth(min: 300, ideal: 520) } detail: { Text("d") }.frame(minWidth: 400)); w.setContentSize(NSSize(width: 1100, height: 420)); w.orderFrontRegardless()
        func maal(_ navn: String, _ t0: Double) {
            vent(t0)
            var tabeller: [NSTableView] = []; func gaa(_ v: NSView) { if let t = v as? NSTableView { tabeller.append(t) }; v.subviews.forEach(gaa) }; gaa(w.contentView!)
            guard let t = tabeller.max(by: { $0.numberOfRows < $1.numberOfRows }) else { return }
            // Kortradene er 4. og 8. element etter overskriften
            let start = t.numberOfRows - (12 - m.borte.count) - 2
            for (k, r) in [(0, start + 3), (1, start + 7)] where r < t.numberOfRows { antall += 1
                let h = t.rect(ofRow: r).height, k0 = m.hoyder[k] ?? 0
                if k0 > h - 2, t.rows(in: t.visibleRect).contains(r) { avvik.append("\(navn): kort \(k) \(Int(k0)) i rad \(Int(h))") } }
        }
        func rull(_ y: CGFloat) { func f(_ v: NSView) { if let s = v as? NSScrollView, let d = s.documentView, d.frame.height > 300 { d.scroll(NSPoint(x: 0, y: y)) }; v.subviews.forEach(f) }; f(w.contentView!) }
        maal("start", 1.5)
        for runde in 0..<6 {
            withAnimation(.snappy) { m.utvidet = runde % 2 == 0 ? [0, 1] : [] }; for p in [0.05, 0.15, 0.3, 1.0] { maal("r\(runde) utvid +\(p)", p) }
            rull(5000); vent(0.3); m.ekstra.toggle(); vent(0.3); rull(0); maal("r\(runde) endret utenfor skjermen", 0.6); maal("r\(runde) senere", 1)
            m.titler[0] = runde % 2 == 0 ? String(repeating: "Send medlemsmailen for desember til alle ", count: 4) : "Send medlemsmailen"; maal("r\(runde) tittel", 0.8)
            m.borte.insert("o\(runde)"); maal("r\(runde) rad borte +0.2", 0.2); maal("r\(runde) rad borte", 1)
            w.setContentSize(NSSize(width: runde % 2 == 0 ? 800 : 1100, height: 420)); maal("r\(runde) bredde", 1)
        }
        print("::notice::\(fast ? "MED fixedSize" : "SOM I DAG"): \(avvik.count) avvik av \(antall) målinger. \(avvik.prefix(12).joined(separator: " · "))")
        w.close()
    }
}
