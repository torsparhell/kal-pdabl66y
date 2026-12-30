import SwiftUI

/// Dupliser en hendelse til én eller flere andre dager (Tor 2.12.2026).
/// Felles for iPhone og Mac: en stor månedskalender med store piler for å bla,
/// prikker for hendelsene du allerede har, og samme klokkeslett som originalen.
struct DupliserArk: View {
    let event: CalEvent
    var onFerdig: (() -> Void)? = nil

    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @State private var måned: Date
    @State private var valgte: Set<Date> = []
    @State private var kalenderKey: String
    @State private var medDeltakere = false

    init(event: CalEvent, onFerdig: (() -> Void)? = nil) {
        self.event = event
        self.onFerdig = onFerdig
        _måned = State(initialValue: CalendarMath.startOfMonth(event.start))
        _kalenderKey = State(initialValue: event.calendarKey)
    }

    private static let ukedager = ["man", "tir", "ons", "tor", "fre", "lør", "søn"]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Hele tittelen i innholdet: i tittellinja ble den kuttet (25.12.2026)
                    Text(event.title)
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    månedsHode
                    // Sju kolonner: med svært stor skrift ble datoene til prikker (25.12.2026)
                    rutenett.dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    valg
                    Text(forklaring)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .navigationTitle("Dupliser")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Avbryt", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(valgte.count > 1 ? "Legg til \(valgte.count)" : "Legg til") { lagre() }
                        .disabled(valgte.isEmpty)
                }
            }
            .task(id: måned) { await calendar.ensureLoaded(around: måned) }
            .onAppear {
                // Originalen ligger i en kalender du ikke kan skrive i (delt, helligdager): start på standardkalenderen,
                // ellers så valget tomt ut og kopiene ble avvist av Google (gjennomgang 7.12.2026)
                if !calendar.writableCalendars.contains(where: { $0.id == kalenderKey }), let std = calendar.defaultCalendar { kalenderKey = std.id }
            }
            .sensoryFeedback(.selection, trigger: valgte)
        }
        #if os(iOS)
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        #else
        .frame(minWidth: 420, minHeight: 560)
        #endif
    }

    // MARK: Måned med store piler

    private var månedsHode: some View {
        HStack(spacing: 8) {
            Button { bla(-1) } label: {
                Image(systemName: "chevron.left")
                    .font(.title2.weight(.semibold))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Forrige måned")

            Spacer()
            Text(månedsnavn)
                .font(.title3.weight(.bold))
                .contentTransition(.numericText())
            Spacer()

            Button { bla(1) } label: {
                Image(systemName: "chevron.right")
                    .font(.title2.weight(.semibold))
                    .frame(width: 52, height: 52)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Neste måned")
        }
        .padding(.top, 6)
    }

    private func bla(_ n: Int) {
        withAnimation(.snappy) { måned = CalendarMath.add(.month, n, to: måned) }
    }

    private var månedsnavn: String {
        let f = KalFmt.nb("LLLL yyyy")   // delt formatter, ikke ny for hver dagsrute
        return f.string(from: måned).capitalizedFirst
    }

    // MARK: Rutenettet

    private var dager: [Date] {
        let start = CalendarMath.monday(of: måned)
        let neste = CalendarMath.add(.month, 1, to: måned)
        var liste: [Date] = []
        var d = start
        while d < neste || liste.count % 7 != 0 {
            liste.append(d)
            d = CalendarMath.add(.day, 1, to: d)
        }
        return liste
    }

    private var rutenett: some View {
        let kolonner = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        let originalDag = CalendarMath.cal.startOfDay(for: event.start)
        let iDag = CalendarMath.cal.startOfDay(for: Date())
        return LazyVGrid(columns: kolonner, spacing: 4) {
            ForEach(Self.ukedager, id: \.self) { u in
                Text(u).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
            ForEach(dager, id: \.self) { dag in
                dagRute(dag, iMåned: CalendarMath.sameMonth(dag, måned),
                        original: dag == originalDag, iDag: dag == iDag)
            }
        }
    }

    private func dagRute(_ dag: Date, iMåned: Bool, original: Bool, iDag: Bool) -> some View {
        let valgt = valgte.contains(dag)
        // Prikkene leses fra det som allerede er hentet (ett oppslag per dag, også til VoiceOver-teksten), så arket blir ikke tregt
        let hendelser = calendar.events(on: dag)
        let farger = hendelser.prefix(3).map { calendar.calendar($0.calendarKey)?.color ?? Theme.accent }
        return Button {
            if valgt { valgte.remove(dag) } else { valgte.insert(dag) }
        } label: {
            VStack(spacing: 4) {
                Text("\(CalendarMath.day(dag))")
                    .font(.body.weight(valgt || iDag ? .bold : .regular))
                    .foregroundStyle(valgt ? Color.white : (original ? Theme.accent : (iMåned ? Color.primary : Color.secondary)))
                    .frame(width: 38, height: 38)
                    .background {
                        if valgt { Circle().fill(Theme.accent) }
                        else if original { Circle().strokeBorder(Theme.accent, lineWidth: 1.5) }
                    }
                HStack(spacing: 3) {
                    ForEach(Array(farger.enumerated()), id: \.offset) { _, f in
                        Circle().fill(f).frame(width: 5, height: 5)
                    }
                }
                .frame(height: 5)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .contentShape(Rectangle())
            .opacity(iMåned ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tilgjengelig(dag, antall: hendelser.count) + (valgt ? ", valgt" : ""))
    }

    private func tilgjengelig(_ dag: Date, antall n: Int) -> String {
        let f = KalFmt.nb("EEEE d. MMMM")   // delt formatter, ikke ny for hver dagsrute
        return f.string(from: dag) + (n > 0 ? ", \(n) hendelser" : "")
    }

    // MARK: Tid, kalender, deltakere

    @ViewBuilder
    private var valg: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Tid")
                Spacer()
                Text(tidTekst).foregroundStyle(.secondary)
            }
            .padding(.vertical, 10)
            Divider()
            KalenderValgRad(valgt: $kalenderKey)
                .padding(.vertical, 4)
            if event.attendees.contains(where: { !$0.isSelf }) {
                Divider()
                Toggle("Ta med deltakerne (de får invitasjon)", isOn: $medDeltakere)
                    .padding(.vertical, 6)
            }
        }
        .padding(.horizontal, 14)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private var tidTekst: String {
        if event.allDay { return "Hele dagen (som før)" }
        let f = KalFmt.nb("HH:mm")   // delt formatter, ikke ny for hver dagsrute
        return "\(f.string(from: event.start))–\(f.string(from: event.end)) (som før)"
    }

    private var forklaring: String {
        if valgte.isEmpty { return "Velg én eller flere dager. Tittel, sted, notater og vedlegg kopieres." }
        let f = KalFmt.nb("EEEE d. MMMM")   // delt formatter, ikke ny for hver dagsrute
        let tekst = valgte.sorted().prefix(4).map { f.string(from: $0) }.joined(separator: ", ")
        let mer = valgte.count > 4 ? " og \(valgte.count - 4) til" : ""
        return "Lager en kopi " + tekst + mer + ". Tittel, sted, notater og vedlegg kopieres."
    }

    // MARK: Lagre

    private func lagre() {
        let valgt = calendar.writableCalendars.first { $0.id == kalenderKey }
        guard let mål = valgt ?? calendar.defaultCalendar else { return }
        for d in Self.utkast(event, til: valgte.sorted(), medDeltakere: medDeltakere) {
            calendar.lagreIBakgrunnen(d, in: mål, scope: .this, send: medDeltakere)
        }
        onFerdig?()
        dismiss()
    }

    /// Ett nytt utkast per valgt dag, med samme klokkeslett og varighet som originalen
    static func utkast(_ e: CalEvent, til dager: [Date], medDeltakere: Bool) -> [EventDraft] {
        let originalDag = CalendarMath.cal.startOfDay(for: e.start)
        return dager.compactMap { dag in
            guard let skift = CalendarMath.cal.dateComponents([.day], from: originalDag, to: dag).day else { return nil }
            var d = EventDraft.editing(e)
            d.existing = nil
            d.recurrence = nil
            d.sourceItemID = nil
            d.start = CalendarMath.add(.day, skift, to: d.start)
            d.end = CalendarMath.add(.day, skift, to: d.end)
            // Svarene («Kommer»/«Kommer ikke») gjelder originalen, ikke kopien på ny dato
            d.attendees = medDeltakere ? e.attendees.map { var a = $0; if !a.isSelf { a.status = nil }; return a } : []
            return d
        }
    }
}

/// Raden «Kalender» med navnet og en meny. Et Picker utenfor Form viser ikke etiketten på iPhone, og i Form
/// kuttet den lange kalendernavn (25.12.2026). Brukes av Dupliser og «Finn et tidspunkt».
struct KalenderValgRad: View {
    @Binding var valgt: String
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        HStack(spacing: 8) {
            Text("Kalender")
            Spacer(minLength: 8)
            Menu {
                Picker("Kalender", selection: $valgt) {
                    ForEach(calendar.writableCalendars) { c in Text(c.name).tag(c.id) }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(calendar.calendar(valgt)?.name ?? "Velg kalender")
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                    Image(systemName: "chevron.up.chevron.down").font(.footnote)
                }
                .frame(minHeight: 36)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Kalender, \(calendar.calendar(valgt)?.name ?? "ikke valgt")")
        }
    }
}
