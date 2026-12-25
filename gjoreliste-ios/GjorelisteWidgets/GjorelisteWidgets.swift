import WidgetKit
import SwiftUI
import AppIntents

private let accent = Color(UIColor { $0.userInterfaceStyle == .dark
    ? UIColor(red: 0.18, green: 0.59, blue: 0.45, alpha: 1) : UIColor(red: 0.12, green: 0.42, blue: 0.33, alpha: 1) })
/// Bunnen bak hvit tekst: den mørke grønne også i mørk modus
private let accentFyll = Color(red: 0.12, green: 0.42, blue: 0.33)
private let accentLight = Color(red: 0.18, green: 0.59, blue: 0.45)

// MARK: - Tidslinje

struct Entry: TimelineEntry {
    let date: Date
    let snap: WidgetSnapshot
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snap: .preview) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        let s = current()
        completion(Entry(date: .now, snap: (context.isPreview && s.items.isEmpty) ? .preview : s.visible(at: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        // Kalenderdag, ikke 24 timer: natta klokka stilles tilbake, er dagen 25 timer (kontroll 22.12.2026)
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: .now)) ?? .now.addingTimeInterval(86_400)
        let next = min(midnight, Date().addingTimeInterval(3_600))
        let s = current()
        // Ny oppføring hver gang en oppgave med klokkeslett skal dukke opp.
        let times = Set(s.items.compactMap { $0.appears(on: .now) }.filter { $0 > .now && $0 < next })
        let dates = [Date.now] + times.sorted()
        let entries = dates.map { Entry(date: $0, snap: s.visible(at: $0)) }
        completion(Timeline(entries: entries, policy: .after(next)))
    }

    /// Poengene gjelder bare den dagen appen skrev dem.
    private func current() -> WidgetSnapshot {
        var s = Shared.loadSnapshot()
        if s.day != ShortDate.today {
            s.points = 0
            s.doneToday = 0
            if s.lukket != nil { s.lukket = 0 }
            s.urgentLeft = s.items.filter(\.urgent).count
        }
        return s
    }
}

private func taskURL(_ id: String) -> URL { URL(string: "gjoreliste://task/\(id)")! }
private let appURL = URL(string: "gjoreliste://open")!

// MARK: - Byggeklosser

struct CheckButton: View {
    let item: WidgetItem
    var size: CGFloat = 20
    /// Bonus etter dagsmålet (Tor 17.12.2026, skisse A): stiplet grønn sirkel – valgfritt, ikke «må»
    var bonus = false
    var body: some View {
        Button(intent: CompleteTaskIntent(taskId: item.id)) {
            Image(systemName: bonus ? "circle.dashed" : "circle")
                .font(.system(size: size, weight: .regular))
                .foregroundStyle(bonus ? accentLight : (item.star ? Color.green : accentLight))   // «viktig» er grønn, som i appen (gk-gjoreliste-2-16)
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle())
        .accessibilityLabel("Merk «\(item.t)» som gjort")
    }
}

// Dagsmålet slik appen viser det (Tor 9.12.2026: widgeten viste 42 poeng igjen mens appen viste 14 oppgaver).
extension WidgetSnapshot {
    var malVerdi: Int { mal != nil ? (lukket ?? 0) : points }
    var malMal: Int { mal ?? goal }
    var malNadd: Bool { malVerdi >= malMal }
    var malTekst: String {
        if malNadd { return "dagsmålet nådd!" }
        return mal != nil ? "\(malMal - malVerdi) igjen til målet" : "\(malMal - malVerdi) poeng til målet"
    }

    /// Aldri ellipser (Tor 17.12.2026): titlene brytes over flere linjer i stedet for å kuttes,
    /// så widgeten viser bare så mange oppgaver som får plass med hele titlene.
    /// `tegn` = omtrent hvor mange tegn som får plass på én linje, `linjer` = linjene widgeten har til lista,
    /// `ekstra` = linjer hver oppgave bruker i tillegg til tittelen (den grå linja under).
    func fårPlass(tegn: Int, linjer: Int, ekstra: Int = 0, maks: Int) -> [WidgetItem] {
        var brukt = 0
        var ut: [WidgetItem] = []
        for item in items.prefix(maks) {
            let l = max(1, Int((Double(item.t.count) / Double(tegn)).rounded(.up))) + ekstra
            if brukt + l > linjer && !ut.isEmpty { break }
            brukt += l
            ut.append(item)
        }
        return ut
    }
}

