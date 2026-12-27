import SwiftUI
import Felles

// Deler av skjermen som også Gjøreliste-flisa i Hjem bruker (flyttet ordrett fra Views.swift, 27.12.2026).
// Endres noe her, endres det begge steder.

struct HeroView: View {
    @EnvironmentObject var store: Store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var big: CGFloat = 72
    @State private var gain = 0
    @State private var showGain = false
    /// Tallet som vises mens det teller opp etter «siden sist» (nil = det ekte tallet)
    @State private var visTall: Int?
    @State private var visBeste = false
    @Environment(\.dynamicTypeSize) private var skrift

    var body: some View {
        let st = store.todayStats()
        let goal = store.goal
        let ms = store.malStatus()
        let reached = ms.nadd
        Group {
            if reached {
                reachedCard(st)
            } else if store.settings.topp == "strekning" {
                strekning(st, goal: goal, ms: ms)
            } else {
                tavle(st, goal: goal, ms: ms)
            }
        }
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.3), value: st.p)
        .sensoryFeedback(.success, trigger: reached) { old, new in !old && new }
        .onChange(of: st.p) { old, new in
            guard new > old, Date().timeIntervalSince(store.lastAction) < 3 else { return }
            gain = new - old
            withAnimation(reduceMotion ? nil : .spring(duration: 0.35, bounce: 0.5)) { showGain = true }
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                withAnimation(.easeOut(duration: 0.4)) { showGain = false }
            }
        }
        .onChange(of: store.sidenSist) { _, s in tellOpp(s) }
        .onAppear { tellOpp(store.sidenSist) }
        .accessibilityElement(children: .combine)
    }

    /// Siden sist (skisse B): tallet starter der det sto da Tor gikk, og teller opp til det det er nå
    private func tellOpp(_ s: SidenSist?) {
        guard let s, s.ny, s.pluss > 0, !reduceMotion, visTall == nil else { return }
        visTall = s.fra
        Task {
            try? await Task.sleep(for: .seconds(0.5))
            withAnimation(.spring(duration: 1.1, bounce: 0.2)) { visTall = nil }
        }
    }

    // MARK: A · Poengtavla

    private func tavle(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        // Ingen hilsen øverst (Tor 19.12.2026). Ukas beste vises når du trykker på tallet (skisse A).
        VStack(alignment: .leading, spacing: 10) {
            tallRad(spacing: 12) {
                Button { if store.weekBest() > 0 { visBeste = true } } label: { bigNumber(st.p) }
                    .buttonStyle(.plain)
                    .popover(isPresented: $visBeste) {
                        Label("Ukas beste \(store.weekBest())", systemImage: "trophy.fill")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .presentationCompactAdaptation(.popover)
                    }
                    .accessibilityHint("Viser ukas beste")
            } tekst: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("poeng i dag").font(.headline)
                    // «5 av 23 oppgaver» – forklarer stripa og erstatter brikken «5 gjort» (Tor 19.12.2026)
                    Text(store.aktiv(.dagsmal) ? "\(ms.verdi) av \(ms.mal) oppgaver" : ms.tekst)
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            sidenSistLinje()
            bar(value: stripe(Double(ms.verdi) / Double(max(1, ms.mal)), p: st.p))
            chips(st)
        }
        .padding(.vertical, 4)
    }

    // MARK: B · Dagens strekning

    private func strekning(_ st: (n: Int, p: Int), goal: Int, ms: (verdi: Int, mal: Int, tekst: String, nadd: Bool)) -> some View {
        let frac = min(1, Double(ms.verdi) / Double(max(1, ms.mal)))
        let dagsmal = store.aktiv(.dagsmal)
        let next = ((st.p / 25) + 1) * 25
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(st.n) gjort").font(.subheadline).foregroundStyle(.secondary)
            tallRad(spacing: 10) {
                bigNumber(st.p)
            } tekst: {
                Group {
                    if dagsmal {
                        // Får ikke hele teksten plass ved tallet, deles den ved prikken – før ble den «poeng · 8 a…»
                        ViewThatFits(in: .horizontal) {
                            Text("poeng · \(ms.verdi) av \(ms.mal) unna").fixedSize()
                            VStack(alignment: .leading, spacing: 0) {
                                Text("poeng")
                                Text("\(ms.verdi) av \(ms.mal) unna").fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    } else {
                        Text("av \(goal)")
                    }
                }
                .font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            }
            sidenSistLinje()
            TrackView(fraction: stripe(frac, p: st.p))
                .frame(height: 54)
                .accessibilityHidden(true)
            Text(dagsmal ? "\(ms.tekst)." : (next >= goal ? "\(goal - st.p) poeng igjen til målet." : "Neste stasjon om \(next - st.p) poeng."))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    /// Tallet, teksten ved siden av og Hjemme-ringen (begge variantene). Med de største skriftene står teksten under
    /// tallet: ved siden av ble hvert ord brutt midt i.
    private func tallRad(spacing: CGFloat, @ViewBuilder _ tall: () -> some View, @ViewBuilder tekst: () -> some View) -> some View {
        let t = tall(), x = tekst()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                HStack(alignment: .lastTextBaseline, spacing: spacing) {
                    t
                    if !skrift.isAccessibilitySize { x }
                }
                .overlay(alignment: .topTrailing) { gainBadge }
                Spacer(minLength: 8)
                HjemmeRing()
            }
            if skrift.isAccessibilitySize { x.fixedSize(horizontal: false, vertical: true) }
        }
    }

    // MARK: Målet nådd (begge variantene)

    private func reachedCard(_ st: (n: Int, p: Int)) -> some View {
        // Dager på rad og ukerekord er tatt ut; i stedet gjøremål og andre ting (Tor 16.12.2026)
        let extra: [String] = [store.gjortLinje(st, on: store.today)]
        return HStack(alignment: .bottom, spacing: 10) {
        VStack(alignment: .leading, spacing: 4) {
            Text("Dagsmålet er nådd!").font(.headline).opacity(0.9)
            bigNumber(st.p, color: .white)
            sidenSistLinje(farge: .white)
            Text(extra.joined(separator: " · ")).font(.subheadline.weight(.medium)).opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
            // Rådet skal kunne leses helt ut: brytes, aldri kuttet
            Text(store.ajourLinje())
                .font(.footnote).opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
            // Ringen har egen plass, så ajour-teksten brytes før den (feiljakt gjoreliste-dagsmal-tekst-under-hjemme-ring)
            Spacer(minLength: 0)
            HjemmeRing(farge: .white)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(accentFyll.gradient, in: .rect(cornerRadius: 26))
        .overlay(alignment: .topTrailing) { Confetti().allowsHitTesting(false).accessibilityHidden(true) }
        .overlay(alignment: .topTrailing) { gainBadge.foregroundStyle(.white).padding(14) }
    }

    // MARK: Deler

    /// «+214 fra Regnskap, Fiken og Brev mens du var borte» – bare når det er nytt
    @ViewBuilder private func sidenSistLinje(farge: Color = .green) -> some View {
        if let s = store.sidenSist, s.ny, s.dag == store.today {
            Label(s.tekst, systemImage: "sparkles")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(farge)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
        }
    }

    private func bigNumber(_ p: Int, color: Color = accent) -> some View {
        let vis = visTall ?? p
        return Text("\(vis)")
            .font(.system(size: big, weight: .heavy, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(color)
            .contentTransition(.numericText(value: Double(vis)))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            // Bare bredden får krympe tallet – aldri at linja «fra Regnskap …» tar høyden (Tor: like stort hele tiden)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var gainBadge: some View {
        if showGain {
            Text("+\(gain)")
                .font(.title2.weight(.heavy))
                .foregroundStyle(.green)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity),
                                                                    removal: .move(edge: .top).combined(with: .opacity)))
                .accessibilityHidden(true)
        }
    }

    /// Stripa følger tallet mens det teller opp (Tor 7.12.2026: «animasjon som viser den grønne linja gå opp også»)
    private func stripe(_ v: Double, p: Int) -> Double {
        guard let vt = visTall, p > 0 else { return v }
        return v * Double(vt) / Double(p)
    }

    private func bar(value: Double) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(accent.opacity(0.14))
                Capsule().fill(accent.gradient).frame(width: max(10, g.size.width * min(1, value)))
            }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }

    private func chips(_ st: (n: Int, p: Int)) -> some View {
        // Én lav linje som alltid får plass – aldri sideveis rulling (Tor 19.12.2026). Er det for trangt, kortes
        // tekstene; ukas beste er tatt ut av raden og vises når du trykker på tallet.
        // Ajour regnes én gang, ikke én gang per utgave av raden (feiljakt 20.12.2026)
        let ajour: (tekst: String, trend: Int?)? = store.aktiv(.ajour) ? (store.ajourTekst(), store.ajourTrend()) : nil
        let andre = store.andreTing(on: store.today)   // én gang, ikke én per utgave av raden (gk-gjoreliste-1-07)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chipItems(st, kort: 0, ajour: ajour, andre: andre) }
            HStack(spacing: 6) { chipItems(st, kort: 1, ajour: ajour, andre: andre) }
            HStack(spacing: 5) { chipItems(st, kort: 2, ajour: ajour, andre: andre) }
            // Stor skrift: får ikke de korteste tekstene plass, får brikkene tak på skriftstørrelsen. Før ble raden
            // bredere enn skjermen, og hele toppen ble kuttet i begge ender
            HStack(spacing: 5) { chipItems(st, kort: 1, ajour: ajour, andre: andre) }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
            HStack(spacing: 5) { chipItems(st, kort: 2, ajour: ajour, andre: andre) }.dynamicTypeSize(...DynamicTypeSize.xxLarge)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func chipItems(_ st: (n: Int, p: Int), kort: Int, ajour: (tekst: String, trend: Int?)?,
                                        andre: (antall: Int, rader: Int)) -> some View {
        // Dager på rad er tatt ut; «andre ting» fra de andre appene står ved siden av gjøremålene (Tor 16.12.2026)
        // «X gjort» er flyttet opp til linja ved tallet («5 av 23 oppgaver», Tor 19.12.2026)
        if !store.aktiv(.dagsmal) {
            Chip(symbol: "checkmark.circle.fill", tint: accent, text: kort == 2 ? "\(max(0, st.n - andre.rader))" : "\(max(0, st.n - andre.rader)) gjort")
                .accessibilityLabel("\(max(0, st.n - andre.rader)) gjøremål gjort")
        }
        if andre.antall > 0 {
            Chip(symbol: "checkmark.circle.fill", tint: .green, text: kort < 2 ? "+\(andre.antall) andre" : "+\(andre.antall)")
                .accessibilityLabel("\(andre.antall) andre ting gjort")
        }
        if let ajour {
            let trend = ajour.trend
            Chip(symbol: "target", tint: .teal, text: kort < 2 ? ajour.tekst : ajour.tekst.replacingOccurrences(of: "Ajour: ", with: "").replacingOccurrences(of: "Ajour ", with: ""),
                 pil: trend.map { $0 < 0 ? "arrow.down" : ($0 > 0 ? "arrow.up" : "arrow.right") }, pilFarge: (trend ?? 0) < 0 ? accent : .secondary)
                .accessibilityLabel(ajour.tekst + (trend.map { $0 < 0 ? ", du tar innpå" : ($0 > 0 ? ", flytter seg lenger fram" : ", uendret") } ?? ""))
        }
        // Er det trangt, forsvinner «Siden sist» heller enn å bli et kryptisk «+80» (Tor 19.12.2026)
        if kort == 0, let s = store.sidenSist, !s.ny, s.dag == store.today, s.pluss > 0 {
            Chip(symbol: "sparkles", tint: .green, text: "Siden sist +\(s.pluss)")
                .accessibilityLabel("Siden sist: \(s.tekst)")
        }
    }

}

