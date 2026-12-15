import ActivityKit
import AppIntents
import Foundation

/// Live Activity for økta (låseskjermen og Dynamic Island). Delt mellom appen og LoftWidgets.
struct OktAktivitet: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var ovelse: String
        var sett: Int
        var av: Int
        var kg: Double
        var reps: Int
        var hvileSlutt: Date?
        var puls: Int?
        var coachLytter: Bool
        var sang: String?
    }
    var navn: String
}

/// Knappene på låseskjermen kjører i appen (LiveActivityIntent). Appen setter `utfor` ved oppstart;
/// i widget-utvidelsen er den tom.
@MainActor
enum Laaseknapper {
    static var utfor: ((String) -> Void)?
}

struct HvilePlussIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "15 sekunder mer hvile"
    func perform() async throws -> some IntentResult {
        await MainActor.run { Laaseknapper.utfor?("pluss15") }
        return .result()
    }
}

struct KlarIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Klar for neste sett"
    func perform() async throws -> some IntentResult {
        await MainActor.run { Laaseknapper.utfor?("klar") }
        return .result()
    }
}

struct SettFerdigIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Sett ferdig"
    func perform() async throws -> some IntentResult {
        await MainActor.run { Laaseknapper.utfor?("sett") }
        return .result()
    }
}

struct CoachIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Slå coachen av eller på"
    func perform() async throws -> some IntentResult {
        await MainActor.run { Laaseknapper.utfor?("coach") }
        return .result()
    }
}

struct SpotifyIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Spotify"
    @Parameter(title: "Handling") var handling: String
    init() {}
    init(_ handling: String) { self.handling = handling }
    func perform() async throws -> some IntentResult {
        let h = handling
        await MainActor.run { Laaseknapper.utfor?("spotify-" + h) }
        return .result()
    }
}
