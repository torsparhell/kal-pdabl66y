// Minesveiper (Pausespill, Tor 21.12.2026): 9 × 9 ruter og 10 miner. Første trykk er alltid trygt.
// «Flagg»-knappen er synlig (ikke bare langt trykk / høyreklikk). Minene vises i grått og oransje – aldri rødt.
import Felles
import Foundation
import SwiftUI

struct MineTilstand: Codable, Equatable {
    static let n = 9
    static let antallMiner = 10
    var miner: Set<Int> = []
    var apnet: Set<Int> = []
    var flagg: Set<Int> = []
    var tapt = false
    var startet = false
    var vunnetIRad = 0
    var vunnet: Bool { startet && !tapt && apnet.count == Self.n * Self.n - Self.antallMiner }
    var ferdig: Bool { tapt || vunnet }

    static func naboer(_ i: Int) -> [Int] {
        let r = i / n, k = i % n
        var l: [Int] = []
        for dr in -1...1 { for dk in -1...1 where !(dr == 0 && dk == 0) {
            let rr = r + dr, kk = k + dk
            if rr >= 0, rr < n, kk >= 0, kk < n { l.append(rr * n + kk) }
        } }
        return l
    }
    func tall(_ i: Int) -> Int { Self.naboer(i).filter { miner.contains($0) }.count }

    mutating func apne(_ i: Int) {
        // Trykk på et flagg starter ikke spillet: før ble minene lagt rundt flagget, og det første ordentlige trykket kunne treffe en mine
        guard !flagg.contains(i), !apnet.contains(i) else { return }
        if !startet {
            // Første trykk: minene legges unna ruta og naboene, så du alltid får en åpning
            let fri = Set([i] + Self.naboer(i))
            miner = Set((0..<(Self.n * Self.n)).filter { !fri.contains($0) }.shuffled().prefix(Self.antallMiner))
            startet = true
        }
        if miner.contains(i) { tapt = true; vunnetIRad = 0; return }
        var ko = [i]
        while let j = ko.popLast() {
            guard !apnet.contains(j), !flagg.contains(j) else { continue }
            apnet.insert(j)
            if tall(j) == 0 { ko.append(contentsOf: Self.naboer(j).filter { !apnet.contains($0) }) }
        }
        if vunnet { vunnetIRad += 1 }
    }
}

