import SwiftUI

/// Listevisningen på Mac (Tor 22.12.2026, skissen «Liste i vinduet»): dagene nedover med dato, ukedag og vær til venstre
/// og hendelsene til høyre. Sidemenyen og panelet er som i de andre visningene. Hvilke dager og hvor langt lista går:
/// `Listelogikk`, delt med iPhone.
struct MacListeVisning: View {
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject var ui = MacUI.shared
    /// Dagen øverst på skjermen
    @State private var topp: Date?
    @State private var idag = CalendarMath.cal.startOfDay(for: Date())
    @State private var synlige = SynligeDager()

    static let lagretNokkel = "almanakk.mac.listeDag"
    /// Hvor kalenderen sto da lista sist ble forlatt (nil = appen er nettopp startet)
    private static var forlot: Listelogikk.Sted?

    /// En klasse, ikke @State-verdi, så rullingen ikke tegner lista på nytt
    private final class SynligeDager { var dager: Set<Date> = [] }

    private var her: Listelogikk.Sted { .init(dato: ui.dato, hopp: ui.hopp) }

    /// Er dagen øverst tom, må den bli stående til han ruller videre – ellers hopper lista når månedene hentes
    private var festet: Date? {
        topp.flatMap { calendar.visteHendelser($0).isEmpty ? $0 : nil }
    }

    var body: some View {
        ScrollView(.vertical) {
            MacListeDager(idag: idag, valgt: ui.dato, festet: festet)
                .padding(.horizontal, 26)
        }
        .scrollPosition(id: $topp, anchor: .top)
        .onScrollTargetVisibilityChange(idType: Date.self, threshold: 0.2) { synlige.dager = Set($0) }
        .background(Color(nsColor: .textBackgroundColor))
        .onAppear {
            guard topp == nil else { return }
            let lagret = UserDefaults.standard.double(forKey: Self.lagretNokkel)
            topp = Listelogikk.startdag(lagret: lagret > 0 ? Date(timeIntervalSince1970: lagret) : nil,
                                        forlot: Self.forlot, naa: her, idag: idag)
        }
        .onDisappear {
            Self.forlot = her
            ui.synligMåned = nil
        }
        .onChange(of: topp) { _, dag in
            guard let dag else { return }
            UserDefaults.standard.set(dag.timeIntervalSince1970, forKey: Self.lagretNokkel)
            let måned = CalendarMath.startOfMonth(dag)
            if måned != ui.synligMåned { ui.synligMåned = måned }
            if let f = calendar.forslag, Listelogikk.forbiForslaget(f.dag, topp: dag) { calendar.forslag = nil }
        }
        .onChange(of: ui.synligMåned) { _, m in
            guard let m else { return }
            Task { await calendar.ensureLoaded(around: m, vist: true) }
        }
        // «I dag», pilene og widgeten: alltid dit, også når dagen er den samme som sist
        .onChange(of: ui.hopp) { _, _ in rull(til: ui.dato) }
        // Valgt i minikalenderen, søket eller panelet: bare når dagen ikke alt er på skjermen
        .onChange(of: ui.dato) { _, dag in
            if !synlige.dager.contains(dag) { rull(til: dag) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged).receive(on: RunLoop.main)) { _ in
            idag = CalendarMath.cal.startOfDay(for: Date())
        }
    }

    private func rull(til dag: Date) {
        withAnimation(.snappy) { topp = CalendarMath.cal.startOfDay(for: dag) }
    }
}

/// Dagene. Egen visning, så lista bare regnes ut på nytt når kalenderen eller valgt dag endres – ikke mens han ruller.
private struct MacListeDager: View {
    let idag: Date
    let valgt: Date
    let festet: Date?
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        let rader = Listelogikk.rader(Listelogikk.dager(idag: idag, med: valgt),
                                      alltid: Set([idag, valgt, festet].compactMap { $0 })) { !calendar.visteHendelser($0).isEmpty }
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rader) { rad in
                MacListeDag(rad: rad, erIdag: rad.dag == idag)
            }
        }
        .scrollTargetLayout()
    }
}

/// Én dag: dato, ukedag og vær til venstre, hendelsene til høyre
private struct MacListeDag: View {
    let rad: Listelogikk.Rad
    let erIdag: Bool
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var weather: WeatherStore
    @ObservedObject var ui = MacUI.shared

    var body: some View {
        let hendelser = calendar.visteHendelser(rad.dag)
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 1) {
                Text(KalFmt.nb("d. MMM").string(from: rad.dag))
                    .font(.title.weight(.semibold))
                    .foregroundStyle(erIdag ? Theme.accent : Color.primary)
                Text(KalFmt.nb("EEEE").string(from: rad.dag))
                    .foregroundStyle(.secondary)
                if let w = weather.weather(on: rad.dag) {
                    Text(Vaerord.tekst(ikon: w.icon, hoy: w.high))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .help(w.temperatureText)
                }
            }
            .frame(width: 100, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                if hendelser.isEmpty {
                    Text(rad.tomMaaned ? "Ingen hendelser i " + KalFmt.nb("LLLL").string(from: rad.dag) : "Ingen hendelser")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                }
                ForEach(hendelser) { e in
                    if e.erForslag {
                        // Forslaget fra Gjøreliste: klikk åpner gjøremålet, der «Godta» står
                        Button { calendar.aapneForslag() } label: {
                            MacListeRad(event: e, dag: rad.dag).modifier(ForslagKant())
                        }
                        .buttonStyle(.plain)
                        .help("Åpne i Gjøreliste")
                    } else {
                        MacListeRad(event: e, dag: rad.dag)
                            .background(ui.valgtHendelse == e.id ? Theme.accent.opacity(0.16) : Color.clear,
                                        in: RoundedRectangle(cornerRadius: 7))
                            .klikk(enkelt: { ui.velg(e); ui.dato = rad.dag },
                                   dobbelt: { ui.rediger(e, calendar: calendar) })
                            .contextMenu { MacHendelseMeny(event: e) }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 12)
        .overlay(alignment: .bottom) { Divider() }
        .contentShape(Rectangle())
        // Klikk på dagen viser den i panelet, dobbeltklikk lager ny hendelse der – som i måneden
        .klikk(enkelt: { ui.dato = rad.dag; ui.valgtHendelse = nil }, dobbelt: { ui.nyHendelse(rad.dag) })
        .contextMenu {
            Button { ui.nyHendelse(rad.dag) } label: { Label("Ny hendelse", systemImage: "plus") }
        }
    }
}

/// Én hendelse: tid, fargestrek, navn og sted på én linje. Er det for trangt, står stedet under navnet – aldri «…».
private struct MacListeRad: View {
    let event: CalEvent
    let dag: Date
    @EnvironmentObject var calendar: CalendarStore

    var body: some View {
        HStack(spacing: 12) {
            Text(Listelogikk.tid(event, paa: dag))
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)
            RoundedRectangle(cornerRadius: 2)
                .fill(event.erForslag ? Color.orange : (calendar.calendar(event.calendarKey)?.color ?? Theme.accent))
                .frame(width: 4)
                .frame(minHeight: 26)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { navn; sted }
                VStack(alignment: .leading, spacing: 2) { navn; sted }
            }
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var navn: some View { Text(event.title).fontWeight(.semibold) }

    @ViewBuilder
    private var sted: some View {
        if let s = event.location, !s.isEmpty { Text(s).foregroundStyle(.secondary) }
    }
}
