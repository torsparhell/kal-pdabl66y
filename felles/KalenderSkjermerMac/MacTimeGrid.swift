import SwiftUI

/// Dag- og ukevisning med timer, som i Kalender og Fantastical.
/// Heldags og flerdags øverst. Dra en hendelse til en ny tid eller dag; dobbeltklikk på tom plass lager en ny.
struct MacTimeGrid: View {
    let days: [Date]
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var ui = MacUI.shared
    /// Hvor musa står i en dagkolonne – høyreklikkmenyen bruker det til klokkeslettet.
    /// En klasse, ikke @State-verdi, så musebevegelser ikke tegner rutenettet på nytt (hakking).
    @State private var mus = MusPosisjon()

    private let time: CGFloat = 52
    private let marg: CGFloat = 52
    private let båndLinje: CGFloat = 20

    var body: some View {
        let hendelser = days.map { calendar.visteHendelser($0) }
        let spenn = MacSpenn.legg(hendelser, bånd: Self.øverst)
        let linjer = (spenn.map(\.linje).max() ?? -1) + 1

        VStack(spacing: 0) {
            // Dagene
            HStack(spacing: 0) {
                Color.clear.frame(width: marg, height: 1)   // uten høyde tok den like mye plass som timene under
                ForEach(days, id: \.self) { dag in
                    dagHode(dag).frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 6)
            // Heldags og flerdags
            GeometryReader { geo in
                let bredde = (geo.size.width - marg) / CGFloat(days.count)
                ZStack(alignment: .topLeading) {
                    Text("hele\ndagen")
                        .font(.system(size: 9))
                        .foregroundStyle(.tertiary)
                        .multilineTextAlignment(.trailing)
                        .frame(width: marg - 8, alignment: .trailing)
                        .opacity(linjer > 0 ? 1 : 0)
                    ForEach(spenn) { s in
                        Group { if s.event.erForslag { MacForslagMerke(event: s.event) } else { båndVisning(s) } }
                            .frame(width: CGFloat(s.til - s.fra + 1) * bredde - 4, height: båndLinje - 3)
                            .offset(x: marg + CGFloat(s.fra) * bredde + 2, y: CGFloat(s.linje) * båndLinje)
                    }
                }
            }
            .frame(height: max(CGFloat(linjer) * båndLinje, 6))
            Divider()
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    GeometryReader { geo in
                        let bredde = (geo.size.width - marg) / CGFloat(days.count)
                        ZStack(alignment: .topLeading) {
                            timelinjer
                            ForEach(Array(days.enumerated()), id: \.element) { i, dag in
                                dagKolonne(dag, hendelser: hendelser[i].filter { !Self.øverst($0) }, bredde: bredde)
                                    .frame(width: bredde, height: time * 24)
                                    .offset(x: marg + CGFloat(i) * bredde)
                            }
                            nåStrek(bredde: bredde)
                        }
                    }
                    .frame(height: time * 24)
                    .overlay(alignment: .topLeading) {
                        VStack(spacing: 0) {
                            ForEach(0..<24, id: \.self) { h in Color.clear.frame(height: time).id(h) }
                        }
                    }
                }
                // Bare første gang visningen åpnes. Før rullet den til kl. 07 ved hvert bytte av uke eller dag –
                // Tors regel: aldri bytt hvor på siden han ser (ytelse 22.12.2026)
                .onAppear { proxy.scrollTo(7, anchor: .top) }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .gesture(MagnifyGesture().onEnded { v in
            if v.magnification < 0.75 { ui.visning = ui.visning == .dag ? .uke : .maaned }
            if v.magnification > 1.3, ui.visning == .uke { ui.visning = .dag }
        })
    }

    /// Øverst: heldags og alt som varer et døgn eller mer. Nattevakter vises i timene (delt på to dager).
    static func øverst(_ e: CalEvent) -> Bool {
        e.allDay || e.end.timeIntervalSince(e.start) >= 20 * 3600
    }

    private func dagHode(_ dag: Date) -> some View {
        // Smale kolonner (uke med panelet åpent): tettere, og til slutt været under dagen, så datoen aldri deles («2» og «7»)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { dagNavn(dag, luft: 6); dagVaer(dag) }
            HStack(spacing: 3) { dagNavn(dag, luft: 3); dagVaer(dag) }
            VStack(spacing: 2) {
                HStack(spacing: 3) { dagNavn(dag, luft: 3) }
                HStack(spacing: 3) { dagVaer(dag) }
            }
        }
        .font(.callout)
        .contentShape(Rectangle())
        // Klikk uten ventetid (Tor 21.12.2026)
        .klikk(enkelt: { ui.dato = dag }, dobbelt: { ui.dato = dag; ui.visning = .dag })
    }

