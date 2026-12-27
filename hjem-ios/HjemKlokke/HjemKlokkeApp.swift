import SwiftUI
import WatchConnectivity

/// Hjemme på klokka (Tor 27.12.2026, skisse A): å åpne appen, også fra urskiven, åpner veggen uten flere trykk.
@main
struct HjemKlokkeApp: App {
    @StateObject private var vegg = Veggen()

    var body: some Scene {
        WindowGroup {
            VeggenView(vegg: vegg)
                .task { await vegg.send("apne") }
                .onOpenURL { _ in Task { await vegg.send("apne") } }
        }
    }
}

@MainActor
final class Veggen: NSObject, ObservableObject, WCSessionDelegate {
    enum Tilstand: Equatable { case sender, åpen(Date), låst, feil(String) }
    @Published private(set) var tilstand = Tilstand.låst
    private var sender = false

    override init() {
        super.init()
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    nonisolated func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {}

    func send(_ handling: String) async {
        guard !sender else { return }
        sender = true
        defer { sender = false }
        tilstand = .sender
        // Rett etter oppstart kan forbindelsen til iPhonen bruke et øyeblikk
        for _ in 0..<20 where !(WCSession.default.activationState == .activated && WCSession.default.isReachable) {
            try? await Task.sleep(for: .milliseconds(250))
        }
        guard WCSession.default.isReachable else { tilstand = .feil("Får ikke kontakt med iPhonen"); return }
        let svar: (minutter: Int?, feil: String?) = await withCheckedContinuation { c in
            WCSession.default.sendMessage(["handling": handling], replyHandler: { r in
                c.resume(returning: (r["minutter"] as? Int, r["feil"] as? String))
            }, errorHandler: { _ in
                c.resume(returning: (nil, "Får ikke kontakt med iPhonen"))
            })
        }
        if let f = svar.feil { tilstand = .feil(f) }
        else if handling == "las" { tilstand = .låst }
        else { tilstand = .åpen(Date().addingTimeInterval(TimeInterval((svar.minutter ?? 2) * 60))) }
    }
}

struct VeggenView: View {
    @ObservedObject var vegg: Veggen

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            VStack(spacing: 8) {
                switch vegg.tilstand {
                case .sender:
                    ProgressView()
                    Text("Åpner veggen")
                case .åpen(let til) where til > ctx.date:
                    Text("Veggen er åpen")
                    Text(timerInterval: ctx.date...til).font(.title2.monospacedDigit())
                    Button("Lås nå", systemImage: "lock") { Task { await vegg.send("las") } }
                case .feil(let f):
                    Text(f).multilineTextAlignment(.center)
                    Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await vegg.send("apne") } }
                default:
                    Text("Veggen er låst")
                    Button("Åpne veggen", systemImage: "lock.open") { Task { await vegg.send("apne") } }
                }
            }
        }
    }
}
