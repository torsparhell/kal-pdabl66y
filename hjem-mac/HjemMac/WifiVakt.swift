import AppKit
import CoreLocation
import CoreWLAN
import Felles
import SwiftUI
import UserNotifications

/// Wi-Fi-vakta (Tor 20.12.2026): sier fra når Mac-en ikke er på 6 GHz, men et 6 GHz-nett er tilgjengelig med sterkt signal.
/// – Er Mac-en på 6 GHz, leses bare kanalen (ingen skanning, så strømming ikke hakker).
/// – Ellers skannes det hvert 2. minutt (skanning gir et kort hikk på Wi-Fi-en, så ikke oftere).
/// – Varsel én gang per økt: ny økt når Mac-en har vært på 6 GHz igjen.
/// macOS lar ikke en sandkasse-app bytte nett selv, så «Bytt» åpner Wi-Fi-innstillingene.
@MainActor
final class WifiVakt: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WifiVakt()

    enum Tilstand: Equatable {
        case ukjent
        case pa6(nett: String?)
        case feilBand(band: String, nett: String?, ledig6: String?)
    }

    @Published var pa: Bool = UserDefaults.standard.object(forKey: "wifiVakt") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(pa, forKey: "wifiVakt")
            if pa { start() } else { stopp() }
        }
    }
    @Published private(set) var tilstand: Tilstand = .ukjent

    static let kategori = "wifi-vakt"
    static let byttHandling = "wifi-bytt"

    private let posisjon = CLLocationManager()
    private var jobb: Task<Void, Never>?
    private var sisteSkann: Date = .distantPast
    private var varsletIOkt = false
    /// Skanninger på rad uten 6 GHz på nettet vi står på nå. En skanning gir et kort hikk på Wi-Fi-en, så på et
    /// sted uten 6 GHz (kontoret, på reise) skannes det sjeldnere etter tre tomme forsøk (fe-hjem-04).
    private var tommeSkann = 0
    private var skannetNett: String?
    private static let kjenteNokkel = "wifiVakt.nettMed6GHz"
    /// Nettene (navn) der 6 GHz er sett før: der skannes det hvert 2. minutt som før
    private var kjente6: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: Self.kjenteNokkel) ?? []) }
        set { UserDefaults.standard.set(Array(Array(newValue).suffix(30)), forKey: Self.kjenteNokkel) }
    }

    /// Sterkt nok til at 6 GHz er bedre enn det vi har (6 GHz rekker kort)
    private let sterktSignal = -67

    func start() {
        guard pa, jobb == nil else { return }
        posisjon.delegate = self
        // macOS viser nettnavn bare når appen har posisjonstilgang
        if posisjon.authorizationStatus == .notDetermined { posisjon.requestWhenInUseAuthorization() }
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: Self.kategori,
                                   actions: [UNNotificationAction(identifier: Self.byttHandling, title: "Bytt nett", options: [.foreground])],
                                   intentIdentifiers: [])
        ])
        jobb = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sjekk()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }

    func stopp() {
        jobb?.cancel()
        jobb = nil
        tilstand = .ukjent
    }

    /// Åpner Wi-Fi-innstillingene, der Tor velger 6 GHz-nettet
    static func apneWifiInnstillinger() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
            NSWorkspace.shared.open(url)
        }
    }

    private func sjekk() async {
        guard pa, let iface = CWWiFiClient.shared().interface(), iface.powerOn(), let kanal = iface.wlanChannel() else {
            tilstand = .ukjent
            return
        }
        let nett = iface.ssid()
        if kanal.channelBand == .band6GHz {
            tilstand = .pa6(nett: nett)
            varsletIOkt = false
            return
        }
        let band = kanal.channelBand == .band5GHz ? "5 GHz" : "2,4 GHz"
        // Skann bare hvert 2. minutt, og bare når vi ikke er på 6 GHz
        var ledig6: String?
        var fant6 = false
        if nett != skannetNett { skannetNett = nett; tommeSkann = 0; sisteSkann = .distantPast }
        let kjent = nett.map { kjente6.contains($0) } ?? false
        // Hvert 2. minutt der 6 GHz er sett før (og de tre første forsøkene på et nytt nett), ellers hver halvtime
        let pause: TimeInterval = (kjent || tommeSkann < 3) ? 120 : 1800
        if Date().timeIntervalSince(sisteSkann) >= pause {
            sisteSkann = Date()
            let funn: [(String?, Int)] = await Task.detached(priority: .utility) {
                guard let liste = try? CWWiFiClient.shared().interface()?.scanForNetworks(withName: nil) else { return [] }
                return liste.compactMap { n in
                    guard n.wlanChannel?.channelBand == .band6GHz else { return nil }
                    return (n.ssid, n.rssiValue)
                }
            }.value
            if funn.isEmpty { tommeSkann += 1 } else {
                tommeSkann = 0
                if let nett, !kjente6.contains(nett) { kjente6.insert(nett) }
            }
            if let beste = funn.filter({ $0.1 >= sterktSignal }).max(by: { $0.1 < $1.1 }) {
                fant6 = true
                ledig6 = beste.0
            }
        } else if case .feilBand(_, _, let forrige) = tilstand, forrige != nil {
            // Mellom skanningene: behold det vi fant sist
            fant6 = true
            ledig6 = forrige
        }
        tilstand = .feilBand(band: band, nett: nett, ledig6: fant6 ? (ledig6 ?? "6 GHz-nettet") : nil)
        if fant6 && !varsletIOkt {
            varsletIOkt = true
            send(band: band, ledig6: ledig6 ?? "6 GHz-nettet")
        }
    }

    private func send(band: String, ledig6: String) {
        let c = UNMutableNotificationContent()
        c.title = "Du er på \(band)"
        c.body = "\(ledig6) er tilgjengelig med sterkt signal."
        c.categoryIdentifier = Self.kategori
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: Self.kategori, content: c, trigger: nil))
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.sisteSkann = .distantPast; await self.sjekk() }
    }
}

/// Raden øverst i menylinjevinduet: gul når 6 GHz er ledig og vi er på feil bånd, grå på 6 GHz, ellers ingenting
struct WifiRad: View {
    @ObservedObject var vakt = WifiVakt.shared

    var body: some View {
        if vakt.pa {
            switch vakt.tilstand {
            case .feilBand(let band, let nett, let ledig6?):
                HStack(spacing: 10) {
                    Image(systemName: "wifi").font(.title3)
                    VStack(alignment: .leading, spacing: 1) {
                        Text([band, nett].compactMap { $0 }.joined(separator: " · ")).font(.headline)
                        Text("\(ledig6) tilgjengelig").font(.subheadline)
                    }
                    Spacer()
                    Button("Bytt") { WifiVakt.apneWifiInnstillinger() }
                }
                .foregroundStyle(.orange)
                .padding(8)
                .background(.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
                Divider()
            case .pa6(let nett):
                Label(["6 GHz", nett].compactMap { $0 }.joined(separator: " · "), systemImage: "wifi")
                    .foregroundStyle(.secondary)
                Divider()
            default:
                EmptyView()
            }
        }
    }
}
