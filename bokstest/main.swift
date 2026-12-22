import SwiftUI
import AppKit

let accent = Color(red: 0.12, green: 0.42, blue: 0.33)
final class Mal: ObservableObject {
    @Published var utvidet: Set<Int> = []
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
    @State private var valgt: String?
    var body: some View {
        List(selection: $valgt) {
            Section {
                ForEach(0..<3, id: \.self) { n in Text("Oppgave \(n)").tag("o\(n)") }
                Kort(m: m, id: 0, fast: fast).selectionDisabled()
                ForEach(3..<6, id: \.self) { n in Text("Oppgave \(n)").tag("o\(n)") }
                Kort(m: m, id: 1, fast: fast).selectionDisabled()
                Text("Siste")
            } header: { Text("Gjøremål") }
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
    for fast in [false, true] {
        let m = Mal()
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 900), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
        w.contentView = NSHostingView(rootView: Liste(m: m, fast: fast)); w.orderFrontRegardless()
        func maal(_ navn: String) {
            guard let t = finnTabell(w.contentView!) else { print("::notice::\(navn): fant ingen tabell"); return }
            var ut: [String] = []
            for r in 0..<t.numberOfRows { let h = t.rect(ofRow: r).height
                if h > 45 { ut.append("rad \(r) høyde \(Int(h))") } }
            let k = m.hoyder.sorted { $0.key < $1.key }.map { "kort \($0.key) høyde \(Int($0.value))" }
            print("::notice::\(fast ? "MED fixedSize" : "SOM I DAG") · \(navn): \(ut.joined(separator: ", ")) | \(k.joined(separator: ", "))")
            if let c = w.contentView, let b = c.bitmapImageRepForCachingDisplay(in: c.bounds) { c.cacheDisplay(in: c.bounds, to: b)
                try? b.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "ut/\(fast ? "fast" : "idag")-\(navn.replacingOccurrences(of: " ", with: "_")).png")) }
        }
        vent(1.5); maal("1 start 520")
        withAnimation(.snappy) { m.utvidet = [0, 1] }; vent(1.5); maal("2 utvidet")
        w.setContentSize(NSSize(width: 400, height: 900)); vent(1.5); maal("3 smalere 400")
        withAnimation(.snappy) { m.utvidet = [] }; vent(1.5); maal("4 skjult")
        w.setContentSize(NSSize(width: 330, height: 900)); vent(1.5); maal("5 smalere 330")
        m.titler[0] = "Send medlemsmailen for desember til alle medlemmene, også de som har meldt seg inn etter årsmøtet i november"; vent(1.5); maal("6 lengre tittel")
        m.ekstra = true; vent(2); maal("7 Claude foreslår")
        m.ekstra = false; withAnimation(.snappy) { m.utvidet = [0] }; vent(0.05); w.setContentSize(NSSize(width: 480, height: 900)); vent(1.5); maal("8 utvidet mens bredden endres")
        w.setContentSize(NSSize(width: 340, height: 900)); vent(1.5); maal("9 smalt igjen")
        w.close()
    }
    let sett: [(String, [(String, String)])] = [
        ("alle tre", [("checkmark.circle.fill", "+12 andre"), ("target", "Ajour 21. des"), ("sparkles", "Siden sist +214")]),
        ("to", [("checkmark.circle.fill", "+12 andre"), ("target", "Ajour 21. des")])]
    for (n, l) in sett {
        let v = NSHostingView(rootView: HStack(spacing: 6) { ForEach(l, id: \.1) { Brikke(s: $0.0, t: $0.1) } })
        print("::notice::Brikker \(n): bredde \(Int(v.fittingSize.width)) punkter (sidepanelet er 230–340, vanlig 270)")
    }
}
