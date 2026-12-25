// Sudoku (Pausespill, Tor 21.12.2026). Lett eller middels. Trykk en rute, så et tall. «Notater» skriver små tall.
// Tall som kolliderer, markeres oransje (aldri rødt). Brettet lages på enheten og har alltid bare én løsning.
import Felles
import Foundation
import SwiftUI

struct SudokuTilstand: Codable, Equatable {
    var losning: [Int]
    var start: [Int]          // 0 = tom
    var tall: [Int]           // det Tor har fylt inn (startene inkludert)
    var notater: [[Int]]
    var niva: Int             // 0 lett, 1 middels
    var tid: Int = 0          // sekunder brukt (bare mens spillet er åpent)
    var ferdig: Bool { tall == losning && !losning.isEmpty }
    var paabegynt: Bool { tall != start && !ferdig }
    static let tomt = SudokuTilstand(losning: [], start: Array(repeating: 0, count: 81), tall: Array(repeating: 0, count: 81),
                                     notater: Array(repeating: [], count: 81), niva: 0)
}

enum SudokuLager {
    static func lag(niva: Int) -> SudokuTilstand {
        var g = SystemRandomNumberGenerator()
        var brett = Array(repeating: 0, count: 81)
        _ = fyll(&brett, &g)
        let losning = brett
        var celler = Array(0..<81).shuffled(using: &g)
        let mal = niva == 0 ? 38 : 30   // antall tall som står igjen
        var igjen = 81
        while let c = celler.popLast(), igjen > mal {
            let gammel = brett[c]
            brett[c] = 0
            var kopi = brett
            if antallLosninger(&kopi, grense: 2) != 1 { brett[c] = gammel } else { igjen -= 1 }
        }
        return SudokuTilstand(losning: losning, start: brett, tall: brett, notater: Array(repeating: [], count: 81), niva: niva)
    }

    static func lovlig(_ b: [Int], _ i: Int, _ v: Int) -> Bool {
        let r = i / 9, k = i % 9, br = r / 3 * 3, bk = k / 3 * 3
        for j in 0..<9 {
            if b[r * 9 + j] == v || b[j * 9 + k] == v { return false }
            if b[(br + j / 3) * 9 + bk + j % 3] == v { return false }
        }
        return true
    }

    private static func fyll<G: RandomNumberGenerator>(_ b: inout [Int], _ g: inout G) -> Bool {
        guard let i = b.firstIndex(of: 0) else { return true }
        for v in Array(1...9).shuffled(using: &g) where lovlig(b, i, v) {
            b[i] = v
            if fyll(&b, &g) { return true }
            b[i] = 0
        }
        return false
    }

    private static func antallLosninger(_ b: inout [Int], grense: Int) -> Int {
        // Ruten med færrest muligheter først – raskt nok for 9×9
        var best = -1, bestValg: [Int] = []
        for i in 0..<81 where b[i] == 0 {
            let valg = (1...9).filter { lovlig(b, i, $0) }
            if valg.isEmpty { return 0 }
            if best < 0 || valg.count < bestValg.count { best = i; bestValg = valg; if valg.count == 1 { break } }
        }
        if best < 0 { return 1 }
        var n = 0
        for v in bestValg {
            b[best] = v
            n += antallLosninger(&b, grense: grense - n)
            b[best] = 0
            if n >= grense { break }
        }
        return n
    }
}

