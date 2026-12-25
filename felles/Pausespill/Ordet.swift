// Ordet – norsk ordgjetting med fem bokstaver og seks forsøk (Pausespill, Tor 21.12.2026).
// Dagens ord er likt hele dagen; «Nytt ord» gir et tilfeldig ord etterpå.
// Grønn = riktig plass, gul = finnes et annet sted, grå = finnes ikke. Ingen rødfarge.
import Felles
import Foundation
import SwiftUI

struct OrdetTilstand: Codable, Equatable {
    var ord: String
    var gjetninger: [String] = []
    var dag: String
    var dagens: Bool
    var vunnetPaRad: Int = 0
    /// Bokstavene i raden som ikke er gjettet ennå – lagres, så de ikke forsvinner når spillet lukkes (gjennomgang 21.12.2026).
    /// Valgfri, så lagrede spill fra før fortsatt kan leses.
    var utkast: String?
    var ferdig: Bool { gjetninger.last == ord || gjetninger.count >= 6 }
    var vunnet: Bool { gjetninger.last == ord }
}

enum OrdetFarge: Int { case ukjent, ikke, annetSted, riktig }

private func vurder(_ gjett: [Character], _ svar: [Character]) -> [OrdetFarge] {
    var res = Array(repeating: OrdetFarge.ikke, count: 5)
    var igjen: [Character: Int] = [:]
    for i in 0..<5 {
        if gjett[i] == svar[i] { res[i] = .riktig } else { igjen[svar[i], default: 0] += 1 }
    }
    for i in 0..<5 where res[i] != .riktig {
        if let n = igjen[gjett[i]], n > 0 { res[i] = .annetSted; igjen[gjett[i]] = n - 1 }
    }
    return res
}

struct OrdetView: View {
    @Environment(\.pausespillFarge) private var farge
    @State private var t: OrdetTilstand = OrdetView.start()
    private var skriver: String {
        get { t.utkast ?? "" }
        nonmutating set { t.utkast = newValue.isEmpty ? nil : newValue }
    }
    @State private var rist = 0
    @State private var beskjed: String?
    @State private var vist = 0
    @FocusState private var fokus: Bool
    @ScaledMetric private var knappHoyde: CGFloat = 22
    /// Mac: rutene og tastene krymper når vinduet er lavt, så hele tastaturet får plass (1 = full størrelse)
    @State private var skala: CGFloat = 1

    /// Svarlista stokket én gang med fast frø. Dagens ord går gjennom den i rekkefølge, så ingen ord kommer to ganger
    /// før alle har vært brukt. Stokkingen er skrevet ut her, så den blir lik på alle enheter og Swift-versjoner.
    private static let rekkefolge: [String] = {
        var l = Ordlister.svar
        var g = PausespillTilfeldig(7919)
        for i in stride(from: l.count - 1, to: 0, by: -1) { l.swapAt(i, Int(g.next() % UInt64(i + 1))) }
        return l
    }()
    static func dagensOrd(_ dag: Int = PausespillDag.nummer) -> String { rekkefolge[dag % rekkefolge.count] }
    static func start() -> OrdetTilstand {
        if let s = PausespillLager.les("ordet", OrdetTilstand.self) { return iDag(s) }
        return OrdetTilstand(ord: dagensOrd(), dag: PausespillDag.iso, dagens: true)
    }
    /// Ny dag: nytt dagens ord, men rekka beholdes. Også etter «Nytt ord» i går, når det frie ordet er ferdig
    /// (gjennomgang 21.12.2026: før kom dagens ord aldri tilbake).
    static func iDag(_ s: OrdetTilstand) -> OrdetTilstand {
        guard s.dag != PausespillDag.iso && (s.dagens || s.ferdig) else { return s }
        return OrdetTilstand(ord: dagensOrd(), dag: PausespillDag.iso, dagens: true, vunnetPaRad: s.vunnetPaRad)
    }

