import SwiftUI
import Felles

/// Kompakt hendelseskort. Trykk på et felt for å gå rett til redigering av det feltet.
struct EventDetailView: View {
    @State var eventID: String
    /// Tilpass arkets høyde til innholdet (når kortet vises alene)
    var fitsSheet = false

    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject private var epostListe = OpprinneligEpostListe.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// Lukker hele arket (dagslista også), så du står i månedsvisningen etter sletting (Tor 18.12.2026)
    @Environment(\.lukkKalenderArk) private var lukkArk

    @State private var editing: EditRequest?
    @State private var askDelete = false
    @State private var deleting = false
    @State private var error: String?
    @State private var rule: RecurrenceRule?
    @State private var contentHeight: CGFloat = 300
    @State private var dupliser = false

    private struct EditRequest: Identifiable {
        let id = UUID()
        let draft: EventDraft
        let focus: EditorField
        /// Bare det lille arket «Endre tid» (Tor 12.12.2026)
        var bareTid = false
    }

    private var event: CalEvent? { calendar.event(eventID) }

    var body: some View {
        Group {
            if let event {
                card(event)
            } else {
                ContentUnavailableView("Hendelsen finnes ikke lenger", systemImage: "calendar")
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        // Arket fra kalenderen: ingen tittellinje og ingen tilbakeknapp – sveip ned eller trykk på kalenderen (Tor 2.12.2026)
        .toolbar(fitsSheet ? .hidden : .automatic, for: .navigationBar)
        .presentationDragIndicator(fitsSheet ? .visible : .automatic)
        .sensoryFeedback(.selection, trigger: eventID)
        // «+» nederst i søylen: ny hendelse samme dag, i det vanlige skjemaet (Tor 15.12.2026)
        .toolbar {
            if let event {
                // Slett i søylen (Tor 18.12.2026). Over «+», og alltid med spørsmål først, så den ikke trykkes ved et uhell.
                if !calendar.erAndresJobbkalender(event.calendarKey), calendar.calendar(event.calendarKey)?.writable != false {
                    ToolbarItem(placement: .bottomBar) {
                        Button(role: .destructive) { slettTrykk(event) } label: { Label("Slett", systemImage: "trash") }
                            .tint(.red)
                            .disabled(deleting)
                    }
                }
                ToolbarItem(placement: .bottomBar) {
                    Button {
                        editing = EditRequest(draft: EventDraft.at(event.start), focus: .title)
                    } label: { Label("Ny hendelse", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Ny hendelse denne dagen")
                }
            }
        }
        .sheet(item: $editing) { request in
            EventEditorView(draft: request.draft, focus: request.focus, bareTid: request.bareTid) { newID in
                if let newID { eventID = newID } else { dismiss() }
            }
        }
        .sheet(isPresented: $dupliser) {
            if let event { DupliserArk(event: event) }
        }
        .task(id: eventID) {
            rule = nil
            if let event, event.recurring { rule = await calendar.recurrence(for: event) }
        }
        .task(id: eventID) {
            if let event { await EndringsforslagListe.shared.hent(for: event.eventID) }
        }
        // Vakt med endring i TPO: kortet åpner i full høyde, så Godta og Avvis synes med en gang (Tor 20.12.2026)
        .modifier(FitSheet(enabled: fitsSheet, height: contentHeight + 64, stor: JobbNotat.harForslag(event?.notes)))
    }

    // MARK: Kortet

    static func videoNavn(_ u: URL) -> String {
        let h = u.host()?.lowercased() ?? ""
        if h.contains("teams") { return "Bli med i Teams" }
        if h.contains("zoom") { return "Bli med i Zoom" }
        if h.contains("meet.google") { return "Bli med i Google Meet" }
        if h.contains("webex") { return "Bli med i Webex" }
        return "Bli med i videomøtet"
    }

    private func card(_ event: CalEvent) -> some View {
        let dag = dagensAndre(event)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Tor 12.12.2026: hendelsen selv alltid øverst. Dagens andre hendelser (alle den dagen, bare
                // samme dag – Tor 10.12.2026) står samlet under kortet og knappene, aldri over.
                hovedkort(event)

                // Ny info i en e-post om denne hendelsen: forslag fra Brev (Tor 7.12.2026)
                EndringsforslagIHendelsen(event: event, topp: 8)

                // Endret i TPO: før og nå, Godta eller Avvis (Tor 18.12.2026)
                TPOForslagKort(event: event, lukk: lukkAlt, nyId: { eventID = $0 })
                    .padding(.top, 8)

                seIJobb(event)

                // Andres jobbkalendere: ingen Rediger/Dupliser/Del/Slett (Tor 15.12.2026, skisse A1)
                if !calendar.erAndresJobbkalender(event.calendarKey) {
                    handlinger(event)
                }

                if let error {
                    Text(error).font(.footnote).foregroundStyle(.red).padding(.top, 6)
                }

                if !dag.før.isEmpty || !dag.etter.isEmpty {
                    Text("Samme dag")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 10)
                }
                ForEach(dag.før) { naboRad($0, forward: false) }
                ForEach(dag.etter) { naboRad($0, forward: true) }
            }
            .padding(.horizontal, 16)
            .padding(.top, fitsSheet ? 18 : 4)
            .padding(.bottom, 16)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // Valgboksen bare når det er et ekte valg: serie (bare denne / alle) eller møte med andre (slett / skjul).
        // Ellers slettes det med en gang, med angre-boble (designgjennomgang 20.12.2026). Knappene sier hele handlingen.
        .confirmationDialog("Slett", isPresented: $askDelete, titleVisibility: .hidden) {
            let avlys = event.megSomGjest == nil && harAndre(event) ? " og send avlysning" : ""
            if event.recurring {
                Button("Slett bare denne" + avlys, role: .destructive) { Task { await delete(event, .this) } }
                Button("Slett denne og alle senere" + avlys, role: .destructive) { Task { await delete(event, .following) } }
                Button("Slett hele serien" + avlys, role: .destructive) { Task { await delete(event, .all) } }
            } else {
                Button(avlys.isEmpty ? "Slett fra kalenderen" : "Slett og send avlysning", role: .destructive) {
                    Task { await delete(event, .this) }
                }
            }
            // «Skjul» (Tor 3.12.2026): fjerner møtet bare fra din kalender – ingen avlysning til deltakerne
            if harAndre(event) {
                if event.recurring {
                    Button("Skjul bare denne i min kalender") { skjul(event, serie: false) }
                    Button("Skjul hele serien i min kalender") { skjul(event, serie: true) }
                } else {
                    Button("Skjul bare i min kalender") { skjul(event, serie: false) }
                }
            }
            Button("Avbryt", role: .cancel) {}
        }
    }

    /// Hendelsen selv, uthevet. Trykk på et felt for å endre det.
    private func hovedkort(_ event: CalEvent) -> some View {
        let cal = calendar.calendar(event.calendarKey)
        let guests = event.attendees
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(cal?.color ?? Theme.accent)
                    .frame(width: 5)
                VStack(alignment: .leading, spacing: 0) {
                    row(event, .title) {
                        Text(event.title)
                            .font(.title3.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    tidRad(event)
                    // Invitert: hvem som inviterte og Ja / Kanskje / Nei rett under tittel og tid (Tor 12.12.2026)
                    if event.megSomGjest != nil {
                        SvarPaaMotet(event: event)
                            .padding(.vertical, 6)
                    }
        // Videomøte (0.9): «Bli med» rett fra kortet, som i Fantastical
        if let video = event.videoURL ?? CalEvent.videoLenke([event.location, event.notes]) {
            Link(destination: video) {
                Label(Self.videoNavn(video), systemImage: "video.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .padding(.vertical, 6)
        }
        // «Ingen varsel» vises ikke – bare et varsel som finnes (Tor 14.12.2026). Varsel legges til via Rediger.
        if let m = event.alertMinutes, m != -1 {
            row(event, .alert) {
                Label("Varsel " + CalEvent.varselTekst(m).lowercased(), systemImage: "bell")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        if event.recurring {
            row(event, .repeatRule) {
                Label(rule?.description ?? "Gjentakende hendelse", systemImage: "repeat")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }

                }
            }

            Divider().padding(.vertical, 6)

            if let location = event.location, !location.isEmpty {
            // Trykk på teksten endrer stedet som før; «Kart» til høyre åpner det i Kart, som på Mac (Tor 12.12.2026, skisse 3)
            HStack(alignment: .center, spacing: 8) {
                row(event, .location) {
                    Label(location, systemImage: "mappin.and.ellipse")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let kart = Self.kartLenke(location) {
                    Button { openURL(kart) } label: {
                        Label("Kart", systemImage: "map")
                            .font(.footnote.weight(.semibold))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Åpne stedet i Kart")
                }
            }
            // Reisetid og «Dra kl.» (forslag 20.12.2026)
            ReisetidRad(event: event)
        }
        row(event, .calendar) {
            HStack(spacing: 8) {
                Circle().fill(cal?.color ?? Theme.accent).frame(width: 10, height: 10)
                Text(cal?.name ?? "Kalender").font(.subheadline).fixedSize(horizontal: false, vertical: true)
            }
        }
        if !guests.isEmpty {
            row(event, .attendees) {
                VStack(alignment: .leading, spacing: 2) {
                    Label("\(guests.count) deltakere", systemImage: "person.2")
                        .font(.subheadline)
                    ForEach(guests.prefix(4)) { a in
                        Text("\(a.displayName) · \(a.organizer ? "arrangør" : a.statusText.lowercased())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if guests.count > 4 {
                        Text("+ \(guests.count - 4) til").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        // Vedlegg under deltakerne, som på Mac: én boble per vedlegg, trykk åpner fila eller lenken (Tor 12.12.2026, skisse 3)
        if let vedlegg = event.vedlegg, !vedlegg.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Label("Vedlegg", systemImage: "paperclip")
                    .font(.subheadline)
                    .padding(.top, 5)
                ForEach(vedlegg) { v in
                    Button { openURL(v.url) } label: {
                        Label(v.tittel, systemImage: "paperclip")
                            .font(.caption)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Vedlegg: " + v.tittel)
                    .accessibilityHint("Åpner vedlegget")
                }
            }
        }
        if let notes = event.notes, !notes.isEmpty, !notatErKopiAvEposten(event) {
            row(event, .notes) {
                if JobbNotat.erJobb(cal?.name) {
                    // Vakter: hele notatet, lesbart – dagsverket som overskrift og én oppgave per linje (Tor 14.12.2026)
                    JobbNotatVisning(notater: notes, tittel: event.title)
                } else {
                    Text(Notattekst.lesbar(notes))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
            }
            // Lenkene i notatet som egne trykkbare rader; trykk på selve notatet endrer det som før (Tor 12.12.2026, skisse 3)
            ForEach(Self.lenker(i: notes), id: \.absoluteString) { lenke in
                Button { openURL(lenke) } label: {
                    Label(Self.lenkeTekst(lenke), systemImage: "link")
                        .font(.footnote)
                        .foregroundStyle(.tint)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Åpner lenken")
            }
        }
        // Den opprinnelige e-posten, med «Åpne i Brev» (Tor 10.12.2026, skisse B)
        OpprinneligEpostIHendelsen(event: event)

        }
        .padding(12)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: Kart og lenker (Tor 12.12.2026, skisse 3)

    /// Stedet som søk i Kart (samme måte som på Mac). Er «stedet» en nettadresse (videomøte), vises ikke knappen.
    static func kartLenke(_ sted: String) -> URL? {
        let tekst = sted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tekst.isEmpty, !tekst.lowercased().hasPrefix("http") else { return nil }
        var tillatt = CharacterSet.urlQueryAllowed
        tillatt.remove(charactersIn: "&+=?#")
        guard let q = tekst.addingPercentEncoding(withAllowedCharacters: tillatt) else { return nil }
        return URL(string: "maps://?q=" + q)
    }

    /// Nettadressene i notatet (bare http og https), hver bare én gang og høyst seks – også lenker bak tekst i HTML
    static func lenker(i tekst: String) -> [URL] { Notattekst.lenker(tekst) }

    /// «docs.google.com/document/d»: domenet og starten av stien, kortet ved en skråstrek (aldri med ellipse)
    static func lenkeTekst(_ url: URL) -> String {
        var vert = url.host() ?? url.absoluteString
        if vert.hasPrefix("www.") { vert.removeFirst(4) }
        var sti = ""
        for del in url.path(percentEncoded: false).split(separator: "/") {
            if sti.count + del.count + 1 > 28 { break }
            sti += "/" + del
        }
        return vert + sti
    }

    /// Tidsraden er en egen knapp med blyant som åpner det lille arket «Endre tid» (Tor 12.12.2026)
    private func tidRad(_ event: CalEvent) -> some View {
        let writable = calendar.calendar(event.calendarKey)?.writable != false
        return Button {
            edit(event, .time, bareTid: true)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(event.whenText)
                    .font(.subheadline)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                if writable {
                    Image(systemName: "pencil")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tint)
                }
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(event.whenText)
        .accessibilityHint(writable ? "Endre tid" : "")
    }

    /// Forrige/neste hendelse som en dempet rad med klokkeslett og kalenderfarge, som i dagsbolken
    private func naboRad(_ target: CalEvent, forward: Bool) -> some View {
        let color = calendar.calendar(target.calendarKey)?.color ?? Theme.accent
        return Button {
            withAnimation(.snappy) { eventID = target.id }
        } label: {
            HStack(spacing: 10) {
                Text(target.allDay ? "hele\ndagen" : Self.klokke.string(from: target.start))
                    .font(.caption.monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(.secondary)
                    .frame(width: 42, alignment: .trailing)
                // Samme dag (Tor 15.12.2026, skisse A1): datoen står i kortet øverst, så radene har ingen dato
                // eller varighet. Møterom: stiplet strek, blå dør-rute og romnavnet. Andres jobbkalendere: kalendernavnet.
                let rom = calendar.erMoterom(target.calendarKey)
                let kalendernavn = calendar.calendar(target.calendarKey)?.name ?? ""
                if rom {
                    StipletStrek(farge: color).frame(width: 6, height: 34)
                    Image(systemName: "door.left.hand.closed")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 24, height: 24)
                        .background(color, in: RoundedRectangle(cornerRadius: 6))
                } else {
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 4, height: 34)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(target.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    if rom {
                        Text(kalendernavn).font(.caption).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
                    } else if calendar.erAndresJobbkalender(target.calendarKey) {
                        Text(kalendernavn).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: forward ? "chevron.down" : "chevron.up")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(0.7)
        }
        .buttonStyle(.plain)
        .padding(.vertical, 4)
        .accessibilityLabel((forward ? "Neste: " : "Forrige: ") + target.title)
    }

    private static let klokke: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()

    /// Stor «Se i Jobb»-knapp på vakter i jobbkalenderen (Tor 6.12.2026). Åpner Jobb-appen på
    /// dagsverket den dagen: Dagsverk-fanen hvis det er snart (TOPAS), ellers dagen i TPO.
    @ViewBuilder private func seIJobb(_ event: CalEvent) -> some View {
        let navn = calendar.calendar(event.calendarKey)?.name ?? ""
        if navn.range(of: "jobb", options: .caseInsensitive) != nil {
            Button {
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Europe/Oslo"); f.dateFormat = "yyyy-MM-dd"
                guard let url = URL(string: "jobb://dagsverk?dato=\(f.string(from: event.start))") else { return }
                openURL(url) { ok in if !ok { error = "Fant ikke Jobb-appen på telefonen." } }
            } label: {
                KnappEtikett(tekst: "Se i Jobb", symbol: "list.bullet.clipboard", hoyde: 50, fyll: true)
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .tint(.orange)
            .padding(.top, 12)
            .accessibilityHint("Åpner dagsverket i Jobb-appen")
        }
    }

    /// Fire like knapper under hendelsen: Rediger, Dupliser, Del og Slett (som i Kontakter)
    private func handlinger(_ event: CalEvent) -> some View {
        let writable = calendar.calendar(event.calendarKey)?.writable != false
        return HStack(spacing: 8) {
            Button { edit(event, .title) } label: { handling("Rediger", "pencil") }
                .disabled(!writable)
            Button { dupliser = true } label: { handling("Dupliser", "plus.square.on.square") }
            // Del sender en kalenderfil (Styremøte.ics) mottakeren kan legge i kalenderen (Tor 12.12.2026)
            ShareLink(item: Kalenderdeling(event: event), preview: SharePreview(event.title, image: Image(systemName: "calendar"))) {
                handling("Del", "square.and.arrow.up")
            }
            Button(role: .destructive) { slettTrykk(event) } label: {
                handling(deleting ? "Sletter …" : "Slett", "trash")
            }
            .tint(.red)
            .disabled(deleting || !writable)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .padding(.top, 12)
        .padding(.bottom, 4)
    }

    private func handling(_ tekst: String, _ symbol: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.title3)
            Text(tekst).font(.caption.weight(.semibold))
        }
        .frame(maxWidth: .infinity, minHeight: 50)
    }

    private func row<Content: View>(_ event: CalEvent, _ field: EditorField,
                                    @ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { edit(event, field) }
    }

    private func edit(_ event: CalEvent, _ field: EditorField, bareTid: Bool = false) {
        guard calendar.calendar(event.calendarKey)?.writable != false else { return }
        editing = EditRequest(draft: EventDraft.editing(event, recurrence: rule), focus: field, bareTid: bareTid)
    }

    /// Notatet er bare en kopi av e-posten, og e-posten vises: da vises ikke notatet i tillegg
    private func notatErKopiAvEposten(_ event: CalEvent) -> Bool {
        guard OpprinneligEpostListe.notatErEpost(event.notes) else { return false }
        if case .funnet = epostListe.tilstand[event.id] { return true }
        return false
    }

    /// Hendelsene før og etter denne samme dag (Tor 10.12.2026: «bare samme dag»). Begge vises under kortet (12.12.2026).
    private func dagensAndre(_ event: CalEvent) -> (før: [CalEvent], etter: [CalEvent]) {
        var sett = Set<String>()
        let liste = calendar.events(on: event.start)
            .filter { sett.insert($0.id).inserted }
            .sorted { ($0.allDay ? 0 : 1, $0.start, $0.title) < ($1.allDay ? 0 : 1, $1.start, $1.title) }
        guard let i = liste.firstIndex(where: { $0.id == event.id }) else {
            return (liste.filter { $0.start < event.start }, liste.filter { $0.start >= event.start && $0.id != event.id })
        }
        return (Array(liste[..<i]), Array(liste[(i + 1)...]))
    }

    private func harAndre(_ event: CalEvent) -> Bool { event.attendees.contains { !$0.isSelf } }

    /// Slett: valgboks bare for serier og møter med andre, ellers med en gang med angre-boble
    private func slettTrykk(_ event: CalEvent) {
        if event.recurring || harAndre(event) { askDelete = true } else { deleting = true; Task { await delete(event, .this) } }
    }

    private func skjul(_ event: CalEvent, serie: Bool) {
        calendar.skjul(event, serie: serie)
        lukkAlt()
    }

    /// Tilbake til månedsvisningen: lukker hele arket når kortet ligger i dagslista, ellers bare kortet
    private func lukkAlt() {
        if let lukkArk { lukkArk() } else { dismiss() }
    }

    /// Lukker med en gang og sletter i bakgrunnen (Tor 4.12.2026: kortet skal ikke henge mens Google svarer)
    private func delete(_ event: CalEvent, _ scope: EditScope) async {
        // Bare når du er arrangør: som gjest skal det ikke gå e-post til de andre (gjennomgang 12.12.2026)
        let notify = event.megSomGjest == nil && harAndre(event)
        calendar.slettIBakgrunnen(event, scope: scope, send: notify)
        lukkAlt()
    }
}

/// Gjør arket akkurat høyt nok for innholdet, så ingenting må rulles fram.
private struct FitSheet: ViewModifier {
    let enabled: Bool
    let height: CGFloat
    /// Åpne i full høyde (vakt med endring i TPO, Tor 20.12.2026)
    var stor = false
    @State private var valgt: PresentationDetent = .large

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled && stor {
            content.presentationDetents([.medium, .large], selection: $valgt)
        } else if enabled {
            // Arket åpner på det minste stoppet: høyt nok for innholdet, men aldri over halvveis – så
            // lange kort (vakter med oppgaver) også stopper halvveis med kalenderen synlig over (Tor 14.12.2026)
            content.presentationDetents([.medium, .height(min(max(height, 220), 700)), .large])
        } else {
            content
        }
    }
}

/// Stiplet fargestrek for møterom i «Samme dag» (Tor 15.12.2026, skisse A1)
private struct StipletStrek: View {
    let farge: Color
    var body: some View {
        GeometryReader { g in
            VStack(spacing: 3) {
                ForEach(0..<max(1, Int(g.size.height / 8)), id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 1).fill(farge).frame(height: 5)
                }
            }
        }
    }
}

/// Lukker arket kortet ligger i (dagslista), så Tor kommer rett til månedsvisningen (Tor 18.12.2026)
extension EnvironmentValues {
    @Entry var lukkKalenderArk: (() -> Void)? = nil
}
