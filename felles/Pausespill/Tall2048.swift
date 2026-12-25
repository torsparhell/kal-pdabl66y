// 2048 (Pausespill, Tor 21.12.2026): sveip (eller piltastene på Mac) og slå sammen like tall.
// Rolige, grønne fargetoner som blir mørkere jo høyere tallet er. Angre ett trekk med knappen.
import Felles
import Foundation
import SwiftUI

struct TallBrikke: Codable, Equatable, Identifiable {
    var id: Int
    var v: Int
    var r: Int
    var k: Int
}

struct TallTilstand: Codable, Equatable {
    var brikker: [TallBrikke] = []
    var poeng = 0
    var beste = 0
    var neste = 0
    var forrige: [TallBrikke]?
    var forrigePoeng = 0
    var naddMaal = false
    var ferdig: Bool {
        if brikker.count < 16 { return false }
        for b in brikker {
            if brikker.contains(where: { $0.v == b.v && (($0.r == b.r && abs($0.k - b.k) == 1) || ($0.k == b.k && abs($0.r - b.r) == 1)) }) { return false }
        }
        return true
    }
}

enum TallRetning { case opp, ned, venstre, hoyre }

enum TallRegler {
    static func nytt(beste: Int) -> TallTilstand {
        var t = TallTilstand(beste: beste)
        leggTil(&t); leggTil(&t)
        return t
    }
    static func leggTil(_ t: inout TallTilstand) {
        let ledige = (0..<16).filter { i in !t.brikker.contains { $0.r == i / 4 && $0.k == i % 4 } }
        guard let i = ledige.randomElement() else { return }
        t.brikker.append(TallBrikke(id: t.neste, v: Int.random(in: 0..<10) == 0 ? 4 : 2, r: i / 4, k: i % 4))
        t.neste += 1
    }
    /// Gjør et trekk. Gir false hvis ingenting flyttet seg.
    static func trekk(_ t: inout TallTilstand, _ d: TallRetning) -> Bool {
        let for_ = t.brikker, forPoeng = t.poeng
        var nye: [TallBrikke] = []
        for linje in 0..<4 {
            // Brikkene i linja, i rekkefølgen de skyves
            var l = t.brikker.filter { d == .venstre || d == .hoyre ? $0.r == linje : $0.k == linje }
            switch d {
            case .venstre: l.sort { $0.k < $1.k }
            case .hoyre: l.sort { $0.k > $1.k }
            case .opp: l.sort { $0.r < $1.r }
            case .ned: l.sort { $0.r > $1.r }
            }
            var pos = 0
            var i = 0
            while i < l.count {
                var b = l[i]
                if i + 1 < l.count, l[i + 1].v == b.v {
                    b.v *= 2
                    t.poeng += b.v
                    i += 2
                } else { i += 1 }
                let (r, k): (Int, Int) = {
                    switch d {
                    case .venstre: return (linje, pos)
                    case .hoyre: return (linje, 3 - pos)
                    case .opp: return (pos, linje)
                    case .ned: return (3 - pos, linje)
                    }
                }()
                b.r = r; b.k = k
                nye.append(b)
                pos += 1
            }
        }
        let nokkel: (TallBrikke) -> String = { "\($0.id)-\($0.r)-\($0.k)-\($0.v)" }
        guard for_.map(nokkel).sorted() != nye.map(nokkel).sorted() else { return false }
        t.forrige = for_
        t.forrigePoeng = forPoeng
        t.brikker = nye
        t.beste = max(t.beste, t.poeng)
        leggTil(&t)
        if t.brikker.contains(where: { $0.v >= 2048 }) { t.naddMaal = true }
        return true
    }
    /// Angrer siste trekk. «2048!»-beskjeden forsvinner med trekket som ga den.
    static func angre(_ t: inout TallTilstand) {
        guard let f = t.forrige else { return }
        t.brikker = f
        t.poeng = t.forrigePoeng
        t.forrige = nil
        t.naddMaal = f.contains { $0.v >= 2048 }
    }
}

struct TallSpillView: View {
    @Environment(\.pausespillFarge) private var farge
    @State private var t: TallTilstand = PausespillLager.les("2048", TallTilstand.self) ?? TallRegler.nytt(beste: 0)
    @State private var trekk = 0
    @State private var forrigeSpill: TallTilstand?   // spillet før «Nytt» – kan angres
    @ScaledMetric private var knappHoyde: CGFloat = 22
    @ScaledMetric private var statusHoyde: CGFloat = 40
    #if os(macOS)
    private static let hjelp = "Bruk piltastene, eller dra over brettet"
    #else
    private static let hjelp = "Sveip for å skyve brikkene"
    #endif
    @FocusState private var fokus: Bool

