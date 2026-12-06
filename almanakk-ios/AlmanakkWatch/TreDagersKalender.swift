import SwiftUI

/// Mål for linjene i en dagsrute på klokka (følger tekststørrelsen)
struct KlokkeMål {
    var hode: CGFloat
    var linje: CGFloat
    var bånd: CGFloat

    func linjer(for høyde: CGFloat) -> Int { max(1, Int((høyde - hode - 1) / linje)) }
}

/// Én «ukesrad» med tre dagskolonner. Sidene går tre dager om gangen, med i dag først.
struct TreDagersKalender: View {
    let snap: WidgetSnapshot
    @EnvironmentObject var mottak: KlokkeMottak

    /// Side 0 starter i dag. Dataene fra iPhonen går en uke tilbake og to måneder fram.
    private let sider = -2...20
    @State private var side: Int? = 0
    @State private var krone: Double = 0
    @State private var valgtDag: Date?
    /// Dagen sidene sist ble tegnet for – ny dag når appen kommer fram igjen etter midnatt: tilbake til i dag
    @State private var tegnetFor = KlokkeFormat.cal.startOfDay(for: Date())
    @Environment(\.scenePhase) private var scenePhase

    private var idag: Date { KlokkeFormat.cal.startOfDay(for: Date()) }
    private func start(_ i: Int) -> Date { KlokkeFormat.cal.date(byAdding: .day, value: 3 * i, to: idag) ?? idag }

    /// Måneden som vises: den midterste dagen på siden
    private var måned: Date {
        let midt = KlokkeFormat.cal.date(byAdding: .day, value: 1, to: start(side ?? 0)) ?? idag
        return KlokkeFormat.cal.date(from: KlokkeFormat.cal.dateComponents([.year, .month], from: midt)) ?? midt
    }

    var body: some View {
        let hendelser = snap.synlige(sett: mottak.sett)
        VStack(spacing: 0) {
            topp
            GeometryReader { geo in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(sider, id: \.self) { i in
                            TreDager(start: start(i), måned: måned, hendelser: hendelser, snap: snap) { valgtDag = $0 }
                                .frame(width: geo.size.width, height: geo.size.height)
                                .id(i)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $side)
                .scrollIndicators(.hidden)
            }
        }
        .ignoresSafeArea(.container, edges: .bottom)
        // Kronen blar tre dager om gangen, med et lite klikk per side
        .focusable()
        .digitalCrownRotation($krone, from: Double(sider.lowerBound), through: Double(sider.upperBound),
                              by: 1, sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true)
        .onChange(of: krone) { _, ny in
            let i = Int(ny.rounded())
            if i != side { withAnimation(.snappy) { side = i } }
        }
        .onChange(of: side) { _, ny in
            if let ny, Double(ny) != krone.rounded() { krone = Double(ny) }
        }
        .navigationDestination(item: $valgtDag) { dag in
            KlokkeDag(dag: dag, snap: snap)
        }
        .sensoryFeedback(.selection, trigger: valgtDag)
        .task { await mottak.hent() }
        .onChange(of: scenePhase) { _, fase in
            guard fase == .active, idag != tegnetFor else { return }
            tegnetFor = idag
            side = 0
            krone = 0
        }
    }

    /// Månedsnavnet med årstallet i rødt, som i appen. Trykk går til i dag.
    private var topp: some View {
        let navn = KlokkeFormat.maned.string(from: måned)
        let år = String(KlokkeFormat.cal.component(.year, from: måned))
        return Button {
            withAnimation(.snappy) { side = 0 }
        } label: {
            Text("\(navn) \(Text(år).foregroundStyle(.red))")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 4)
        .padding(.bottom, 2)
        .accessibilityHint("Gå til i dag")
    }
}

/// Et bånd for én hendelse over dagene på siden
struct KlokkeBånd: Identifiable {
    let hendelse: WidgetSnapshot.Event
    let fra: Int
    let til: Int
    var bane = 0
    var id: String { hendelse.id }
}

/// Tre dager side om side, tegnet som en uke i appens månedsvisning
struct TreDager: View {
    let start: Date
    let måned: Date
    let hendelser: [WidgetSnapshot.Event]
    let snap: WidgetSnapshot
    let onTrykk: (Date) -> Void

