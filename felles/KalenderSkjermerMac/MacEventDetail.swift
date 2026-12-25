import SwiftUI
import Felles

/// Hendelsen i panelet til høyre: alt om den, og knapper for å endre, duplisere og slette.
struct MacEventDetail: View {
    let eventID: String
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @ObservedObject private var epostListe = OpprinneligEpostListe.shared
    @State private var regel: RecurrenceRule?
    @State private var dupliser = false

    var body: some View {
        if let e = calendar.event(eventID) {
            innhold(e)
                .sheet(isPresented: $dupliser) { DupliserArk(event: e) }
                .task(id: eventID) {
                    if e.recurring { regel = await calendar.recurrence(for: e) } else { regel = nil }
                }
                .task(id: eventID) { await EndringsforslagListe.shared.hent(for: e.eventID) }
        }
    }

    private func innhold(_ e: CalEvent) -> some View {
        let cal = calendar.calendar(e.calendarKey)
        let farge = cal?.color ?? Theme.accent
        let gjester = e.attendees
        // Bare samme dag, som på iPhone (Tor 10.12.2026: aldri hendelser fra dagen før eller etter; gjennomgang 12.12.2026)
        let alle = calendar.neighbors(of: e)
        let sammeDag: (CalEvent?) -> CalEvent? = { n in
            n.flatMap { Calendar.current.isDate($0.start, inSameDayAs: e.start) ? $0 : nil }
        }
        let nabo = (previous: sammeDag(alle.previous), next: sammeDag(alle.next))
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 2).fill(farge).frame(width: 4)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(e.title)
                            .font(.title2.weight(.bold))
                            .textSelection(.enabled)
                        Text(e.whenText).foregroundStyle(.secondary)
                        if e.recurring {
                            Label(regel?.description ?? "Gjentakende hendelse", systemImage: "repeat")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                        if !e.allDay, !CalendarMath.cal.isDate(e.start, inSameDayAs: e.end.addingTimeInterval(-1)) {
                            Label("Over midnatt", systemImage: "moon.stars")
                                .font(.callout)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                // Invitert: hvem som inviterte og Ja / Kanskje / Nei rett under tittel og tid, som på iPhone (Tor 12.12.2026)
                SvarPaaMotet(event: e)

                // «Bli med» før sted, som på iPhone (Tor 12.12.2026)
                if let lenke = e.videoURL ?? Self.møtelenke(e) {
                    Button { openURL(lenke) } label: {
                        KnappEtikett(tekst: "Bli med i møtet", symbol: "video", hoyde: 16)
                    }
                    .buttonStyle(.borderedProminent)
                    .help(lenke.absoluteString)
                }

                // Ny info i en e-post om denne hendelsen: forslag fra Brev (Tor 7.12.2026)
                EndringsforslagIHendelsen(event: e)

                if let sted = e.location, !sted.isEmpty {
                    Button {
                        if let q = sted.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
                           let url = URL(string: "maps://?q=" + q) { openURL(url) }
                    } label: {
                        Label(sted, systemImage: "mappin.and.ellipse").multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.link)
                    .help("Åpne i Kart")
                }
                // Reisetid og «Dra kl.» som på iPhone (Tor valgte skissen 21.12.2026)
                ReisetidRad(event: e)

                if e.alertMinutes != nil {
                    Label("Varsel: " + CalEvent.varselTekst(e.alertMinutes), systemImage: "bell")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Circle().fill(farge).frame(width: 10, height: 10)
                    Text(cal?.name ?? "Kalender")
                    if cal?.writable == false { Text("(bare lesing)").foregroundStyle(.secondary) }
                }
                .font(.callout)

                if !gjester.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(gjester.count) deltakere").font(.headline)
                        ForEach(gjester) { a in
                            HStack(spacing: 6) {
                                Image(systemName: Self.svarIkon(a))
                                    .foregroundStyle(Self.svarFarge(a))
                                    .frame(width: 16)
                                Text(a.displayName).fixedSize(horizontal: false, vertical: true)
                                Spacer()
                                Text(a.organizer ? "Arrangør" : a.statusText)
                                    .font(.callout)
                                    .foregroundStyle(.secondary)
                            }
                            .help(a.email)
                        }
                    }
                }

