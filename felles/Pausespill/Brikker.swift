// Bokstavbrikker (Pausespill, Tor 21.12.2026): sju brikker med norske bokstavverdier. Lag ord, få poeng, ti runder.
// Bruker alle sju brikkene i ett ord: +50. Ordlista ligger på enheten (Ordlister.ordbok).
import Felles
import Foundation
import SwiftUI

struct Brikke: Codable, Equatable, Identifiable, Hashable {
    var id: Int
    var b: String
}

struct BrikkeTilstand: Codable, Equatable {
    var pose: [String]
    var hylle: [Brikke]
    var ord: [Brikke] = []
    var poeng = 0
    var runde = 1
    var neste = 100
    var beste = 0
    var lagdeOrd: [String] = []
    static let runder = 10
    var ferdig: Bool { runde > Self.runder || (hylle.isEmpty && ord.isEmpty) }
}

enum BrikkeRegler {
    /// Bokstavene og verdiene i et norsk brettspill med bokstavbrikker
    static let verdi: [String: Int] = ["a": 1, "b": 4, "c": 10, "d": 1, "e": 1, "f": 2, "g": 2, "h": 3, "i": 1, "j": 4,
        "k": 2, "l": 1, "m": 2, "n": 1, "o": 2, "p": 4, "r": 1, "s": 1, "t": 1, "u": 4, "v": 4, "w": 8, "y": 6,
        "æ": 6, "ø": 5, "å": 4]
    static let antall: [String: Int] = ["a": 7, "b": 3, "c": 1, "d": 5, "e": 9, "f": 4, "g": 4, "h": 3, "i": 5, "j": 2,
        "k": 4, "l": 5, "m": 3, "n": 6, "o": 4, "p": 2, "r": 6, "s": 6, "t": 6, "u": 3, "v": 3, "w": 1, "y": 1,
        "æ": 1, "ø": 2, "å": 2]
    static func nyPose() -> [String] { antall.flatMap { Array(repeating: $0.key, count: $0.value) }.shuffled() }
    static func poeng(_ ord: [Brikke]) -> Int { ord.reduce(0) { $0 + (verdi[$1.b] ?? 0) } + (ord.count >= 7 ? 50 : 0) }

    static func nytt(beste: Int) -> BrikkeTilstand {
        var t = BrikkeTilstand(pose: nyPose(), hylle: [], beste: beste)
        fyll(&t)
        return t
    }
    static func fyll(_ t: inout BrikkeTilstand) {
        while t.hylle.count + t.ord.count < 7, let b = t.pose.popLast() {
            t.hylle.append(Brikke(id: t.neste, b: b)); t.neste += 1
        }
    }
}

