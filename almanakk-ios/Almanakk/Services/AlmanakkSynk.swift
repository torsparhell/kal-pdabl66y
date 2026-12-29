import Foundation
import Combine
import Security
import SwiftUI

/// Synk av innstillinger og kalendersett mellom iPhone og Mac (Tor 2.12.2026).
///
/// Hendelsene synkes allerede gjennom Google. Det som bare lå på enheten – kalendersettene, standardkalenderen,
/// skjulte kalendere, vær, varsler og «Skjul bursdager» – ligger nå i Supabase-tabellen `almanakk_oppsett`
/// (én rad). Innloggingen er Tors vanlige e-post og passord fra Gjøreliste, én gang per enhet.
///
/// Kalendernøklene i appen er «konto-UUID|kalender-id», og konto-UUID-en er forskjellig på hver enhet.
/// I tabellen lagres de derfor som «e-post|kalender-id» og oversettes tilbake på hver enhet.
@MainActor
final class AlmanakkSynk: ObservableObject {
    static let shared = AlmanakkSynk()

    @Published private(set) var innloggetSom: String?
    @Published private(set) var sistSynket: Date?
    @Published private(set) var jobber = false
    @Published var feil: String?

    nonisolated static let supabaseURL = Supabase.url.absoluteString
    /// Den offentlige (publishable) nøkkelen – samme som i krasjrapportene. Tilgangen styres av innloggingen.
    nonisolated static let nokkel = Supabase.nokkel

    private weak var settings: SettingsStore?
    private weak var accounts: AccountStore?
    private var bag = Set<AnyCancellable>()
    private var opplasting: Task<Void, Never>?
    private var bruker = false
    /// Det siste vi fikk fra serveren (beholder sett-nøkler for kontoer som ikke finnes på denne enheten)
    private var sisteFraServer: Oppsett?
    /// Oppsettet slik det var ved siste synk – endringer som ikke synkes (f.eks. hvilket sett som vises),
    /// skal ikke laste opp noe (gjennomgang 7.12.2026)
    private var kjentOppsett: Oppsett?

    private let d = UserDefaults.standard
    private let endretNokkel = "almanakk.synk.endret"       // lokal klokke: sist endret her
    private let synketLokalt = "almanakk.synk.lokalt"       // lokal klokke: sist synket
    private let synketServer = "almanakk.synk.server"       // serverens tid for raden vi sist så

    private init() {
        innloggetSom = Innlogging.les()?.email
        sistSynket = d.object(forKey: synketLokalt) as? Date
    }

    /// Kalles én gang når appen starter
    func start(settings: SettingsStore, accounts: AccountStore) {
        guard self.settings == nil else { return }
        self.settings = settings
        self.accounts = accounts
        // Avvis på en vakt endret i TPO: høyt prioritert gjøremål med varsel (Tor 20.12.2026)
        TPOSvar.vedAvvis = { [weak self] tekst in self?.tpoAvvist(tekst) }
        sendAvvisteIgjen()
        // Oppsettet ved oppstart er det kjente – ellers regnet første trykk på en sett-knapp som en endring,
        // og det gamle oppsettet her ble lastet opp over nyere endringer fra den andre enheten
        self.kjentOppsett = lagOppsett(settings)
        settings.objectWillChange
            .sink { [weak self] _ in
                guard let self, !self.bruker else { return }
                // objectWillChange kommer før endringen: sammenlign når den er gjort
                Task { @MainActor [weak self] in
                    guard let self, !self.bruker, let settings = self.settings else { return }
                    guard self.lagOppsett(settings) != self.kjentOppsett else { return }
                    self.d.set(Date(), forKey: self.endretNokkel)
                    self.planleggOpplasting()
                }
            }
            .store(in: &bag)
    }

    // MARK: Innlogging

    /// nil: ferdig innlogget og synket. Ellers mangler koden fra Proton, og ingenting er lagret ennå (29.12.2026).
    func loggInn(epost: String, passord: String) async throws -> HalvInnlogging? {
        if let halv = try await Innlogging.loggInn(epost: epost, passord: passord) { return halv }
        await inne(epost)
        return nil
    }

    /// Godtatt kode eller passkey: først nå lagres økta og synken starter
    func taInn(_ okt: SupabaseOkt) async {
        Innlogging.lagre(okt)
        await inne(okt.email ?? "")
    }

