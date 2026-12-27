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
            feil = ny
            await lager.reload(around: Date())
        } catch {
            feil = ErrorText.describe(error)
        }
        if let feil { Feillogg.logg("vegg.google", feil) }
        objectWillChange.send()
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

    /// Månedsskjermen viser et kalendersett: bare Tors egne kalendere, uten dem han har slått av for flisa
    func bareEgne(_ skjulte: Set<String>) {
        let nøkler = lager.calendars.filter { $0.eier == true && !skjulte.contains($0.id) }.map(\.id)
        guard !nøkler.isEmpty else { return }
        let id = UUID(uuidString: "00000000-0000-0000-0000-00000000E66E")!
        var sett = CalendarSet(name: "Mine", calendarKeys: nøkler)
        sett.id = id
        if lager.settings.activeCalendarSet == id, lager.settings.calendarSets.first?.calendarKeys == nøkler { return }
        lager.settings.calendarSets = [sett]
        lager.settings.activeCalendarSet = id
    }

    /// Alle hendelsene den dagen i Tors egne kalendere (til prikkene)
    func egne(_ dag: Date, skjulte: Set<String>) -> [CalEvent] {
        lager.events(on: dag).filter { !skjulte.contains($0.calendarKey) && lager.calendar($0.calendarKey)?.eier == true }
    }

    /// Bare Tors egne kalendere (ikke de andre har delt med ham)
    func hendelser(_ dag: Date, skjulte: Set<String> = []) -> [CalEvent] {
        lager.events(on: dag)
            .filter { !skjulte.contains($0.calendarKey) }
            .filter { lager.calendar($0.calendarKey)?.eier == true && ($0.allDay || $0.end > Date()) }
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
    @Environment(\.veggLaast) private var laast
    private struct Valgt: Identifiable { let id: String }

    var body: some View {
        let morgen = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        dag("I dag", Date())
        if høyde > 1 { dag("I morgen", morgen) }
        if let f = vegg.feil ?? lager.error {
            Text(f).font(.callout).foregroundStyle(.orange)
        }
        Color.clear.frame(height: 0)
            .sheet(item: $valgt) { v in
                NavigationStack { EventDetailView(eventID: v.id, fitsSheet: true) }
                    .environmentObject(lager)
            }
    }

    @ViewBuilder private func dag(_ navn: String, _ dato: Date) -> some View {
        let h = vegg.hendelser(dato, skjulte: skjulte)
        let maks = høyde >= 3 ? 5 : (høyde == 2 ? 3 : 1)
        Text(navn).font(.title3.weight(.bold))
        if h.isEmpty {
            Text("Ingenting").font(.title3).foregroundStyle(.secondary)
        }
        ForEach(h.prefix(maks)) { e in
            Button { if !laast { valgt = Valgt(id: e.id) } } label: {
            if almanakk {
                DayEventRow(event: e, dag: dato)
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
        if h.count > maks {
            Text("og \(h.count - maks) til").font(.callout).foregroundStyle(.secondary)
        }
    }
}