    @ScaledMetric(relativeTo: .caption2) private var hode: CGFloat = 26
    @ScaledMetric(relativeTo: .caption2) private var linje: CGFloat = 17
    @ScaledMetric(relativeTo: .caption2) private var båndHøyde: CGFloat = 16

    private static let bokstaver = ["M", "T", "O", "T", "F", "L", "S"]

    var body: some View {
        let cal = KlokkeFormat.cal
        let dager = (0..<3).map { cal.date(byAdding: .day, value: $0, to: start) ?? start }
        let perDag = dager.map { d in hendelser.filter { $0.gjelder(d) } }
        let bånd = Self.legg(perDag)
        let mål = KlokkeMål(hode: hode, linje: linje, bånd: båndHøyde)

        VStack(spacing: 0) {
            // Norske ukedager som én bokstav, som i appen (Tor 30.11.2026)
            HStack(spacing: 0) {
                ForEach(dager, id: \.self) { dag in
                    Text(Self.bokstaver[(cal.component(.weekday, from: dag) + 5) % 7])
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.bottom, 3)
            Divider()

            GeometryReader { geo in
                let bredde = geo.size.width / 3
                let linjer = mål.linjer(for: geo.size.height)
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { i in
                            let dag = dager[i]
                            let dekker = bånd.filter { $0.fra <= i && $0.til >= i }
                            let baner = dekker.map { $0.bane + 1 }.max() ?? 0
                            Button { onTrykk(dag) } label: {
                                KlokkeDagCelle(dag: dag,
                                               uke: i == 0 || cal.component(.weekday, from: dag) == 2
                                                   ? cal.component(.weekOfYear, from: dag) : nil,
                                               iMåned: cal.isDate(dag, equalTo: måned, toGranularity: .month),
                                               tidsatte: perDag[i].filter { !$0.erBånd }.sorted { $0.start < $1.start },
                                               reserverte: min(baner, linjer),
                                               skjulteBånd: dekker.filter { $0.bane >= linjer }.count,
                                               linjer: linjer,
                                               mål: mål,
                                               snap: snap)
                                    .frame(width: bredde, height: geo.size.height, alignment: .topLeading)
                                    .clipped()
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .overlay(alignment: .leading) {
                                if i > 0 {
                                    // Blå strek der en ny måned begynner, ellers tynn skillelinje
                                    if cal.component(.day, from: dag) == 1 {
                                        Rectangle().fill(KlokkeTema.accent).frame(width: 2)
                                    } else {
                                        Rectangle().fill(Color.gray.opacity(0.4)).frame(width: 0.5)
                                    }
                                }
                            }
                        }
                    }

                    // Heldags, flerdags og nattevakter: ett bånd med navnet én gang
                    ForEach(bånd.filter { $0.bane < linjer }) { b in
                        let hex = snap.hex(for: b.hendelse.calendarKey)
                        Text(b.hendelse.title)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(KlokkeTema.lysTekst(hex))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 3)
                            .frame(width: CGFloat(b.til - b.fra + 1) * bredde - 3, height: mål.bånd, alignment: .leading)
                            .clipped()
                            .background(Color(widgetHex: hex).opacity(0.30), in: RoundedRectangle(cornerRadius: 3))
                            .offset(x: CGFloat(b.fra) * bredde + 1.5, y: mål.hode + CGFloat(b.bane) * mål.linje)
                            .allowsHitTesting(false)
                    }
                }
            }
        }
    }

    /// Fordeler båndene på linjer så de ikke overlapper (som WeekRow.layout i appen)
    static func legg(_ perDag: [[WidgetSnapshot.Event]]) -> [KlokkeBånd] {
        var bånd: [KlokkeBånd] = []
        var sett = Set<String>()
        for i in perDag.indices {
            for e in perDag[i] where e.erBånd && !sett.contains(e.id) {
                sett.insert(e.id)
                var siste = i
                while siste < perDag.count - 1 && perDag[siste + 1].contains(where: { $0.id == e.id }) { siste += 1 }
                bånd.append(KlokkeBånd(hendelse: e, fra: i, til: siste))
            }
        }
        bånd.sort { ($0.fra, $1.til - $1.fra, $0.hendelse.title) < ($1.fra, $0.til - $0.fra, $1.hendelse.title) }
        var slutt: [Int] = []
        for k in bånd.indices {
            if let l = slutt.firstIndex(where: { $0 < bånd[k].fra }) {
                bånd[k].bane = l
                slutt[l] = bånd[k].til
            } else {
                bånd[k].bane = slutt.count
                slutt.append(bånd[k].til)
            }
        }
        return bånd
    }
}