    private func inne(_ epost: String) async {
        innloggetSom = Innlogging.les()?.email ?? epost
        feil = nil
        // Første gang: har serveren noe, hentes det. Ellers lastes det som ligger her opp.
        // Bare en enhet som aldri har synket lar serveren vinne. Mistet appen innloggingen (ikke utlogget),
        // beholdes endringene som er gjort her i mellomtiden. loggUt() fjerner synketServer.
        if d.object(forKey: synketServer) == nil { d.set(Date.distantPast, forKey: endretNokkel) }
        await synk()
    }

    func loggUt() {
        Innlogging.lagre(nil)
        innloggetSom = nil
        d.removeObject(forKey: synketServer)
        d.removeObject(forKey: synketLokalt)
        sistSynket = nil
    }

    // MARK: Synk

    /// Henter fra serveren når den er nyere, ellers lastes endringer herfra opp.
    func synk() async {
        guard innloggetSom != nil, let settings, accounts != nil, !jobber else { return }
        jobber = true
        defer { jobber = false }
        var lagrer = false
        do {
            let server = try await hent()
            sisteFraServer = server?.oppsett
            let endret = d.object(forKey: endretNokkel) as? Date ?? .distantPast
            let lokalt = d.object(forKey: synketLokalt) as? Date ?? .distantPast
            let serverSist = d.object(forKey: synketServer) as? Date ?? .distantPast
            // Nyere på serveren og ingen endringer her siden sist: hent. Endret begge steder: denne enheten vinner.
            if let server, server.oppdatert > serverSist, endret <= lokalt {
                bruk(server.oppsett, på: settings)
                d.set(server.oppdatert, forKey: synketServer)
                merkSynket()
            } else if endret > lokalt || server == nil {
                lagrer = true
                try await lastOpp()
            } else {
                merkSynket()
            }
            feil = nil
        } catch where !lagrer && KalenderFeil.avbrutt(error) {   // hentingen ble avbrutt: ikke en feil
        } catch {
            feil = ErrorText.describe(error)
        }
    }

    /// Henter oppsettet fra serveren og bruker det, uansett hva som er endret her.
    /// Brukes når en Google-konto er lagt til, så sett fra den andre enheten får med kalenderne for kontoen.
    func hentFraServer() async {
        guard innloggetSom != nil, let settings, !jobber else { return }
        jobber = true
        defer { jobber = false }
        do {
            guard let server = try await hent() else { return }
            sisteFraServer = server.oppsett
            bruk(server.oppsett, på: settings)
            d.set(server.oppdatert, forKey: synketServer)
            merkSynket()
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            feil = ErrorText.describe(error)
        }
    }

    private func planleggOpplasting() {
        guard innloggetSom != nil else { return }
        opplasting?.cancel()
        opplasting = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let self else { return }
            // En synk som alt er i gang, har kanskje ikke fått med endringen: vent på den
            while self.jobber {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            // Via synk(): henter fra serveren først og sammenligner tid, så en endring gjort på den andre
            // enheten ikke blir skrevet over med et gammelt oppsett herfra (gjennomgang 7.12.2026)
            await self.synk()
        }
    }

    private func merkSynket() {
        kjentOppsett = settings.map(lagOppsett)
        let nå = Date()
        d.set(nå, forKey: synketLokalt)
        sistSynket = nå
    }

    // MARK: Oversetting mellom enhetens nøkler og e-post-nøkler

    /// «konto-UUID|kalender» → «e-post|kalender» (felles for alle enheter)
    func serverNøkkel(_ nøkkel: String) -> String? { tilServer(nøkkel) }
    /// «e-post|kalender» → nøkkelen på denne enheten
    func lokalNøkkel(_ nøkkel: String) -> String? { fraServer(nøkkel) }

    /// Tilgangsnøkkel til Supabase (for møteforslag); nil = ikke logget inn
    func tilgang() async -> String? { await Innlogging.tilgang() }

    private func tilServer(_ nøkkel: String) -> String? {
        let deler = nøkkel.split(separator: "|", maxSplits: 1).map(String.init)
        guard deler.count == 2, let id = UUID(uuidString: deler[0]),
              let konto = accounts?.account(id) else { return nil }
        return konto.email.lowercased() + "|" + deler[1]
    }

