import Foundation

/// Forhåndsvisningene (første linje av teksten) lagret på enheten, så søk og lister viser dem med en
/// gang – også etter omstart, og også når samme e-post ligger i en annen mappe (Tor 3.12.2026:
/// «i hvert fall første setning burde vært cachet»). Nøkkelen er Message-ID når den finnes, så
/// forhåndsvisningen fra innboksen også brukes for treffet i «Alle e-poster».
@MainActor
enum PreviewDisk {
    private struct Entry: Codable, Sendable { var p: String; var t: Double }

    /// Holder rikelig for et år med e-post (ca. 200 byte per post)
    private static let limit = 25_000
    /// Tom til fila er lest i bakgrunnen (forvarm): før ble ca. 5 MB dekodet på hovedtråden første gang
    /// lista tegnet en rad (gk-brev-1-22)
    private static var map: [String: Entry] = [:]
    private static var lest = false
    /// Fila skrives ikke før den er lest, ellers kunne en halv liste skrive over den
    private static var ferdigLest = false

    /// Leser fila utenfor hovedtråden ved oppstart og legger den under det som alt er satt
    static func forvarm() {
        guard !lest else { return }
        lest = true
        Task {
            let fraDisk = await Task.detached(priority: .userInitiated) { load() }.value
            map = fraDisk.merging(map) { _, ny in ny }
            renset.removeAll()
            ferdigLest = true
        }
    }
    private static var saveTask: Task<Void, Never>?

    nonisolated private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("brev-forhandsvisning.json")
    }

    private static func key(_ item: MailItem) -> String {
        if let mid = item.info.messageId?.description, !mid.isEmpty { return "m:" + mid }
        return "i:" + item.id
    }

    /// Renses ved lesing, så forhåndsvisninger lagret før 7.12.2026 heller ikke viser <https://…>
    /// Reservetekster fra nyhetsbrev («Hello, You have received a newsletter …») lagret før 7.12.2026 hoppes over, så de hentes på nytt.
    static func get(_ item: MailItem) -> String? {
        let k = key(item)
        // Rensingen (mange regulære uttrykk) gjøres én gang per forhåndsvisning, ikke ved hver lesing (gj-26)
        if let ferdig = renset[k] { return ferdig }
        guard let e = map[k], !MailStore.erLagretReservetekst(e.p) else { return nil }
        let ren = MailStore.renForhandsvisning(e.p)
        if renset.count > 5_000 { renset.removeAll() }
        renset[k] = ren
        return ren
    }
    private static var renset: [String: String] = [:]

    static func set(_ preview: String, for item: MailItem) {
        let k = key(item)
        if map[k]?.p == preview { return }
        map[k] = Entry(p: preview, t: item.date.timeIntervalSince1970)
        renset[k] = nil
        scheduleSave()
    }

    /// Lagrer forhåndsvisningene som allerede står på e-postene (f.eks. innboksen)
    static func remember(_ items: [MailItem]) {
        for item in items { if let p = item.preview { set(p, for: item) } }
    }

    nonisolated private static func load() -> [String: Entry] {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: Entry].self, from: data) else { return [:] }
        return decoded
    }

    /// Skriver til disk høyst én gang i minuttet, utenfor hovedtråden. Fila kan være flere MB, og før
    /// ble hele den skrevet på nytt for hver nye forhåndsvisning (for mye skriving på Mac, 12.12.2026).
    private static func scheduleSave() {
        // En lagring venter alt: den tar med endringen
        guard saveTask == nil else { return }
        saveTask = Task {
            try? await Task.sleep(for: .seconds(60))
            saveTask = nil
            guard ferdigLest else { scheduleSave(); return }
            if map.count > limit {
                // De eldste e-postene går ut først
                let drop = map.sorted { $0.value.t < $1.value.t }.prefix(map.count - limit * 9 / 10)
                for (k, _) in drop { map[k] = nil }
            }
            let snapshot = map
            let target = url
            await Task.detached(priority: .utility) {
                if let data = try? JSONEncoder().encode(snapshot) {
                    try? data.write(to: target, options: .atomic)
                    target.utenforSikkerhetskopi()   // feiljakt b09-11
                }
            }.value
        }
    }
}
