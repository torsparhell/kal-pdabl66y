import Foundation

/// Hvilket kort på foreningens kortkonto som ble brukt (Tor 10.12.2026: «se på detaljene og se om du finner hvilket
/// kort som er brukt»). Bankteksten har de fire siste sifrene («VISA VARE *3668 …»); hvem som har kortet står i
/// tabellen regnskap_kort. Hentes én gang og huskes (Caches/kort-eiere-v1.json) – aldri per linje.
@MainActor
final class Kortbruk: ObservableObject {
    static let delt = Kortbruk()
    @Published private(set) var navn: [String: String] = [:]
    private var hentet = false
    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("kort-eiere-v1.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let n = try? JSONDecoder().decode([String: String].self, from: d) { navn = n }
        Task { await hent() }
    }

    func hent() async {
        guard !hentet else { return }
        guard let d = try? await API.rpc("regnskap_kort_navn"),
              let n = try? JSONDecoder().decode([String: String].self, from: d) else { return }
        hentet = true
        navn = n
        try? d.write(to: fil, options: .atomic)
    }

    /// «3668» fra «VISA VARE *3668 09.04 …»
    nonisolated static func kort(i tekst: String) -> String? {
        guard let r = tekst.range(of: #"\*(\d{4})\b"#, options: .regularExpression) else { return nil }
        return String(tekst[r].dropFirst())
    }
}
