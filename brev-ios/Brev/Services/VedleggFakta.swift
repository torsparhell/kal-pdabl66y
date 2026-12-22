import Foundation
import SwiftMail
import CryptoKit

/// Én linje under et vedlegg (Tor 18.12.2026, plan «les hvert dokument én gang», trinn 5): hva som alt er lest i
/// fila (faktura/kvittering, leverandør, beløp, forfall) og hvor langt den har kommet («Sendt til Fiken»,
/// «I Fiken-innboksen», «Ført i Fiken»). Serveren slår opp på sha256 av fila (RPC brev_vedlegg_info) og bruker bare
/// det som alt er lest – intet KI-kall. Finnes ingenting, vises ingen linje.
/// Delt mellom iPhone og Mac (Services-mappa).
@MainActor
final class VedleggFakta: ObservableObject {
    static let delt = VedleggFakta()

    /// sha256 → linje. Tom streng = spurt, ingenting å vise (spørres ikke igjen før appen startes på nytt).
    @Published private(set) var linjer: [String: String] = [:]
    private var henter: Set<String> = []

    nonisolated static func sha(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Kontrollsummen av hver fil (nr i lista), regnet utenfor hovedtråden
    nonisolated static func shaer(_ deler: [MessagePart]) async -> [Int: String] {
        await Task.detached(priority: .utility) {
            var ut: [Int: String] = [:]
            for (nr, del) in deler.enumerated() {
                if let d = del.decodedData(), d.count > 200 { ut[nr] = sha(d) }
            }
            return ut
        }.value
    }

    func linje(_ sha: String) -> String? {
        guard let l = linjer[sha], !l.isEmpty else { return nil }
        return l
    }

    /// Henter linjene for filene som ikke er spurt om før, i ett kall
    func hent(_ shaer: [String]) async {
        let nye = Array(Set(shaer)).filter { linjer[$0] == nil && !henter.contains($0) }
        guard !nye.isEmpty else { return }
        henter.formUnion(nye)
        defer { henter.subtract(nye) }
        struct Rad: Decodable { let sha256: String; let linje: String? }
        guard let d = try? await PushAPI.rpc("brev_vedlegg_info", ["p_sha256": nye]),
              let rader = try? JSONDecoder().decode([Rad].self, from: d) else { return }
        var ny = linjer
        for s in nye { ny[s] = "" }
        for r in rader { ny[r.sha256] = r.linje ?? "" }
        linjer = ny
    }
}