    private func fraServer(_ nøkkel: String) -> String? {
        let deler = nøkkel.split(separator: "|", maxSplits: 1).map(String.init)
        guard deler.count == 2,
              let konto = accounts?.accounts.first(where: { $0.email.lowercased() == deler[0].lowercased() }) else { return nil }
        return konto.id.uuidString + "|" + deler[1]
    }

    /// Server-nøkler for kontoer som ikke er lagt til på denne enheten (beholdes uendret)
    private func fremmede(_ nøkler: [String]) -> [String] {
        nøkler.filter { fraServer($0) == nil }
    }

    private func lagOppsett(_ s: SettingsStore) -> Oppsett {
        let gamleSett = Dictionary(uniqueKeysWithValues: (sisteFraServer?.sett ?? []).map { ($0.id, $0) })
        return Oppsett(
            sett: s.calendarSets.map { set in
                let egne = set.calendarKeys.compactMap(tilServer)
                let andre = fremmede(gamleSett[set.id]?.kalendere ?? [])
                return .init(id: set.id, navn: set.name, kalendere: egne + andre, ikon: set.ikon)
            },
            standardkalender: s.defaultCalendar.flatMap(tilServer) ?? sisteFraServer?.standardkalender.flatMap { fraServer($0) == nil ? $0 : nil },
            skjulte: s.hiddenCalendars.compactMap(tilServer) + fremmede(sisteFraServer?.skjulte ?? []),
            visVær: s.showWeather,
            værsted: s.weatherPlace,
            varsler: s.eventAlerts,
            varselMinutter: s.eventAlertMinutes,
            skjulBursdager: s.hideBirthdays,
            skjulteHendelser: s.hiddenEvents.sorted()
        )
    }

    private func bruk(_ o: Oppsett, på s: SettingsStore) {
        bruker = true
        defer { bruker = false }
        let sett = o.sett.map { CalendarSet(id: $0.id, name: $0.navn, calendarKeys: $0.kalendere.compactMap(fraServer), ikon: $0.ikon) }
        if sett != s.calendarSets { s.calendarSets = sett }
        if let aktiv = s.activeCalendarSet, !sett.contains(where: { $0.id == aktiv }) { s.activeCalendarSet = nil }
        if let std = o.standardkalender.flatMap(fraServer), std != s.defaultCalendar { s.defaultCalendar = std }
        let skjulte = Set(o.skjulte.compactMap(fraServer))
        if skjulte != s.hiddenCalendars { s.hiddenCalendars = skjulte }
        if o.visVær != s.showWeather { s.showWeather = o.visVær }
        if o.værsted != s.weatherPlace { s.weatherPlace = o.værsted }
        if o.varsler != s.eventAlerts {
            s.eventAlerts = o.varsler
            // Slått på fra den andre enheten: spør om lov her også, ellers kom det aldri varsler på denne
            // (feiljakt 13.12.2026). Har Tor alt svart, spør ikke systemet på nytt.
            if o.varsler { Task { await NotificationManager.shared.beOmUspurt() } }
        }
        if o.varselMinutter != s.eventAlertMinutes { s.eventAlertMinutes = o.varselMinutter }
        if o.skjulBursdager != s.hideBirthdays { s.hideBirthdays = o.skjulBursdager }
        if let h = o.skjulteHendelser, Set(h) != s.hiddenEvents { s.hiddenEvents = Set(h) }
    }

    // MARK: Nettverk

    struct Oppsett: Codable, Equatable {
        struct Sett: Codable, Equatable { var id: UUID; var navn: String; var kalendere: [String]; var ikon: String? = nil }
        var sett: [Sett] = []
        var standardkalender: String?
        var skjulte: [String] = []
        var visVær = true
        var værsted: WeatherPlace?
        var varsler = false
        var varselMinutter = 10
        var skjulBursdager = false
        /// Skjulte hendelser (3.12.2026) – valgfri, så eldre rader fortsatt kan leses
        var skjulteHendelser: [String]? = nil

        var harInnhold: Bool { !sett.isEmpty || standardkalender != nil || !skjulte.isEmpty }
    }

    private struct Rad: Decodable { let data: Oppsett?; let oppdatert: String? }

