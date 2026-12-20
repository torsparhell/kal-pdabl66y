import SwiftUI
import Felles
import UIKit

// «Finn et tidspunkt» på iPhone (Tor 12.12.2026, skisse 13): spørreundersøkelse om når det passer, som Mac alt har
// (almanakk-mac/AlmanakkMac/MacMoteforslag.swift). Tor: «gjør det tydelig at dette er en doodle og ikke en vanlig
// møteinnkalling». Tjenestekoden er den samme som på Mac (Services/Moteforslag.swift) og brukes som den er.

private let nb = Locale(identifier: "nb_NO")

private func forslagDag(_ d: Date) -> String {
    d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(nb)).capitalizedFirst
}

private func forslagKlokke(_ a: Date, _ b: Date) -> String {
    KalFmt.nb("HH:mm").string(from: a) + "–" + KalFmt.nb("HH:mm").string(from: b)
}

private func forslagVarighet(_ m: Int) -> String {
    m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) t" : "\(m / 60),5 t"
}

/// Raden øverst i Kalendere-arket: inngangen til spørreundersøkelsene, med antall åpne til høyre
struct MoteforslagRad: View {
    @ObservedObject private var store = MoteforslagStore.shared

    var body: some View {
        NavigationLink {
            MoteforslagListe()
        } label: {
            HStack(spacing: 8) {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Finn et tidspunkt")
                        Text("Spørreundersøkelse om når det passer – ikke en møteinnkalling")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } icon: {
                    Image(systemName: "calendar.badge.clock")
                }
                Spacer(minLength: 0)
                if !store.åpne.isEmpty {
                    Text("\(store.åpne.count)")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("\(store.åpne.count) åpne")
                }
            }
        }
        .task { await store.hent() }
    }
}

/// Alle spørreundersøkelsene: tittel og hvor mange som har svart. «Ny» nederst i søylen.
struct MoteforslagListe: View {
    @ObservedObject private var store = MoteforslagStore.shared
    @State private var nytt = false
    /// Undersøkelsen som nettopp ble laget åpnes med en gang, så lenken kan deles
    @State private var vis: UUID?

