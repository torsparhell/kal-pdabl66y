import SwiftUI
import Felles

// FELLES KALENDERSKJERMER (felles/KalenderSkjermer, fra 3.12.2026) – brukes av Almanakk og Brev på iPhone.


/// Feltene i skjemaet – brukes for å hoppe rett til feltet man trykket på i hendelseskortet.
enum EditorField: Hashable {
    case title, time, repeatRule, location, calendar, attendees, notes, alert
}

/// Skjema for ny eller endret kalenderhendelse.
struct EventEditorView: View {
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kalenderTillegg) private var tillegg

    @State private var draft: EventDraft
    @State private var calendarKey: String
    @State private var originalRecurrence: RecurrenceRule?
    @State private var recurrenceLoaded: Bool
    @State private var newAttendee = ""
    @State private var saving = false
    @State private var askScope = false
    @State private var askSend = false
    @State private var chosenScope: EditScope = .all
    @FocusState private var focused: EditorField?
    @State private var tolkning: TittelTolkning
    @State private var visAndre = false
    /// Sluttid satt av tolkningen, så «flytt slutten like mye» ikke flytter den en gang til
    @State private var tolketSlutt: Date?
    /// Arket der sluttdag og sluttid velges (Tor 11.12.2026, skisse A)
    @State private var velgerSlutt = false
    /// Slik hendelsen var da skjemaet åpnet – endret Tor noe, kan arket ikke dras bort ved et uhell
    /// (gjennomgang 21.12.2026: endringer i en eksisterende hendelse forsvant ved sveip ned)
    @State private var opprinnelig: Avtrykk

    private struct Avtrykk: Equatable {
        var title, location, notes: String
        var start, end: Date
        var allDay: Bool
        var attendees: [Attendee]
        var alertMinutes: Int?
        init(_ d: EventDraft) {
            title = d.title; location = d.location; notes = d.notes
            start = d.start; end = d.end; allDay = d.allDay
            attendees = d.attendees; alertMinutes = d.alertMinutes
        }
    }

    private let initialFocus: EditorField?
    /// Det lille arket «Endre tid» fra tidsraden på hendelseskortet (Tor 12.12.2026): bare start, slutt og
    /// hurtigvalg. Lagringen og spørsmålene (serie, sende til deltakerne) er de samme som i hele skjemaet.
    private let bareTid: Bool
    /// Kalles etter lagring med hendelsens id (nil hvis serien ble hentet på nytt)
    var onSaved: ((String?) -> Void)?

    init(draft: EventDraft, focus: EditorField? = nil, bareTid: Bool = false, onSaved: ((String?) -> Void)? = nil) {
        _draft = State(initialValue: draft)
        _calendarKey = State(initialValue: draft.existing?.calendarKey ?? "")
        _originalRecurrence = State(initialValue: draft.recurrence)
        _recurrenceLoaded = State(initialValue: draft.recurrence != nil || draft.existing?.recurring != true)
        _tolkning = State(initialValue: TittelTolkning(draft))
        _opprinnelig = State(initialValue: Avtrykk(draft))
        initialFocus = focus
        self.bareTid = bareTid
        self.onSaved = onSaved
    }

    private var isEditing: Bool { draft.existing != nil }
    private var isSeries: Bool { draft.existing?.recurring == true }
    private var guests: [Attendee] { draft.attendees.filter { !$0.isSelf } }
    private var harSkrevetNy: Bool {
        !isEditing && !(draft.title.trimmingCharacters(in: .whitespaces).isEmpty
                        && draft.location.trimmingCharacters(in: .whitespaces).isEmpty
                        && draft.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        && draft.attendees.isEmpty)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                sluttHjulOppforsel(proxy: proxy, Form {
                    if bareTid {
                        endreTidInnhold
                    } else {
                    Section {
                        TextField("Tittel", text: $draft.title)
                            .focused($focused, equals: .title)
                            .onChange(of: draft.title) { _, _ in
                                // Ny hendelse: «fre 19 på Lorry /jobb» fyller ut tid, sted og kalender (Tor 7.12.2026)
                                guard !isEditing else { return }
                                let førStart = draft.start
                                tolkning.oppdater(&draft, kalenderKey: &calendarKey, kalendere: calendar.writableCalendars)
                                if draft.start != førStart { tolketSlutt = draft.end }
                            }
                        TextField("Sted", text: $draft.location)
                            .focused($focused, equals: .location)
                        // Tiden rett under sted, så den synes over tastaturet (Tor 7.12.2026, skisse A1)
                        tidRad
                        // Trykk på sluttiden folder ut hjulet her i skjemaet – ikke noe ark og ingen «Ferdig»,
                        // så hendelsen lagres med ett trykk (Tor 15.12.2026, skisse)
                        if velgerSlutt && !draft.allDay { sluttHjul }
                    }
                    .environment(\.locale, Locale(identifier: "nb_NO"))
                    .id(EditorField.title)

                    // Kalendervalget på én linje: Privat, Jobb og Andre (Tor 7.12.2026)
                    Section("Kalender") {
                        calendarPicker
                    }
                    .id(EditorField.calendar)

                    // Book møterom når Kasserer er valgt (Tor 11.12.2026, skisse B)
                    MoteromSeksjon(draft: $draft, kalenderKey: calendarKey)

                    Section {
                        heleDagenBryter
                    }
                    .id(EditorField.time)

                    varselSeksjon

                    Section("Gjentakelse") {
                        if recurrenceLoaded {
                            RecurrenceEditor(rule: $draft.recurrence)
                        } else {
                            HStack { Text("Henter gjentakelse").foregroundStyle(.secondary); Spacer(); ProgressView() }
                        }
                    }
                    .id(EditorField.repeatRule)

                    attendeeSection
                        .id(EditorField.attendees)

                    Section("Notater") {
                        TextField("Notater", text: $draft.notes, axis: .vertical)
                            .lineLimit(2...6)
                            .focused($focused, equals: .notes)
                    }
                    .id(EditorField.notes)
                    }

                })
                .onAppear {
                    // Ny hendelse: tastaturet kommer med en gang, med markøren i tittelen (Tor 1.12.2026)
                    if !isEditing && initialFocus == nil {
                        focused = .title
                        return
                    }
                }
                // Redigering fra hendelseskortet: skjemaet åpnes øverst og blir stående der – ingen rulling
                // (Tor 10.12.2026: «den scroller alltid ned kortet til bunn»). Bare tittel og sted får markøren.
                .task {
                    guard let field = initialFocus, [.title, .location].contains(field) else { return }
                    try? await Task.sleep(for: .milliseconds(350))
                    focused = field
                }
            }
            .navigationTitle(bareTid ? "Endre tid" : (isEditing ? "Rediger hendelse" : "Ny hendelse"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { redigerSoyle }
            .confirmationDialog("Endre", isPresented: $askScope, titleVisibility: .hidden) {   // knappene sier hele handlingen, som i SlettValg
                if draft.recurrence == originalRecurrence {
                    Button("Endre bare denne") { afterScope(.this) }
                }
                Button("Endre denne og alle senere") { afterScope(.following) }
                Button("Endre hele serien") { afterScope(.all) }
                Button("Avbryt", role: .cancel) {}
            }
            .confirmationDialog("Lagre", isPresented: $askSend, titleVisibility: .hidden) {
                Button(isEditing ? "Lagre og send oppdatering" : "Lagre og send invitasjon") { Task { await save(send: true) } }
                Button("Lagre uten å sende") { Task { await save(send: false) } }
                Button("Avbryt", role: .cancel) {}
            } message: {
                Text(guests.map(\.displayName).joined(separator: ", ")
                     + "\nSendes fra " + (calendar.calendar(calendarKey).flatMap { cal in
                         calendar.googleAccounts.first { $0.id == cal.accountID }?.email } ?? "Google-kontoen"))
            }
            .navigationDestination(isPresented: $visAndre) {
                AndreKalendereListe(valgt: $calendarKey)
            }
            .onChange(of: calendarKey) { _, ny in
                // Møterom valgt som kalender: møtet legges i Kasserer med rommet booket (Tor 15.12.2026)
                let k = calendar.moteromTilKasserer(&draft, key: ny)
                if k != ny { calendarKey = k }
            }
            .onChange(of: draft.start) { old, new in
                // Flytt slutten like mye, så varigheten beholdes
                if let slutt = tolketSlutt { draft.end = slutt; tolketSlutt = nil; return }
                // Heldags regnes i dager: over sommertid mistet en flerdags hendelse ellers siste dag (kontroll 22.12.2026)
                if draft.allDay {
                    let cal = CalendarMath.cal
                    let dager = cal.dateComponents([.day], from: cal.startOfDay(for: old), to: cal.startOfDay(for: new)).day ?? 0
                    draft.end = CalendarMath.add(.day, dager, to: draft.end)
                    return
                }
                draft.end = draft.end.addingTimeInterval(new.timeIntervalSince(old))
            }
            .task {
                await calendar.loadCalendarsIfNeeded()
                if calendarKey.isEmpty { calendarKey = calendar.defaultCalendar?.id ?? "" }
                calendarKey = calendar.moteromTilKasserer(&draft, key: calendarKey)
                if !recurrenceLoaded, let existing = draft.existing {
                    let rule = await calendar.recurrence(for: existing)
                    draft.recurrence = rule
                    draft.gjentakelseHentet = rule != nil   // «Aldri» lagres bare når regelen faktisk ble hentet
                    originalRecurrence = rule
                    recurrenceLoaded = true
                }
            }
        }
        // Ny hendelse med noe skrevet i: arket kan ikke dras bort ved et uhell (feiljakt gk-felles-17).
        // «Avbryt» lukker som før.
        // Gjelder også endringer i en hendelse som finnes (gjennomgang 21.12.2026).
        .interactiveDismissDisabled(harSkrevetNy || (isEditing && Avtrykk(draft) != opprinnelig))
        .presentationDetents(bareTid ? [.height(540), .large] : [.large])
        .presentationDragIndicator(bareTid ? .visible : .automatic)
    }

    /// Avbryt og Lagre i søylen (delt ut av body 15.12.2026)
    @ToolbarContentBuilder private var redigerSoyle: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Avbryt") { dismiss() }
        }
        // «Endre tid» har hovedknappen «Lagre ny tid» i arket i stedet
        if !bareTid {
        ToolbarItem(placement: .confirmationAction) {
            if saving {
                ProgressView()
            } else {
                Button(isEditing ? "Lagre" : "Legg til") {
                    if !isEditing { draft.title = tolkning.ferdigTittel(draft.title) }
                    startSave()
                }
                    .disabled(calendar.calendar(calendarKey) == nil || !recurrenceLoaded)
            }
        }
        }
    }

    /// Varsel-valget (delt ut av body 15.12.2026)
    private var varselSeksjon: some View {
        Section {
            Picker("Varsel", selection: $draft.alertMinutes) {
                Text("Standard").tag(Int?.none)
                Text("Ingen").tag(Int?.some(-1))
                ForEach([0, 5, 10, 15, 30, 60, 120, 1440, 2880], id: \.self) { m in
                    Text(CalEvent.varselTekst(m)).tag(Int?.some(m))
                }
            }
        } footer: {
            if draft.alertMinutes == nil { Text("Standard bruker innstillingen for varsler i \(KalenderApp.navn).") }
        }
        .id(EditorField.alert)
    }

    // MARK: Endre tid (lite ark fra hendelseskortet, Tor 12.12.2026)

    private var tidDeler: DatePickerComponents {
        draft.allDay ? [.date] : [.date, .hourAndMinute]
    }

    /// «Hele dagen» – samme bryter i hele skjemaet og i «Endre tid» (Tor 13.12.2026: start- og sluttid på flerdags)
    private var heleDagenBryter: some View {
        Toggle("Hele dagen", isOn: $draft.allDay)
            .onChange(of: draft.allDay) { _, allDay in
                // Som i Apples Kalender: av gir klokkeslett (09:00, flerdags slutter 17:00 siste dag)
                guard !allDay, let tider = draft.tiderUtenHeleDagen() else { return }
                // Sluttida settes via tolketSlutt, så start-onChange ikke flytter den en gang til (feiljakt b17-02)
                tolketSlutt = tider.slutt
                draft.start = tider.start
            }
    }

    @ViewBuilder
    private var endreTidInnhold: some View {
        Section {
            heleDagenBryter
            DatePicker("Starter", selection: $draft.start, displayedComponents: tidDeler)
            DatePicker("Slutter", selection: $draft.end, in: draft.start..., displayedComponents: tidDeler)
        }
        .environment(\.locale, Locale(identifier: "nb_NO"))

        Section {
            // Får ikke alle plass på én linje, står de under hverandre – aldri «…»
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { hurtigvalgTid }
                VStack(alignment: .leading, spacing: 8) { hurtigvalgTid }
            }
            .buttonStyle(.bordered)
        }

        Section {
            Button {
                startSave()
            } label: {
                KnappEtikett(tekst: "Lagre ny tid", symbol: "checkmark", hoyde: 34, fyll: true)
                    .font(.headline)
            }
            .buttonStyle(.borderedProminent)
            .disabled(saving || calendar.calendar(calendarKey) == nil || !recurrenceLoaded)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        }
    }

    @ViewBuilder
    private var hurtigvalgTid: some View {
        if !draft.allDay {
            Button { flyttTid(minutter: 30) } label: { Text("30 min senere").fixedSize() }
            Button { flyttTid(minutter: 60) } label: { Text("1 t senere").fixedSize() }
        }
        Button { flyttTilIMorgen() } label: { Text("Dagen etter").fixedSize() }
    }

    /// Flytter start og slutt like mye (slutten settes via tolketSlutt, så start-onChange ikke flytter den en gang til)
    private func flyttTid(minutter: Int) {
        let sek = TimeInterval(minutter * 60)
        tolketSlutt = draft.end.addingTimeInterval(sek)
        draft.start = draft.start.addingTimeInterval(sek)
    }

    /// Samme klokkeslett og varighet, én dag senere enn hendelsen står nå
    private func flyttTilIMorgen() {
        tolketSlutt = CalendarMath.add(.day, 1, to: draft.end)
        draft.start = CalendarMath.add(.day, 1, to: draft.start)
    }

    /// Trykk på sluttiden: tastaturet går ned og skjemaet ruller så hele hjulet synes.
    /// Trykk i tittel eller sted igjen lukker hjulet (Tor 18.12.2026, skisse: hjulet lå bak tastaturet)
    private func sluttHjulOppforsel<V: View>(proxy: ScrollViewProxy, _ innhold: V) -> some View {
        innhold
            .onChange(of: velgerSlutt) { _, åpen in
                guard åpen else { return }
                focused = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    withAnimation(.snappy) { proxy.scrollTo("sluttHjul", anchor: .bottom) }
                }
            }
            .onChange(of: focused) { _, felt in
                guard velgerSlutt, felt == .title || felt == .location else { return }
                withAnimation(.snappy) { velgerSlutt = false }
            }
    }

    // MARK: Tid

    /// Én rad: dato til venstre, start – slutt til høyre (Tor 7.12.2026, skisse A1).
    /// Trykk på sluttiden velger både dag og klokkeslett, så hendelsen kan gå over flere dager (Tor 11.12.2026, skisse A).
    /// Heldags får Starter og Slutter med dato, som før.
    @ViewBuilder
    private var tidRad: some View {
        if !draft.allDay {
            // Får ikke alt plass på én linje (flerdags), går slutten ned på egen linje – aldri «…» (Tor 11.12.2026)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    datoVelger
                    Spacer(minLength: 4)
                    startVelger
                    Text("–").foregroundStyle(.secondary)
                    sluttKnapp
                }
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        datoVelger
                        Spacer(minLength: 4)
                        startVelger
                    }
                    HStack(spacing: 6) {
                        Text("–").foregroundStyle(.secondary)
                        sluttKnapp
                    }
                }
            }
        } else {
            DatePicker("Starter", selection: $draft.start, displayedComponents: [.date])
            DatePicker("Slutter", selection: $draft.end, in: draft.start..., displayedComponents: [.date])
        }
    }

    private var datoVelger: some View {
        DatePicker("Dato", selection: $draft.start, displayedComponents: [.date]).labelsHidden()
    }

    private var startVelger: some View {
        DatePicker("Starter", selection: $draft.start, displayedComponents: [.hourAndMinute]).labelsHidden()
    }

    private var sluttKnapp: some View {
        Button { withAnimation(.snappy) { velgerSlutt.toggle() } } label: {
            Text(sluttTekst)
                .monospacedDigit()
                .fixedSize()
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .foregroundStyle(velgerSlutt ? Color.white : Color.primary)
                .background(velgerSlutt ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color(uiColor: .tertiarySystemFill)), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Slutter \(sluttTekst)")
        .accessibilityHint("Velg dag og klokkeslett")
    }

    /// «20:00» samme dag, ellers «søn. 13. des. 18:00»
    private var sluttTekst: String {
        let tid = draft.end.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)
            .locale(Locale(identifier: "nb_NO")))
        guard !CalendarMath.cal.isDate(draft.start, inSameDayAs: draft.end) else { return tid }
        let dag = draft.end.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)
            .locale(Locale(identifier: "nb_NO")))
        return dag + " " + tid
    }

    /// Sluttiden: dagen øverst (Apples kalenderboble der du trykker), tidshjulet åpent under
    @ViewBuilder
    private var sluttHjul: some View {
        DatePicker("Slutter", selection: $draft.end, in: draft.start..., displayedComponents: [.date])
        DatePicker("Klokkeslett", selection: $draft.end, in: draft.start..., displayedComponents: [.hourAndMinute])
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .id("sluttHjul")
    }

    // MARK: Kalender

    @ViewBuilder
    private var calendarPicker: some View {
        if calendar.writableCalendars.isEmpty {
            let missing = calendar.googleAccounts.filter { calendar.needsAccess.contains($0.id) }
            if missing.isEmpty {
                Text(calendar.googleAccounts.isEmpty
                     ? "Legg til Gmail-kontoen med «Logg inn med Google» først."
                     : "Henter kalendere")
                    .foregroundStyle(.secondary)
            }
            ForEach(missing) { account in
                Button("Gi \(KalenderApp.navn) tilgang til kalenderen for \(account.email)") {
                    Task {
                        await calendar.grantAccess(account)
                        if calendarKey.isEmpty { calendarKey = calendar.defaultCalendar?.id ?? "" }
                    }
                }
            }
        } else {
            // Én linje: Privat, Jobb og Kasserer med ett trykk, resten bak en pil › (trening osv. først).
            // Pila står alltid på samme linje (Tor 10.12.2026). Er en av de andre kalenderne valgt,
            // vises navnet foran pila når det er plass, ellers bare fargeprikken.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 14) {
                    hurtigValgene
                    Spacer(minLength: 0)
                    andreKnapp(medNavn: true)
                }
                HStack(spacing: 14) {
                    hurtigValgene
                    Spacer(minLength: 0)
                    andreKnapp(medNavn: false)
                }
            }
            .sensoryFeedback(.selection, trigger: calendarKey)
        }
    }

    @ViewBuilder private var hurtigValgene: some View {
        ForEach(calendar.hurtigKalendere) { c in
            kalenderValg(c, navn: calendar.hurtigNavn(c))
        }
    }

    /// Pila › til de andre kalenderne, på samme linje som hurtigvalgene
    @ViewBuilder private func andreKnapp(medNavn: Bool) -> some View {
        if !calendar.andreKalendere.isEmpty {
            Button {
                visAndre = true
            } label: {
                HStack(spacing: 4) {
                    if let valgt = calendar.andreKalendere.first(where: { $0.id == calendarKey }) {
                        Image(systemName: "circle.fill").font(.system(size: 10)).foregroundStyle(valgt.color)
                        if medNavn {
                            Text(valgt.name).lineLimit(1).fixedSize().foregroundStyle(.tint)
                            Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint)
                        }
                    }
                    Image(systemName: "chevron.right").font(.body.weight(.semibold)).foregroundStyle(.tertiary)
                }
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Andre kalendere")
        }
    }

    private func kalenderValg(_ c: GCalendar, navn: String) -> some View {
        Button {
            calendarKey = c.id
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(c.color)
                Text(navn).lineLimit(1).fixedSize().foregroundStyle(.tint)
                if calendarKey == c.id {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(.tint)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityAddTraits(calendarKey == c.id ? .isSelected : [])
    }

    // MARK: Deltakere

    private struct Contact: Hashable {
        let name: String
        let address: String
    }

    private var suggestions: [Contact] {
        let text = newAttendee.trimmingCharacters(in: .whitespaces).lowercased()
        guard text.count >= 2 else { return [] }
        let taken = Set(draft.attendees.map { $0.email.lowercased() })
        var seen = Set<String>()
        var result: [Contact] = []
        // Forslag fra deltakere i hendelser som allerede er hentet
        for person in calendar.knownPeople {
            let address = person.address.lowercased()
            guard !address.isEmpty, !taken.contains(address), !seen.contains(address) else { continue }
            guard address.contains(text) || person.name.lowercased().contains(text) else { continue }
            seen.insert(address)
            result.append(Contact(name: person.name, address: person.address))
            if result.count == 4 { break }
        }
        // Appens egne forslag (Brev: avsendere fra e-posten)
        if result.count < 4 {
            for k in tillegg.kontakter(text) {
                let address = k.adresse.lowercased()
                guard !address.isEmpty, !taken.contains(address), !seen.contains(address) else { continue }
                seen.insert(address)
                result.append(Contact(name: k.navn, address: k.adresse))
                if result.count == 4 { break }
            }
        }
        return result
    }

    private var attendeeSection: some View {
        Section {
            ForEach(draft.attendees) { a in
                HStack {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.displayName)
                        if a.name?.isEmpty == false {
                            Text(a.email).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if a.organizer {
                        Text("Arrangør").font(.caption).foregroundStyle(.secondary)
                    } else if !a.isSelf {
                        Text(a.statusText).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .onDelete { draft.attendees.remove(atOffsets: $0) }

            HStack {
                TextField("Legg til e-postadresse", text: $newAttendee)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused, equals: .attendees)
                    .onSubmit { addAttendee(newAttendee, name: nil) }
                Button {
                    addAttendee(newAttendee, name: nil)
                } label: {
                    Image(systemName: "plus.circle.fill")
                }
                .accessibilityLabel("Legg til deltakeren")
                .disabled(!newAttendee.contains("@"))
            }

            ForEach(suggestions, id: \.self) { contact in
                Button {
                    addAttendee(contact.address, name: contact.name)
                } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(contact.name).foregroundStyle(.primary)
                        Text(contact.address).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        } header: {
            Text("Deltakere")
        } footer: {
            Text("Invitasjonen sendes fra Google-kontoen kalenderen ligger på. Du blir spurt før noe sendes.")
        }
    }

    private func addAttendee(_ text: String, name: String?) {
        let email = text.trimmingCharacters(in: CharacterSet(charactersIn: " <>,;"))
        guard email.contains("@"),
              !draft.attendees.contains(where: { $0.email.lowercased() == email.lowercased() }) else { return }
        draft.attendees.append(Attendee(email: email, name: name == email ? nil : name))
        newAttendee = ""
    }

    // MARK: Lagre

    private func startSave() {
        if isSeries {
            askScope = true
        } else {
            afterScope(.all)
        }
    }

    private func afterScope(_ scope: EditScope) {
        chosenScope = scope
        if guests.isEmpty {
            Task { await save(send: false) }
        } else {
            // Vent til forrige spørsmål er lukket
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { askSend = true }
        }
    }

    /// Lukker med en gang; Google oppdateres i bakgrunnen (Tor 2.12.2026). Feil vises som varsel i kalenderen.
    private func save(send: Bool) async {
        guard let target = calendar.calendar(calendarKey) else { return }
        let id = calendar.lagreIBakgrunnen(draft, in: target, scope: chosenScope, send: send)
        tillegg.lagret(draft)
        onSaved?(id)
        dismiss()
    }
}

/// Velge gjentakelse: aldri, hver dag/uke/måned/år, annenhver uke eller egendefinert.
struct RecurrenceEditor: View {
    @Binding var rule: RecurrenceRule?
    @State private var custom = false

    enum Preset: String, CaseIterable, Identifiable {
        case none, daily, weekly, biweekly, monthly, yearly, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .none: return "Aldri"
            case .daily: return "Hver dag"
            case .weekly: return "Hver uke"
            case .biweekly: return "Annenhver uke"
            case .monthly: return "Hver måned"
            case .yearly: return "Hvert år"
            case .custom: return "Egendefinert"
            }
        }
    }

    private static let dager: [(String, String)] = [("MO", "M"), ("TU", "T"), ("WE", "O"), ("TH", "T"), ("FR", "F"), ("SA", "L"), ("SU", "S")]

    private var preset: Preset {
        guard let r = rule else { return .none }
        if custom { return .custom }
        let simpleWeek = r.byDay.count <= 1 && r.extra.isEmpty
        switch (r.frequency, r.interval) {
        case (.daily, 1) where r.extra.isEmpty: return .daily
        case (.weekly, 1) where simpleWeek: return .weekly
        case (.weekly, 2) where simpleWeek: return .biweekly
        case (.monthly, 1) where r.extra.isEmpty && r.byDay.isEmpty: return .monthly
        case (.yearly, 1) where r.extra.isEmpty: return .yearly
        default: return .custom
        }
    }

    var body: some View {
        Picker("Gjentas", selection: Binding(get: { preset }, set: apply)) {
            ForEach(Preset.allCases) { Text($0.title).tag($0) }
        }
        if let r = rule {
            if preset == .custom {
                Stepper(value: Binding(get: { r.interval }, set: { rule?.interval = max(1, $0) }), in: 1...99) {
                    Text(r.interval == 1 ? "Hver \(r.frequency.unit)" : "Hver \(r.interval). \(r.frequency.unit)")
                }
                Picker("Enhet", selection: Binding(get: { r.frequency }, set: { rule?.frequency = $0; rule?.byDay = [] })) {
                    ForEach(RecurrenceFrequency.allCases) { Text($0.title).tag($0) }
                }
                // Ukedager, som på Mac (gjennomgang 21.12.2026: fantes bare der)
                if r.frequency == .weekly {
                    HStack(spacing: 6) {
                        ForEach(Self.dager, id: \.0) { kode, bokstav in
                            let på = r.byDay.contains(kode)
                            Button {
                                var d = rule?.byDay ?? []
                                if på { d.removeAll { $0 == kode } } else { d.append(kode) }
                                rule?.byDay = Self.dager.map(\.0).filter { d.contains($0) }
                            } label: {
                                Text(bokstav)
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 36)
                                    .foregroundStyle(på ? Color.white : Color.primary)
                                    .background(på ? Color.accentColor : Color(.tertiarySystemFill), in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(på ? .isSelected : [])
                        }
                    }
                    .sensoryFeedback(.selection, trigger: r.byDay)
                }
            }
            Picker("Slutter", selection: Binding(get: { endMode }, set: setEndMode)) {
                Text("Aldri").tag(0)
                Text("På dato").tag(1)
                Text("Etter antall ganger").tag(2)
            }
            if let until = r.until {
                DatePicker("Siste dag", selection: Binding(get: { until }, set: { rule?.until = $0 }),
                           displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "nb_NO"))
            } else if let count = r.count {
                Stepper(value: Binding(get: { count }, set: { rule?.count = max(1, $0) }), in: 1...500) {
                    Text("\(count) ganger")
                }
            }
        }
    }

    private var endMode: Int {
        if rule?.until != nil { return 1 }
        if rule?.count != nil { return 2 }
        return 0
    }

    private func setEndMode(_ mode: Int) {
        switch mode {
        case 1:
            rule?.count = nil
            rule?.until = CalendarMath.add(.month, 3, to: Date())
        case 2:
            rule?.until = nil
            rule?.count = 10
        default:
            rule?.until = nil
            rule?.count = nil
        }
    }

    private func apply(_ p: Preset) {
        custom = (p == .custom)
        let until = rule?.until
        let count = rule?.count
        var next: RecurrenceRule?
        switch p {
        case .none: next = nil
        case .daily: next = RecurrenceRule(frequency: .daily)
        case .weekly: next = RecurrenceRule(frequency: .weekly)
        case .biweekly: next = RecurrenceRule(frequency: .weekly, interval: 2)
        case .monthly: next = RecurrenceRule(frequency: .monthly)
        case .yearly: next = RecurrenceRule(frequency: .yearly)
        case .custom: next = rule ?? RecurrenceRule(frequency: .weekly, interval: 2)
        }
        next?.until = until
        next?.count = until == nil ? count : nil
        rule = next
    }
}


/// Resten av kalenderne – går tilbake til skjemaet når du velger, som Apples velgere (Tor 7.12.2026)
private struct AndreKalendereListe: View {
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @Binding var valgt: String

    var body: some View {
        List {
            ForEach(calendar.andreKalendere) { c in
                Button {
                    valgt = c.id
                    dismiss()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(c.color)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(c.name).foregroundStyle(.primary)
                            Text(calendar.epost(for: c)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if valgt == c.id {
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(valgt == c.id ? .isSelected : [])
            }
        }
        .navigationTitle("Kalender")
        .navigationBarTitleDisplayMode(.inline)
    }
}
