import SwiftUI
import UIKit
import UserNotifications
import BackgroundTasks

/// Morgenhilsenen som ekte push (Tor 9.12.2026, tone A; bygget 16.12.2026).
/// Telefonen registrerer push-tokenet sitt i `gjoreliste_push_enheter`. Når BRIEF-kjøringen skriver
/// `gjoreliste_morgenhilsen`, kaller triggeren Edge-funksjonen gjoreliste-push, som sender hilsenen med APNs.
/// Trykk på hilsenen åpner den som infopunkt (`VarselVisning`, 20.12.2026).
/// Ingen ny skjerm og ingen bryter: tillatelsen til varsler har appen fra før (påminnelsene).
@MainActor
final class PushVarsler {
    static let shared = PushVarsler()
    private var token: String? = UserDefaults.standard.string(forKey: "gjorelistePushToken")
    private var ringetoken: String? = UserDefaults.standard.string(forKey: "gjorelisteRingetoken")

    /// Kalles ved oppstart, når appen blir aktiv og etter innlogging
    func oppdater() async {
        guard API.shared.isLoggedIn else { return }
        let ok = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        guard ok else { return }
        UIApplication.shared.registerForRemoteNotifications()
        if let token { await registrer(token) }
    }

    func nyttToken(_ t: String) {
        let nytt = t != token
        token = t
        UserDefaults.standard.set(t, forKey: "gjorelistePushToken")
        if nytt { Task { await registrer(t) } }
    }

    /// Tokenet for anropspush («Ring meg»). Lagres på samme rad som varsel-tokenet.
    func nyttRingetoken(_ t: String) {
        ringetoken = t
        UserDefaults.standard.set(t, forKey: "gjorelisteRingetoken")
        if let token { Task { await registrer(token) } }
    }

    /// Utlogging: tokenet fjernes fra databasen (mens innloggingen ennå finnes), så push ikke når en utlogget telefon.
    func fjernEnhet() async {
        guard let token, API.shared.isLoggedIn else { return }
        try? await API.shared.delete("gjoreliste_push_enheter", hvor: "token", er: token)
    }

    private func registrer(_ t: String) async {
        guard API.shared.isLoggedIn else { return }
        do {
            var rad = ["token": t, "oppdatert": ISO8601DateFormatter().string(from: Date())]
            if let ringetoken { rad["voip_token"] = ringetoken }
            try await API.shared.upsert("gjoreliste_push_enheter", rad)
        } catch {
            NSLog("Gjøreliste push-token: %@", String(describing: error))
        }
    }
}

/// Sørger for at et svar til iOS gis nøyaktig én gang – enten når jobben er ferdig eller når tiden er ute.
final class EnGang: @unchecked Sendable {
    private var gjort = false
    private let las = NSLock()
    func forste() -> Bool {
        las.lock(); defer { las.unlock() }
        if gjort { return false }
        gjort = true
        return true
    }
}

final class GjorelisteAppDelegate: NSObject, UIApplicationDelegate {
    /// Widget i bakgrunnen (Tor 17.12.2026): hjemskjerm-widgeten viser bare det appen sist lagret.
    /// To veier vekker appen så den henter lista og skriver widgeten på nytt, uten at Tor åpner den:
    /// 1. stille push fra Supabase (cron gjoreliste-stille-push) når oppgaver er endret,
    /// 2. bakgrunnsoppdatering fra iOS omtrent hver halvtime som reserve (iOS bestemmer selv når).
    static let widgetOppgave = "no.sparhell.gjoreliste.widget"

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.widgetOppgave, using: nil) { oppgave in
            Self.planleggBakgrunn()
            // iOS avslutter appen hvis jobben ikke melder seg ferdig når tiden er ute. Hentingen går i sin egen
            // oppgave og lar seg ikke avbryte, så utløpet melder fra selv (fe-gjoreliste-05).
            let meldt = EnGang()
            let jobb = Task { @MainActor in
                if Store.shared.loggedIn { await Self.hentIBakgrunnen(); await Ring.shared.oppdaterIBakgrunnen() }
                if meldt.forste() { oppgave.setTaskCompleted(success: true) }
            }
            oppgave.expirationHandler = {
                jobb.cancel()
                if meldt.forste() { oppgave.setTaskCompleted(success: false) }
            }
        }
        Self.planleggBakgrunn()
        Ring.shared.koble()
        return true
    }

    /// Henter lista når iOS har vekket appen: ett forsøk uten ventepauser, og avkrysninger fra widgeten (som hentingen
    /// tar med før widgeten skrives) er sendt før appen melder seg ferdig og kan fryses (fe-gjoreliste-02 og -05).
    @MainActor static func hentIBakgrunnen() async {
        Store.ettForsok = true
        await Store.shared.load()
        Store.ettForsok = false
        await Store.shared.ventPaKo()
        Store.shared.skrivCacheNa()
    }

    static func planleggBakgrunn() {
        let r = BGAppRefreshTaskRequest(identifier: widgetOppgave)
        r.earliestBeginDate = Date().addingTimeInterval(30 * 60)
        try? BGTaskScheduler.shared.submit(r)
    }

    func application(_ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
                     fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        guard userInfo["type"] as? String == "widget" else { completionHandler(.noData); return }
        // iOS gir 30 sekunder. Svaret gis når hentingen er ferdig, og senest etter 25 sekunder.
        let meldt = EnGang()
        Task { @MainActor in
            // Er appen åpen, holder Live-koblingen lista oppdatert fra før.
            guard Store.shared.loggedIn, application.applicationState != .active else {
                if meldt.forste() { completionHandler(.noData) }
                return
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(25))
                if meldt.forste() { completionHandler(.failed) }
            }
            await Self.hentIBakgrunnen()
            await Ring.shared.oppdaterIBakgrunnen()
            if meldt.forste() { completionHandler(.newData) }
        }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let t = deviceToken.map { String(format: "%02x", $0) }.joined()
        Task { @MainActor in PushVarsler.shared.nyttToken(t) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        NSLog("Gjøreliste push: %@", String(describing: error))
    }
}

