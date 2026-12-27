import Accessibility
import SwiftUI

/// Stor grønn feiring når noen trykker på en knapp hjemme (Tor 21.12.2026, skisse A): hele skjermen blir grønn med
/// konfetti, poengene og hva som ble gjort, og er borte på litt over ett sekund. Hvert trykk får sitt eget blink.
/// Brukes av Gjøreliste og Hjem (iPhone, iPad og Mac). Nettsidene og Hjem Android har samme feiring i egen kode.
@MainActor
public final class Feiring: ObservableObject {
    public static let shared = Feiring()

    struct Ting: Identifiable, Equatable {
        let id = UUID()
        let tekst: String
        let poeng: Int
    }
    @Published private(set) var naa: Ting?
    private var ko: [Ting] = []
    private var gar = false
    private var sett: [String] = []

    /// En ny rad i chore_log fra sanntid. Bare trykk på en fysisk knapp har `feires` satt; alt annet feires ikke her.
    public func vis(rad: [String: Any]) {
        guard let p = (rad["feires"] as? NSNumber)?.intValue, p > 0,
              let id = rad["id"] as? String, !sett.contains(id) else { return }
        sett.append(id)
        if sett.count > 50 { sett.removeFirst() }
        ko.append(Ting(tekst: rad["label"] as? String ?? "Gjort", poeng: p))
        guard !gar else { return }
        gar = true
        Task { await kjor() }
    }

    private func kjor() async {
        while !ko.isEmpty {
            naa = ko.removeFirst()
            // Står i 1,2 sekund, men viker etter 0,45 når neste trykk alt er kommet
            for steg in 0..<24 {
                try? await Task.sleep(for: .milliseconds(50))
                if steg >= 8, !ko.isEmpty { break }
            }
        }
        naa = nil
        gar = false
    }
}

public extension View {
    /// Legges ytterst i vinduet. Tar aldri imot trykk, så appen kan brukes mens den vises.
    func feiring() -> some View { overlay { FeiringVisning() } }
}

private struct FeiringVisning: View {
    @ObservedObject private var f = Feiring.shared
    @Environment(\.accessibilityReduceMotion) private var rolig
    private let gronn = Color(red: 0.12, green: 0.42, blue: 0.33)

    var body: some View {
        GeometryReader { g in
            let minst = min(g.size.width, g.size.height)
            let hele = hypot(g.size.width, g.size.height)
            ZStack {
                if let t = f.naa {
                    Circle()
                        .fill(gronn)
                        .frame(width: hele * 1.1, height: hele * 1.1)
                        .transition(rolig ? .opacity : .asymmetric(insertion: .scale(scale: 0.01), removal: .opacity))
                    if !rolig { KonfettiRegn(storrelse: g.size).id(t.id) }
                    VStack(spacing: minst * 0.01) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: minst * 0.17))
                        Text("+\(t.poeng)")
                            .font(.system(size: minst * 0.27, weight: .heavy, design: .rounded))
                            .monospacedDigit()
                        Text(t.tekst)
                            .font(.system(size: max(20, minst * 0.06), weight: .semibold, design: .rounded))
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .frame(width: g.size.width)
                    .id(t.id)
                    .transition(rolig ? .opacity : .asymmetric(insertion: .scale(scale: 0.4).combined(with: .opacity), removal: .opacity))
                }
            }
            .frame(width: g.size.width, height: g.size.height)
            .clipped()
            .animation(rolig ? .easeOut(duration: 0.15) : .spring(response: 0.3, dampingFraction: 0.62), value: f.naa)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .sensoryFeedback(trigger: f.naa) { _, ny in ny == nil ? nil : .success }
        .onChange(of: f.naa) { _, ny in
            if let ny { AccessibilityNotification.Announcement("\(ny.tekst), \(ny.poeng) poeng").post() }
        }
    }
}

/// Konfetti som spretter ut fra midten og faller. Tegnes i ett lerret, så den er lett også på en gammel iPad.
public struct KonfettiRegn: View {
    let storrelse: CGSize
    @State private var start = Date()
    @State private var biter: [Bit] = (0..<70).map { _ in Bit() }

    struct Bit {
        let vinkel = Double.random(in: 0..<(2 * .pi))
        let fart = Double.random(in: 0.25...1)
        let snurr = Double.random(in: -12...12)
        let bredde = Double.random(in: 7...13)
        let farge = [Color(red: 0.96, green: 0.77, blue: 0.26), .white, Color(red: 0.5, green: 0.82, blue: 0.68),
                     Color(red: 0.94, green: 0.54, blue: 0.36), Color(red: 0.43, green: 0.71, blue: 1)].randomElement()!
    }

    public init(storrelse: CGSize) { self.storrelse = storrelse }