/// En dagsrute: ukenummer, vær og dato øverst, så prikk + tekst for hendelsene
struct KlokkeDagCelle: View {
    let dag: Date
    let uke: Int?
    let iMåned: Bool
    let tidsatte: [WidgetSnapshot.Event]
    let reserverte: Int
    let skjulteBånd: Int
    let linjer: Int
    let mål: KlokkeMål
    let snap: WidgetSnapshot

    var body: some View {
        let ledig = max(0, linjer - reserverte)
        let fårPlass = tidsatte.count + skjulteBånd <= ledig
        let vist = fårPlass ? tidsatte : Array(tidsatte.prefix(max(0, ledig - 1)))
        let skjult = tidsatte.count - vist.count + skjulteBånd

        VStack(alignment: .leading, spacing: 0) {
            // Hvis det ikke er plass til været, droppes været – datoen kuttes aldri
            ViewThatFits(in: .horizontal) {
                hodelinje(medVær: true)
                hodelinje(medVær: false)
            }
            .padding(.horizontal, 2)
            .frame(height: mål.hode - 3)
            .padding(.top, 3)

            Color.clear.frame(height: CGFloat(reserverte) * mål.linje)

            ForEach(vist) { e in
                HStack(spacing: 2) {
                    Circle().fill(Color(widgetHex: snap.hex(for: e.calendarKey))).frame(width: 6, height: 6)
                    Text(e.title)
                        .font(.caption2)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.leading, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: mål.linje)
                .clipped()
            }
            if skjult > 0 {
                Text("\(skjult) til …")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, 2)
                    .frame(height: mål.linje)
            }
            Spacer(minLength: 0)
        }
        .background(iMåned ? Color.clear : Color.gray.opacity(0.2))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(tilgjengelighet)
    }

    private var erIdag: Bool { KlokkeFormat.cal.isDateInToday(dag) }
    private var erDenneUka: Bool { KlokkeFormat.cal.isDate(dag, equalTo: Date(), toGranularity: .weekOfYear) }

    private func hodelinje(medVær: Bool) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if let uke {
                // Ukenummer som tall, aldri «CW» (Tor 30.11.2026)
                Text("\(uke)")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(erDenneUka ? KlokkeTema.accent : .secondary)
                    .fixedSize()
            }
            Spacer(minLength: 1)
            if medVær, let v = snap.weather.first(where: { KlokkeFormat.cal.isDate($0.day, inSameDayAs: dag) }) {
                Image(systemName: v.icon)
                    .symbolRenderingMode(.multicolor)
                    .font(.caption2)
                    .padding(.trailing, 1)
                    .fixedSize()
            }
            dagstall.fixedSize()
        }
    }

    @ViewBuilder
    private var dagstall: some View {
        let nr = KlokkeFormat.cal.component(.day, from: dag)
        if erIdag {
            Text(nr == 1 ? KlokkeFormat.forsteIManed.string(from: dag) : "\(nr)")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .padding(.horizontal, nr == 1 ? 4 : 0)
                .frame(minWidth: 20, minHeight: 20)
                .background(KlokkeTema.accent, in: Capsule())
        } else if nr == 1 {
            Text(KlokkeFormat.forsteIManed.string(from: dag))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 4)
                .padding(.vertical, 1)
                .background(Color.gray, in: Capsule())
        } else {
            Text("\(nr)")
                .font(.footnote.weight(.medium))
                .foregroundStyle(iMåned ? Color.primary : Color.secondary)
                .padding(.trailing, 1)
        }
    }

    private var tilgjengelighet: String {
        let dato = KlokkeFormat.dagTittel.string(from: dag)
        let antall = tidsatte.count + reserverte + skjulteBånd
        return antall == 0 ? dato : "\(dato), \(antall) hendelser"
    }
}