    private static func dato(_ tekst: String?) -> Date {
        let t = (tekst ?? "").replacingOccurrences(of: " ", with: "T")
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: t) ?? f.date(from: t + ":00") { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: t) ?? f.date(from: t + ":00") ?? .distantPast
    }

    // MARK: Avviste vakter → gjøremål (Tor 20.12.2026)

    private let avvistKo = "almanakk.tpo.avvist.ko"

    /// «Mail Tjenestekontoret og avvis vaktene»: ett gjøremål samler alle avviste vakter (almanakk_tpo_avvist).
    /// Uten nett eller innlogging står teksten i kø og sendes neste gang appen åpnes.
    func tpoAvvist(_ tekst: String) {
        var ko = d.stringArray(forKey: avvistKo) ?? []
        if !ko.contains(tekst) { ko.append(tekst) }
        d.set(ko, forKey: avvistKo)
        sendAvvisteIgjen()
    }

    func sendAvvisteIgjen() {
        let ko = d.stringArray(forKey: avvistKo) ?? []
        guard !ko.isEmpty else { return }
        Task {
            for tekst in ko {
                do {
                    var r = try await forespørsel("rpc/almanakk_tpo_avvist")
                    r.httpMethod = "POST"
                    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    r.httpBody = try JSONSerialization.data(withJSONObject: ["p_tekst": tekst])
                    let (_, svar) = try await URLSession.shared.data(for: r)
                    let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
                    guard (200..<300).contains(kode) else { throw SynkFeil.server(kode) }
                    d.set((d.stringArray(forKey: avvistKo) ?? []).filter { $0 != tekst }, forKey: avvistKo)
                } catch {
                    Feillogg.logg("tpo-avvist", "Gjøremålet for avvist vakt ble ikke lagret", feil: error)
                    return
                }
            }
        }
    }

    private func forespørsel(_ sti: String) async throws -> URLRequest {
        guard let tilgang = await Innlogging.tilgang() else {
            innloggetSom = nil
            throw SynkFeil.ikkeInnlogget
        }
        var r = URLRequest(url: URL(string: Self.supabaseURL + "/rest/v1/" + sti)!)
        r.timeoutInterval = 20
        r.setValue(Self.nokkel, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        return r
    }

    /// Sender kallet. Avviser serveren nøkkelen (401), fornyes den og kallet prøves én gang til. Er det innloggingen eller koden
    /// som mangler, vises innloggingen, og endringene her beholdes (29.12.2026).
    private func send(_ forste: URLRequest) async throws -> (Data, URLResponse) {
        var r = forste
        let svar = try await URLSession.shared.data(for: r)
        guard (svar.1 as? HTTPURLResponse)?.statusCode == 401,
              let brukt = r.value(forHTTPHeaderField: "Authorization")?.dropFirst("Bearer ".count) else { return svar }
        guard let ny = await Innlogging.etterAvslag(String(brukt)) else {
            guard Innlogging.les() == nil else { return svar }
            innloggetSom = nil
            throw SynkFeil.ikkeInnlogget
        }
        r.setValue("Bearer " + ny, forHTTPHeaderField: "Authorization")
        return try await URLSession.shared.data(for: r)
    }

    private func hent() async throws -> (oppsett: Oppsett, oppdatert: Date)? {
        let r = try await forespørsel("almanakk_oppsett?select=data,oppdatert&id=eq.tor")
        let (data, svar) = try await send(r)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw SynkFeil.server(kode) }
        guard let rad = try JSONDecoder().decode([Rad].self, from: data).first, let o = rad.data else { return nil }
        return (o, Self.dato(rad.oppdatert))
    }

    private func lastOpp() async throws {
        guard let settings else { return }
        let oppsett = lagOppsett(settings)
        var r = try await forespørsel("almanakk_oppsett?on_conflict=id")
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("resolution=merge-duplicates,return=representation", forHTTPHeaderField: "Prefer")
        #if os(macOS)
        let enhet = "Mac"
        #else
        let enhet = "iPhone"
        #endif
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let body: [String: Any] = [
            "id": "tor",
            "data": try JSONSerialization.jsonObject(with: JSONEncoder().encode(oppsett)),
            "enhet": enhet,
            "oppdatert": f.string(from: Date())
        ]
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, svar) = try await send(r)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw SynkFeil.server(kode) }
        if let rad = try? JSONDecoder().decode([Rad].self, from: data).first {
            d.set(Self.dato(rad.oppdatert), forKey: synketServer)
            sisteFraServer = rad.data
        }
        merkSynket()
    }

    enum SynkFeil: LocalizedError {
        case ikkeInnlogget, server(Int)
        var errorDescription: String? {
            switch self {
            case .ikkeInnlogget: return "Logg inn på nytt for å synke."
            case .server(let k) where k == 401 || k == 403:
                return "Innloggingen for synk har gått ut. Logg inn på nytt for å synke."
            // Lovet «Prøver igjen senere», men det skjer først ved neste endring eller åpning (gjennomgang 21.12.2026)
            case .server(let k): return "Synken feilet (feilkode \(k)). Den prøves igjen neste gang du endrer noe eller åpner appen."
            }
        }
    }

    // MARK: Innlogging i Supabase (som i Brev, men egen oppføring i nøkkelringen)

    /// Selve innloggingen ligger i felles/Sources/Felles/Supabase.swift (3.12.2026); oppføringen i nøkkelringen er den samme som før
    enum Innlogging {
        typealias Okt = SupabaseOkt
        private static let lagret = LagretInnlogging(tjeneste: "no.sparhell.almanakk.synk", konto: "gjoreliste-okt")

        static func les() -> Okt? { lagret.les() }
        static func lagre(_ o: Okt?) { lagret.lagre(o) }
        static func loggInn(epost: String, passord: String) async throws -> HalvInnlogging? { try await lagret.loggInn(epost: epost, passord: passord) }
        /// Kontoen er kjent, men koden fra Proton mangler
        static var ventende: HalvInnlogging? { lagret.ventende }
        /// Serveren avviste nøkkelen: en fornyet nøkkel å prøve med, eller nil
        static func etterAvslag(_ brukt: String) async -> String? { await lagret.etterAvslag(brukt) }

        /// Gyldig tilgangsnøkkel, fornyet ved behov. nil = ikke logget inn.
        static func tilgang() async -> String? { await lagret.tilgang() }
    }
}

