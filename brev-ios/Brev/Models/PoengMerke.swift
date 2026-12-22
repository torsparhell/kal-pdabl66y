import SwiftUI

/// «+30» på e-post som er et gjøremål, «✓ 30» når det er gjort (Tor 3.12.2026)
struct PoengMerke: View {
    let task: GjorelisteAPI.LinkedTask
    @Environment(\.colorScheme) private var modus

    /// Samme grønne som pillen i Gjøreliste (Tor 22.12.2026: «Gjørelista er jo grønn»), lysere i mørk modus så den kan leses
    private var gronn: Color {
        modus == .dark ? Color(red: 0.45, green: 0.82, blue: 0.66) : Color(red: 0.12, green: 0.42, blue: 0.33)
    }

    var body: some View {
        let gjort = task.done == true
        let p = task.pts ?? 10
        Text(gjort ? "\(Image(systemName: "checkmark")) \(p)" : "+\(p)")
            .font(.caption2.weight(.heavy))
            .monospacedDigit()
            .foregroundStyle(gjort ? Color.green : gronn)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(gjort ? Color.green.opacity(0.18) : gronn.opacity(modus == .dark ? 0.22 : 0.12), in: Capsule())
            .accessibilityLabel(gjort ? "Gjøremålet er gjort, \(p) poeng" : "Gjøremål: \(task.t), \(p) poeng når det er gjort")
            .help(task.t)
    }
}

/// Dagens poeng: ring med dagsmålet «mer ut enn inn», poengene og tom-innboks-rekken.
/// «+N» spretter opp når du får poeng.
struct PoengRing: View {
    @ObservedObject var poeng = PoengStore.shared
    var storrelse: CGFloat = 44

    var body: some View {
        let s = poeng.status
        let andel = s.map { Double($0.lukket) / Double(max(1, $0.dagsmal)) } ?? 0
        ZStack {
            Circle().stroke(Color.green.opacity(0.18), lineWidth: storrelse / 9)
            Circle().trim(from: 0, to: min(1, andel))
                .stroke(Color.green, style: StrokeStyle(lineWidth: storrelse / 9, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.5, bounce: 0.3), value: andel)
            Text(s.map { "\($0.lukket)" } ?? "–")
                .font(.callout.weight(.heavy))
                .fontDesign(.rounded)
                .minimumScaleFactor(0.5)
                .monospacedDigit()
                .contentTransition(.numericText())
        }
        .frame(width: storrelse, height: storrelse)
        .overlay(alignment: .topTrailing) {
            if let g = poeng.gevinst {
                Text("+\(g.poeng)")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(.green)
                    .offset(x: 14, y: -10)
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
                    .id(g.id)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(s.map { "\($0.lukket) av \($0.dagsmal) til dagsmålet, \($0.poeng) poeng i dag" } ?? "Poeng")
    }
}
