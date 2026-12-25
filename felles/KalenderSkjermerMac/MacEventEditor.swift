import SwiftUI

/// Skjema for ny eller endret hendelse (samme felt og regler som på iPhone)
struct MacEventEditor: View {
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.kalenderTillegg) private var tillegg

    @State private var draft: EventDraft
    @State private var calendarKey: String
    @State private var originalRecurrence: RecurrenceRule?
    @State private var recurrenceLoaded: Bool
    @State private var newAttendee = ""
    /// Adressen i feltet er ikke hel (feiljakt 25.12.2026)
    @State private var adresseFeil: String?
    @State private var askScope = false
    @State private var askSend = false
    @State private var chosenScope: EditScope = .all
    @FocusState private var tittelFokus: Bool
    @State private var tolkning: TittelTolkning
    @State private var tolketSlutt: Date?
    /// Det som skrives, lagres mens Tor skriver, som på iPhone (feiljakt gk-felles-1-5)
    @State private var apnet: EventDraft
    @State private var kladd = Kladdvakt()

    var onSaved: ((String?) -> Void)?

    init(draft: EventDraft, calendarKey: String? = nil, onSaved: ((String?) -> Void)? = nil) {
        let gammel = Hendelseskladder.hent(for: draft)
        _draft = State(initialValue: gammel?.draft ?? draft)
        _apnet = State(initialValue: draft)
        _calendarKey = State(initialValue: gammel?.kalender ?? calendarKey ?? draft.existing?.calendarKey ?? "")
        _originalRecurrence = State(initialValue: draft.recurrence)
        _recurrenceLoaded = State(initialValue: draft.recurrence != nil || draft.existing?.recurring != true)
        _tolkning = State(initialValue: TittelTolkning(draft))
        self.onSaved = onSaved
    }

    private var isEditing: Bool { draft.existing != nil }
    private var isSeries: Bool { draft.existing?.recurring == true }
    private var guests: [Attendee] { draft.attendees.filter { !$0.isSelf } }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Tittel", text: $draft.title)
                        .focused($tittelFokus)
                        .font(.title3)
                        .onChange(of: draft.title) { _, _ in
                            // Som på iPhone: «fre 19 på Lorry /jobb» fyller ut tid, sted og kalender (Tor 7.12.2026)
                            guard !isEditing else { return }
                            let førStart = draft.start
                            tolkning.oppdater(&draft, kalenderKey: &calendarKey, kalendere: calendar.writableCalendars)
                            if draft.start != førStart { tolketSlutt = draft.end }
                        }
                    TextField("Sted eller videolenke", text: $draft.location)
                }

                // Kalendervalget rett under tittelen, med privat og jobb som hurtigvalg (Tor 7.12.2026)
                Section("Kalender") {
                    kalenderVelger
                }

                // Book møterom når Kasserer er valgt (Tor 11.12.2026, skisse B – samme som på iPhone)
                MoteromSeksjon(draft: $draft, kalenderKey: calendarKey)

                Section {
                    Toggle("Hele dagen", isOn: $draft.allDay)
                        .onChange(of: draft.allDay) { _, allDay in
                            // Samme som på iPhone: 09:00, flerdags slutter 17:00 siste dag (Tor 13.12.2026)
                            guard !allDay, let tider = draft.tiderUtenHeleDagen() else { return }
                            // Sluttida settes via tolketSlutt, så start-onChange ikke flytter den en gang til (feiljakt b17-02)
                            tolketSlutt = tider.slutt
                            draft.start = tider.start
                        }
                    DatePicker("Starter", selection: $draft.start,
                               displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                    DatePicker("Slutter", selection: $draft.end, in: draft.start...,
                               displayedComponents: draft.allDay ? [.date] : [.date, .hourAndMinute])
                    if !draft.allDay {
                        LabeledContent("Varighet", value: varighet)
                            .foregroundStyle(.secondary)
                    }
                }
                .environment(\.locale, Locale(identifier: "nb_NO"))

                Section("Gjentakelse") {
                    if recurrenceLoaded {
                        MacRecurrenceEditor(rule: $draft.recurrence)
                    } else {
                        HStack { Text("Henter gjentakelse").foregroundStyle(.secondary); Spacer(); ProgressView().controlSize(.small) }
                    }
                }

                Section("Varsel") {
                    Picker("Varsel", selection: $draft.alertMinutes) {
                        // Samme valg som iPhone, med «2 dager» (gjennomgang 21.12.2026)
                        ForEach([nil, -1, 0, 5, 10, 15, 30, 60, 120, 1440, 2880] as [Int?], id: \.self) { m in
                            Text(CalEvent.varselTekst(m)).tag(m)
                        }
                    }
                }

                deltakere

                Section("Vedlegg") {
                    MacVedleggListe(vedlegg: draft.vedlegg ?? []) { v in
                        draft.vedlegg = (draft.vedlegg ?? []).filter { $0 != v }
                    }
                    MacVedleggKnapper(konto: calendar.calendar(calendarKey).flatMap { c in calendar.googleAccounts.first { $0.id == c.accountID } },
                                      tittel: draft.title, start: draft.start, end: draft.end, allDay: draft.allDay,
                                      sted: draft.location, deltakere: draft.attendees) { nye in
                        draft.vedlegg = (draft.vedlegg ?? []) + nye
                    }
                }

                Section("Notater") {
                    TextEditor(text: $draft.notes.somNotat(apnet: apnet.notes))
                        .font(.body)
                        .frame(minHeight: 70)
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 520, height: 640)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt") { kladd.slutt(draft); dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isEditing ? "Lagre" : "Legg til") {
                    if !isEditing { draft.title = tolkning.ferdigTittel(draft.title) }
                    startSave()
                }
                // Ikke tittelkrav: iPhone lar deg lagre uten tittel, og utgavene skal virke likt (gjennomgang 21.12.2026)
                .disabled(calendar.calendar(calendarKey) == nil || !recurrenceLoaded)
            }
        }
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
        .onChange(of: calendarKey) { _, ny in
            // Møterom valgt som kalender: møtet legges i Kasserer med rommet booket (Tor 15.12.2026)
            let k = calendar.moteromTilKasserer(&draft, key: ny)
            if k != ny { calendarKey = k }
        }
        .onChange(of: draft.start) { old, new in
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
        .hendelseskladd(draft, apnet: apnet, kalender: calendarKey, vakt: kladd)
        .onAppear { if !isEditing { tittelFokus = true } }
        .task {
            guard Skjermtest.navn == "ny-halv" else { return }
            try? await Task.sleep(for: .milliseconds(900))
            newAttendee = "ola.nordmann@nlf"
            try? await Task.sleep(for: .milliseconds(300))
            startSave()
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

    private var varighet: String {
        let min = Int(draft.end.timeIntervalSince(draft.start) / 60)
        let t = min / 60, m = min % 60
        if t == 0 { return "\(m) min" }
        return m == 0 ? "\(t) t" : "\(t) t \(m) min"
    }

    @ViewBuilder
    private var kalenderVelger: some View {
        if calendar.writableCalendars.isEmpty {
            Text(calendar.googleAccounts.isEmpty ? "Legg til en Google-konto i Innstillinger først." : "Henter kalendere")
                .foregroundStyle(.secondary)
        } else {
            if !calendar.hurtigKalendere.isEmpty {
                Picker("Hurtigvalg", selection: $calendarKey) {
                    ForEach(calendar.hurtigKalendere) { c in
                        Text(calendar.hurtigNavn(c)).tag(c.id)
                    }
                }
                .pickerStyle(.segmented)
            }
            // Alle kalenderne: hurtigvalgene, så resten med privatkontoens (trening osv.) først
            Picker("Kalender", selection: $calendarKey) {
                ForEach(calendar.hurtigKalendere + calendar.andreKalendere) { c in
                    Label { Text(calendar.hurtigKalendere.contains(c) ? calendar.hurtigNavn(c) : c.name) }
                        icon: { Image(systemName: "circle.fill").foregroundStyle(c.color) }
                        .tag(c.id)
                }
            }
        }
    }

    // MARK: Deltakere

    private var forslag: [CalendarStore.Person] {
        let t = newAttendee.trimmingCharacters(in: .whitespaces).lowercased()
        guard t.count >= 2 else { return [] }
        let tatt = Set(draft.attendees.map { $0.email.lowercased() })
        var liste = calendar.knownPeople.filter {
            !tatt.contains($0.address.lowercased()) && ($0.address.lowercased().contains(t) || $0.name.lowercased().contains(t))
        }
        // Appens egne forslag (Brev: avsendere fra e-posten)
        var sett = Set(liste.map { $0.address.lowercased() })
        for k in tillegg.kontakter(t) where !tatt.contains(k.adresse.lowercased()) && sett.insert(k.adresse.lowercased()).inserted {
            liste.append(CalendarStore.Person(name: k.navn, address: k.adresse))
        }
        return Array(liste.prefix(5))
    }

    private var deltakere: some View {
        Section {
            ForEach(draft.attendees) { a in
                HStack {
                    Image(systemName: MacEventDetail.svarIkon(a)).foregroundStyle(MacEventDetail.svarFarge(a))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(a.displayName)
                        if a.name?.isEmpty == false { Text(a.email).font(.callout).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    if !a.organizer && !a.isSelf {
                        Button { draft.attendees.removeAll { $0.id == a.id } } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .help("Fjern")
                    }
                }
            }
            HStack {
                TextField("Legg til e-postadresse", text: $newAttendee)
                    .autocorrectionDisabled()
                    .onSubmit { leggTil(forslag.first?.address ?? newAttendee, navn: forslag.first?.name) }
                Button { leggTil(newAttendee, navn: nil) } label: { Image(systemName: "plus.circle.fill") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Legg til deltakeren")
                    .disabled(!newAttendee.contains("@"))
            }
            .onChange(of: newAttendee) { _, _ in adresseFeil = nil }
            if let adresseFeil {
                Label(adresseFeil, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(forslag, id: \.self) { p in
                Button { leggTil(p.address, navn: p.name) } label: {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(p.name.isEmpty ? p.address : p.name)
                        if !p.name.isEmpty { Text(p.address).font(.callout).foregroundStyle(.secondary) }
                    }
                }
                .buttonStyle(.plain)
            }
        } header: {
            Text("Deltakere")
        } footer: {
            Text("Invitasjonen sendes fra Google-kontoen kalenderen ligger på. Du blir spurt før noe sendes.")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    @discardableResult
    private func leggTil(_ tekst: String, navn: String?) -> Bool {
        guard let epost = Attendee.helAdresse(tekst) else {
            adresseFeil = Attendee.ugyldigTekst(tekst)
            return false
        }
        if !draft.attendees.contains(where: { $0.email.lowercased() == epost.lowercased() }) {
            draft.attendees.append(Attendee(email: epost, name: (navn?.isEmpty == false && navn != epost) ? navn : nil))
        }
        newAttendee = ""
        return true
    }

    // MARK: Lagre

    private func startSave() {
        // En adresse som står igjen i feltet, legges til før lagringen, som på iPhone (feiljakt 25.12.2026)
        if !newAttendee.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !leggTil(newAttendee, navn: nil) { return }
        if isSeries { askScope = true } else { afterScope(.all) }
    }

    private func afterScope(_ scope: EditScope) {
        chosenScope = scope
        if guests.isEmpty {
            Task { await save(send: false) }
        } else {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(300))   // vent til forrige spørsmål er lukket
                askSend = true
            }
        }
    }

    /// Lukker med en gang; Google oppdateres i bakgrunnen (Tor 2.12.2026). Feil vises som varsel i hovedvinduet.
    private func save(send: Bool) async {
        guard let target = calendar.calendar(calendarKey) else { return }
        var d = draft
        d.title = d.title.trimmingCharacters(in: .whitespaces)
        let id = calendar.lagreIBakgrunnen(d, in: target, scope: chosenScope, send: send)
        kladd.slutt(draft)
        tillegg.lagret(d)
        onSaved?(id)
        dismiss()
    }
}

/// Gjentakelse: aldri, hver dag/uke/måned/år, annenhver uke eller egendefinert (som på iPhone)
struct MacRecurrenceEditor: View {
    @Binding var rule: RecurrenceRule?
    @State private var custom = false

    private var preset: GjentakelseValg { .finn(rule, egendefinert: custom) }

    var body: some View {
        Picker("Gjentas", selection: Binding(get: { preset }, set: apply)) {
            ForEach(GjentakelseValg.allCases) { Text($0.title).tag($0) }
        }
        if let r = rule {
            if preset == .custom {
                Stepper(value: Binding(get: { r.interval }, set: { rule?.interval = max(1, $0) }), in: 1...99) {
                    Text(r.interval == 1 ? "Hver \(r.frequency.unit)" : "Hver \(r.interval). \(r.frequency.unit)")
                }
                Picker("Enhet", selection: Binding(get: { r.frequency }, set: { rule?.frequency = $0; rule?.byDay = [] })) {
                    ForEach(RecurrenceFrequency.allCases) { Text($0.title).tag($0) }
                }
                if r.frequency == .weekly {
                    LabeledContent("Dager") {
                        HStack(spacing: 4) {
                            ForEach(GjentakelseValg.dager, id: \.0) { kode, bokstav in
                                Toggle(bokstav, isOn: Binding(
                                    get: { r.byDay.contains(kode) },
                                    set: { _ in rule?.veksle(dag: kode) }))
                                .toggleStyle(.button)
                            }
                        }
                    }
                }
            }
            Picker("Slutter", selection: Binding(get: { r.sluttvalg }, set: { rule?.sluttvalg = $0 })) {
                Text("Aldri").tag(0)
                Text("På dato").tag(1)
                Text("Etter antall ganger").tag(2)
            }
            if let until = r.until {
                DatePicker("Siste dag", selection: Binding(get: { until }, set: { rule?.until = $0 }), displayedComponents: .date)
                    .environment(\.locale, Locale(identifier: "nb_NO"))
            } else if let count = r.count {
                Stepper(value: Binding(get: { count }, set: { rule?.count = max(1, $0) }), in: 1...500) {
                    Text("\(count) ganger")
                }
            }
        }
    }

    private func apply(_ valg: GjentakelseValg) {
        custom = (valg == .custom)
        rule = valg.regel(fra: rule)
    }
}

/// Hurtigvinduet (⌘N): skriv hendelsen som vanlig tekst, som i Fantastical.
/// «Styremøte fredag kl 18–20 på Folkets hus /jobb» – Retur legger den rett i kalenderen.
struct MacHurtigView: View {
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var ui = MacUI.shared
    @State private var tekst = ""
    @State private var lagrer = false
    @State private var feil: String?
    /// Kalenderen Tor har klikket på (nil = «/jobb» i teksten, ellers standardkalenderen)
    @State private var valgt: String?
    @FocusState private var fokus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HurtigFelt(tekst: $tekst, valgt: $valgt, standardDag: ui.dato, lagrer: lagrer, feil: feil, onLagre: { Task { await lagre() } })
                .focused($fokus)
            HStack {
                Button("Avbryt") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Flere valg") {
                    let r = Hurtigtolk.tolk(tekst, standardDag: ui.dato)
                    let key = valgt ?? Hurtigtolk.kalender(for: r.calendarHint, blant: calendar.writableCalendars)?.id
                    dismiss()
                    ui.skjemaKalender = key
                    ui.skjema = r.draft
                }
                Button("Legg til") { Task { await lagre() } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(Hurtigtolk.tolk(tekst, standardDag: ui.dato).title.isEmpty || lagrer)
            }
        }
        .padding(20)
        .frame(width: 520)
        .onAppear { fokus = true }
    }

    private func lagre() async {
        // Sperre mot dobbel Retur: settes før første await, så to raske trykk ikke gir to like hendelser
        guard !lagrer else { return }
        let r = Hurtigtolk.tolk(tekst, standardDag: ui.dato)
        guard !r.title.isEmpty else { return }
        lagrer = true
        defer { lagrer = false }
        await calendar.loadCalendarsIfNeeded()
        guard let mål = HurtigFelt.mål(r, valgt: valgt, calendar: calendar) else {
            feil = "Fant ingen kalender å legge den i."
            return
        }
        // Lukkes med en gang og lagres i bakgrunnen (gjennomgang 21.12.2026: vinduet ble stående til Google svarte).
        // Avviser Google, kommer feilbanneret med «Prøv igjen».
        ui.valgtHendelse = calendar.lagreIBakgrunnen(r.draft, in: mål, scope: .all, send: false)
        ui.dato = CalendarMath.cal.startOfDay(for: r.start)
        dismiss()
    }
}

/// Tekstfeltet med forhåndsvisning (brukes i hurtigvinduet og i menylinja)
struct HurtigFelt: View {
    @Binding var tekst: String
    /// Kalenderen Tor har klikket på – går foran «/jobb» i teksten til han skriver en ny «/…»
    @Binding var valgt: String?
    /// Den markerte dagen i hurtigvinduet; menylinja sender ingen (der gjelder i dag)
    var standardDag: Date? = nil
    var lagrer = false
    var feil: String?
    let onLagre: () -> Void
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        let r = Hurtigtolk.tolk(tekst, standardDag: standardDag)
        let mål = Self.mål(r, valgt: valgt, calendar: calendar)
        VStack(alignment: .leading, spacing: 10) {
            TextField("F.eks. «Styremøte fredag kl 18–20 på Folkets hus /jobb»", text: $tekst)
                .textFieldStyle(.roundedBorder)
                .font(.title3)
                .onSubmit { if !r.title.isEmpty { onLagre() } }
                .onChange(of: r.calendarHint) { _, ny in if ny != nil { valgt = nil } }
            MacHurtigKalender(valgt: $valgt, gjelder: mål?.id)
            if !tekst.isEmpty {
                HStack(alignment: .top, spacing: 10) {
                    RoundedRectangle(cornerRadius: 2).fill(mål?.color ?? Theme.accent).frame(width: 4)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(r.title.isEmpty ? "Uten tittel" : r.title).fontWeight(.semibold)
                        Text(Self.når(r)).font(.callout).foregroundStyle(.secondary)
                        if !r.location.isEmpty { Label(r.location, systemImage: "mappin.and.ellipse").font(.callout).foregroundStyle(.secondary) }
                        Text(mål?.name ?? "Ingen kalender").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if lagrer { ProgressView().controlSize(.small) }
                }
                .fixedSize(horizontal: false, vertical: true)
                // Ukedagen stemmer ikke med datoen, f.eks. limt inn fra en e-post (Tor 7.12.2026)
                if let avvik = Datosjekk.finn(i: tekst, sendt: Date()).first {
                    Label("«\(avvik.skrevet)» er en \(avvik.faktiskUkedag) – sjekk at dagen er riktig.",
                          systemImage: "exclamationmark.triangle.fill")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(.orange)
                }
            }
            if let feil {
                // Oransje, ikke rødt (Tor 12.12.2026)
                Label(feil, systemImage: "exclamationmark.triangle.fill").font(.callout).foregroundStyle(.orange)
            }
        }
    }

    /// Kalenderen hendelsen havner i: den Tor klikket på, ellers «/jobb» i teksten, ellers standardkalenderen
    @MainActor static func mål(_ r: Hurtigtolk.Resultat, valgt: String?, calendar: CalendarStore) -> GCalendar? {
        valgt.flatMap { calendar.calendar($0) } ?? Hurtigtolk.kalender(for: r.calendarHint, blant: calendar.writableCalendars) ?? calendar.defaultCalendar
    }

    // Lages én gang – forhåndsvisningen tegnes for hvert tegn (ytelse 22.12.2026)
    private static func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = format; return f
    }
    private static let dagFormat = formatter("EEEE d. MMMM")
    private static let dagTidFormat = formatter("EEEE d. MMMM 'kl.' HH:mm")
    private static let tidFormat = formatter("HH:mm")

    static func når(_ r: Hurtigtolk.Resultat) -> String {
        if r.allDay {
            let a = dagFormat.string(from: r.start).capitalizedFirst
            return CalendarMath.cal.isDate(r.start, inSameDayAs: r.end) ? "Hele dagen, " + a : "Hele dagen, " + a + " – " + dagFormat.string(from: r.end)
        }
        return dagTidFormat.string(from: r.start).capitalizedFirst + "–" + tidFormat.string(from: r.end)
            + (CalendarMath.cal.isDate(r.start, inSameDayAs: r.end) ? "" : " (neste dag)")
    }
}

