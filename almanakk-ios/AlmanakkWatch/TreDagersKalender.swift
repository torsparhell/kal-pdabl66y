import SwiftUI

/// Mål for linjene i en dagsrute på klokka (følger tekststørrelsen)
struct KlokkeMål {
    var hode: CGFloat
    var linje: CGFloat
    var bånd: CGFloat
    /// Linja med klokkeslett over og under en hendelse (Tor 7.12.2026)
    var tid: CGFloat
    /// Innstillingen i Almanakk (Tor 7.12.2026): B = start og slutt på én linje over navnet, A = sluttid høyrestilt under
    var énLinje = false

    /// Høyden på én hendelse: tidslinje(r) og tittel
    var blokk: CGFloat { énLinje ? tid + linje + 3 : tid + linje + tid + 2 }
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
    /// Trykk rett på en hendelse åpner den, uten å gå via dagen (Tor 7.12.2026)
    @State private var valgtHendelse: WidgetSnapshot.Event?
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
            GeometryReader { geo in
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(sider, id: \.self) { i in
                            TreDager(start: start(i), måned: måned, hendelser: hendelser, snap: snap,
                                     onTrykk: { valgtDag = $0 }, onHendelse: { valgtHendelse = $0 })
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
        // Måneden står i topplinja ved klokka, så kalenderen får mer høyde (Tor 7.12.2026)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { topp }
        }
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
        .navigationDestination(item: $valgtHendelse) { e in
            KlokkeHendelse(hendelse: e, snap: snap)
        }
        .sensoryFeedback(.selection, trigger: valgtDag)
        .sensoryFeedback(.selection, trigger: valgtHendelse)
        .task { await mottak.hent() }
        // Gamle data, eller iPhonen svarer ikke: si når kalenderen sist ble hentet (gjennomgang 21.12.2026)
        .overlay(alignment: .bottom) {
            if let oppdatert = mottak.snapshot?.updated,
               mottak.ikkeKontakt || Date().timeIntervalSince(oppdatert) > 2 * 3600 {
                Label("Fra " + KlokkeFormat.tid.string(from: oppdatert)
                      + (Calendar.current.isDateInToday(oppdatert) ? "" : " " + KlokkeFormat.forsteIManed.string(from: oppdatert)),
                      systemImage: mottak.ikkeKontakt ? "iphone.slash" : "clock.arrow.circlepath")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(.ultraThinMaterial, in: Capsule())
                    .padding(.bottom, 2)
                    .allowsHitTesting(false)
            }
        }
        .onChange(of: scenePhase) { _, fase in
            if fase == .active { Task { await mottak.hent() } }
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
            // Én tekst med farget årstall (AttributedString), så måned og år står på samme grunnlinje
            // – den innfelte Text-en med foregroundStyle ble tegnet litt forskjøvet (Tor 7.12.2026)
            Text(Self.tittel(navn, år))
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.5)   // krymper heller enn «…»
        }
        .buttonStyle(.plain)
        .accessibilityHint("Gå til i dag")
    }

    private static func tittel(_ navn: String, _ år: String) -> AttributedString {
        var a = AttributedString(navn + " ")
        var b = AttributedString(år)
        b.foregroundColor = .red
        a.append(b)
        return a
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

/// Tre dager side om side, tegnet som en uke i appens månedsvisning.
/// Rull opp og ned med fingeren når en dag har flere hendelser enn det er plass til (Tor 7.12.2026).
struct TreDager: View {
    let start: Date
    let måned: Date
    let hendelser: [WidgetSnapshot.Event]
    let snap: WidgetSnapshot
    let onTrykk: (Date) -> Void
    let onHendelse: (WidgetSnapshot.Event) -> Void

    @ScaledMetric(relativeTo: .caption2) private var hode: CGFloat = 26
    @ScaledMetric(relativeTo: .caption2) private var linje: CGFloat = 17
    @ScaledMetric(relativeTo: .caption2) private var båndHøyde: CGFloat = 16
    @ScaledMetric(relativeTo: .caption2) private var tidHøyde: CGFloat = 12

    private static let bokstaver = ["M", "T", "O", "T", "F", "L", "S"]

    /// Høyden den fulleste dagen trenger (delt opp så kompilatoren klarer typesjekken)
    private static func trenger(mål: KlokkeMål, reservert: [Int], antall: [Int]) -> CGFloat {
        var størst: CGFloat = 0
        for i in 0..<min(reservert.count, antall.count) {
            let bånd: CGFloat = CGFloat(reservert[i]) * mål.linje
            let tider: CGFloat = CGFloat(antall[i]) * mål.blokk
            størst = max(størst, mål.hode + bånd + tider + 6)
        }
        return størst
    }

    var body: some View {
        let cal = KlokkeFormat.cal
        let dager = (0..<3).map { cal.date(byAdding: .day, value: $0, to: start) ?? start }
        let perDag = dager.map { d in hendelser.filter { $0.gjelder(d) } }
        let tidsatte = perDag.map { $0.filter { !$0.erBånd }.sorted { $0.start < $1.start } }
        let bånd = Self.legg(perDag)
        let mål = KlokkeMål(hode: hode, linje: linje, bånd: båndHøyde, tid: tidHøyde, énLinje: snap.klokkeTider == "B")
        let reservert: [Int] = (0..<3).map { (i: Int) -> Int in
            let baner: [Int] = bånd.filter { $0.fra <= i && $0.til >= i }.map { $0.bane + 1 }
            return baner.max() ?? 0
        }
        let trenger: CGFloat = Self.trenger(mål: mål, reservert: reservert, antall: tidsatte.map(\.count))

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
                let høyde = max(geo.size.height, trenger)
                ScrollView(.vertical) {
                    ZStack(alignment: .topLeading) {
                        HStack(spacing: 0) {
                            ForEach(0..<3, id: \.self) { i in
                                let dag = dager[i]
                                KlokkeDagCelle(dag: dag,
                                               uke: i == 0 || cal.component(.weekday, from: dag) == 2
                                                   ? cal.component(.weekOfYear, from: dag) : nil,
                                               iMåned: cal.isDate(dag, equalTo: måned, toGranularity: .month),
                                               tidsatte: tidsatte[i],
                                               reserverte: reservert[i],
                                               mål: mål,
                                               snap: snap,
                                               onDag: { onTrykk(dag) },
                                               onHendelse: onHendelse)
                                    .frame(width: bredde, height: høyde, alignment: .topLeading)
                                    .clipped()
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

                        // Heldags, flerdags og nattevakter: ett bånd med navnet én gang. Trykk åpner hendelsen.
                        ForEach(bånd) { b in
                            båndVisning(b, bredde: bredde, mål: mål)
                        }
                    }
                    .frame(width: geo.size.width, height: høyde, alignment: .topLeading)
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
    }

    /// Båndet: starttid og navn, og sluttid til høyre når båndet går over flere dager
    private func båndVisning(_ b: KlokkeBånd, bredde: CGFloat, mål: KlokkeMål) -> some View {
        let e = b.hendelse
        let hex = snap.hex(for: e.calendarKey)
        let farge = KlokkeTema.lysTekst(hex)
        return Button { onHendelse(e) } label: {
            HStack(spacing: 3) {
                if e.jobbAvvik != nil {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                if !e.allDay {
                    Text(KlokkeFormat.tid.string(from: e.start)).monospacedDigit().opacity(0.85)
                }
                Text(e.title).utenEllipse()
                if !e.allDay && b.til > b.fra {
                    Text(KlokkeFormat.tid.string(from: e.end)).monospacedDigit().opacity(0.85)
                }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(farge)
            .padding(.horizontal, 3)
            .frame(width: CGFloat(b.til - b.fra + 1) * bredde - 3, height: mål.bånd, alignment: .leading)
            .clipped()
            .background(Color(widgetHex: hex).opacity(0.30), in: RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: CGFloat(b.fra) * bredde + 1.5, y: mål.hode + CGFloat(b.bane) * mål.linje)
        .accessibilityLabel(KlokkeFormat.tilgjengelig(e))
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

/// En dagsrute: ukenummer, vær og dato øverst, så hendelsene med starttid over og sluttid under (Tor 7.12.2026).
/// Trykk på en hendelse åpner den, trykk ellers i ruta åpner dagen.
struct KlokkeDagCelle: View {
    let dag: Date
    let uke: Int?
    let iMåned: Bool
    let tidsatte: [WidgetSnapshot.Event]
    let reserverte: Int
    let mål: KlokkeMål
    let snap: WidgetSnapshot
    let onDag: () -> Void
    let onHendelse: (WidgetSnapshot.Event) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Hvis det ikke er plass til været, droppes været – datoen kuttes aldri
            Button(action: onDag) {
                ViewThatFits(in: .horizontal) {
                    hodelinje(medVær: true)
                    hodelinje(medVær: false)
                }
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: mål.hode - 3)
                .padding(.top, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tilgjengelighet)
            .accessibilityHint("Åpner dagen")

            Color.clear.frame(height: CGFloat(reserverte) * mål.linje)

            ForEach(tidsatte) { e in
                Button { onHendelse(e) } label: { hendelse(e) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(KlokkeFormat.tilgjengelig(e))
            }
            // Tomrommet under hendelsene åpner dagen
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture(perform: onDag)
                .accessibilityHidden(true)
        }
        .background(iMåned ? Color.clear : Color.gray.opacity(0.2))
    }

    /// Navnet står i kalenderfargen, uten prikk foran (Tor 7.12.2026). Endret i TPO: oransje trekant foran.
    private func hendelse(_ e: WidgetSnapshot.Event) -> some View {
        let tidsstil = Font.system(size: mål.tid * 0.85, weight: .medium).monospacedDigit()
        return VStack(alignment: .leading, spacing: 0) {
            if mål.énLinje {
                // B: start til venstre og slutt til høyre på samme linje, over navnet
                HStack(spacing: 2) {
                    Text(KlokkeFormat.kortTid(e.start))
                    Spacer(minLength: 0)
                    Text(KlokkeFormat.kortTid(e.end))
                }
                .font(tidsstil)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: mål.tid)
                .padding(.horizontal, 2)
                .padding(.top, 1)
            } else {
                Text(KlokkeFormat.tid.string(from: e.start))
                    .font(tidsstil)
                    .foregroundStyle(.secondary)
                    .frame(height: mål.tid)
                    .padding(.leading, 2)
            }
            HStack(spacing: 2) {
                if e.jobbAvvik != nil {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 7))
                        .foregroundStyle(.orange)
                        .frame(width: 6)
                }
                Text(e.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(KlokkeTema.lysTekst(snap.hex(for: e.calendarKey)))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.leading, 2)
            .frame(height: mål.linje)
            if !mål.énLinje {
                // A: sluttida høyrestilt under navnet, så den ikke blandes med starttida til neste hendelse
                Text(KlokkeFormat.tid.string(from: e.end))
                    .font(tidsstil)
                    .foregroundStyle(.secondary)
                    .frame(height: mål.tid)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: mål.blokk, alignment: .top)
        .clipped()
        .contentShape(Rectangle())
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
        let antall = tidsatte.count + reserverte
        return antall == 0 ? dato : "\(dato), \(antall) hendelser"
    }
}


/// Aldri «…» (Tor 11.12.2026): teksten krympes litt først, og det som fortsatt ikke får plass, klippes uten
/// ellipse – trykk åpner hendelseskortet med hele teksten (gjennomgang 21.12.2026).
fileprivate extension View {
    func utenEllipse(_ krymp: CGFloat = 0.8) -> some View {
        self.lineLimit(1) // kutt-ok: ingen «…» – fixedSize + clipped under klipper uten ellipse
            .minimumScaleFactor(krymp)
            .fixedSize(horizontal: true, vertical: false)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
            .clipped()
    }
}