struct UndoBanner: View {
    @EnvironmentObject var store: Store
    let item: UndoItem

    var body: some View {
        // Liten boble nederst, som «Angre» i e-postappene.
        HStack(spacing: 12) {
            Text(item.text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
            Button("Angre") { Task { await store.undo(item) } }
                .font(.subheadline.bold())
                .frame(minHeight: 44)
        }
        .padding(.horizontal, 18)
        // Rundet rektangel: én linje ser ut som før, lange titler går ikke ut i hjørnene
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .id(item.id)
    }
}

/// Stegene i alle kjedene i en gruppe, og «Hele kjeden gjort» / «Gjør alle» under. To oppsett Tor velger mellom i
/// Innstillinger (19.12.2026): vannrett = én rad med like knapper uten rulling, loddrett = en smal kolonne med én rad
/// per steg. Rutenettet fra tidligere samme dag regnet feil i menyen (én smal kolonne, tom plass) og er borte.
struct ChainMeny: View {
    @EnvironmentObject var store: Store
    let chains: [Chain]
    let loddrett: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if loddrett {
                VStack(spacing: 6) {
                    ForEach(chains, id: \.id) { c in
                        let run = store.displayRun(c)
                        ForEach(c.steps, id: \.id) { s in StepRad(step: s, kind: store.stepKind(s.id, run: run)) }
                    }
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(chains, id: \.id) { c in
                        let run = store.displayRun(c)
                        ForEach(c.steps, id: \.id) { s in StepChip(step: s, kind: store.stepKind(s.id, run: run)).frame(width: 76) }
                    }
                }
            }
            ForEach(chains.filter { $0.bonus > 0 }, id: \.id) { c in
                let tekst = chains.count > 1 ? c.steps.map(\.title).joined(separator: " og ") : "alle \(c.steps.count)"
                if store.bonusEarned(c, run: store.displayRun(c)) {
                    Label(chains.count > 1 ? "\(tekst): +\(c.bonus) bonus" : "Hele kjeden gjort: +\(c.bonus) bonus", systemImage: "star.fill")
                        .font(.caption.weight(.bold)).foregroundStyle(.green)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Gjør \(tekst) for +\(c.bonus) bonus")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Ett steg som en lav rad: symbol, navn og poeng (loddrett meny).
struct StepRad: View {
    @EnvironmentObject var store: Store
    let step: ChainStep
    let kind: String?
    var body: some View {
        let mine = kind == "done" || kind == "clean"
        Button { Task { await store.logStep(step.id) } } label: {
            HStack(spacing: 10) {
                Image(systemName: kind == nil ? step.symbol : (mine ? "checkmark.circle.fill" : "minus.circle"))
                    .font(.body).frame(width: 24)
                Text(step.title).font(.subheadline.weight(.semibold))
                Spacer(minLength: 12)
                Text(kind == nil ? "+\(store.stepPoints(step))" : (mine ? "gjort" : (kind == "elisabeth" ? "Elisabeth" : "ikke aktuelt")))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(mine ? Color.green : Color.secondary)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .foregroundStyle(kind == nil ? accent : (mine ? Color.green : Color.secondary))
            .background(RoundedRectangle(cornerRadius: 12).fill(mine ? Color.green.opacity(0.15) : accent.opacity(0.08)))
            .contentShape(.rect)
            .animation(.default, value: kind)
        }
        .buttonStyle(.plain)
    }
}

struct StepChip: View {
    @EnvironmentObject var store: Store
    let step: ChainStep
    let kind: String?
    /// Fyller hele ruta i rutenettet, så alle knappene er like brede (Tor 19.12.2026)
    var fyll = false

    var body: some View {
        let mine = kind == "done" || kind == "clean"
        Button {
            Task { await store.logStep(step.id) }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: kind == nil ? step.symbol : (mine ? "checkmark.circle.fill" : "minus.circle"))
                    .font(.title3)
                // Stegtittelen kuttes aldri – går over flere linjer (designgjennomgang 20.12.2026)
                Text(step.title).font(.caption.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(kind == nil ? "+\(store.stepPoints(step))" : (mine ? "gjort" : (kind == "elisabeth" ? "Elisabeth" : "ikke aktuelt")))
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(mine ? Color.green : Color.secondary)
            }
            .frame(minWidth: 72, maxWidth: fyll ? .infinity : nil, minHeight: 64)
            .padding(.horizontal, 4)
            .foregroundStyle(kind == nil ? accent : (mine ? Color.green : Color.secondary))
            .background(RoundedRectangle(cornerRadius: 12).fill(mine ? Color.green.opacity(0.15) : accent.opacity(0.08)))
            .animation(.default, value: kind)
        }
        .buttonStyle(.plain)
        // Ikke låst etter ett trykk (Tor 14.12.2026): trykk igjen på et steg som er gjort, starter en ny runde,
        // så alt gjort i løpet av dagen kan hurtigregistreres. Ingen sperre – hvert trykk teller (Tor 15.12.2026).
    }
}

private struct Chip: View {
    let symbol: String
    let tint: Color
    let text: String
    /// Liten pil etter teksten (Ajour: ned = du tar innpå, opp = datoen flytter seg fram – grå, aldri rød)
    var pil: String? = nil
    var pilFarge: Color = .secondary
    var body: some View {
        Label {
            HStack(spacing: 2) {
                Text(text).fixedSize()
                if let pil { Image(systemName: pil).font(.caption.weight(.bold)).foregroundStyle(pilFarge) }
            }
        } icon: { Image(systemName: symbol).foregroundStyle(tint) }
            .labelStyle(TettLabel())
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemGroupedBackground), in: .capsule)
    }
}

/// B: toget kjører mot dagsmålet, med en stasjon for hver 25. del.
private struct TrackView: View {
    let fraction: Double
    private let stations: [Double] = [0, 0.25, 0.5, 0.75, 1]
    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 16
            let y: CGFloat = 32
            ZStack(alignment: .topLeading) {
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w, y: y)) }
                    .stroke(Color(.systemGray3), style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [8, 4]))
                Path { p in p.move(to: CGPoint(x: 8, y: y)); p.addLine(to: CGPoint(x: 8 + w * fraction, y: y)) }
                    .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                ForEach(stations, id: \.self) { s in
                    let on = fraction >= s
                    Circle()
                        .fill(on ? accent : Color(.systemBackground))
                        .strokeBorder(on ? accent : Color(.systemGray3), lineWidth: 3)
                        .frame(width: 16, height: 16)
                        .position(x: 8 + w * s, y: y)
                    if s > 0 {
                        Text(s == 1 ? "Mål" : "\(Int(s * 100))")
                            .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                            // Siste stasjon står helt til høyre: teksten slutter ved kanten i stedet for å stikke ut
                            .frame(width: s == 1 ? g.size.width : nil, alignment: .trailing)
                            .position(x: s == 1 ? g.size.width / 2 : 8 + w * s, y: y + 18)
                    }
                }
                Image(systemName: "train.side.front.car")
                    .font(.title2)
                    .foregroundStyle(accent)
                    .position(x: 8 + w * fraction, y: y - 18)
            }
        }
    }
}

/// Litt konfetti i hjørnet når dagsmålet er nådd. Står stille (ingen animasjon), så den passer også med «Reduser bevegelse».
private struct Confetti: View {
    private let bits: [(x: CGFloat, y: CGFloat, r: Double, c: Color)] = [
        (-30, 14, 20, .yellow), (-80, 28, -30, .orange), (-130, 10, 50, .cyan),
        (-50, 52, -10, .pink), (-110, 60, 70, .white), (-170, 34, -60, .green),
    ]
    var body: some View {
        ZStack(alignment: .topTrailing) {
            ForEach(bits.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 2)
                    .fill(bits[i].c)
                    .frame(width: 7, height: 12)
                    .rotationEffect(.degrees(bits[i].r))
                    .offset(x: bits[i].x, y: bits[i].y)
            }
        }
        .frame(width: 200, height: 80, alignment: .topTrailing)
    }
}