struct BrikkeView: View {
    @Environment(\.pausespillFarge) private var farge
    @State private var t: BrikkeTilstand = PausespillLager.les("brikker", BrikkeTilstand.self) ?? BrikkeRegler.nytt(beste: 0)
    @State private var beskjed: String?
    @State private var rist = 0
    @State private var siste: (String, Int)?
    @Namespace private var ns
    @FocusState private var fokus: Bool

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                VStack(alignment: .leading) {
                    Text("\(t.poeng)").font(.system(size: 40, weight: .bold, design: .rounded)).foregroundStyle(farge)
                        .contentTransition(.numericText())
                    Text("poeng").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text(t.ferdig ? "Ferdig" : "Runde \(t.runde) av \(BrikkeTilstand.runder)").font(.headline)
                    Text("Beste: \(max(t.beste, t.poeng))").font(.caption).foregroundStyle(.secondary)
                }
            }
            if let s = siste {
                Text("\(Text(s.0.uppercased()).bold()) ga \(s.1) poeng").font(.subheadline).foregroundStyle(.secondary)
                    .transition(.opacity)
            }
            // Ordet du bygger
            HStack(spacing: 6) {
                if t.ord.isEmpty {
                    Text("Trykk på brikkene for å lage et ord").font(.subheadline).foregroundStyle(.tertiary)
                        .frame(height: 52)
                }
                ForEach(t.ord) { b in
                    Button { flytt(b, tilOrd: false) } label: { brikke(b) }
                        .buttonStyle(.plain)
                        .matchedGeometryEffect(id: b.id, in: ns)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(Color.gray.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .modifier(Rist(antall: CGFloat(rist)))
            if let b = beskjed { Text(b).font(.subheadline).foregroundStyle(.secondary) }
            // Hylla
            HStack(spacing: 6) {
                ForEach(t.hylle) { b in
                    Button { flytt(b, tilOrd: true) } label: { brikke(b) }
                        .buttonStyle(.plain)
                        .matchedGeometryEffect(id: b.id, in: ns)
                }
            }
            .frame(minHeight: 60)
            if t.ferdig {
                PausespillFeiring(tekst: t.poeng >= t.beste && t.poeng > 0 ? "Ny rekord: \(t.poeng) poeng" : "\(t.poeng) poeng")
                Button { withAnimation { t = BrikkeRegler.nytt(beste: max(t.beste, t.poeng)); siste = nil } } label: {
                    KnappEtikett(tekst: "Nytt spill", symbol: "arrow.clockwise", hoyde: 22)
                }
                .buttonStyle(.borderedProminent)
            } else {
                HStack(spacing: 10) {
                    Button { legg() } label: { KnappEtikett(tekst: "Legg ordet", symbol: "checkmark", hoyde: 22) }
                        .buttonStyle(.borderedProminent)
                        .disabled(t.ord.count < 2)
                    Button { stokk() } label: { KnappEtikett(tekst: "Stokk", symbol: "shuffle", hoyde: 22) }
                        .buttonStyle(.bordered).tint(.gray)
                    Button { bytt() } label: { KnappEtikett(tekst: "Bytt alle", symbol: "arrow.triangle.2.circlepath", hoyde: 22) }
                        .buttonStyle(.bordered).tint(.gray)
                        .help("Nye sju brikker – koster en runde")
                }
            }
            if !t.lagdeOrd.isEmpty {
                Text(t.lagdeOrd.map { $0.uppercased() }.joined(separator: " · "))
                    .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        // Tastatur på Mac som i de andre spillene (gjennomgang 21.12.2026): bokstav legger brikken, ⌫ tar den siste tilbake, ↩ legger ordet
        .focusable()
        .focused($fokus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { tast($0) }
        .onAppear { fokus = true }
        .onChange(of: t) { _, ny in PausespillLager.lagre("brikker", ny) }
        .sensoryFeedback(.error, trigger: rist)
        .sensoryFeedback(.success, trigger: t.poeng)
        .sensoryFeedback(.selection, trigger: t.ord.count)
    }

    private func brikke(_ b: Brikke) -> some View {
        ZStack(alignment: .bottomTrailing) {
            Text(b.b.uppercased())
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .frame(width: 42, height: 50)
            Text("\(BrikkeRegler.verdi[b.b] ?? 0)")
                .font(.system(size: 10, weight: .semibold))
                .padding(4)
        }
        .foregroundStyle(Color(red: 0.25, green: 0.2, blue: 0.12))
        .background(Color(red: 0.96, green: 0.89, blue: 0.72), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color(red: 0.8, green: 0.68, blue: 0.45), lineWidth: 1))
        .contentShape(Rectangle())
        .accessibilityLabel("\(b.b), \(BrikkeRegler.verdi[b.b] ?? 0) poeng")
    }

    private func tast(_ k: KeyPress) -> KeyPress.Result {
        guard !t.ferdig else { return .ignored }
        if k.key == .return { if t.ord.count >= 2 { legg() }; return .handled }
        if k.key == .delete || k.key == .deleteForward {
            if let b = t.ord.last { flytt(b, tilOrd: false) }
            return .handled
        }
        let c = k.characters.lowercased()
        if c.count == 1, let b = t.hylle.first(where: { $0.b == c }) { flytt(b, tilOrd: true); return .handled }
        return .ignored
    }

    private func flytt(_ b: Brikke, tilOrd: Bool) {
        beskjed = nil
        withAnimation(.spring(duration: 0.3)) {
            if tilOrd { t.hylle.removeAll { $0.id == b.id }; t.ord.append(b) }
            else { t.ord.removeAll { $0.id == b.id }; t.hylle.append(b) }
        }
    }

    private func legg() {
        let ord = t.ord.map(\.b).joined()
        guard Ordlister.ordbok.contains(ord) else {
            withAnimation(.default) { rist += 1 }
            beskjed = "Finner ikke «\(ord.uppercased())» i ordlista"
            return
        }
        let p = BrikkeRegler.poeng(t.ord)
        withAnimation(.spring(duration: 0.4)) {
            t.poeng += p
            t.lagdeOrd.append(ord)
            t.ord = []
            t.runde += 1
            BrikkeRegler.fyll(&t)
            siste = (ord, p)
        }
    }

    private func stokk() { withAnimation(.spring(duration: 0.35)) { t.hylle.shuffle() } }

    private func bytt() {
        withAnimation(.spring(duration: 0.4)) {
            let alle = t.hylle + t.ord
            t.pose.insert(contentsOf: alle.map(\.b), at: 0)
            t.pose.shuffle()
            t.hylle = []; t.ord = []
            t.runde += 1
            BrikkeRegler.fyll(&t)
            siste = nil
        }
    }
}