/// Skjema for synk (Innstillinger → Synk med Mac/iPhone)
struct AlmanakkSynkView: View {
    @ObservedObject var synk = AlmanakkSynk.shared
    @State private var epost = ""
    @State private var passord = ""
    @State private var logger = false
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = AlmanakkSynk.Innlogging.ventende

    var body: some View {
        Form {
            if let som = synk.innloggetSom {
                Section {
                    LabeledContent("Logget inn som", value: som)
                    if let sist = synk.sistSynket {
                        LabeledContent("Sist synket", value: sist.formatted(.relative(presentation: .named)))
                    }
                    Button {
                        Task { await synk.synk() }
                    } label: {
                        HStack {
                            Text("Synk nå")
                            if synk.jobber { Spacer(); ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(synk.jobber)
                    Button("Logg ut", role: .destructive) { synk.loggUt() }
                } footer: {
                    Text("Kalendersett, standardkalender, skjulte kalendere, vær, varsler og «Skjul bursdager» er like på iPhone og Mac. Hendelsene synkes alltid gjennom Google.")
                }
            } else if let halv {
                KodeDel(halv, tilbake: { self.halv = nil }) { await inne($0) }
            } else {
                Section {
                    PasskeyDel { await inne($0) }
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    TextField("E-post", text: $epost)
                        .textContentType(.username)
                        #if os(iOS)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        #endif
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $passord)
                        .textContentType(.password)
                    Button {
                        Task {
                            logger = true
                            do { halv = try await synk.loggInn(epost: epost, passord: passord); passord = "" }
                            catch { synk.feil = ErrorText.describe(error) }
                            logger = false
                        }
                    } label: {
                        HStack {
                            Text("Logg inn")
                            if logger { Spacer(); ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(logger || epost.isEmpty || passord.isEmpty)
                } footer: {
                    Text("Samme e-post og passord som i Gjøreliste. Gjøres én gang på iPhone og én gang på Mac.")
                }
            }
        }
        // Banner øverst, ikke rød tekst nederst (gjennomgang 21.12.2026)
        .feilbanner($synk.feil, tjeneste: "Synk", sted: "synk",
                    provIgjen: synk.innloggetSom == nil ? nil : { await synk.synk() })
        .navigationTitle("Synk")
        // Økta kan miste gyldigheten mens siden står: spør om koden når det er det som mangler
        .onChange(of: synk.innloggetSom) { _, som in if som == nil { halv = AlmanakkSynk.Innlogging.ventende } }
    }

    private func inne(_ okt: SupabaseOkt) async {
        halv = nil; passord = ""
        await synk.taInn(okt)
    }
}