                // Vedlegg og møtenotater, som i Google Kalender (2.12.2026)
                VStack(alignment: .leading, spacing: 6) {
                    if !(e.vedlegg ?? []).isEmpty {
                        Text("Vedlegg").font(.headline)
                        if calendar.kanEndres(e) {
                            MacVedleggListe(vedlegg: e.vedlegg ?? [], onFjern: { v in
                                VedleggLagring.sett((e.vedlegg ?? []).filter { $0 != v }, på: e, calendar: calendar)
                            })
                        } else {
                            MacVedleggListe(vedlegg: e.vedlegg ?? [])
                        }
                    }
                    // Ikke i en kollegas jobbkalender (25.12.2026)
                    if calendar.kanEndres(e) {
                        MacVedleggKnapper(konto: calendar.googleAccounts.first { $0.id == cal?.accountID },
                                          tittel: e.title, start: e.start, end: e.end, allDay: e.allDay,
                                          sted: e.location ?? "", deltakere: e.attendees) { nye in
                            let nå = calendar.event(e.id) ?? e
                            VedleggLagring.sett((nå.vedlegg ?? []) + nye, på: nå, calendar: calendar)
                        }
                        .controlSize(.small)
                    }
                    // Feil med vedlegg vises i feilbanneret øverst (gjennomgang 21.12.2026)
                }

                // Den opprinnelige e-posten, med «Åpne i Brev» (Tor 10.12.2026, skisse B). Er notatet bare en kopi
                // av e-posten, vises e-posten i stedet for notatet.
                OpprinneligEpostIHendelsen(event: e)

                // Endret i TPO: før og nå, Godta eller Avvis – som på iPhone (Tor 18.12.2026)
                if JobbNotat.erJobb(cal?.name) {
                    TPOForslagKort(event: e, lukk: { ui.valgtHendelse = nil }, nyId: { ui.valgtHendelse = $0 })
                }