// MARK: - Trykk på et varsel uten gjøremål: infopunkt med hele teksten (Tor 20.12.2026)

/// Et varsel slik det er lagret i `gjoreliste_varsler` (gjoreliste-push og planlagt_push lagrer hvert varsel med tekst).
/// Har varselet et gjøremål (`task_id`), åpnes gjøremålet i stedet.
struct VarselRad: Decodable, Identifiable, Equatable {
    var id: Int
    var sendt: String?
    var tittel: String
    var tekst: String
    var task_id: String?
    var kilde: String?
    var detaljer: JSONVerdi?
}

/// Fritt JSON fra `detaljer` (jsonb), så infopunktet kan vise det som ble sendt med.
indirect enum JSONVerdi: Decodable, Equatable {
    case tekst(String), tall(Double), sann(Bool), liste([JSONVerdi]), objekt([String: JSONVerdi]), ingenting

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .ingenting }
        else if let b = try? c.decode(Bool.self) { self = .sann(b) }
        else if let d = try? c.decode(Double.self) { self = .tall(d) }
        else if let s = try? c.decode(String.self) { self = .tekst(s) }
        else if let l = try? c.decode([JSONVerdi].self) { self = .liste(l) }
        else if let o = try? c.decode([String: JSONVerdi].self) { self = .objekt(o) }
        else { self = .ingenting }
    }

    subscript(_ n: String) -> JSONVerdi? { if case .objekt(let o) = self { return o[n] }; return nil }
    var streng: String? {
        switch self {
        case .tekst(let s): return s
        case .tall(let d): return d == d.rounded() ? String(Int(d)) : String(format: "%.2f", d).replacingOccurrences(of: ".", with: ",")
        case .sann(let b): return b ? "ja" : "nei"
        default: return nil
        }
    }
    var liste: [JSONVerdi] { if case .liste(let l) = self { return l }; return [] }
}

/// Holder infopunktet som vises når Tor trykker på et varsel uten gjøremål.
@MainActor
final class VarselVisning: ObservableObject {
    static let shared = VarselVisning()
    @Published var vist: VarselRad?
    /// Norsk feiltekst når detaljene ikke kunne hentes (teksten fra selve varselet vises likevel)
    @Published var feil: String?
    private var sist: (id: Int?, tittel: String?)

    /// Viser teksten fra varselet med en gang, og henter så hele varselet fra databasen.
    /// Uten id (varsler sendt før 20.12.2026): det siste varselet med samme tittel. Finnes det ikke, står teksten fra
    /// selve varselet – før ble den byttet ut med det siste varselet i tabellen, altså et helt annet (fe-gjoreliste-04).
    func apne(id: Int?, tittel: String?, tekst: String?, dato: Date?) async {
        if let tekst, !tekst.isEmpty {
            vist = VarselRad(id: id ?? -1, sendt: dato.map { ISO8601DateFormatter().string(from: $0) },
                             tittel: tittel ?? "Gjøreliste", tekst: tekst, task_id: nil, kilde: nil, detaljer: nil)
        }
        sist = (id, tittel)
        await hent()
    }

    func hent() async {
        feil = nil
        let (id, tittel) = sist
        do {
            var rad: VarselRad?
            if let id {
                rad = try await API.shared.select("gjoreliste_varsler", [URLQueryItem(name: "id", value: "eq.\(id)")]).first
            }
            if rad == nil, let tittel, !tittel.isEmpty {
                rad = try await API.shared.select("gjoreliste_varsler", [URLQueryItem(name: "tittel", value: "eq.\(tittel)"),
                    URLQueryItem(name: "order", value: "sendt.desc"), URLQueryItem(name: "limit", value: "1")]).first
            }
            if let rad { vist = rad }
        } catch where erAvbrutt(error) {
        } catch {
            feil = "Gjøreliste-databasen: " + norskFeil(error)
        }
    }

