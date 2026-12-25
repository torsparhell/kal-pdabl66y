import SwiftUI

/// Felles regler for visningene (samme som på iPhone, se almanakk-ios/DESIGN.md)
enum MacRegler {
    /// Heldags, flerdags og hendelser med klokkeslett over midnatt (nattevakter) vises som bånd
    static func erBånd(_ e: CalEvent) -> Bool { e.erBaand }

    static let tid: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()
}

/// Et bånd innen én uke (eller én rad med dager)
struct MacSpenn: Identifiable {
    let event: CalEvent
    let fra: Int
    let til: Int
    /// Hvor båndet tegnes, i dagkolonner. Vanlige bånd dekker hele dager; nattevakter i
    /// Jobb-kalenderen er midtstilt over midnatt i månedsvisningen (`Nattbaand`, Tor 8.12.2026).
    var x0: Double
    var x1: Double
    var linje = 0
    /// Resten av en vakt som begynte i uka før
    var slutten = false
    var id: String { event.id }

    init(event: CalEvent, fra: Int, til: Int, x0: Double? = nil, x1: Double? = nil) {
        self.event = event
        self.fra = fra
        self.til = til
        self.x0 = x0 ?? Double(fra)
        self.x1 = x1 ?? Double(til + 1)
    }

    /// Fordeler båndene på linjer så de ikke overlapper (lengste først).
    /// `forsteDag` og `kalenderNavn` gis bare fra månedsvisningen: da blir nattevakter i
    /// Jobb-kalenderen midtstilt over midnatt.
    static func legg(_ dager: [[CalEvent]], bånd: (CalEvent) -> Bool,
                     forsteDag: Date? = nil, nesteMandag: [CalEvent] = [], vaktslutt: Vaktslutt = .skjult, kortDobbelttur: Bool = false,
                     kalenderNavn: (CalEvent) -> String? = { _ in nil }) -> [MacSpenn] {
        var spenn: [MacSpenn] = []
        var sett = Set<String>()
        for i in 0...dager.count {
            for e in i < dager.count ? dager[i] : nesteMandag where !sett.contains(e.id) {
                let vakt = forsteDag != nil && Nattbaand.gjelder(e, kalenderNavn: kalenderNavn(e))
                guard vakt || bånd(e) else { continue }
                sett.insert(e.id)
                if let forsteDag, vakt {
                    // Slutten av søndagsvakta: skjult, avkortet eller lang nok til hele navnet (Tor 23.12.2026)
                    let slutten = Nattbaand.erSlutten(e, forsteDag: forsteDag)
                    if slutten && vaktslutt == .skjult { continue }
                    var p = Nattbaand.plass(e, forsteDag: forsteDag, dager: dager.count)
                    if slutten && vaktslutt == .heleTeksten {
                        let tittel = JobbNotat.kortTittel(e.title, kalendernavn: kalenderNavn(e))
                        p.til = max(p.til, Nattbaand.breddeForTekst(tittel, dagbredde: 100))
                    }
                    guard p.til > p.fra else { continue }
                    let første = max(0, Int(p.fra.rounded(.down)))
                    let siste = min(dager.count - 1, Int(p.til.rounded(.up)) - 1)
                    var s = MacSpenn(event: e, fra: første, til: max(første, siste), x0: p.fra, x1: p.til)
                    s.slutten = slutten
                    spenn.append(s)
                    continue
                }
                var siste = i
                while siste < dager.count - 1 && dager[siste + 1].contains(where: { $0.id == e.id }) { siste += 1 }
                var s = MacSpenn(event: e, fra: i, til: siste)
                // Dobbelttur: båndet slutter tidlig den siste dagen, som nattevaktene (Tor 23.12.2026)
                if let forsteDag, kortDobbelttur, Nattbaand.erDobbelttur(e, kalenderNavn: kalenderNavn(e)),
                   Nattbaand.sluttKolonne(e, forsteDag: forsteDag) == siste {
                    s.x1 = Double(siste) + Nattbaand.dobbeltturSlutt
                    // Bare siste morgen ligger i denne uka: samme valg som for andre søndagsvakter
                    s.slutten = siste == 0 && e.start < forsteDag
                    if s.slutten && vaktslutt == .skjult { continue }
                    if s.slutten && vaktslutt == .heleTeksten {
                        let tittel = JobbNotat.kortTittel(e.title, kalendernavn: kalenderNavn(e))
                        s.x1 = max(s.x1, Nattbaand.breddeForTekst(tittel, dagbredde: 100))
                    }
                }
                spenn.append(s)
            }
        }
        spenn.sort { ($0.x0, $1.x1 - $1.x0, $0.event.title) < ($1.x0, $0.x1 - $0.x0, $1.event.title) }
        var slutter: [Double] = []
        for k in spenn.indices {
            if let l = slutter.firstIndex(where: { $0 <= spenn[k].x0 + 0.0001 }) {
                spenn[k].linje = l
                slutter[l] = spenn[k].x1
            } else {
                spenn[k].linje = slutter.count
                slutter.append(spenn[k].x1)
            }
        }
        return spenn
    }
}