                if let notater = e.notes, !notater.isEmpty, !notatErKopiAvEposten(e) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Notater").font(.headline)
                        if JobbNotat.erJobb(cal?.name) {
                            // Vakter lesbart, som på iPhone (Tor 14.12.2026)
                            JobbNotatVisning(notater: notater, tittel: e.title)
                                .textSelection(.enabled)
                        } else {
                            Text(Self.medLenker(Notattekst.lesbar(notater)))
                                .textSelection(.enabled)
                                .font(.callout)
                        }
                    }
                }

                Divider()
                // Samme fire handlinger som på iPhone (Tor 2.12.2026): Rediger, Dupliser til en annen dag, Del, Slett.
                // Ikke for andres jobbkalendere (Tor 15.12.2026, skisse A1).
                if !calendar.erAndresJobbkalender(e.calendarKey) {
                HStack {
                    Button("Rediger") { ui.skjema = EventDraft.editing(e, recurrence: regel) }
                        .disabled(cal?.writable == false)
                    Button("Dupliser") { dupliser = true }
                        .help("Kopier hendelsen til én eller flere andre dager")
                    // Del sender en kalenderfil (Styremøte.ics), som på iPhone (Tor 12.12.2026)
                    ShareLink(item: Kalenderdeling(event: e), preview: SharePreview(e.title, image: Image(systemName: "calendar"))) {
                        Label("Del", systemImage: "square.and.arrow.up")
                    }
                    Spacer()
                    Button("Slett", role: .destructive) { ui.slettValgt = true }
                        .disabled(cal?.writable == false)
                }
                }

                // Forrige/neste hendelse samme dag står under kortet, aldri over (Tor 12.12.2026)
                // «+ Ny hendelse» samme dag, som på iPhone (Tor 15.12.2026)
                // Får de tre ikke plass på én linje i panelet, står «Ny hendelse» for seg selv over
                ViewThatFits(in: .horizontal) {
                    HStack {
                        if let p = nabo.previous { hopp(p, fram: false) }
                        Spacer()
                        nyKnapp(e)
                        Spacer()
                        if let n = nabo.next { hopp(n, fram: true) }
                    }
                    VStack(spacing: 8) {
                        nyKnapp(e)
                        HStack {
                            if let p = nabo.previous { hopp(p, fram: false) }
                            Spacer()
                            if let n = nabo.next { hopp(n, fram: true) }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private func notatErKopiAvEposten(_ e: CalEvent) -> Bool {
        guard OpprinneligEpostListe.notatErEpost(e.notes) else { return false }
        if case .funnet = epostListe.tilstand[e.id] { return true }
        return false
    }

    private func nyKnapp(_ e: CalEvent) -> some View {
        Button { ui.nyHendelse(e.start) } label: { KnappEtikett(tekst: "Ny hendelse", symbol: "plus", hoyde: 16) }
            .help("Ny hendelse denne dagen")
    }

    private func hopp(_ mål: CalEvent, fram: Bool) -> some View {
        let farge = calendar.calendar(mål.calendarKey)?.color ?? Theme.accent
        return Button {
            ui.valgtHendelse = mål.id
            ui.dato = CalendarMath.cal.startOfDay(for: mål.start)
        } label: {
            HStack(spacing: 3) {
                if !fram { Image(systemName: "chevron.left") }
                Text(mål.title).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if fram { Image(systemName: "chevron.right") }
            }
            .font(.callout.weight(.semibold))
            .frame(maxWidth: 120)
        }
        .buttonStyle(.borderedProminent)
        .tint(farge)
        .controlSize(.small)
        .help((fram ? "Neste: " : "Forrige: ") + mål.title)
    }

    /// Google Meet, Zoom, Teams eller Webex i sted eller notater
    static func møtelenke(_ e: CalEvent) -> URL? {
        // Bare ekte møteverter (feiljakt b17-07): samme sjekk som iPhone (CalEvent.videoLenke)
        CalEvent.videoLenke([e.location, e.notes])
    }

    /// Gjør nettadresser i notatene klikkbare
    static func medLenker(_ tekst: String) -> AttributedString {
        var a = AttributedString(tekst)
        guard let detektor = Notattekst.lenkefinner else { return a }   // delt, ikke ny per tegning (ytelse 22.12.2026)
        let ns = tekst as NSString
        for treff in detektor.matches(in: tekst, range: NSRange(location: 0, length: ns.length)) {
            guard let url = treff.url, ["http", "https", "mailto", "tel"].contains(url.scheme?.lowercased() ?? ""), let r = Range(treff.range, in: tekst),
                  let fra = AttributedString.Index(r.lowerBound, within: a),
                  let til = AttributedString.Index(r.upperBound, within: a) else { continue }
            a[fra..<til].link = url
        }
        return a
    }

    static func svarIkon(_ a: Attendee) -> String {
        if a.organizer { return "star.circle.fill" }
        switch a.status {
        case "accepted": return "checkmark.circle.fill"
        case "declined": return "xmark.circle.fill"
        case "tentative": return "questionmark.circle.fill"
        default: return "circle"
        }
    }

    static func svarFarge(_ a: Attendee) -> Color {
        if a.organizer { return .orange }
        switch a.status {
        case "accepted": return .green
        case "declined": return .red
        case "tentative": return .orange
        default: return .secondary
        }
    }
}

/// Panelet når ingen hendelse er valgt: dagen som er valgt
struct MacDayAgenda: View {
    let day: Date
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore
    @ObservedObject var ui = MacUI.shared

    var body: some View {
        let hendelser = calendar.visteHendelser(day)
        List {
            Section {
                if let w = weather.weather(on: day) {
                    HStack(spacing: 8) {
                        VaerIkon(navn: w.icon)
                        Text(w.temperatureText)
                        Spacer()
                        Text("Yr").font(.callout).foregroundStyle(.secondary)
                    }
                }
                if hendelser.isEmpty {
                    Text("Ingen hendelser").foregroundStyle(.secondary)
                }
                ForEach(hendelser) { e in
                    if e.erForslag {
                        // Forslaget fra Gjøreliste: klikk åpner gjøremålet, der «Godta» står
                        Button { calendar.aapneForslag() } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                MacAgendaRad(event: e, dag: day)
                                Label("Åpne i Gjøreliste", systemImage: "arrow.up.forward.app").font(.callout).foregroundStyle(.orange)
                            }
                            .padding(6)
                            .modifier(ForslagKant())
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button { ui.velg(e) } label: { MacAgendaRad(event: e, dag: day).contentShape(Rectangle()) }
                            .buttonStyle(.plain)
                            .contextMenu { MacHendelseMeny(event: e) }
                    }
                }
            } header: {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "nb_NO"))).capitalizedFirst)
                    .font(.title3.bold())
                    .foregroundStyle(.primary)
            }
        }
        .safeAreaInset(edge: .bottom) {
            Button { ui.nyHendelse(day) } label: { Label("Ny hendelse denne dagen", systemImage: "plus") }
                .buttonStyle(.borderless)
                .padding(10)
        }
    }
}

