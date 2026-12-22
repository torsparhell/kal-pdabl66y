import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Datoen Claude foreslår for et gjøremål i Gjøreliste, vist blant de ekte avtalene (Tor 22.12.2026: «så jeg kan se
/// forslaget der»). Kommer med lenken almanakk://forslag?dato=ÅÅÅÅ-MM-DD&kl=HH:MM&tittel=…&id=<gjøremål>.
/// Finnes bare i minnet: lagres aldri i kalenderen, synkes aldri, og verken tittelen eller lenken logges noe sted.
/// Forsvinner når han går videre til en annen dag, åpner gjøremålet, eller appen startes på nytt.
struct Gjoremalsforslag: Equatable {
    static let nokkel = "__gjoreliste_forslag"
    /// Ny for hver lenke, så samme forslag åpnet to ganger også går til dagen
    let nr = UUID()
    let oppgave: String?
    let hendelse: CalEvent

    var dag: Date { CalendarMath.cal.startOfDay(for: hendelse.start) }

    init?(_ url: URL) {
        guard url.scheme == "almanakk", url.host == "forslag",
              let deler = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func felt(_ navn: String) -> String? { deler.first { $0.name == navn }?.value.flatMap { $0.isEmpty ? nil : $0 } }
        let d = (felt("dato") ?? "").split(separator: "-").compactMap { Int($0) }
        let cal = CalendarMath.cal
        guard d.count == 3, (2000...2100).contains(d[0]),
              let dag = cal.date(from: DateComponents(year: d[0], month: d[1], day: d[2])),
              cal.component(.month, from: dag) == d[1], cal.component(.day, from: dag) == d[2] else { return nil }
        let k = (felt("kl") ?? "").split(separator: ":").compactMap { Int($0) }
        var start = dag, slutt = CalendarMath.add(.day, 1, to: dag), heldag = true
        if k.count == 2, (0..<24).contains(k[0]), (0..<60).contains(k[1]),
           let s = cal.date(bySettingHour: k[0], minute: k[1], second: 0, of: dag) {
            start = s; slutt = s.addingTimeInterval(3600); heldag = false
        }
        oppgave = felt("id")
        hendelse = CalEvent(id: Self.nokkel, calendarKey: Self.nokkel, eventID: Self.nokkel,
                            title: "Forslag: " + (felt("tittel") ?? "gjøremål"), start: start, end: slutt, allDay: heldag,
                            location: nil, notes: nil, recurringEventID: nil)
    }
}

extension CalEvent {
    /// Forslaget fra Gjøreliste, ikke en ekte hendelse
    var erForslag: Bool { calendarKey == Gjoremalsforslag.nokkel }
}

extension CalendarStore {
    /// Det skjermene viser: de ekte hendelsene og forslaget fra Gjøreliste. Alt annet (synk, varsler, widget, ledig tid)
    /// bruker `events(on:)`, så forslaget aldri regnes som en avtale.
    func visteHendelser(_ dag: Date) -> [CalEvent] {
        let ekte = events(on: dag)
        guard let f = forslag, CalendarMath.cal.isDate(f.dag, inSameDayAs: dag) else { return ekte }
        let i = f.hendelse.allDay ? 0 : (ekte.firstIndex { !$0.allDay && $0.start > f.hendelse.start } ?? ekte.count)
        return Array(ekte[..<i]) + [f.hendelse] + Array(ekte[i...])
    }

    /// Han har gått videre til en annen dag: forslaget tas bort
    func glemForslag(utenom dag: Date? = nil) {
        guard let f = forslag else { return }
        if let dag, CalendarMath.cal.isDate(f.dag, inSameDayAs: dag) { return }
        forslag = nil
    }

    /// Trykk på forslaget: tilbake til gjøremålet i Gjøreliste, der «Godta» står
    func aapneForslag() {
        guard let f = forslag else { return }
        let id = f.oppgave?.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-_")))
        guard let url = URL(string: id.map { "gjoreliste://task/\($0)" } ?? "gjoreliste://open") else { return }
        #if os(macOS)
        guard NSWorkspace.shared.urlForApplication(toOpen: url) != nil else { return fantIkkeGjoreliste() }
        NSWorkspace.shared.open(url)
        forslag = nil
        #else
        UIApplication.shared.open(url) { [weak self] ok in
            MainActor.assumeIsolated { if ok { self?.forslag = nil } else { self?.fantIkkeGjoreliste() } }
        }
        #endif
    }
    private func fantIkkeGjoreliste() {
        meldFeil("Gjøreliste er ikke installert her.", tjeneste: "Gjøreliste", sted: "forslag")
    }
}

/// Utseendet: oransje med stiplet kant, som invitasjoner som ikke står i kalenderen ennå
struct ForslagKant: ViewModifier {
    var radius: CGFloat = 5
    func body(content: Content) -> some View {
        content
            .background(Color.orange.opacity(0.16), in: RoundedRectangle(cornerRadius: radius))
            .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])) }
    }
}

/// Kanten bare når hendelsen er et forslag
struct ForslagHvis: ViewModifier {
    let ja: Bool
    init(_ ja: Bool) { self.ja = ja }
    func body(content: Content) -> some View { if ja { content.modifier(ForslagKant()) } else { content } }
}

#if os(macOS)
/// Forslaget i måneden, uka og dagen på Mac. Ett klikk åpner gjøremålet; det kan ikke dras, endres eller slettes.
struct MacForslagMerke: View {
    let event: CalEvent
    @EnvironmentObject var calendar: CalendarStore
    var body: some View {
        Button { calendar.aapneForslag() } label: {
            Text(event.title)
                .font(.caption.weight(.semibold)).foregroundStyle(Color.primary)
                .fixedSize()   // aldri «…»: det som ikke får plass, klippes ved kanten. Hele teksten står i dagslista til høyre.
                .padding(.horizontal, 5)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
                .modifier(ForslagKant(radius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(event.title + "\nÅpne i Gjøreliste")
    }
}
#endif