struct SudokuView: View {
    @Environment(\.pausespillFarge) private var farge
    // Brettet lages ikke på hovedtråden ved hver init: står ingenting lagret, lages det i bakgrunnen (gjennomgang 21.12.2026)
    @State private var t: SudokuTilstand = PausespillLager.les("sudoku", SudokuTilstand.self) ?? .tomt
    @State private var forrige: SudokuTilstand?   // brettet før «nytt brett» – kan angres
    @State private var valgt: Int?
    @State private var notatModus = false
    @State private var lager = false
    @FocusState private var fokus: Bool
    @Environment(\.colorScheme) private var modus
    @ScaledMetric private var knappHoyde: CGFloat = 22
    #if os(macOS)
    private static let minsteNotat: CGFloat = 12
    #else
    private static let minsteNotat: CGFloat = 0
    #endif

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Picker("Nivå", selection: Binding(get: { t.niva }, set: { nytt($0) })) {
                    Text("Lett").tag(0)
                    Text("Middels").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 220)
                Spacer()
                SudokuKlokke(brett: t.start, start: t.tid, stopp: t.ferdig || t.losning.isEmpty) { t.tid = $0 }
            }
            brett
                .opacity(lager ? 0.3 : 1)
            if t.ferdig {
                PausespillFeiring(tekst: "Løst på \(tidTekst)")
                Button { nytt(t.niva) } label: { KnappEtikett(tekst: "Nytt brett", symbol: "arrow.clockwise", hoyde: knappHoyde) }
                    .buttonStyle(.borderedProminent)
            } else {
                tallknapper
            }
            Spacer(minLength: 0)
        }
        .padding()
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .modifier(PausespillRulling())
        .pausespillAngre("Angre nytt brett", $forrige) { gammelt in t = gammelt; valgt = nil }
        .focusable()
        .focused($fokus)
        .focusEffectDisabled()
        .onKeyPress(phases: .down) { tast($0) }
        .onAppear {
            fokus = true
            if Skjermtest.navn == "sudoku-midt" { valgt = 40 }
            if Skjermtest.navn == "sudoku-notatmodus" { valgt = 40; notatModus = true }
        }
        .task {
            if Skjermtest.navn == "sudoku-angre" { await Skjermtest.vent(2); nytt(1) }
            if Skjermtest.navn == "sudoku-notatfylt" { await Skjermtest.vent(1); valgt = (0..<81).first { t.start[$0] == 0 && t.tall[$0] != 0 }; notatModus = true; await Skjermtest.vent(0.5); sett(3) }
        }
        .pausespillLagres("sudoku", $t)
        .sensoryFeedback(.success, trigger: t.ferdig)
        .task { if t.losning.isEmpty { nytt(0) } }
    }

    private var tidTekst: String { String(format: "%d:%02d", t.tid / 60, t.tid % 60) }

    private var brett: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height) / 9
            ZStack(alignment: .topLeading) {
                ForEach(0..<81, id: \.self) { i in
                    celle(i, s).frame(width: s, height: s).offset(x: CGFloat(i % 9) * s, y: CGFloat(i / 9) * s)
                }
                Path { p in
                    for n in 0...9 {
                        let x = CGFloat(n) * s
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s * 9))
                        p.move(to: CGPoint(x: 0, y: x)); p.addLine(to: CGPoint(x: s * 9, y: x))
                    }
                }
                .stroke(Color.gray.opacity(0.35), lineWidth: 0.5)
                Path { p in
                    for n in stride(from: 0, through: 9, by: 3) {
                        let x = CGFloat(n) * s
                        p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: s * 9))
                        p.move(to: CGPoint(x: 0, y: x)); p.addLine(to: CGPoint(x: s * 9, y: x))
                    }
                }
                .stroke(Color.primary.opacity(0.7), lineWidth: 1.5)
            }
            .frame(width: s * 9, height: s * 9)
            .frame(maxWidth: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func celle(_ i: Int, _ s: CGFloat) -> some View {
        let v = t.tall[i], fast = t.start[i] != 0
        let samme = valgt.map { t.tall[$0] != 0 && t.tall[$0] == v } ?? false
        let iLinje = valgt.map { $0 / 9 == i / 9 || $0 % 9 == i % 9 || ($0 / 27 == i / 27 && $0 % 9 / 3 == i % 9 / 3) } ?? false
        let kollisjon = v != 0 && !fast && kolliderer(i)
        return Button { valgt = i } label: {
            ZStack {
                Rectangle().fill(valgt == i ? farge.opacity(0.35) : samme ? farge.opacity(0.22) : iLinje ? farge.opacity(0.08) : Color.clear)
                if v != 0 {
                    Text("\(v)")
                        .font(.system(size: s * 0.55, weight: fast ? .semibold : .regular, design: .rounded))
                        .foregroundStyle(kollisjon ? AnyShapeStyle(Color.orange) : fast ? AnyShapeStyle(Color.primary) : AnyShapeStyle(pausespillTekstfarge(farge, modus)))
                        .transition(.scale.combined(with: .opacity))
                } else if !t.notater[i].isEmpty {
                    Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                        ForEach(0..<3, id: \.self) { r in
                            GridRow {
                                ForEach(1...3, id: \.self) { k in
                                    let n = r * 3 + k
                                    Text(t.notater[i].contains(n) ? "\(n)" : " ")
                                        .font(.system(size: max(Self.minsteNotat, s * 0.22))).foregroundStyle(.secondary)
                                        .frame(width: s / 3.3, height: s / 3.3)
                                }
                            }
                        }
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(duration: 0.25), value: v)
    }

    private func kolliderer(_ i: Int) -> Bool {
        var b = t.tall; let v = b[i]; b[i] = 0
        return !SudokuLager.lovlig(b, i, v)
    }

    private var tallknapper: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(1...9, id: \.self) { n in
                    let brukt = t.tall.filter { $0 == n }.count
                    Button { sett(n) } label: {
                        Text("\(n)")
                            .font(.system(size: 22, weight: .medium, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(Color.gray.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .opacity(brukt >= 9 ? 0.3 : 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) { notatKnapp; viskKnapp; nyttKnapp }
                VStack(spacing: 8) { HStack(spacing: 6) { notatKnapp; viskKnapp }; nyttKnapp }
                VStack(spacing: 8) { notatKnapp; viskKnapp; nyttKnapp }
            }
        }
    }

    private var notatKnapp: some View {
        Button { notatModus.toggle() } label: {
            KnappEtikett(tekst: "Notater", symbol: notatModus ? "pencil.circle.fill" : "pencil.circle", hoyde: knappHoyde)
        }
        .buttonStyle(.bordered)
        .tint(notatModus ? pausespillTekstfarge(farge, modus) : Color.primary)
    }

    private var viskKnapp: some View {
        Button { sett(0) } label: { KnappEtikett(tekst: "Visk ut", symbol: "eraser", hoyde: knappHoyde) }
            .buttonStyle(.bordered).tint(.primary)
    }

    /// Nytt brett på samme nivå, også før det gamle er løst (det kan angres)
    private var nyttKnapp: some View {
        Button { nytt(t.niva) } label: { KnappEtikett(tekst: "Nytt", symbol: "arrow.clockwise", hoyde: knappHoyde) }
            .buttonStyle(.bordered).tint(.primary)
            .disabled(lager)
    }

    private func sett(_ n: Int) {
        guard let i = valgt, t.start[i] == 0, !t.ferdig else { return }
        if notatModus && n != 0 {
            // I en utfylt rute bytter notatet ut tallet, ellers ble det lagret usynlig bak det
            if t.tall[i] != 0 { withAnimation { t.tall[i] = 0; t.notater[i] = [n] }; return }
            if t.notater[i].contains(n) { t.notater[i].removeAll { $0 == n } } else { t.notater[i].append(n) }
            return
        }
        if n == 0 && t.tall[i] == 0 { withAnimation { t.notater[i] = [] }; return }   // «Visk ut» i tom rute tar notatene
        withAnimation { t.tall[i] = n }
        if n != 0 {
            t.notater[i] = []
            // Tallet stryker seg selv fra notatene i samme rad, kolonne og boks
            for j in 0..<81 where j / 9 == i / 9 || j % 9 == i % 9 || (j / 27 == i / 27 && j % 9 / 3 == i % 9 / 3) {
                t.notater[j].removeAll { $0 == n }
            }
        }
    }

    private func tast(_ k: KeyPress) -> KeyPress.Result {
        if let n = Int(k.characters), (1...9).contains(n) { sett(n); return .handled }
        if k.key == .delete || k.key == .deleteForward || k.characters == "0" { sett(0); return .handled }
        let i = valgt ?? 40
        switch k.key {
        case .upArrow: valgt = i >= 9 ? i - 9 : i
        case .downArrow: valgt = i < 72 ? i + 9 : i
        case .leftArrow: valgt = i % 9 > 0 ? i - 1 : i
        case .rightArrow: valgt = i % 9 < 8 ? i + 1 : i
        default: return .ignored
        }
        return .handled
    }

    private func nytt(_ niva: Int) {
        let gammelt = t.paabegynt ? t : nil
        lager = true
        Task.detached(priority: .userInitiated) {
            let ny = SudokuLager.lag(niva: niva)
            await MainActor.run {
                withAnimation { t = ny; valgt = nil; lager = false; forrige = gammelt }
            }
        }
    }
}

/// Klokka har egen tilstand, så bare teksten tegnes på nytt hvert sekund – ikke de 81 rutene, og spillet lagres ikke
/// hvert sekund (gjennomgang 21.12.2026). Tiden skrives tilbake hvert 15. sekund, når spillet er løst og når det lukkes.
private struct SudokuKlokke: View {
    let brett: [Int]
    let start: Int
    let stopp: Bool
    let lagre: (Int) -> Void
    @State private var sek: Int?

    var body: some View {
        let s = sek ?? start
        Text(String(format: "%d:%02d", s / 60, s % 60)).font(.spillTekst.monospacedDigit()).foregroundStyle(.secondary)
            .onChange(of: start) { _, ny in sek = ny }
            // Nytt brett før første lagring av tiden (15 s): starttallet er 0 begge gangene, så klokka gikk videre
            .onChange(of: brett) { _, _ in sek = start }
            .onChange(of: stopp) { _, ferdig in if ferdig, let sek { lagre(sek) } }
            .onDisappear { if let sek { lagre(sek) } }
            .task(id: stopp) {
                guard !stopp else { return }
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    if Task.isCancelled || stopp { break }
                    let ny = (sek ?? start) + 1
                    sek = ny
                    if ny % 15 == 0 { lagre(ny) }
                }
            }
    }
}