/// Én rad i dagslister og søk
struct MacAgendaRad: View {
    let event: CalEvent
    var dag: Date? = nil
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let cal = calendar.calendar(event.calendarKey)
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2)
                .fill(event.erForslag ? Color.orange : (cal?.color ?? Theme.accent))
                .frame(width: 4)
            VStack(alignment: .leading, spacing: 2) {
                Text(event.title).fontWeight(.medium)
                Text(tidTekst).font(.callout).foregroundStyle(.secondary)
                if let sted = event.location, !sted.isEmpty {
                    Text(sted).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var tidTekst: String {
        if event.allDay { return "Hele dagen" }
        let t = MacRegler.tid
        if CalendarMath.cal.isDate(event.start, inSameDayAs: event.end.addingTimeInterval(-1)) {
            return t.string(from: event.start) + "–" + t.string(from: event.end)
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "EEE HH:mm"
        return f.string(from: event.start) + " – " + f.string(from: event.end)
    }
}

/// Søk i hendelsene: treff fra det som er hentet med en gang, resten fra Google etter et øyeblikk
struct MacSearchResults: View {
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared
    @State private var treff: [CalEvent] = []
    @State private var søker = false
    @State private var feil: String?

    private var tekst: String { ui.søk.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        let iDag = CalendarMath.cal.startOfDay(for: Date())
        let viste = calendar.ferske(treff)   // en hendelse som slettes eller endres herfra, følger med (feiljakt 25.12.2026)
        let kommende = gruppert(viste.filter { $0.end > Date() || $0.start >= iDag })
        let tidligere = gruppert(viste.filter { !($0.end > Date() || $0.start >= iDag) }).reversed()
        List(selection: Binding(get: { ui.valgtHendelse }, set: { id in
            ui.valgtHendelse = id
            if let id, let e = calendar.event(id) { ui.dato = CalendarMath.cal.startOfDay(for: e.start); ui.visPanel = true }
        })) {
            ForEach(kommende, id: \.0) { dag, liste in seksjon(dag, liste) }
            if !tidligere.isEmpty {
                Section { EmptyView() } header: { Text("Tidligere").font(.title3.bold()).foregroundStyle(.primary) }
                ForEach(Array(tidligere), id: \.0) { dag, liste in seksjon(dag, liste) }
            }
        }
        .overlay {
            if viste.isEmpty {
                if søker { ProgressView("Søker") }
                else if let feil { ContentUnavailableView("Søket feilet", systemImage: "exclamationmark.triangle", description: Text(feil)) }
                else { ContentUnavailableView.search(text: tekst) }
            }
        }
        .task(id: tekst) {
            feil = nil
            søker = true
            // Kort pause og søk utenfor hovedtråden, som på iPhone (ytelse 22.12.2026)
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            let lokale = await calendar.lokaleTreff(tekst)
            guard !Task.isCancelled else { return }
            treff = unike(lokale)
            try? await Task.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            do {
                let fra = try await calendar.search(tekst)
                guard !Task.isCancelled else { return }
                let etter = await calendar.lokaleTreff(tekst)
                guard !Task.isCancelled else { return }
                treff = unike(etter + fra)
            } catch {
                guard !Task.isCancelled else { return }
                feil = KalenderApp.beskriv(error)
            }
            søker = false
        }
    }

    private func seksjon(_ dag: Date, _ liste: [CalEvent]) -> some View {
        Section(dag.formatted(.dateTime.weekday(.wide).day().month(.wide).year().locale(Locale(identifier: "nb_NO"))).capitalizedFirst) {
            ForEach(liste) { e in MacAgendaRad(event: e).tag(e.id) }
        }
    }

    private func gruppert(_ l: [CalEvent]) -> [(Date, [CalEvent])] {
        let d = Dictionary(grouping: l) { CalendarMath.cal.startOfDay(for: $0.start) }
        return d.keys.sorted().map { ($0, d[$0]!.sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }) }
    }

    private func unike(_ l: [CalEvent]) -> [CalEvent] {
        var sett = Set<String>()
        return l.filter { sett.insert($0.id).inserted }
    }
}
