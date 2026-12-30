import SwiftUI

/// Kalenderen på veggen: hentet rett fra Google med samme kode som Almanakk (felles/Kalender).
/// Ingen egen Google-innlogging: serveren har nøklene (samme vei som Brev for Windows), og Hjem er alt logget inn.
@MainActor
final class VeggKalender: ObservableObject {
    static let shared = VeggKalender()

    let kontoer: AccountStore
    let lager: CalendarStore
    @Published var feil: String?
    /// Været i månedsrutene, som i Almanakk
    private(set) var vær: WeatherStore!
    private var utløper: [UUID: Date] = [:]

    private init() {
        GoogleAuth.oppsett = GoogleOppsett(
            scopes: "openid email",
            utgattTekst: "Google-innloggingen har gått ut. Logg inn på nytt i Brev på iPhone.",
            refreshToken: { _ in nil })
        let a = AccountStore()
        kontoer = a
        let s = SettingsStore()
        lager = CalendarStore(accounts: a, settings: s)
        vær = WeatherStore(settings: s)
    }

    private struct Konto: Decodable { let konto_id: UUID; let etikett: String; let epost: String; let type: String }
    private struct Nøkkel: Decodable { let access_token: String; let expires_in: Double }

    func hent() async {
        let forrige = feil
        // Uten innlogging er det ingenting å hente, og det er ikke en feil (app_feil 769–773: simulatorprøvene er ikke logget inn)
        guard API.shared.isLoggedIn else { return }
        do {
            let data = try await API.shared.rest("POST", "rpc/brev_kontoer_synk", body: Data("{}".utf8))
            var ny: String?
            for k in try JSONDecoder().decode([Konto].self, from: data) where k.type == "gmail" {
                var konto = Account(displayName: "", label: k.etikett, email: k.epost)
                konto.id = k.konto_id
                konto.kind = .gmail
                kontoer.upsert(konto)
                if (utløper[k.konto_id] ?? .distantPast) > Date().addingTimeInterval(300) { continue }
                do {
                    let n = try await nøkkel(k.konto_id)
                    await GoogleAuth.shared.husk(n.access_token, varer: n.expires_in, for: k.konto_id)
                    utløper[k.konto_id] = Date().addingTimeInterval(n.expires_in)
                } catch {
                    ny = "\(k.etikett): \(ErrorText.describe(error))"
                }
            }
            if Task.isCancelled { return }
            feil = ny
            await lager.reload(around: Date())
        } catch {
            if erAvbrutt(error) || Task.isCancelled { return }
            feil = ErrorText.describe(error)
        }
        if let feil, feil != forrige { Feillogg.logg("vegg.google", feil) }
        objectWillChange.send()
    }

    /// Fornyer Google-nøkler som går ut innen fem minutter, uten å hente kontolista på nytt. Brev på veggen kaller den før hver
    /// henting: et signal fra serveren hentet e-post før kalenderens runde, med en nøkkel over en time gammel, og veggen sa
    /// «Google-innloggingen har gått ut» (app_feil 28. og 29.12.2026). Feiler fornyingen, sier Brev-flisa fra som før.
    func fornyUtløpte() async {
        guard API.shared.isLoggedIn else { return }
        for konto in kontoer.accounts where konto.kind == .gmail && (utløper[konto.id] ?? .distantPast) <= Date().addingTimeInterval(300) {
            do {
                let n = try await nøkkel(konto.id)
                await GoogleAuth.shared.husk(n.access_token, varer: n.expires_in, for: konto.id)
                utløper[konto.id] = Date().addingTimeInterval(n.expires_in)
            } catch {
                continue   // feilen vises og logges av Brev-flisa når den bruker nøkkelen
            }
        }
    }

    /// Kort Google-nøkkel (1 time) fra Edge-funksjonen brev-google-tilgang.
    private func nøkkel(_ konto: UUID) async throws -> Nøkkel {
        var req = URLRequest(url: Config.url.appendingPathComponent("functions/v1/brev-google-tilgang"))
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(Config.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(try await API.shared.token())", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: ["konto_id": konto.uuidString.lowercased()])
        let (data, resp) = try await URLSession.shared.data(for: req)
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard kode == 200 else {
            let melding = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["melding"] as? String
            throw APIError.http(kode, melding ?? "")
        }
        return try JSONDecoder().decode(Nøkkel.self, from: data)
    }

    private var sistSkjulte: Set<String>?

    /// Det private settet kan være endret i Almanakk siden månedsskjermen satte sitt
    func friskSett() { if let s = sistSkjulte { bareEgne(s) } }

    /// Månedsskjermen viser et kalendersett: kalenderne i det private settet i Almanakk, uten dem han har slått av for flisa
    func bareEgne(_ skjulte: Set<String>) {
        sistSkjulte = skjulte
        let nøkler = lager.calendars.filter { RNBro.shared.paaVeggen($0) && !skjulte.contains($0.id) }.map(\.id)
        guard !nøkler.isEmpty else { return }
        let id = UUID(uuidString: "00000000-0000-0000-0000-00000000E66E")!
        var sett = CalendarSet(name: "Mine", calendarKeys: nøkler)
        sett.id = id
        if lager.settings.activeCalendarSet == id, lager.settings.calendarSets.first?.calendarKeys == nøkler { return }
        lager.settings.calendarSets = [sett]
        lager.settings.activeCalendarSet = id
    }

    /// Alle hendelsene den dagen i kalenderne på veggen (til prikkene)
    func egne(_ dag: Date, skjulte: Set<String>) -> [CalEvent] {
        lager.events(on: dag).filter { !skjulte.contains($0.calendarKey) && lager.calendar($0.calendarKey).map(RNBro.shared.paaVeggen) == true && !nattRest($0, dag) }
    }

    /// Nattevakt på dag to (Tor 27.12.2026): den står på dagen den starter, ikke en gang til
    private func nattRest(_ e: CalEvent, _ dag: Date) -> Bool {
        !e.allDay && e.start < Calendar.current.startOfDay(for: dag) && e.end.timeIntervalSince(e.start) < 86_400
    }

    /// Bare kalenderne i det private settet i Almanakk (Tor 30.12.2026)
    func hendelser(_ dag: Date, skjulte: Set<String> = []) -> [CalEvent] {
        lager.events(on: dag)
            .filter { !skjulte.contains($0.calendarKey) }
            .filter { lager.calendar($0.calendarKey).map(RNBro.shared.paaVeggen) == true && ($0.allDay || $0.end > Date()) }
            // En vakt som startet før i dag og ennå varer, vises fortsatt
            .filter { !(nattRest($0, dag) && $0.start >= Calendar.current.startOfDay(for: Date())) }
            .sorted { ($0.allDay ? 0 : 1, $0.start) < ($1.allDay ? 0 : 1, $1.start) }
    }
}

struct VeggKalenderInnhold: View {
    var skjulte: Set<String> = []
    /// Almanakks egne dagsrader i stedet for den enkle lista
    var almanakk = false
    @Environment(\.flisHoyde) private var høyde
    @ObservedObject private var vegg = VeggKalender.shared
    @ObservedObject private var lager = VeggKalender.shared.lager