    public var body: some View {
        TimelineView(.animation) { tid in
            Canvas { c, s in
                let t = min(1.2, tid.date.timeIntervalSince(start))
                let ut = 1 - pow(1 - min(1, t / 0.9), 3)          // raskt ut, så rolig
                let radius = max(s.width, s.height) * 0.62
                for b in biter {
                    var l = c
                    l.opacity = max(0, 1 - max(0, t - 0.6) / 0.6)
                    l.translateBy(x: s.width / 2 + cos(b.vinkel) * b.fart * radius * ut,
                                  y: s.height / 2 + sin(b.vinkel) * b.fart * radius * ut + 180 * t * t)
                    l.rotate(by: .radians(b.snurr * t))
                    l.fill(Path(CGRect(x: -b.bredde / 2, y: -b.bredde * 0.75, width: b.bredde, height: b.bredde * 1.5)), with: .color(b.farge))
                }
            }
        }
        .frame(width: storrelse.width, height: storrelse.height)
    }
}

/// Sanntid for apper som ikke har det fra før (Hjem): hører bare etter nye rader i chore_log.
/// Gjøreliste har sin egen forbindelse (GjoreLive) og kaller `Feiring.shared.vis` selv.
@MainActor
public final class FeiringLive {
    public static let shared = FeiringLive()
    private var jobb: Task<Void, Never>?
    private static let emne = "realtime:feiring"

    /// Gjør ingenting hvis den alt går. `endret` kalles etter hvert trykk, så appen kan hente gjøremålene på nytt.
    public func start(token: @escaping @Sendable () async -> String?, endret: @escaping @MainActor () async -> Void) {
        guard jobb == nil else { return }
        jobb = Task { [weak self] in
            var vent = 2.0
            while !Task.isCancelled {
                let varKoblet = await self?.lytt(token, endret) ?? false
                vent = varKoblet ? 2 : min(vent * 2, 60)
                try? await Task.sleep(for: .seconds(vent))
            }
        }
    }

    public func stopp() {
        jobb?.cancel()
        jobb = nil
    }

    /// Holder forbindelsen til den brytes. Sier om den kom i gang.
    private func lytt(_ token: @escaping @Sendable () async -> String?, _ endret: @escaping @MainActor () async -> Void) async -> Bool {
        guard let nokkel = await token(), var c = URLComponents(url: Supabase.url, resolvingAgainstBaseURL: false) else { return false }
        c.scheme = "wss"
        c.path = "/realtime/v1/websocket"
        c.queryItems = [URLQueryItem(name: "apikey", value: Supabase.nokkel), URLQueryItem(name: "vsn", value: "1.0.0")]
        guard let url = c.url else { return false }
        let ws = URLSession.shared.webSocketTask(with: url)
        ws.resume()
        let emne = Self.emne
        let config: [String: Any] = ["broadcast": ["self": false], "presence": ["key": ""],
                                     "postgres_changes": [["event": "INSERT", "schema": "public", "table": "chore_log"]]]
        Self.send(ws, ["topic": emne, "event": "phx_join", "payload": ["config": config, "access_token": nokkel], "ref": "1"])
        let hjerte = Task {
            var runde = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(25))
                guard !Task.isCancelled else { return }
                runde += 1
                Self.send(ws, ["topic": "phoenix", "event": "heartbeat", "payload": [String: Any](), "ref": "h\(runde)"])
                // Innloggingen varer en time – gi forbindelsen en ny i god tid
                if runde % 36 == 0, let ny = await token() {
                    Self.send(ws, ["topic": emne, "event": "access_token", "payload": ["access_token": ny], "ref": "t\(runde)"])
                }
            }
        }
        defer { hjerte.cancel(); ws.cancel(with: .goingAway, reason: nil) }
        var koblet = false
        return await withTaskCancellationHandler {
            while !Task.isCancelled, let m = try? await ws.receive() {
                guard case .string(let s) = m, let d = s.data(using: .utf8),
                      let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      o["topic"] as? String == emne, let hva = o["event"] as? String else { continue }
                let payload = o["payload"] as? [String: Any] ?? [:]
                switch hva {
                case "phx_reply":
                    guard payload["status"] as? String == "ok" else { return koblet }
                    koblet = true
                case "phx_error", "phx_close":
                    return koblet
                case "system" where payload["status"] as? String == "error":
                    return koblet
                case "postgres_changes":
                    if let rad = (payload["data"] as? [String: Any])?["record"] as? [String: Any] {
                        Feiring.shared.vis(rad: rad)
                        Task { await endret() }
                    }
                default: break
                }
            }
            return koblet
        } onCancel: {
            ws.cancel(with: .goingAway, reason: nil)
        }
    }

    /// Feiler sendingen, er forbindelsen død: steng den, så `lytt` går ut og kobler til på nytt
    private nonisolated static func send(_ ws: URLSessionWebSocketTask, _ o: [String: Any]) {
        guard let d = try? JSONSerialization.data(withJSONObject: o), let s = String(data: d, encoding: .utf8) else { return }
        ws.send(.string(s)) { feil in if feil != nil { ws.cancel(with: .goingAway, reason: nil) } }
    }
}