/// Månedsvisningen ruller jevnt gjennom ukene, som på iPhone (Tor 3.12.2026).
/// Pilene, «I dag» og valgt dato flytter visningen; rulling endrer bare måneden i tittelen.
struct MacMonthView: View {
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared
    @State private var toppUke: Date?
    @State private var uker: [Date] = MacMonthView.lagUker(rundt: Date())
    /// Hvor mange uker som vises på skjermen om gangen
    private let synligeUker = 6

    private static func lagUker(rundt dato: Date) -> [Date] {
        let første = CalendarMath.add(.weekOfYear, -104, to: CalendarMath.monday(of: dato))
        return (0..<260).map { CalendarMath.add(.weekOfYear, $0, to: første) }
    }

    /// Mandagen øverst når en måned skal vises (uka med den 1.)
    private func toppFor(_ dato: Date) -> Date { CalendarMath.monday(of: CalendarMath.startOfMonth(dato)) }

    private var måned: Date {
        ui.synligMåned ?? CalendarMath.startOfMonth(ui.dato)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Text("").frame(width: 28)
                ForEach(["man.", "tir.", "ons.", "tor.", "fre.", "lør.", "søn."], id: \.self) { d in
                    Text(d)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.trailing, 8)
                }
            }
            .padding(.vertical, 6)
            Divider()
            GeometryReader { geo in
                let høyde = geo.size.height / CGFloat(synligeUker)
                ScrollView(.vertical) {
                    LazyVStack(spacing: 0) {
                        ForEach(uker, id: \.self) { man in
                            MacUkeRad(mandag: man, høyde: høyde, måned: måned)
                                .id(man)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollPosition(id: $toppUke, anchor: .top)
                .scrollIndicators(.automatic)
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .gesture(MagnifyGesture().onEnded { v in if v.magnification > 1.3 { ui.visning = .uke } })
        .onAppear {
            sørgForUke(toppFor(ui.dato))
            toppUke = toppFor(ui.dato)
            ui.synligMåned = CalendarMath.startOfMonth(ui.dato)
        }
        .onDisappear { ui.synligMåned = nil }
        .onChange(of: toppUke) { _, man in
            guard let man else { return }
            // Måneden som fyller mest av skjermen: torsdagen i uke nr. 2 fra toppen
            let ny = CalendarMath.startOfMonth(CalendarMath.add(.day, 10, to: man))
            if ny != ui.synligMåned { ui.synligMåned = ny }
            // Nær kanten: legg til flere uker, så rullingen aldri stopper
            if let i = uker.firstIndex(of: man), i > uker.count - 30 {
                let siste = uker[uker.count - 1]
                uker += (1...104).map { CalendarMath.add(.weekOfYear, $0, to: siste) }
            }
        }
        .onChange(of: ui.synligMåned) { _, m in
            guard let m else { return }
            Task { await calendar.ensureLoaded(around: m, vist: true) }
        }
        // Valgt dag utenfor ukene du ser (pilene, «I dag», søk): rull dit
        .onChange(of: ui.dato) { _, _ in visValgtDag() }
        // «I dag» når i dag alt er valgt, men du har rullet bort: datoen er den samme, så bare hoppet sier fra (22.12.2026)
        .onChange(of: ui.hopp) { _, _ in visValgtDag() }
    }

    /// Ruller til den valgte dagen når uka den ligger i, ikke er på skjermen
    private func visValgtDag() {
        let man = CalendarMath.monday(of: ui.dato)
        if let topp = toppUke, man >= topp, man < CalendarMath.add(.weekOfYear, synligeUker, to: topp) { return }
        let mål = toppFor(ui.dato)
        sørgForUke(mål)
        withAnimation(.snappy) { toppUke = mål }
    }

    /// Lager ukene på nytt hvis datoen ligger utenfor det som finnes
    private func sørgForUke(_ man: Date) {
        guard let første = uker.first, let siste = uker.last, man < CalendarMath.add(.weekOfYear, 10, to: første) || man > CalendarMath.add(.weekOfYear, -10, to: siste) else { return }
        uker = Self.lagUker(rundt: man)
    }
}

/// Én uke i månedsvisningen
struct MacUkeRad: View {
    let mandag: Date
    let høyde: CGFloat
    /// Måneden som vises (dagene utenfor er dempet)
    var måned: Date? = nil
    @AppStorage(Vaktslutt.nokkel) private var vaktslutt = Vaktslutt.skjult
    @AppStorage(VaktsluttStil.nokkel) private var vaktsluttStil = VaktsluttStil.skravert
    @AppStorage(Nattbaand.kortDobbelttur) private var kortDobbelttur = true
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var ui = MacUI.shared

    private let topp: CGFloat = 24
    private let linje: CGFloat = 17

    var body: some View {
        let dager = (0..<7).map { CalendarMath.add(.day, $0, to: mandag) }
        let hendelser = dager.map { calendar.visteHendelser($0) }
        let navn: (CalEvent) -> String? = { calendar.calendar($0.calendarKey)?.name }
        // Vakter som begynner natt til mandag, hører til søndagen i denne uka (Tor 23.12.2026)
        let nesteMandag = calendar.visteHendelser(CalendarMath.add(.day, 7, to: mandag))
            .filter { Nattbaand.starterOmNatta($0) && Nattbaand.gjelder($0, kalenderNavn: navn($0)) }
        let spenn = MacSpenn.legg(hendelser, bånd: MacRegler.erBånd, forsteDag: mandag,
                                  nesteMandag: nesteMandag, vaktslutt: vaktslutt, kortDobbelttur: kortDobbelttur, kalenderNavn: navn)
        let linjer = max(1, Int((høyde - topp - 4) / linje))

        HStack(spacing: 0) {
            Text("\(CalendarMath.weekNumber(mandag))")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.tertiary)
                .frame(width: 28, alignment: .center)
                .padding(.top, 6)
                .frame(maxHeight: .infinity, alignment: .top)
            GeometryReader { geo in
                let bredde = geo.size.width / 7
                ZStack(alignment: .topLeading) {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            let dekker = spenn.filter { $0.fra <= i && $0.til >= i }
                            let brukt = min((dekker.map { $0.linje + 1 }.max() ?? 0), linjer)
                            dagCelle(dager[i],
                                     tidsatte: hendelser[i].filter { !MacRegler.erBånd($0) && !Nattbaand.gjelder($0, kalenderNavn: navn($0)) },
                                     reservert: brukt,
                                     skjulteBånd: dekker.filter { $0.linje >= linjer }.count,
                                     linjer: linjer)
                                .frame(width: bredde, height: høyde, alignment: .topLeading)
                                .clipped()
                        }
                    }
                    ForEach(spenn.filter { $0.linje < linjer }) { s in
                        if s.event.erForslag {
                            MacForslagMerke(event: s.event)
                                .frame(width: CGFloat(s.x1 - s.x0) * bredde - 4, height: linje - 2)
                                .offset(x: CGFloat(s.x0) * bredde + 2, y: topp + CGFloat(s.linje) * linje)
                        } else {
                            bånd(s, bredde: bredde)
                        }
                    }
                }
            }
        }
        .frame(height: høyde)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func dagCelle(_ dag: Date, tidsatte: [CalEvent], reservert: Int, skjulteBånd: Int, linjer: Int) -> some View {
        let iMåned = CalendarMath.sameMonth(dag, måned ?? ui.dato)
        let iDag = CalendarMath.cal.isDateInToday(dag)
        let valgt = CalendarMath.cal.isDate(dag, inSameDayAs: ui.dato)
        let plass = max(0, linjer - reservert)
        let viste = tidsatte.count > plass ? Array(tidsatte.prefix(max(0, plass - 1))) : tidsatte
        let skjult = tidsatte.count - viste.count + skjulteBånd

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                if let w = weather.weather(on: dag) {
                    Image(systemName: w.icon).symbolRenderingMode(.multicolor).font(.caption2)
                        .help(w.temperatureText)
                }
                Spacer()
                Text(CalendarMath.day(dag) == 1 && !iMåned ? dag.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO"))) : "\(CalendarMath.day(dag))")
                    .font(.callout.weight(iDag ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(iDag ? Color.white : iMåned ? Color.primary : Color.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background { if iDag { Capsule().fill(Color.red) } }
            }
            .frame(height: topp)
            .padding(.horizontal, 4)
            Color.clear.frame(height: CGFloat(reservert) * linje)
            ForEach(viste) { e in
                if e.erForslag {
                    MacForslagMerke(event: e).padding(.horizontal, 2).frame(height: linje - 1).padding(.bottom, 1)
                } else {
                    MacHendelseLinje(event: e, dag: dag)
                        .frame(height: linje)
                }
            }
            if skjult > 0 {
                Text("\(skjult) til")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 6)
                    .frame(height: linje)
            }
            Spacer(minLength: 0)
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(valgt ? Theme.accent.opacity(0.08) : iMåned ? Color.clear : Color.primary.opacity(0.025))
        .overlay(alignment: .leading) { Rectangle().fill(Color(nsColor: .separatorColor).opacity(0.6)).frame(width: 0.5) }
        .contentShape(Rectangle())
        // Klikk uten ventetid (Tor 21.12.2026)
        .klikk(enkelt: {
            ui.dato = dag
            ui.valgtHendelse = nil
        }, dobbelt: { ui.nyHendelse(dag) })
        .contextMenu {
            // Høyreklikk i en tom del av ruta (Tor 17.12.2026); hendelsene har sin egen meny
            Button { ui.nyHendelse(dag) } label: { Label("Ny hendelse", systemImage: "plus") }
        }
        .dropDestination(for: String.self) { ids, _ in
            guard let id = ids.first, let e = calendar.event(id) else { return false }
            let dager = CalendarMath.cal.dateComponents([.day], from: CalendarMath.cal.startOfDay(for: e.start), to: dag).day ?? 0
            MacFlytt.start(e, til: CalendarMath.add(.day, dager, to: e.start), calendar: calendar)
            return true
        }
    }

    private func bånd(_ s: MacSpenn, bredde: CGFloat) -> some View {
        let cal = calendar.calendar(s.event.calendarKey)
        // Vakt endret i TPO: oransje bånd med ⚠, som på iPhone (Tor 20.12.2026)
        let endret = JobbNotat.erJobb(cal?.name) && JobbNotat.harForslag(s.event.notes)
        let farge = endret ? Color.orange : (cal?.color ?? Theme.accent)
        let valgt = ui.valgtHendelse == s.event.id
        let stil = s.slutten ? vaktsluttStil : .vanlig
        let tittel = JobbNotat.kortTittel(s.event.title, kalendernavn: cal?.name)
        // Vakter uten parentesen bak, bare her i månedsoversikten (Tor 14.12.2026); hele tittelen i hjelpeteksten
        return (endret ? Text("\(Image(systemName: "exclamationmark.triangle.fill")) \(tittel)") : Text(tittel))
            .font(.caption.weight(.semibold))
            .foregroundStyle(valgt ? Color.white : (endret ? Color.orange : (cal?.text(for: scheme) ?? farge)))
            .lineLimit(1)   // kutt-ok: klippes ved kanten av båndet, uten prikker
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 5)
            .frame(width: CGFloat(s.x1 - s.x0) * bredde - 4, height: linje - 2, alignment: .leading)
            .clipped()
            .background {
                if stil == .skravert && !valgt { Skravering(farge: farge).clipShape(RoundedRectangle(cornerRadius: 4)) }
            }
            .background(valgt ? farge : farge.opacity((scheme == .dark ? 0.42 : 0.22) * stil.styrke), in: RoundedRectangle(cornerRadius: 4))
            .overlay {
                if !valgt && (endret || scheme == .dark) {
                    RoundedRectangle(cornerRadius: 4).strokeBorder(farge.opacity(endret ? 1 : 0.75), lineWidth: endret ? 1.5 : 0.75)
                }
            }
            .contentShape(Rectangle())
            .klikk(enkelt: { ui.velg(s.event); ui.dato = CalendarMath.add(.day, s.fra, to: mandag) },
                   dobbelt: { ui.rediger(s.event, calendar: calendar) })
            .draggable(s.event.id)
            .contextMenu { MacHendelseMeny(event: s.event) }
            .help(s.event.title)
            .offset(x: CGFloat(s.x0) * bredde + 2, y: topp + CGFloat(s.linje) * linje)
    }
}

/// Én hendelse med klokkeslett i en dagrute: prikk, tid og tittel
struct MacHendelseLinje: View {
    let event: CalEvent
    let dag: Date
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared

    var body: some View {
        let kal = calendar.calendar(event.calendarKey)
        let endret = JobbNotat.erJobb(kal?.name) && JobbNotat.harForslag(event.notes)
        let farge = endret ? Color.orange : (kal?.color ?? Theme.accent)
        let valgt = ui.valgtHendelse == event.id
        HStack(spacing: 4) {
            // Vakt endret i TPO: ⚠ i stedet for prikken (Tor 20.12.2026)
            if endret { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8, weight: .bold)).foregroundStyle(valgt ? .white : .orange) }
            else { Circle().fill(farge).frame(width: 6, height: 6) }
            Text(MacRegler.tid.string(from: event.start))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(valgt ? Color.white.opacity(0.85) : Color.secondary)
                .fixedSize()   // klokkeslettet skal aldri bli «09…» (Tor 23.12.2026)
            Text(JobbNotat.kortTittel(event.title, kalendernavn: calendar.calendar(event.calendarKey)?.name))
                .font(.caption)
                .foregroundStyle(valgt ? Color.white : Color.primary)
                .lineLimit(1)   // kutt-ok: klippes ved kanten, uten prikker
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 5)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .background { if valgt { RoundedRectangle(cornerRadius: 4).fill(farge) } }
        .padding(.horizontal, 2)
        .contentShape(Rectangle())
        .klikk(enkelt: { ui.velg(event); ui.dato = dag }, dobbelt: { ui.rediger(event, calendar: calendar) })
        .draggable(event.id)
        .contextMenu { MacHendelseMeny(event: event) }
        .help("\(event.title)\n\(event.whenText)")
    }
}