    /// Trykk på en hendelse: Almanakks eget hendelseskort (Tor 27.12.2026)
    @State private var valgt: Valgt?
    private struct Valgt: Identifiable { let id: String }

    private struct Rad: Identifiable {
        let dag: Date
        let hendelse: CalEvent
        /// Første på dagen får dagens navn over seg
        let forst: Bool
        var id: String { "\(dag.timeIntervalSince1970) \(hendelse.id)" }
    }

    /// Så mange hendelser, med så mye luft mellom. Tettere før noe utelates.
    private struct Forsøk: Hashable {
        let antall: Int, luft: Double
        static func alle(_ mest: Int) -> [Forsøk] { (1...max(1, mest)).reversed().flatMap { n in [8.0, 3.0].map { Forsøk(antall: n, luft: $0) } } }
    }

    /// Bare dager med innhold (Tor 27.12.2026): aldri «Ingenting». Lave fliser viser den neste, høyere de tre neste.
    private var rader: [Rad] {
        let kal = Calendar.current
        let idag = kal.startOfDay(for: Date())
        var ut: [Rad] = []
        var dager = 0
        for i in 0..<30 {
            guard dager < (høyde > 1 ? 3 : 1), let d = kal.date(byAdding: .day, value: i, to: idag) else { break }
            let h = vegg.hendelser(d, skjulte: skjulte)
            if h.isEmpty { continue }
            dager += 1
            ut += h.enumerated().map { Rad(dag: d, hendelse: $0.element, forst: $0.offset == 0) }
        }
        return ut
    }

    var body: some View {
        let alle = rader
        Group {
            if alle.isEmpty {
                Text("Ingen hendelser de neste 30 dagene").font(.title3).foregroundStyle(.secondary)
            } else if almanakk {
                // Neste hendelse vises helt eller ikke i det hele tatt (Tor 28.12.2026). Bare det som mangler i dag, meldes.
                let idag = alle.filter { Calendar.current.isDateInToday($0.dag) }.count
                ViewThatFits(in: .vertical) {
                    // Én liste med egne id-er: en ForEach i en ForEach her gir like id-er, og da stopper SwiftUI appen (krasjrapport 500)
                    ForEach(Forsøk.alle(min(alle.count, 14)), id: \.self) { f in
                        VStack(alignment: .leading, spacing: f.luft) {
                            ForEach(alle.prefix(f.antall)) { rad($0) }
                            if f.antall < idag { Text("\(idag - f.antall) til i dag").font(.footnote).foregroundStyle(.secondary) }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                SomFårPlass(antall: alle.count) { n in
                    ForEach(alle.prefix(n)) { rad($0) }
                }
            }
        }
        .sheet(item: $valgt) { v in
            NavigationStack { EventDetailView(eventID: v.id, fitsSheet: true) }
                .environmentObject(lager)
        }
        if let f = vegg.feil ?? lager.error {
            Text(f).font(.callout).foregroundStyle(.orange)
        }
    }

    private func dagnavn(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return "I dag" }
        if Calendar.current.isDateInTomorrow(d) { return "I morgen" }
        let t = d.formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Dato.norsk))
        return t.prefix(1).uppercased() + t.dropFirst()
    }

    @ViewBuilder private func rad(_ r: Rad) -> some View {
        let e = r.hendelse
        if r.forst {
            Text(dagnavn(r.dag)).font(.title3.weight(.bold))
        }
        Button { valgt = Valgt(id: e.id) } label: {
            if almanakk {
                DayEventRow(event: e, dag: r.dag)
                    .environment(\.visKalendernavn, false)
                    .environmentObject(lager).environmentObject(lager.settings).environmentObject(vegg.vær)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
            } else {
                HStack(spacing: 10) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(lager.calendar(e.calendarKey)?.color ?? .red)
                        .frame(width: 5)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(e.title).font(.title2.weight(.medium))
                        if !e.allDay {
                            Text(e.start.formatted(date: .omitted, time: .shortened) + "–" + e.end.formatted(date: .omitted, time: .shortened))
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
    }
}
