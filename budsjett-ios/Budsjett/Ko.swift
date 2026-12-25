import Foundation

// MARK: - Endringer uten nett (01.12.2026)
//
// Fordeling, flytting, kategorisering og godkjenning uten nett legges i en kø på telefonen (`budsjett-ko.json`)
// og regnes ut lokalt med en gang: kategorien, «Klar til fordeling» og transaksjonslistene oppdateres på skjermen.
// Når nettet er tilbake, sendes køen i rekkefølge, og tallene hentes på nytt fra databasen (som regner nøyaktig).
// Andre endringer (ny transaksjon, autofordeling) legges også i køen, men vises først når nettet er tilbake.

struct BudsjettOp: Codable, Identifiable {
    var id = UUID()
    var handling: String
    var body: Data
    var maned: String?
    /// Antall mislykkede forsøk ved feil på serveren (nil i eldre køer)
    var forsok: Int? = nil
    /// «sett_kategori»: kategorien hver transaksjon hadde før endringen («» = ingen). Trengs for å regne endringen
    /// på nytt oppå tallene ved ny lasting uten nett – da har lageret på telefonen allerede den nye kategorien (gk-budsjett-08).
    var gamle: [String: String]? = nil

    var dict: [String: Any] { (try? JSONSerialization.jsonObject(with: body) as? [String: Any]) ?? [:] }
}

enum BudsjettKo {
    private static var url: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("budsjett-ko.json")
    }
    static func les() -> [BudsjettOp] {
        guard let d = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([BudsjettOp].self, from: d)) ?? []
    }
    static func skriv(_ ko: [BudsjettOp]) {
        if let d = try? JSONEncoder().encode(ko) { try? d.write(to: url, options: [.atomic, .completeFileProtectionUnlessOpen]) }
    }
    static func slett() { try? FileManager.default.removeItem(at: url) }

    /// Regner ut virkningen av en endring lokalt (omtrent som databasen gjør), på oversikten for måneden som vises.
    static func anvend(_ op: BudsjettOp, pa ov: inout Oversikt) {
        let b = op.dict
        func endreKategori(_ id: String?, _ f: (inout BudsjettKategori) -> Void) {
            guard let id else { return }
            for gi in ov.grupper.indices {
                guard var kat = ov.grupper[gi].kategorier, let ki = kat.firstIndex(where: { $0.id == id }) else { continue }
                f(&kat[ki]); ov.grupper[gi].kategorier = kat
            }
        }
        func kategori(_ id: String?) -> BudsjettKategori? {
            ov.grupper.flatMap { $0.kategorier ?? [] }.first { $0.id == id }
        }
        let gjelder = (op.maned ?? b["maned"] as? String).map { $0.prefix(7) == ov.maned.prefix(7) } ?? true
        switch op.handling {
        case "fordel":
            guard gjelder, let id = b["kategori_id"] as? String, let belop = b["belop"] as? Double, let k = kategori(id) else { return }
            let delta = belop - k.fordelt
            endreKategori(id) { $0.fordelt = belop; $0.tilgjengelig += delta }
            ov.klar_til_fordeling -= delta
        case "fordel_flere":
            guard gjelder, let liste = b["belop"] as? [String: Double] else { return }
            for (id, belop) in liste {
                guard let k = kategori(id) else { continue }
                let delta = belop - k.fordelt
                endreKategori(id) { $0.fordelt = belop; $0.tilgjengelig += delta }
                ov.klar_til_fordeling -= delta
            }
        case "flytt":
            guard gjelder, let belop = b["belop"] as? Double else { return }
            let fra = b["fra_kategori_id"] as? String, til = b["til_kategori_id"] as? String
            if let fra { endreKategori(fra) { $0.fordelt -= belop; $0.tilgjengelig -= belop } } else { ov.klar_til_fordeling -= belop }
            if let til { endreKategori(til) { $0.fordelt += belop; $0.tilgjengelig += belop } } else { ov.klar_til_fordeling += belop }
        case "sett_kategori":
            let ids = Set(b["ids"] as? [String] ?? [])
            let ny = b["kategori_id"] as? String
            var ferdige = 0   // rader som går ut av «Til gjennomgang» (alle måneder; serveren godkjenner dem samtidig)
            for t in Mellomlager.alleTransaksjoner() where ids.contains(t.id) {
                var for_ = t, etter = t
                if (t.deler ?? []).isEmpty {
                    if let g = op.gamle?[t.id] { for_.kategori_id = g.isEmpty ? nil : g }
                    etter.kategori_id = ny
                    etter.overforing_konto_id = nil
                }
                if !for_.godkjent || for_.trengerKategori, !etter.trengerKategori { ferdige += 1 }
            }
            if let n = ov.til_gjennomgang { ov.til_gjennomgang = max(0, n - ferdige) }
            for t in Mellomlager.alleTransaksjoner() where ids.contains(t.id) && t.dato.prefix(7) == ov.maned.prefix(7)
                && (t.deler ?? []).isEmpty {   // en delt transaksjon beholder delingen på serveren (ko-budsjett-13)
                // Kategorien før endringen (lagret i køen); eldre køer uten den bruker det som står i lageret.
                let gammelKategori: String?
                if let g = op.gamle?[t.id] { gammelKategori = g.isEmpty ? nil : g } else { gammelKategori = t.kategori_id }
                var forTrengte = t
                forTrengte.kategori_id = gammelKategori
                if let gammel = gammelKategori { endreKategori(gammel) { $0.aktivitet -= t.belop; $0.tilgjengelig -= t.belop } }
                else if forTrengte.trengerKategori { ov.ukategorisert = max(0, (ov.ukategorisert ?? 0) - 1) }
                if let ny { endreKategori(ny) { $0.aktivitet += t.belop; $0.tilgjengelig += t.belop } }
            }
        case "godkjenn":
            let ids = Set(b["ids"] as? [String] ?? [])
            ov.ikke_godkjent = max(0, (ov.ikke_godkjent ?? 0) - ids.count)
            if let n = ov.til_gjennomgang {
                // En godkjent uten kategori blir stående til gjennomgang
                let staar = Mellomlager.alleTransaksjoner().filter { ids.contains($0.id) && $0.trengerKategori }.count
                ov.til_gjennomgang = max(0, n - ids.count + staar)
            }
        default:
            break
        }
    }

    /// Oppdaterer de lagrede transaksjonene (lister uten nett) for kategorisering og godkjenning
    static func anvendPaTransaksjoner(_ op: BudsjettOp) {
        let b = op.dict
        let ids = Set(b["ids"] as? [String] ?? [])
        guard !ids.isEmpty, op.handling == "sett_kategori" || op.handling == "godkjenn" else { return }
        var alle = Mellomlager.alleTransaksjoner()
        for i in alle.indices where ids.contains(alle[i].id) {
            if op.handling == "godkjenn" { alle[i].godkjent = true }
            else if (alle[i].deler ?? []).isEmpty { alle[i].kategori_id = b["kategori_id"] as? String; alle[i].kategori = nil }
        }
        Mellomlager.lagreAlle(alle)
    }
}
