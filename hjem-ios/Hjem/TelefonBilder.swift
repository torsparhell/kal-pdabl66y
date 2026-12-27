import Felles
import SwiftUI

/// «Telefonen» som kilde for bildeflisa (27.12.2026): albumet som er valgt i Hjem på Android («Album til veggen»).
/// Bildene ligger i den private bøtta «hjem-veggbilder», én mappe per person, og lastes ned hit.
/// Det som er tatt ut av albumet, slettes også her. Får vi ikke kontakt, står bildene som alt er hentet.
@MainActor
final class TelefonBilder: ObservableObject {
    static let shared = TelefonBilder()
    private static let bøtte = "hjem-veggbilder"

    @Published private(set) var feil: String?
    @Published private(set) var henter = false
    /// Økes når bildene er byttet ut, så flisene starter på nytt
    @Published private(set) var utgave = 0

    private var jobb: Task<Void, Never>?
    private var startet: Date?

    private static let mappe = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Telefonbilder", isDirectory: true)

    /// De nedlastede bildene, eldste først (navnet begynner med når bildet ble tatt). Selfier fra veggen sist.
    static func bilder() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jpg" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    /// En selfie tatt på veggen vises sammen med bildene fra telefonen. Den sendes ikke noe sted.
    static func leggTil(_ foto: Data) throws -> URL {
        try lagMappe()
        let fil = mappe.appendingPathComponent("selfie-\(Int(Date().timeIntervalSince1970)).jpg")
        try foto.write(to: fil, options: .atomic)
        return fil
    }

    private static func lagMappe() throws {
        try FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        var url = mappe
        var verdier = URLResourceValues()
        verdier.isExcludedFromBackup = true
        try? url.setResourceValues(verdier)
    }

    /// Bare én henting om gangen. `eldreEnn`: gjør ingenting når forrige forsøk er nyere enn det.
    func oppdater(eldreEnn: TimeInterval = 0) async {
        if let jobb { return await jobb.value }
        if eldreEnn > 0, let startet, Date().timeIntervalSince(startet) < eldreEnn { return }
        startet = Date()
        let ny = Task { await hent() }
        jobb = ny
        await ny.value
        jobb = nil
    }

    private func hent() async {
        henter = true
        defer { henter = false }
        var endret = false
        do {
            // Filnavn her → sti i bøtta
            var vil: [String: String] = [:]
            for person in Vegg.profiler {
                for navn in try await liste(person) where navn.hasSuffix(".jpg") {
                    vil["\(navn.dropLast(4))_\(person).jpg"] = "\(person)/\(navn)"
                }
            }
            try Self.lagMappe()
            let har = Set(Self.bilder().map(\.lastPathComponent))
            for fil in har where vil[fil] == nil && !fil.hasPrefix("selfie-") {
                try FileManager.default.removeItem(at: Self.mappe.appendingPathComponent(fil))
                endret = true
            }
            if endret { byttet() }
            var feilet = 0, kode = ""
            var først = har.isEmpty
            // Nyeste først
            for (fil, sti) in vil.sorted(by: { $0.key > $1.key }) where !har.contains(fil) {
                do {
                    let data = try await send("GET", "object/authenticated/\(Self.bøtte)/\(sti)")
                    try data.write(to: Self.mappe.appendingPathComponent(fil), options: .atomic)
                    endret = true
                    // Tom vegg: vis det første med en gang
                    if først { først = false; byttet() }
                } catch let f as URLError {
                    throw f
                } catch {
                    feilet += 1
                    kode = hjemFeilkode(error)
                }
            }
            feil = feilet > 0 ? "Telefonen: \(feilet) bilder kunne ikke lastes ned (\(kode))." : nil
            if let tekst = feil { Feillogg.logg("vegg.telefon", tekst) }
        } catch is URLError {
            feil = "Telefonen: ingen nett. Viser bildene som alt er hentet."
        } catch {
            feil = "Telefonen (\(hjemFeilkode(error))): fikk ikke hentet bildene."
            Feillogg.logg("vegg.telefon", feil ?? "", feil: error)
        }
        if endret { byttet() }
    }

    private func byttet() {
        BildeForrad.siste["telefon"] = nil
        utgave += 1
    }

    private struct Fil: Decodable { let name: String }

    private func liste(_ person: String) async throws -> [String] {
        let body = try JSONSerialization.data(withJSONObject: ["prefix": person, "limit": 1000, "offset": 0] as [String: Any])
        let data = try await send("POST", "object/list/\(Self.bøtte)", body: body)
        return try JSONDecoder().decode([Fil].self, from: data).map(\.name)
    }

    private func send(_ metode: String, _ sti: String, body: Data? = nil) async throws -> Data {
        var req = URLRequest(url: Config.url.appendingPathComponent("storage/v1/" + sti), timeoutInterval: 60)
        req.httpMethod = metode
        req.setValue(Config.key, forHTTPHeaderField: "apikey")
        req.setValue("Bearer \(try await API.shared.token())", forHTTPHeaderField: "Authorization")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, svar) = try await URLSession.shared.data(for: req)
        let kode = (svar as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kode) else { throw APIError.http(kode, String(data: data, encoding: .utf8) ?? "") }
        return data
    }
}

/// Banneret øverst i bildeflisas innstillinger: hva som feilet, koden og «Prøv igjen».
struct TelefonFeil: View {
    @ObservedObject private var telefon = TelefonBilder.shared

    var body: some View {
        if let feil = telefon.feil {
            Section {
                Label(feil, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Button { Task { await telefon.oppdater() } } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                    .disabled(telefon.henter)
            }
        }
    }
}

struct TelefonValg: View {
    @ObservedObject private var telefon = TelefonBilder.shared

    var body: some View {
        Section {
            let antall = TelefonBilder.bilder().count
            LabeledContent("Lastet ned", value: antall == 1 ? "1 bilde" : "\(antall) bilder")
            Button { Task { await telefon.oppdater() } } label: { Label("Hent nå", systemImage: "arrow.clockwise") }
                .disabled(telefon.henter)
        } header: {
            Text("Telefonen")
        } footer: {
            Text("Albumet velges i Hjem på telefonen: Innstillinger, «Album til veggen».")
        }
        .task { await telefon.oppdater() }
    }
}
