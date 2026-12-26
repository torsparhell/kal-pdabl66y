import Felles
import Foundation

/// Adressen til PC-en. Kommer bare fra koden Tor skanner eller adressen han selv limer inn i appen, aldri fra en lenke, et
/// URL-skjema eller et svar fra nettet. Ligger i iCloud-nøkkelringen, så Mac-en kobles til av seg selv. Det er ingen nøkkel:
/// Tailscale sier hvem som spør, og PC-en slipper bare inn Tors konto.
enum Tilkobling {
    private static let ring = SynketNokkelring(tjeneste: "no.sparhell.ny1")
    private static let konto = "tilkobling"

    static func lagret() -> URL? { ring.les(konto).flatMap { String(data: $0, encoding: .utf8) }.flatMap(Tailnett.godkjent) }
    @discardableResult
    static func lagre(_ u: URL?) -> Bool { ring.lagre(u.map { Data($0.absoluteString.utf8) }, konto) }

    /// Koden er {"lokalki":1,"adresse":"https://…"} eller bare adressen. Kravet til adressen er det samme.
    static func tolk(_ kode: String) -> URL? {
        struct Kode: Decodable { var lokalki: Int; var adresse: String }
        guard kode.utf8.count < 400 else { return nil }
        let t = kode.trimmingCharacters(in: .whitespacesAndNewlines)
        if let k = try? JSONDecoder().decode(Kode.self, from: Data(t.utf8)) { return k.lokalki == 1 ? Tailnett.godkjent(k.adresse) : nil }
        return Tailnett.godkjent(t.hasSuffix("/") ? String(t.dropLast()) : t)
    }
}