    @ViewBuilder private func dagNavn(_ dag: Date, luft: CGFloat) -> some View {
        let iDag = CalendarMath.cal.isDateInToday(dag)
        Text(dag.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "nb_NO"))))
            .foregroundStyle(.secondary)
            .fixedSize()
        Text("\(CalendarMath.day(dag))")
            .fontWeight(iDag ? .bold : .regular)
            .foregroundStyle(iDag ? Color.white : Color.primary)
            .fixedSize()
            .padding(.horizontal, luft)
            .background { if iDag { Capsule().fill(Color.red) } }
    }

    @ViewBuilder private func dagVaer(_ dag: Date) -> some View {
        if let w = weather.weather(on: dag) {
            VaerIkon(navn: w.icon)
            Text("\(Int(w.high.rounded()))°").font(.caption).foregroundStyle(.secondary).fixedSize()
        }
    }

    private var timelinjer: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { h in
                HStack(alignment: .top, spacing: 4) {
                    Text(h == 0 ? "" : String(format: "%02d:00", h))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .frame(width: marg - 8, alignment: .trailing)
                        .offset(y: -7)
                    VStack(spacing: 0) {
                        Rectangle().fill(Color(nsColor: .separatorColor)).frame(height: 0.5)
                        Spacer()
                        Rectangle().fill(Color(nsColor: .separatorColor).opacity(0.35)).frame(height: 0.5)
                        Spacer()
                    }
                }
                .frame(height: time)
            }
        }
    }

    private func dagKolonne(_ dag: Date, hendelser: [CalEvent], bredde: CGFloat) -> some View {
        let start = CalendarMath.cal.startOfDay(for: dag)
        let slutt = CalendarMath.add(.day, 1, to: start)
        let plassert = Self.plasser(hendelser, start: start, slutt: slutt)
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(CalendarMath.cal.isDate(dag, inSameDayAs: ui.dato) && days.count > 1 ? Theme.accent.opacity(0.04) : Color.clear)
                .overlay(alignment: .leading) { Rectangle().fill(Color(nsColor: .separatorColor).opacity(0.6)).frame(width: 0.5) }
                .contentShape(Rectangle())
                .onTapGesture(count: 2, coordinateSpace: .local) { p in
                    let min = Int(p.y / time * 60) / 30 * 30
                    let s = CalendarMath.klokkeslett(min, på: start)   // etter klokka, også når den stilles
                    ui.skjema = EventDraft(start: s, end: s.addingTimeInterval(3600))
                }
                .onTapGesture { ui.dato = dag; ui.valgtHendelse = nil }
                .onContinuousHover(coordinateSpace: .local) { fase in
                    if case .active(let p) = fase { mus.y = p.y }
                }
                .contextMenu {
                    // Høyreklikk i en tom del av kolonnen (Tor 17.12.2026): ny hendelse på halvtimen der musa står.
                    // Klokkeslettet regnes ut når du velger, ikke når rutenettet tegnes: musa er med vilje ikke
                    // observert, så tiden i menyen var den fra forrige tegning (feiljakt 20.12.2026).
                    Button {
                        let m = min(max(Int(mus.y / time * 60) / 30 * 30, 0), 23 * 60 + 30)
                        let s = CalendarMath.klokkeslett(m, på: start)
                        ui.skjema = EventDraft(start: s, end: s.addingTimeInterval(3600))
                    } label: {
                        Label("Ny hendelse her", systemImage: "plus")
                    }
                }
                .dropDestination(for: String.self) { ids, p in
                    guard let id = ids.first, let e = calendar.event(id) else { return false }
                    // Toppen av hendelsen dit musa slapp, rundet til nærmeste kvarter
                    let min = Int((p.y / time * 60 / 15).rounded()) * 15
                    let ny = CalendarMath.klokkeslett(min, på: start)
                    if e.allDay {
                        MacFlytt.start(e, til: CalendarMath.cal.startOfDay(for: ny), calendar: calendar)
                    } else {
                        MacFlytt.start(e, til: ny, calendar: calendar)
                    }
                    return true
                }
            ForEach(plassert) { p in
                let fra = max(p.event.start, start)
                let til = min(p.event.end, slutt)
                // Etter klokka, ikke sekunder siden midnatt: døgnene klokka stilles har 23 eller 25 timer (gk-felles-17)
                let fraT = CalendarMath.klokketimer(fra, dagStart: start)
                let tilT = CalendarMath.klokketimer(til, dagStart: start)
                let y = fraT * time
                let h = max((tilT - fraT) * time, 18)
                let w = (bredde - 6) / CGFloat(p.kolonner)
                Group { if p.event.erForslag { MacForslagMerke(event: p.event) } else { blokk(p.event, fortsetter: p.event.start < start) } }
                    .frame(width: w - 2, height: h - 1)
                    .offset(x: 2 + CGFloat(p.kolonne) * w, y: y)
            }
        }
    }

    struct Plassert: Identifiable {
        let event: CalEvent
        let kolonne: Int
        let kolonner: Int
        var id: String { event.id }
    }

    /// Fordeler overlappende hendelser på kolonner
    private static func plasser(_ liste: [CalEvent], start: Date, slutt: Date) -> [Plassert] {
        let sortert = liste.sorted { ($0.start, $1.end) < ($1.start, $0.end) }
        var ut: [Plassert] = []
        var gruppe: [(CalEvent, Int)] = []
        var gruppeSlutt = Date.distantPast
        func avslutt() {
            let n = (gruppe.map { $0.1 }.max() ?? 0) + 1
            ut += gruppe.map { Plassert(event: $0.0, kolonne: $0.1, kolonner: n) }
            gruppe = []
        }
        for e in sortert {
            if e.start >= gruppeSlutt && !gruppe.isEmpty { avslutt() }
            var k = 0
            while gruppe.contains(where: { $0.1 == k && $0.0.end > e.start }) { k += 1 }
            gruppe.append((e, k))
            gruppeSlutt = max(gruppeSlutt, e.end)
        }
        if !gruppe.isEmpty { avslutt() }
        return ut
    }

    private func blokk(_ e: CalEvent, fortsetter: Bool) -> some View {
        let cal = calendar.calendar(e.calendarKey)
        let farge = cal?.color ?? Theme.accent
        let valgt = ui.valgtHendelse == e.id
        return VStack(alignment: .leading, spacing: 1) {
            Text(e.title)
                .font(.caption.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)   // brytes og klippes nederst i blokka, aldri prikker
            // Pil på dag to av en hendelse over midnatt
            ((fortsetter ? Text("\(Image(systemName: "arrow.turn.down.right")) ") : Text("")) + Text(MacRegler.tid.string(from: e.start) + "–" + MacRegler.tid.string(from: e.end)))
                .font(.caption2.monospacedDigit())
                .opacity(0.8)
            if let sted = e.location, !sted.isEmpty {
                Text(sted).font(.caption2).fixedSize(horizontal: false, vertical: true).opacity(0.8)
            }
        }
        .foregroundStyle(valgt ? Color.white : (cal?.text(for: scheme) ?? farge))
        .padding(.horizontal, 5)
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(valgt ? farge : farge.opacity(scheme == .dark ? 0.32 : 0.2), in: RoundedRectangle(cornerRadius: 5))
        .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 1.5).fill(farge).frame(width: 3) }
        .clipped()
        .contentShape(Rectangle())
        .klikk(enkelt: { ui.velg(e) }, dobbelt: { ui.rediger(e, calendar: calendar) })
        .draggable(e.id)
        .contextMenu { MacHendelseMeny(event: e) }
        .help("\(e.title)\n\(e.whenText)")
    }

    private func båndVisning(_ s: MacSpenn) -> some View {
        let cal = calendar.calendar(s.event.calendarKey)
        let farge = cal?.color ?? Theme.accent
        let valgt = ui.valgtHendelse == s.event.id
        return Text(s.event.title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(valgt ? Color.white : (cal?.text(for: scheme) ?? farge))
            .lineLimit(1)   // kutt-ok: klippes ved kanten, uten prikker
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 5)
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .clipped()
            .background(valgt ? farge : farge.opacity(scheme == .dark ? 0.32 : 0.22), in: RoundedRectangle(cornerRadius: 4))
            .contentShape(Rectangle())
            .klikk(enkelt: { ui.velg(s.event) }, dobbelt: { ui.rediger(s.event, calendar: calendar) })
            .draggable(s.event.id)
            .contextMenu { MacHendelseMeny(event: s.event) }
            .help(s.event.title)
    }

    /// Tegnes på nytt hvert minutt, så streken følger klokka når appen står åpen
    private func nåStrek(bredde: CGFloat) -> some View {
        TimelineView(.everyMinute) { kontekst in
            nåStrek(bredde: bredde, nå: kontekst.date)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func nåStrek(bredde: CGFloat, nå: Date) -> some View {
        if let i = days.firstIndex(where: { CalendarMath.cal.isDate($0, inSameDayAs: nå) }) {
            let y = CalendarMath.klokketimer(nå, dagStart: CalendarMath.cal.startOfDay(for: nå)) * time
            HStack(spacing: 0) {
                Circle().fill(Color.red).frame(width: 8, height: 8)
                Rectangle().fill(Color.red).frame(height: 1.5)
            }
            .frame(width: bredde + 4)
            .offset(x: marg + CGFloat(i) * bredde - 4, y: y - 4)
            .allowsHitTesting(false)
        }
    }
}

/// Museposisjonen i uke- og dagvisningen (se MacTimeGrid.mus)
final class MusPosisjon { var y: CGFloat = 0 }