    var body: some View {
        List {
            if let feil = store.feil {
                Section {
                    Label(feil, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                ForEach(store.forslag) { f in
                    NavigationLink {
                        MoteforslagDetalj(id: f.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.tittel).fixedSize(horizontal: false, vertical: true)
                            Text(f.statusTekst)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } footer: {
                if !store.forslag.isEmpty {
                    Text("Spørreundersøkelser om når det passer. Ingen blir invitert til noe før du velger et tidspunkt.")
                }
            }
        }
        .overlay {
            if store.forslag.isEmpty && store.feil == nil {
                if store.laster {
                    ProgressView()
                } else {
                    ContentUnavailableView("Ingen spørreundersøkelser",
                                           systemImage: "calendar.badge.clock",
                                           description: Text("Trykk «Ny» for å spørre flere om når det passer. Det er ikke en møteinnkalling."))
                }
            }
        }
        .navigationTitle("Finn et tidspunkt")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button { nytt = true } label: { Label("Ny", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("Ny spørreundersøkelse")
            }
        }
        .refreshable { await store.hent() }
        .task { await store.hent() }
        .sheet(isPresented: $nytt) {
            NyttMoteforslagArk { laget in vis = laget.id }
        }
        .navigationDestination(item: $vis) { id in
            MoteforslagDetalj(id: id)
        }
    }
}

/// Én spørreundersøkelse: forklaringen, lenken deltakerne svarer på, og tidene med svar og «Velg»
struct MoteforslagDetalj: View {
    let id: UUID
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var store = MoteforslagStore.shared
    @State private var velger: Moteforslag.Tid?
    /// Avlys og Slett som på Mac (designgjennomgang 20.12.2026): valgboks uten tittel, knappen sier hele handlingen
    @State private var spørAvlys = false
    @State private var spørSlett = false
    @State private var jobber = false
    @State private var feil: String?
    @State private var kopiert = false

    private var forslag: Moteforslag? { store.forslag.first { $0.id == id } }

    var body: some View {
        Group {
            if let forslag {
                innhold(forslag)
            } else {
                ContentUnavailableView("Fant ikke spørreundersøkelsen", systemImage: "calendar.badge.clock")
            }
        }
        .navigationTitle(forslag?.tittel ?? "Finn et tidspunkt")
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await store.hent() }
        .task { await store.hent() }
    }

    private func innhold(_ f: Moteforslag) -> some View {
        List {
            Section {
                if f.åpen {
                    Label("Dette er en spørreundersøkelse. Ingen blir invitert før du velger et tidspunkt.",
                          systemImage: "info.circle")
                        .font(.subheadline)
                } else if f.avgjort, let valgt = f.valgt {
                    Label("Avgjort: " + forslagDag(valgt.start) + " kl. " + forslagKlokke(valgt.start, valgt.slutt),
                          systemImage: "checkmark.circle")
                        .font(.subheadline)
                } else {
                    Label(f.statusTekst, systemImage: "info.circle")
                        .font(.subheadline)
                }
                // Svarfristen som på Mac (designgjennomgang 20.12.2026)
                if let frist = f.frist {
                    Label("Svarfrist " + forslagDag(frist) + " kl. " + KalFmt.nb("HH:mm").string(from: frist),
                          systemImage: "hourglass")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }

            if f.åpen {
                Section("Lenken deltakerne svarer på") {
                    HStack(spacing: 10) {
                        ShareLink(item: f.lenke) {
                            Label("Del lenke", systemImage: "square.and.arrow.up")
                                .frame(minHeight: 30)
                        }
                        Button {
                            UIPasteboard.general.string = f.lenke.absoluteString
                            kopiert = true
                        } label: {
                            KnappEtikett(tekst: kopiert ? "Kopiert" : "Kopier", symbol: kopiert ? "checkmark" : "doc.on.doc", hoyde: 30)
                        }
                        .sensoryFeedback(.success, trigger: kopiert)
                    }
                    .buttonStyle(.bordered)
                }
            }

            Section {
                ForEach(f.sorterteTider) { t in
                    tidRad(f, t)
                }
            } header: {
                Text(f.svar.isEmpty ? "Tidene – ingen har svart ennå" : "Tidene – \(f.svar.count) har svart")
            }

            // Avlys og Slett som på Mac (designgjennomgang 20.12.2026)
            Section {
                if f.åpen {
                    Button { spørAvlys = true } label: {
                        Label("Avlys", systemImage: "xmark.circle")
                    }
                }
                Button(role: .destructive) { spørSlett = true } label: {
                    Label("Slett", systemImage: "trash")
                }
            }
        }
        .overlay { if jobber { ProgressView().controlSize(.large) } }
        .disabled(jobber)
        // Valgboks uten tittel: knappene sier hele handlingen. Ingenting sendes før Tor trykker.
        .confirmationDialog("", isPresented: Binding(get: { velger != nil }, set: { if !$0 { velger = nil } }),
                            titleVisibility: .hidden, presenting: velger) { t in
            let antall = gjester(f, t)
            if antall > 0 {
                Button("Lag møtet og send invitasjon til \(antall)") { avgjør(f, t, send: true) }
            }
            Button(antall > 0 ? "Lag møtet uten å sende" : "Lag møtet") { avgjør(f, t, send: false) }
            Button("Avbryt", role: .cancel) {}
        }
        .confirmationDialog("", isPresented: $spørAvlys, titleVisibility: .hidden) {
            Button("Avlys og fjern «Holdt av»-tidene", role: .destructive) {
                kjør { try await store.avlys(f, calendar: calendar) }
            }
            Button("Avbryt", role: .cancel) {}
        }
        .confirmationDialog("", isPresented: $spørSlett, titleVisibility: .hidden) {
            Button("Slett undersøkelsen og alle svarene", role: .destructive) {
                kjør { try await store.slett(f, calendar: calendar); dismiss() }
            }
            Button("Avbryt", role: .cancel) {}
        }
    }

    private func kjør(_ jobb: @escaping () async throws -> Void) {
        Task {
            jobber = true
            defer { jobber = false }
            do {
                try await jobb()
                feil = nil
            } catch {
                feil = ErrorText.describe(error)
            }
        }
    }

    private func tidRad(_ f: Moteforslag, _ t: Moteforslag.Tid) -> some View {
        let c = f.telling(t)
        var deler: [String] = []
        if c.ja > 0 { deler.append("\(c.ja) ja") }
        if c.kanskje > 0 { deler.append("\(c.kanskje) kanskje") }
        if c.nei > 0 { deler.append("\(c.nei) nei") }
        let svar = deler.isEmpty ? "Ingen svar" : deler.joined(separator: " · ")
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(forslagDag(t.start) + " kl. " + forslagKlokke(t.start, t.slutt))
                    .fixedSize(horizontal: false, vertical: true)
                Text(svar)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if f.åpen {
                Button { velger = t } label: {
                    Text("Velg").frame(minHeight: 30)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Velg " + forslagDag(t.start) + " kl. " + forslagKlokke(t.start, t.slutt))
            } else if f.valgtTid == t.id {
                Label("Valgt", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.green)
            }
        }
    }

    /// Hvor mange som får invitasjon hvis den sendes (samme utregning som på Mac)
    private func gjester(_ f: Moteforslag, _ t: Moteforslag.Tid) -> Int {
        let mine = Set(calendar.googleAccounts.map { $0.email.lowercased() })
        var sett = Set(f.inviterte.map { $0.epost.lowercased() })
        for s in f.svar where f.svar(s, på: t) != "nei" {
            if let e = s.epost?.lowercased(), !e.isEmpty { sett.insert(e) }
        }
        return sett.subtracting(mine).count
    }

    private func avgjør(_ f: Moteforslag, _ t: Moteforslag.Tid, send: Bool) {
        Task {
            jobber = true
            defer { jobber = false }
            do {
                _ = try await store.avgjør(f, tid: t, calendar: calendar, send: send)
                feil = nil
            } catch {
                feil = ErrorText.describe(error)
            }
        }
    }
}

/// Ny spørreundersøkelse i tre steg, som på Mac: Hva, Når og Hvem. «Avbryt» forkaster.
struct NyttMoteforslagArk: View {
    var onLaget: (Moteforslag) -> Void

    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @State private var ny = NyttMoteforslag()
    @State private var steg: [Int] = []
    /// Starttidene Tor har lagt til (varigheten legges på når undersøkelsen lages)
    @State private var starter: [Date] = []
    @State private var nyTid: Date = {
        let iMorgen = CalendarMath.add(.day, 1, to: Date())
        return CalendarMath.cal.date(bySettingHour: 9, minute: 0, second: 0, of: iMorgen) ?? iMorgen
    }()
    @State private var nyGjest = ""
    /// Svarfrist som på Mac (feiljakt 2026-12-13-almanakk-svarfrist-ios)
    @State private var harFrist = false
    @State private var frist = CalendarMath.add(.day, 3, to: Date())
    @State private var lagrer = false
    @State private var feil: String?

    private var harTittel: Bool { !ny.tittel.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack(path: $steg) {
            hva
                .navigationDestination(for: Int.self) { s in
                    if s == 1 { når } else { hvem }
                }
        }
        // Det Tor har skrevet forsvinner ikke ved et sveip ned – bare «Avbryt» forkaster
        .interactiveDismissDisabled(harTittel || lagrer)
        .onAppear {
            if ny.kalenderKey.isEmpty { ny.kalenderKey = calendar.defaultCalendar?.id ?? "" }
        }
    }

    // MARK: Steg 1 – Hva

    private var hva: some View {
        Form {
            Section {
                TextField("Hva skal dere finne tid til?", text: $ny.tittel)
                TextField("Sted (valgfritt)", text: $ny.sted)
            } footer: {
                Text("Dette blir en spørreundersøkelse om når det passer – ikke en møteinnkalling. Ingen blir invitert før du velger et tidspunkt.")
            }
            Section {
                Picker("Varighet", selection: $ny.varighetMin) {
                    ForEach([30, 45, 60, 90, 120, 180], id: \.self) { m in
                        Text(forslagVarighet(m)).tag(m)
                    }
                }
            }
            Section {
                Button { steg.append(1) } label: {
                    Label("Velg tider", systemImage: "arrow.right")
                }
                .disabled(!harTittel)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Finn et tidspunkt")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Avbryt") { dismiss() }
            }
        }
    }

    // MARK: Steg 2 – Når

    private var når: some View {
        Form {
            Section {
                DatePicker("Dag og klokkeslett", selection: $nyTid, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                    .environment(\.locale, nb)
                Button { leggTilTid() } label: {
                    Label("Legg til tiden", systemImage: "plus")
                }
                .disabled(starter.contains(nyTid))
                // Som på Mac (designgjennomgang 20.12.2026): ledige tider fra kalenderen, hverdager kl. 8–16
                Button { finnLedige() } label: {
                    Label("Finn ledige tider", systemImage: "sparkles")
                }
            } header: {
                Text("Tider du spør om")
            } footer: {
                Text("Hver tid varer \(forslagVarighet(ny.varighetMin)).")
            }
            Section {
                if starter.isEmpty {
                    Text("Ingen tider ennå").foregroundStyle(.secondary)
                }
                ForEach(starter.sorted(), id: \.self) { t in
                    HStack(spacing: 8) {
                        Text(forslagDag(t) + " kl. " + forslagKlokke(t, t.addingTimeInterval(TimeInterval(ny.varighetMin * 60))))
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { starter.removeAll { $0 == t } } label: {
                            Image(systemName: "minus.circle")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Fjern tiden " + forslagDag(t))
                    }
                }
            }
            Section {
                Button { steg.append(2) } label: {
                    Label("Hvem skal svare", systemImage: "arrow.right")
                }
                .disabled(starter.isEmpty)
            }
        }
        .navigationTitle("Når")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: Steg 3 – Hvem

    private var hvem: some View {
        Form {
            Section {
                ForEach(ny.inviterte) { a in
                    HStack(spacing: 8) {
                        Text(a.displayName).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { ny.inviterte.removeAll { $0.id == a.id } } label: {
                            Image(systemName: "minus.circle")
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Fjern \(a.displayName)")
                    }
                }
                HStack(spacing: 8) {
                    TextField("E-postadresse", text: $nyGjest)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit { leggTilGjest() }
                    Button { leggTilGjest() } label: {
                        Label("Legg til", systemImage: "plus")
                    }
                    .buttonStyle(.borderless)
                    .disabled(!nyGjest.contains("@"))
                }
            } header: {
                Text("Hvem skal svare?")
            } footer: {
                Text("Ingen får noe tilsendt nå. Du deler lenken selv etterpå, og de du skriver inn her, kan få invitasjonen når du har valgt et tidspunkt.")
            }
            Section {
                Picker("Kalender", selection: $ny.kalenderKey) {
                    ForEach(calendar.writableCalendars) { c in Text(c.name).tag(c.id) }
                }
                Toggle(isOn: $ny.holdAv) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Hold av tidene")
                        Text("«Holdt av: …» i kalenderen til du har valgt tid")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Toggle("Svarfrist", isOn: $harFrist.animation(.snappy))
                if harFrist {
                    DatePicker("Svar innen", selection: $frist, in: Date()..., displayedComponents: [.date, .hourAndMinute])
                }
            } footer: {
                if !fristOK {
                    Text("Svarfristen må være fram i tid og før den første foreslåtte tiden.").foregroundStyle(.orange)
                }
            }
            Section {
                Button { Task { await lag() } } label: {
                    HStack(spacing: 8) {
                        if lagrer { ProgressView() }
                        Label(lagrer ? "Lager …" : "Lag spørreundersøkelsen", systemImage: "checkmark")
                    }
                    .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.borderedProminent)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .disabled(lagrer || !harTittel || starter.isEmpty || ny.kalenderKey.isEmpty || !fristOK)
            } footer: {
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle").foregroundStyle(.red)
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Hvem")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Svarfristen er i framtiden og før den første foreslåtte tiden (som på Mac)
    private var fristOK: Bool {
        guard harFrist else { return true }
        guard frist > Date() else { return false }
        if let første = starter.min() { return frist <= første }
        return true
    }

    // MARK: Handlinger

    /// Legger til opptil seks ledige tider de neste to ukene (samme utregning som på Mac)
    private func finnLedige() {
        let ledige = MoteforslagStore.ledigeTider(varighetMin: ny.varighetMin, calendar: calendar)
        withAnimation(.snappy) {
            for l in ledige where !starter.contains(l.start) { starter.append(l.start) }
        }
    }

    private func leggTilTid() {
        guard !starter.contains(nyTid) else { return }
        starter.append(nyTid)
    }

    private func leggTilGjest() {
        let e = nyGjest.trimmingCharacters(in: CharacterSet(charactersIn: " <>,;"))
        guard e.contains("@") else { return }
        if !ny.inviterte.contains(where: { $0.email.lowercased() == e.lowercased() }) {
            ny.inviterte.append(Attendee(email: e, name: nil))
        }
        nyGjest = ""
    }

    private func lag() async {
        // En adresse som står igjen i feltet, tas med
        guard !lagrer else { return }   // to raske trykk ga to forslag (feiljakt 13.12.2026)
        leggTilGjest()
        lagrer = true
        defer { lagrer = false }
        var n = ny
        n.tider = starter.sorted().map { DateInterval(start: $0, duration: TimeInterval(ny.varighetMin * 60)) }
        n.frist = harFrist ? frist : nil
        do {
            let laget = try await MoteforslagStore.shared.opprett(n, calendar: calendar)
            dismiss()
            onLaget(laget)
        } catch {
            feil = ErrorText.describe(error)
        }
    }
}