    var body: some View {
        VStack(spacing: 16) {
            // Poeng og knapper på én linje; får de ikke plass (stor skrift), står knappene under
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { bokser; Spacer(minLength: 0); knapper }
                VStack(spacing: 8) {
                    HStack(spacing: 6) { bokser; Spacer(minLength: 0) }
                    HStack(spacing: 6) { Spacer(minLength: 0); knapper }
                }
            }
            brett
            // Fast plass, så brettet ikke krymper når det kommer en beskjed
            Group {
                if t.ferdig {
                    Text("Ingen flere trekk. Trykk Angre eller Nytt.").font(.spillTekst).foregroundStyle(.secondary)
                } else if t.naddMaal {
                    PausespillFeiring(tekst: "2048! Du kan fortsette så lenge du vil")
                } else {
                    Text(Self.hjelp).font(.spillFot).foregroundStyle(.tertiary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: statusHoyde)
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .modifier(PausespillRulling())
        .pausespillAngre("Angre nytt spill", $forrigeSpill) { gammelt in t = gammelt }
        .focusable()
        .focused($fokus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { k in
            switch k.key {
            case .upArrow: gjor(.opp)
            case .downArrow: gjor(.ned)
            case .leftArrow: gjor(.venstre)
            case .rightArrow: gjor(.hoyre)
            default: return .ignored
            }
            return .handled
        }
        .onAppear { fokus = true }
        .task { if Skjermtest.navn == "2048-nytt" { await Skjermtest.vent(2); nytt() } }
        .pausespillLagres("2048", $t)
        .sensoryFeedback(.impact(weight: .light), trigger: trekk)
    }

    @ViewBuilder
    private var bokser: some View {
        boks("Poeng", t.poeng)
        boks("Beste", t.beste)
    }

    @ViewBuilder
    private var knapper: some View {
        Button { angre() } label: { KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward", hoyde: knappHoyde) }
            .buttonStyle(.bordered).tint(.primary)
            .disabled(t.forrige == nil)
        Button { nytt() } label: { KnappEtikett(tekst: "Nytt", symbol: "arrow.clockwise", hoyde: knappHoyde) }
            .buttonStyle(.bordered).tint(.primary)
    }

    private func nytt() {
        let gammelt = t.paagaar ? t : nil
        withAnimation(.spring(duration: 0.3)) {
            t = TallRegler.nytt(beste: t.beste)
            forrigeSpill = gammelt
        }
    }

    private func boks(_ navn: String, _ v: Int) -> some View {
        VStack(spacing: 0) {
            Text(navn).font(.spillInfo.weight(.semibold)).foregroundStyle(.secondary)
            Text("\(v)").font(.headline.monospacedDigit()).contentTransition(.numericText())
        }
        .fixedSize()   // et tall brytes aldri over to linjer
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(Color.gray.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var brett: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let gap: CGFloat = 8
            let s = (side - gap * 5) / 4
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.gray.opacity(0.15))
                ForEach(0..<16, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.gray.opacity(0.12))
                        .frame(width: s, height: s)
                        .offset(x: gap + CGFloat(i % 4) * (s + gap), y: gap + CGFloat(i / 4) * (s + gap))
                }
                ForEach(t.brikker) { b in
                    Text(verbatim: "\(b.v)")
                        .font(.system(size: s * (b.v >= 1000 ? 0.3 : b.v >= 100 ? 0.36 : 0.44), weight: .bold, design: .rounded))
                        .foregroundStyle(b.v <= 4 ? Color.primary : Color.white)
                        .frame(width: s, height: s)
                        .background(fargeFor(b.v), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .offset(x: gap + CGFloat(b.k) * (s + gap), y: gap + CGFloat(b.r) * (s + gap))
                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                        .id(b.id)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .highPriorityGesture(DragGesture(minimumDistance: 20).onEnded { g in
                let dx = g.translation.width, dy = g.translation.height
                if abs(dx) > abs(dy) { gjor(dx > 0 ? .hoyre : .venstre) } else { gjor(dy > 0 ? .ned : .opp) }
            })
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func fargeFor(_ v: Int) -> Color {
        if v <= 2 { return Color.gray.opacity(0.22) }
        if v == 4 { return farge.opacity(0.22) }
        let steg = min(10.0, log2(Double(v)) - 2)   // 8 → 1, 2048 → 9
        return farge.opacity(0.35 + steg * 0.065)
    }

    private func gjor(_ d: TallRetning) {
        var ny = t
        guard TallRegler.trekk(&ny, d) else { return }
        withAnimation(.spring(duration: 0.18, bounce: 0.15)) { t = ny }
        trekk += 1
    }

    private func angre() {
        guard t.forrige != nil else { return }
        withAnimation(.spring(duration: 0.2)) { TallRegler.angre(&t) }
    }
}