/// Høyreklikk-menyen på en hendelse
struct MacHendelseMeny: View {
    let event: CalEvent
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared

    var body: some View {
        // Andres jobbkalendere: bare Åpne, og uten skrivetilgang ingen Rediger, Flytt eller Slett – som på iPhone (feiljakt 25.12.2026)
        if calendar.erAndresJobbkalender(event.calendarKey) {
            Button { ui.velg(event) } label: { Label("Åpne", systemImage: "info.circle") }
        } else {
            egne(kanEndres: calendar.kanEndres(event))
        }
    }

    @ViewBuilder private func egne(kanEndres: Bool) -> some View {
        // Menyer bruker symboler, ikke prikker (Tor 21.12.2026)
        if kanEndres {
            Button { ui.skjema = EventDraft.editing(event) } label: { Label("Rediger", systemImage: "pencil") }
        }
        Button {
            var d = EventDraft.editing(event)
            d.existing = nil
            d.recurrence = nil
            ui.skjema = d
        } label: { Label("Dupliser", systemImage: "plus.square.on.square") }
        Button { ui.dupliser = event } label: { Label("Dupliser til andre dager", systemImage: "calendar.badge.plus") }
        if kanEndres {
            Button("Flytt til dagen etter") {
                MacFlytt.start(event, til: CalendarMath.add(.day, 1, to: event.start), calendar: calendar)
            }
        }
        Divider()
        Button("Kopier") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(event.title + "\n" + event.whenText.replacingOccurrences(of: "\n", with: " ")
                                           + ((event.location?.isEmpty == false) ? "\n" + event.location! : ""), forType: .string)
        }
        if kanEndres {
            Divider()
            Button(role: .destructive) {
                ui.valgtHendelse = event.id
                ui.slettValgt = true
            } label: { Label("Slett", systemImage: "trash") }
        }
    }
}