struct MineView: View {
    @Environment(\.pausespillFarge) private var farge
    @State private var t: MineTilstand = PausespillLager.les("miner", MineTilstand.self) ?? MineTilstand()
    @State private var flaggModus = false
    @State private var forrige: MineTilstand?   // brettet før «Nytt brett» – kan angres
    @Environment(\.colorScheme) private var modus
    @ScaledMetric private var knappHoyde: CGFloat = 22
    @ScaledMetric private var statusHoyde: CGFloat = 40
    #if os(macOS)
    private static let hjelp = "Høyreklikk setter også flagg"
    #else
    private static let hjelp = "Langt trykk setter også flagg"
    #endif

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Label("\(MineTilstand.antallMiner - t.flagg.count)", systemImage: "flag")
                    .font(.headline.monospacedDigit())
                Spacer()
                Picker("Trykk", selection: $flaggModus) {
                    Label("Åpne", systemImage: "hand.tap").tag(false)
                    Label("Flagg", systemImage: "flag").tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 200)
            }
            brett
            // Fast plass til beskjeden og knappen, så brettet ikke krymper underveis
            Group {
                if t.vunnet {
                    PausespillFeiring(tekst: t.vunnetIRad > 1 ? "Ryddet! \(t.vunnetIRad) på rad" : "Ryddet!")
                } else if t.tapt {
                    Text("Pang. Prøv igjen?").font(.headline).foregroundStyle(.secondary)
                } else {
                    Text(Self.hjelp).font(.spillFot).foregroundStyle(.tertiary)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: statusHoyde)
            if t.ferdig {
                Button { nytt() } label: { KnappEtikett(tekst: "Nytt brett", symbol: "arrow.clockwise", hoyde: knappHoyde) }
                    .buttonStyle(.borderedProminent)
            } else {
                Button { nytt() } label: { KnappEtikett(tekst: "Nytt brett", symbol: "arrow.clockwise", hoyde: knappHoyde) }
                    .buttonStyle(.bordered).tint(.primary)
                    .opacity(t.startet ? 1 : 0)
                    .disabled(!t.startet)
                    .accessibilityHidden(!t.startet)
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
        .modifier(PausespillRulling())
        .pausespillAngre("Angre nytt brett", $forrige) { gammelt in t = gammelt }
        .task { if Skjermtest.navn == "miner-nytt" { await Skjermtest.vent(2); nytt() } }
        .pausespillLagres("miner", $t)
        .sensoryFeedback(.success, trigger: t.vunnet)
        .sensoryFeedback(.warning, trigger: t.tapt)
        .sensoryFeedback(.selection, trigger: t.flagg.count)
    }

    private var brett: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / CGFloat(MineTilstand.n)
            VStack(spacing: 0) {
                ForEach(0..<MineTilstand.n, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<MineTilstand.n, id: \.self) { k in rute(r * MineTilstand.n + k, s) }
                    }
                }
            }
            .frame(width: s * CGFloat(MineTilstand.n), height: s * CGFloat(MineTilstand.n))
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func rute(_ i: Int, _ s: CGFloat) -> some View {
        let apen = t.apnet.contains(i) || (t.ferdig && t.miner.contains(i))
        let mine = t.miner.contains(i)
        let n = t.tall(i)
        return ZStack {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(apen ? Color.gray.opacity(0.08) : farge.opacity(0.28))
                .padding(1.5)
            if apen && mine {
                Image(systemName: "circle.hexagongrid.fill").foregroundStyle(t.tapt ? Color.orange : Color.gray)
                    .font(.system(size: s * 0.45))
            } else if apen && n > 0 {
                Text("\(n)").font(.system(size: s * 0.5, weight: .bold, design: .rounded))
                    .foregroundStyle(n == 1 ? pausespillTekstfarge(farge, modus) : n == 2 ? Color.blue : n == 3 ? Color.purple : Color.orange)
            } else if !apen && t.flagg.contains(i) {
                Image(systemName: "flag.fill").foregroundStyle(Color.orange).font(.system(size: s * 0.42))
            }
        }
        .frame(width: s, height: s)
        .contentShape(Rectangle())
        .onTapGesture { trykk(i) }
        // Langt trykk åpner bare menyen (før satte det flagg OG åpnet menyen, så valget fjernet flagget igjen – gjennomgang 21.12.2026)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: t.flagg.contains(i) ? "Fjern flagg" : "Sett flagg") { flagg(i) }
        .contextMenu { Button { flagg(i) } label: { Label(t.flagg.contains(i) ? "Fjern flagg" : "Sett flagg", systemImage: "flag") } }
        .animation(.easeOut(duration: 0.15), value: apen)
        .accessibilityLabel(apen ? (mine ? "Mine" : n > 0 ? "\(n)" : "Tom") : (t.flagg.contains(i) ? "Flagg" : "Lukket"))
    }

    private func nytt() {
        let gammelt = t.paagaar ? t : nil
        withAnimation(.spring(duration: 0.3)) {
            t = MineTilstand(vunnetIRad: t.vunnetIRad)
            forrige = gammelt
        }
    }

    private func trykk(_ i: Int) {
        guard !t.ferdig else { return }
        if flaggModus { flagg(i); return }
        withAnimation(.easeOut(duration: 0.2)) { t.apne(i) }
    }

    private func flagg(_ i: Int) {
        guard !t.ferdig, !t.apnet.contains(i) else { return }
        if t.flagg.contains(i) { t.flagg.remove(i) } else { t.flagg.insert(i) }
    }
}