    func lukk() { vist = nil; feil = nil }
}

/// Infopunktet: samme utforming som en åpen oppgave (arket med tittel, tekst og en grå linje), uten knappene
/// som bare gjelder gjøremål. Ingen ny skjermtype og ingen popup.
struct VarselDetaljView: View {
    @ObservedObject var visning = VarselVisning.shared
    @Environment(\.dismiss) private var dismiss
    let rad: VarselRad

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(rad.tittel).font(.headline).fixedSize(horizontal: false, vertical: true)
                    Text(rad.tekst).font(.callout).foregroundStyle(.primary).textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    Label(underlinje, systemImage: "bell")
                        .font(.footnote).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !problemer.isEmpty {
                    Section("Det varselet gjelder") {
                        ForEach(Array(problemer.enumerated()), id: \.offset) { _, p in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(p.tittel).font(.subheadline.weight(.semibold))
                                ForEach(p.linjer, id: \.self) { l in
                                    Text(l).font(.subheadline).foregroundStyle(.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
                if let tall = tallLinje {
                    Section { Text(tall).font(.subheadline).foregroundStyle(.secondary) }
                }
                if let f = visning.feil {
                    Section {
                        Label(f, systemImage: "exclamationmark.triangle").font(.footnote)
                            .fixedSize(horizontal: false, vertical: true)
                        Button { Task { await visning.hent() } } label: {
                            KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise")
                        }
                    }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .close) { dismiss() } }
            }
        }
    }

    private var underlinje: String {
        var deler: [String] = []
        if let s = rad.sendt, let d = VarselDetaljView.dato(s) {
            let f = DateFormatter()
            f.locale = Locale(identifier: "nb_NO")
            f.dateFormat = "d. MMMM 'kl.' HH:mm"
            deler.append("Sendt " + f.string(from: d))
        }
        deler.append("Fra " + kildeNavn)
        return deler.joined(separator: " · ")
    }

    private var kildeNavn: String {
        switch rad.kilde {
        case "kreditt_vakt": return "vakta for kjøringene på kreditt"
        case "morgenhilsen": return "morgenhilsenen"
        case "live": return "e-posten (live)"
        case "planlagt": return "en planlagt kjøring"
        case let k?: return k
        case nil: return "Gjøreliste"
        }
    }

    static func dato(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        if let d = f.date(from: s) { return d }
        // Postgres sender «2026-12-20T19:05:00.160719+00:00» – seks desimaler
        let kort = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: kort)
    }

    private struct Problem { var tittel: String; var linjer: [String] }

    /// Problemene kreditt-vakta fant (`detaljer.problemer`), som én rad hver.
    private var problemer: [Problem] {
        (rad.detaljer?["problemer"]?.liste ?? []).map { p in
            let jobb = p["jobb"]?.streng ?? "Kjøring"
            let type: String? = {
                switch p["type"]?.streng {
                case "kjoring-delvis": return "ble bare delvis ferdig"
                case "nektet": return "ble nektet tilgang"
                case let t?: return t
                case nil: return nil
                }
            }()
            var linjer: [String] = []
            if let tid = p["tid"]?.streng { linjer.append("Kjørt " + tid) }
            if let hva = p["hva"]?.streng { linjer.append(hva) }
            if let feil = p["feil"]?.streng { linjer += VarselDetaljView.feilLinjer(feil) }
            return Problem(tittel: [jobb.prefix(1).uppercased() + jobb.dropFirst(), type].compactMap { $0 }.joined(separator: " "),
                           linjer: linjer)
        }
    }

    /// `feil` er en JSON-liste som kan være kuttet midt i: vis bare de hele «kilde: grunn»-parene.
    static func feilLinjer(_ s: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #""grunn":\s*"([^"]*)",\s*"kilde":\s*"([^"]*)""#) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map {
            ns.substring(with: $0.range(at: 2)) + ": " + ns.substring(with: $0.range(at: 1))
        }
    }

    private var tallLinje: String? {
        guard let t = rad.detaljer?["tall"], let brukt = t["brukt_usd"]?.streng, let kreditt = t["kreditt_usd"]?.streng else { return nil }
        var s = "Brukt \(brukt) av \(kreditt) dollar"
        if let p = t["periode"]?.streng { s += " i perioden \(p)" }
        if let a = t["anslag_periode_usd"]?.streng { s += ", anslag \(a) dollar for hele perioden" }
        return s + "."
    }
}