private extension View {
    /// Hele tittelen, unntatt når den alene er høyere enn widgeten: da mindre skrift og et tak på linjene, så tallet
    /// og resten blir stående (widgeter kan korte titler, Tor 12.12.2026)
    @ViewBuilder func kortetHvisForLang(_ forLang: Bool, linjer: Int) -> some View {
        if forLang { lineLimit(linjer).minimumScaleFactor(0.75) }
        else { fixedSize(horizontal: false, vertical: true) }
    }
}

struct TaskLine: View {
    let item: WidgetItem
    var showMeta = true
    /// Settes bare når tittelen alene er høyere enn widgeten
    var maksLinjer: Int? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            CheckButton(item: item, size: 18)
            Link(destination: taskURL(item.id)) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.t)
                        .font(.subheadline)
                        .kortetHvisForLang(maksLinjer != nil, linjer: maksLinjer ?? 1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showMeta {
                        HStack(spacing: 6) {
                            Text(item.dueLabel)
                                .foregroundStyle(Color.secondary)   // ingen rødt i Gjøreliste (DESIGN.md; gjennomgangen 7.12.2026)
                            if item.minutes > 0 { Text("\(item.minutes) min") }
                            if !item.context.isEmpty { Text(item.context) }
                        }
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}

struct PointsRing: View {
    let points: Int
    let goal: Int
    /// Fremdriften i ringen. Med dagsmålet på følger den oppgavene, ikke poengene.
    var fremdrift: Double? = nil
    var body: some View {
        let frac = fremdrift ?? min(1, Double(points) / Double(max(goal, 1)))
        ZStack {
            Circle().stroke(accent.opacity(0.15), lineWidth: 7)
            Circle()
                .trim(from: 0, to: frac)
                .stroke(accentLight, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: -2) {
                // Aldri ellipser (Tor 17.12.2026: ringen viste «14…»): tallet krymper heller enn å kuttes
                Text("\(points)").font(.system(.title2, design: .rounded).weight(.heavy)).foregroundStyle(accent)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.4).padding(.horizontal, 6) // kutt-ok: et tall – krymper til det får plass, kuttes ikke
                Text("poeng").font(.caption2).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Dagsmålet nådd (Tor 17.12.2026, skisse A): den grønne toppen fra appen, og bonuskort under

struct NaddTopp: View {
    let snap: WidgetSnapshot
    var kompakt = false
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Dagsmålet er nådd!")
                .font(.caption.weight(.semibold))
                .opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(snap.points)")
                    .font(.system(kompakt ? .title : .largeTitle, design: .rounded).weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1) // kutt-ok: et tall – krymper til det får plass, kuttes ikke
                    .minimumScaleFactor(0.5)
                Text("poeng").font(.caption).opacity(0.9)
                if !kompakt {
                    Spacer(minLength: 0)
                    Image(systemName: "sparkles").font(.title3).foregroundStyle(.white.opacity(0.75))
                }
            }
            Text(linje)
                .font(.caption)
                .opacity(0.9)
                .fixedSize(horizontal: false, vertical: true)
            if kompakt { Spacer(minLength: 0) }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: kompakt ? .infinity : nil, alignment: .topLeading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(accentFyll.gradient, in: .rect(cornerRadius: 15))
    }

    private var linje: String {
        let gjort = "\(snap.doneToday) gjort"
        guard let a = snap.ajour, !a.isEmpty else { return gjort }
        return kompakt ? gjort : "\(gjort) · \(a)"
    }
}

/// Bonusoppgave etter dagsmålet: mykt grønt kort, stiplet sirkel, symbol for stedet og «+poeng»
struct BonusLine: View {
    let item: WidgetItem
    var showMeta = true
    /// Settes bare når tittelen alene er høyere enn widgeten
    var maksLinjer: Int? = nil
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            CheckButton(item: item, size: 17, bonus: true)
            Link(destination: taskURL(item.id)) {
                HStack(alignment: .top, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.t)
                            .font(.subheadline)
                            .kortetHvisForLang(maksLinjer != nil, linjer: maksLinjer ?? 1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if showMeta && (item.minutes > 0 || !item.context.isEmpty) {
                            HStack(spacing: 4) {
                                if !item.context.isEmpty {
                                    if let sym = Self.symbol(item.context) {
                                        Image(systemName: sym).accessibilityLabel(item.context)
                                    } else {
                                        Text(item.context)
                                    }
                                }
                                if item.minutes > 0 { Text("\(item.minutes) min") }
                            }
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        }
                    }
                    if item.pts > 0 {
                        Text("+\(item.pts)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(accentLight)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(accentLight.opacity(0.18), in: .capsule)
                            .fixedSize()
                    }
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(accentLight.opacity(0.10), in: .rect(cornerRadius: 11))
    }

    static func symbol(_ kontekst: String) -> String? {
        switch kontekst.lowercased() {
        case "telefon": return "phone.fill"
        case "pc", "mac": return "desktopcomputer"
        case "hjemme": return "house.fill"
        case "melding": return "message.fill"
        case "e-post", "epost": return "envelope.fill"
        case "ute", "byen": return "figure.walk"
        default: return nil
        }
    }
}

struct EmptyState: View {
    let snap: WidgetSnapshot
    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: snap.loggedIn ? "checkmark.circle.fill" : "person.crop.circle.badge.questionmark")
                .font(.title2)
                .foregroundStyle(accentLight)
            Text(snap.loggedIn ? "Alt er gjort. Ta fri." : "Åpne appen og logg inn")
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Plakaten (Tor 24.12.2026): bare hilsenen og «Ring meg»-oppgavene

struct PlakatWidget: View {
    @Environment(\.widgetFamily) var family
    let plakat: Plakat
    let oppgaver: [WidgetItem]
    var body: some View {
        let liten = family == .systemSmall
        let vis = Array(oppgaver.prefix(liten ? 1 : family == .systemMedium ? 2 : 5))
        VStack(spacing: 4) {
            if vis.isEmpty || !liten {
                Image(systemName: plakat.symbol).font(vis.isEmpty ? .largeTitle : .title2)
            }
            Text(plakat.tittel)
                .font(.system(vis.isEmpty ? .title2 : .headline, design: .rounded).weight(.heavy))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(vis) { item in
                HStack(alignment: .top, spacing: 6) {
                    Button(intent: CompleteTaskIntent(taskId: item.id)) { Image(systemName: "circle") }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Merk «\(item.t)» som gjort")
                    Link(destination: taskURL(item.id)) {
                        Text(item.t).font(.caption).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .widgetURL(appURL)
    }
}

// MARK: - Hjemskjermen

struct HomeView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        if let p = snap.plakaten(entry.date) {
            PlakatWidget(plakat: p, oppgaver: snap.spesielle(entry.date))
        } else {
            switch family {
            case .systemSmall: small
            case .systemMedium: medium
            default: large
            }
        }
    }

    private var snap: WidgetSnapshot { entry.snap }

    private var header: some View {
        HStack(alignment: .center) {
            ZStack {
                Circle().fill(accentLight)
                Image("Glyph").resizable().scaledToFit().foregroundStyle(.white).padding(6)
            }
            .frame(width: 28, height: 28)
            Spacer()
            Text("\(snap.urgentLeft)")
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(accent)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 6) {
            header
            Text(snap.urgentLeft > 0 ? "Gjør først" : "Neste")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            if snap.items.isEmpty {
                EmptyState(snap: snap)
            } else {
                ForEach(snap.fårPlass(tegn: 16, linjer: 3, maks: 3)) { item in
                    HStack(alignment: .top, spacing: 6) {
                        CheckButton(item: item, size: 16)
                        Text(item.t).font(.caption).kortetHvisForLang(item.t.count > 16 * 3, linjer: 3)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(appURL)
    }

    private var medium: some View {
        Group {
            if snap.malNadd && snap.loggedIn { mediumNadd } else { mediumVanlig }
        }
    }

    private var mediumNadd: some View {
        HStack(spacing: 10) {
            NaddTopp(snap: snap, kompakt: true).frame(width: 118)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(snap.fårPlass(tegn: 20, linjer: 4, maks: 3)) { item in
                    BonusLine(item: item, showMeta: false, maksLinjer: item.t.count > 20 * 4 ? 4 : nil)
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(appURL)
    }

    private var mediumVanlig: some View {
        HStack(spacing: 14) {
            VStack(spacing: 6) {
                PointsRing(points: snap.points, goal: snap.goal, fremdrift: min(1, Double(snap.malVerdi) / Double(max(1, snap.malMal))))
                    .frame(width: 74, height: 74)
                Text("\(snap.doneToday) gjort")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .frame(width: 84)
            VStack(alignment: .leading, spacing: 7) {
                if snap.items.isEmpty {
                    EmptyState(snap: snap)
                } else {
                    ForEach(snap.fårPlass(tegn: 24, linjer: 5, maks: 4)) { item in
                        TaskLine(item: item, showMeta: false, maksLinjer: item.t.count > 24 * 4 ? 4 : nil)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .widgetURL(appURL)
    }

    private var large: some View {
        Group {
            if snap.malNadd && snap.loggedIn { largeNadd } else { largeVanlig }
        }
    }

    private var largeNadd: some View {
        VStack(alignment: .leading, spacing: 6) {
            NaddTopp(snap: snap)
            if !snap.items.isEmpty {
                Label("Bonus om du vil", systemImage: "gift")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accentLight)
                    .padding(.top, 4)
                    .padding(.leading, 2)
                ForEach(snap.fårPlass(tegn: 30, linjer: 8, ekstra: 1, maks: 4)) { item in
                    BonusLine(item: item)
                }
            }
            Spacer(minLength: 0)
        }
        .widgetURL(appURL)
    }

    private var largeVanlig: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                PointsRing(points: snap.points, goal: snap.goal, fremdrift: min(1, Double(snap.malVerdi) / Double(max(1, snap.malMal))))
                    .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 2) {
                    Text(snap.urgentLeft > 0 ? "Gjør disse først" : "Neste")
                        .font(.headline)
                    Text("\(snap.doneToday) gjort · \(snap.malTekst)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }
            Divider()
            if snap.items.isEmpty {
                EmptyState(snap: snap)
            } else {
                ForEach(snap.fårPlass(tegn: 34, linjer: 12, ekstra: 1, maks: 6)) { item in
                    TaskLine(item: item, showMeta: true)
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(appURL)
    }
}

struct HomeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GjorelisteHome", provider: Provider()) { entry in
            HomeView(entry: entry)
                .containerBackground(entry.snap.plakaten(entry.date) != nil ? AnyShapeStyle(plakatGronn.gradient) : AnyShapeStyle(.background), for: .widget)
        }
        .configurationDisplayName("Gjøreliste")
        .description("Det du bør gjøre først. Trykk på sirkelen for å krysse av.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Låseskjermen

struct IconView: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image("Glyph")
                .resizable()
                .scaledToFit()
                .padding(11)
                .widgetAccentable()
        }
        .widgetURL(appURL)
    }
}

struct IconWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GjorelisteIcon", provider: Provider()) { _ in
            IconView().containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Åpne Gjøreliste")
        .description("Ikonet. Trykk for å åpne lista.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct NextView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        let snap = entry.snap
        let spes = snap.spesielle(entry.date).first
        let p = snap.plakaten(entry.date)
        let first = p == nil ? snap.items.first : spes
        if let p, first == nil {
            Label(p.tittel, systemImage: p.symbol).font(.headline).widgetURL(appURL)
        } else {
        switch family {
        case .accessoryInline:
            if let first {
                Label(p == nil && snap.urgentLeft > 1 ? "\(snap.urgentLeft) i dag · \(first.t)" : first.t, image: "Glyph")
                    .widgetURL(taskURL(first.id))
            } else {
                Label("Alt er gjort", image: "Glyph").widgetURL(appURL)
            }
        default:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image("Glyph").resizable().scaledToFit().frame(width: 12, height: 12)
                    Text(p?.tittel ?? (snap.urgentLeft > 0 ? "\(snap.urgentLeft) i dag" : "Neste"))
                        .font(.caption2.weight(.bold))
                    Spacer(minLength: 0)
                    if snap.points > 0 && p == nil {
                        Text("\(snap.points) p").font(.caption2.monospacedDigit())
                    }
                }
                .widgetAccentable()
                if let first {
                    Text(first.t)
                        .font(.headline)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                } else {
                    Text(snap.loggedIn ? "Alt er gjort" : "Åpne appen")
                        .font(.headline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(first.map { taskURL($0.id) } ?? appURL)
        }
        }
    }
}

struct NextWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GjorelisteNext", provider: Provider()) { entry in
            NextView(entry: entry).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Neste oppgave")
        .description("Den øverste oppgaven i lista. Trykk for å åpne den.")
        .supportedFamilies([.accessoryRectangular, .accessoryInline])
    }
}

// MARK: - Dagsmålet (Tor 3.12.2026): ring med «9 av 14» og ajour-datoen

struct DagsmalView: View {
    @Environment(\.widgetFamily) var family
    let entry: Entry

    var body: some View {
        let s = entry.snap
        let verdi = s.mal != nil ? (s.lukket ?? 0) : s.points
        let mal = s.mal ?? s.goal
        let frac = min(1, Double(verdi) / Double(max(1, mal)))
        if let p = s.plakaten(entry.date) {
            VStack(spacing: 4) {
                Image(systemName: p.symbol).font(.title2)
                if family != .accessoryCircular {
                    Text(p.tittel).font(.headline).multilineTextAlignment(.center)
                }
            }
            .accessibilityLabel(p.tittel)
            .widgetURL(appURL)
        } else {
        switch family {
        case .accessoryCircular:
            Gauge(value: frac) {
                Image(systemName: "checklist")
            } currentValueLabel: {
                Text("\(verdi)").font(.system(.title3, design: .rounded).weight(.bold))
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
            .widgetURL(appURL)
            .accessibilityLabel("\(verdi) av \(mal) til dagsmålet")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(verdi >= mal ? "Dagsmålet er nådd" : (s.mal != nil ? "\(verdi) av \(mal) unna" : "\(verdi) av \(mal) poeng"))
                    .font(.headline).widgetAccentable()
                Gauge(value: frac) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                if let a = s.ajour { Text("🎯 " + a).font(.caption) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(appURL)
        default:
            VStack(alignment: .leading, spacing: 6) {
                ZStack {
                    Circle().stroke(accent.opacity(0.15), lineWidth: 9)
                    Circle().trim(from: 0, to: frac)
                        .stroke(accentLight, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: -2) {
                        Text("\(verdi)").font(.system(.title, design: .rounded).weight(.heavy)).foregroundStyle(accent)
                        Text("av \(mal)").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                Text(s.ajour.map { "🎯 " + $0 } ?? "\(s.points) poeng i dag")
                    .font(.caption.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
            }
            .widgetURL(appURL)
        }
        }
    }
}

struct DagsmalWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "GjorelisteDagsmal", provider: Provider()) { entry in
            DagsmalView(entry: entry).containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Dagsmålet")
        .description("Hvor mange som er unna i dag, og når du er ajour.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

// MARK: - Knapp på låst skjerm og i kontrollsenteret

struct OpenControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "no.sparhell.gjoreliste.open") {
            ControlWidgetButton(action: OpenGjorelisteIntent()) {
                Label("Gjøreliste", systemImage: "checklist")
            }
        }
        .displayName("Gjøreliste")
        .description("Åpner gjørelista.")
    }
}

// MARK: - Samling

@main
struct GjorelisteWidgetBundle: WidgetBundle {
    var body: some Widget {
        HomeWidget()
        IconWidget()
        NextWidget()
        DagsmalWidget()
        OpenControl()
    }
}