    var body: some View {
        VStack(spacing: 14) {
            // Beskjeden står der «Dagens ord» står. De usynlige linjene holder av plassen til den lengste beskjeden, også når
            // stor skrift gir to linjer, så brettet og tastaturet aldri flytter seg
            ZStack {
                Text(Self.ikkeIListaBeskjed("MMMMM")).hidden()
                Text(Self.forKortBeskjed).hidden()
                Text(beskjed ?? (t.dagens ? "Dagens ord" : "Fritt ord")).foregroundStyle(.secondary)
            }
            .font(.spillTekst.weight(.semibold))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            brett
            if t.ferdig {
                VStack(spacing: 10) {
                    if t.vunnet {
                        PausespillFeiring(tekst: t.gjetninger.count == 1 ? "Første forsøk!" : "Riktig på \(t.gjetninger.count) forsøk")
                    } else {
                        Text("Ordet var \(Text(t.ord.uppercased()).bold())").font(.headline)
                    }
                    if t.vunnetPaRad > 1 { Text("\(t.vunnetPaRad) på rad").font(.spillTekst).foregroundStyle(.secondary) }
                    Button { nyttOrd() } label: { KnappEtikett(tekst: "Nytt ord", symbol: "arrow.clockwise", hoyde: knappHoyde) }
                        .buttonStyle(.borderedProminent)
                }
            }
            Spacer(minLength: 4)
            // Når spillet er ferdig, trengs plassen til resultatet (tastaturet er uansett slått av)
            if !t.ferdig { tastatur }
        }
        .padding()
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .modifier(PausespillRulling())
        #if os(macOS)
        // 136 punkter er det som ikke krymper (luft, overskrift og mellomrom); 450 er brettet og tastaturet i full størrelse
        .onGeometryChange(for: CGFloat.self) { min(1, max(0.65, ($0.size.height - 136) / 450)) } action: { skala = $0 }
        #endif
        .focusable()
        .focused($fokus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { k in tast(k) }
        .onAppear { fokus = true; vist = t.gjetninger.count }
        .pausespillLagres("ordet", $t, klargjor: Self.iDag) { vist = $0.gjetninger.count }
        .sensoryFeedback(.error, trigger: rist)
        .sensoryFeedback(.success, trigger: t.vunnet)
    }

    // MARK: Brettet

    private var brett: some View {
        VStack(spacing: 6) {
            ForEach(0..<6, id: \.self) { rad in
                HStack(spacing: 6) {
                    let bokst = bokstaver(rad)
                    let farger = rad < t.gjetninger.count ? vurder(Array(t.gjetninger[rad]), Array(t.ord)) : Array(repeating: OrdetFarge.ukjent, count: 5)
                    ForEach(0..<5, id: \.self) { i in
                        rute(i < bokst.count ? String(bokst[i]) : "", farger[i], snudd: rad < vist, forsinkelse: Double(i) * 0.12)
                    }
                }
                .modifier(Rist(antall: rad == t.gjetninger.count ? CGFloat(rist) : 0))
            }
        }
    }

    private func bokstaver(_ rad: Int) -> [Character] {
        if rad < t.gjetninger.count { return Array(t.gjetninger[rad]) }
        if rad == t.gjetninger.count && !t.ferdig { return Array(skriver) }
        return []
    }

    private func rute(_ b: String, _ f: OrdetFarge, snudd: Bool, forsinkelse: Double) -> some View {
        let bak: Color = f == .riktig ? farge : f == .annetSted ? Color(red: 0.86, green: 0.68, blue: 0.18) : f == .ikke ? Color.gray.opacity(0.55) : .clear
        return Text(b.uppercased())
            .font(.system(size: 26 * skala, weight: .bold, design: .rounded))
            .frame(width: 52 * skala, height: 52 * skala)
            .foregroundStyle(f == .ukjent ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.white))
            .background(snudd ? bak : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(snudd && f != .ukjent ? .clear : (b.isEmpty ? Color.gray.opacity(0.3) : Color.gray.opacity(0.7)), lineWidth: 2)
            }
            .rotation3DEffect(.degrees(snudd && f != .ukjent ? 360 : 0), axis: (x: 1, y: 0, z: 0))
            .animation(.easeInOut(duration: 0.45).delay(forsinkelse), value: snudd)
            .scaleEffect(b.isEmpty || f != .ukjent ? 1 : 1.04)
            .animation(.spring(duration: 0.15), value: b)
    }

    // MARK: Tastaturet