/// Hurtigvalget av kalender for en ny hendelse, som i skjemaet på iPhone (Tor 21.12.2026): Privat, Jobb og Kasserer med
/// ett klikk, resten bak pila.
struct MacHurtigKalender: View {
    @Binding var valgt: String?
    /// Kalenderen som gjelder nå
    let gjelder: String?
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        if !calendar.writableCalendars.isEmpty {
            HStack(spacing: 14) {
                ForEach(calendar.hurtigKalendere) { c in
                    Button { valgt = c.id } label: { etikett(c, calendar.hurtigNavn(c)) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(gjelder == c.id ? .isSelected : [])
                }
                if !calendar.andreKalendere.isEmpty {
                    let annen = calendar.andreKalendere.first { $0.id == gjelder }
                    Menu {
                        ForEach(calendar.andreKalendere) { c in
                            Button { valgt = c.id } label: {
                                if gjelder == c.id { Label(c.name, systemImage: "checkmark") } else { Text(c.name) }
                            }
                        }
                    } label: {
                        if let annen { etikett(annen, annen.name) } else { Text("Andre") }
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .fixedSize()
                    .help("Velg en annen kalender")
                    .accessibilityLabel("Andre kalendere")
                }
                Spacer(minLength: 0)
            }
            .font(.callout)
        }
    }

    private func etikett(_ c: GCalendar, _ navn: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "circle.fill").font(.caption2).foregroundStyle(c.color)
            Text(navn).fixedSize()
            if gjelder == c.id { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint) }
        }
        .frame(minHeight: 24)
        .contentShape(Rectangle())
    }
}