    private static let rader: [[String]] = [
        Array("qwertyuiopå").map(String.init),
        Array("asdfghjkløæ").map(String.init),
        ["⏎"] + Array("zxcvbnm").map(String.init) + ["⌫"],
    ]

    private var tastatur: some View {
        let kjent = kjenteFarger()
        return VStack(spacing: 6) {
            ForEach(Array(Self.rader.enumerated()), id: \.offset) { _, rad in
                HStack(spacing: 4) {
                    ForEach(rad, id: \.self) { k in
                        let f = kjent[k] ?? .ukjent
                        Button { trykk(k) } label: {
                            Group {
                                if k == "⏎" { Image(systemName: "return") }
                                else if k == "⌫" { Image(systemName: "delete.left") }
                                else { Text(k.uppercased()) }
                            }
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .frame(maxWidth: k.count > 1 || k == "⏎" || k == "⌫" ? 52 : 36, minHeight: 46 * skala)
                            .frame(maxWidth: .infinity)
                            .foregroundStyle(f == .ukjent ? AnyShapeStyle(Color.primary) : AnyShapeStyle(Color.white))
                            .background(tastFarge(f), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(k == "⏎" ? "Gjett" : k == "⌫" ? "Slett" : k)
                    }
                }
            }
        }
    }

    private func tastFarge(_ f: OrdetFarge) -> Color {
        switch f {
        case .riktig: return farge
        case .annetSted: return Color(red: 0.86, green: 0.68, blue: 0.18)
        case .ikke: return Color.gray.opacity(0.55)
        case .ukjent: return Color.gray.opacity(0.18)
        }
    }

    private func kjenteFarger() -> [String: OrdetFarge] {
        var m: [String: OrdetFarge] = [:]
        for g in t.gjetninger.prefix(vist) {
            for (c, f) in zip(g, vurder(Array(g), Array(t.ord))) {
                let k = String(c)
                if (m[k]?.rawValue ?? 0) < f.rawValue { m[k] = f }
            }
        }
        return m
    }

    // MARK: Handlinger

    private func tast(_ k: KeyPress) -> KeyPress.Result {
        if k.key == .return { trykk("⏎"); return .handled }
        if k.key == .delete || k.key == .deleteForward { trykk("⌫"); return .handled }
        let c = k.characters.lowercased()
        if c.count == 1, "abcdefghijklmnopqrstuvwxyzæøå".contains(c) { trykk(c); return .handled }
        return .ignored
    }

    private func trykk(_ k: String) {
        guard !t.ferdig else { return }
        beskjed = nil
        if k == "⌫" { if !skriver.isEmpty { skriver.removeLast() }; return }
        if k == "⏎" { gjett(); return }
        if skriver.count < 5 { skriver += k }
    }

    private func gjett() {
        guard skriver.count == 5 else { avvis(Self.forKortBeskjed); return }
        guard Ordlister.gjett.contains(skriver) else { avvis(Self.ikkeIListaBeskjed(skriver.uppercased())); return }
        t.gjetninger.append(skriver)
        skriver = ""
        if t.ferdig { t.vunnetPaRad = t.vunnet ? t.vunnetPaRad + 1 : 0 }
        vist = t.gjetninger.count
    }

    private static let forKortBeskjed = "For kort – ordet har fem bokstaver"
    private static func ikkeIListaBeskjed(_ ord: String) -> String { "Finner ikke «\(ord)» i ordlista" }

    private func avvis(_ tekst: String) {
        withAnimation(.default) { rist += 1 }
        withAnimation { beskjed = tekst }
    }

    private func nyttOrd() {
        let l = Ordlister.svar
        var ny = l.randomElement() ?? t.ord
        while ny == t.ord { ny = l.randomElement() ?? ny }
        withAnimation {
            t = OrdetTilstand(ord: ny, dag: PausespillDag.iso, dagens: false, vunnetPaRad: t.vunnetPaRad)
            vist = 0
            skriver = ""
            beskjed = nil
        }
    }
}

/// Raden rister sidelengs når ordet ikke godtas.
struct Rist: GeometryEffect {
    var antall: CGFloat
    var animatableData: CGFloat {
        get { antall }
        set { antall = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(antall * .pi * 4), y: 0))
    }
}
