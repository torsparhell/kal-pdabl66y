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
    /// Hvor mange som går ut av «Til gjennomgang» med denne endringen, telt da den ble lagt i køen (nil i eldre køer)
    var fjernes: Int? = nil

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
        // «Det felles skylder Buffer» følger med når det fordeles til kategorien. Før sto hele beløpet på «Betal tilbake»
        // til serveren hadde svart (uten nett: hele tiden), og et trykk til fordelte alt en gang til (kontroll 26.12.2026).
        func skylder(_ id: String, _ gammel: Double, _ ny: Double) {
            guard let s = ov.skylder_buffer, s.kategori_id == id, s.gjelder(ov.maned) else { return }
            ov.skylder_buffer = s.etter(fordelt: gammel, blir: ny)
        }
        switch op.handling {
        case "fordel":
            guard gjelder, let id = b["kategori_id"] as? String, let belop = b["belop"] as? Double, let k = kategori(id) else { return }
            let delta = belop - k.fordelt
            endreKategori(id) { $0.fordelt = belop; $0.tilgjengelig += delta }
            ov.klar_til_fordeling -= delta
            skylder(id, k.fordelt, belop)
        case "fordel_flere":
            guard gjelder, let liste = b["belop"] as? [String: Double] else { return }
            for (id, belop) in liste {
                guard let k = kategori(id) else { continue }
                let delta = belop - k.fordelt
                endreKategori(id) { $0.fordelt = belop; $0.tilgjengelig += delta }
                ov.klar_til_fordeling -= delta
                skylder(id, k.fordelt, belop)
            }
        case "flytt":
            guard gjelder, let belop = b["belop"] as? Double else { return }
            let fra = b["fra_kategori_id"] as? String, til = b["til_kategori_id"] as? String
            if let fra, let k = kategori(fra) { skylder(fra, k.fordelt, k.fordelt - belop) }
            if let til, let k = kategori(til) { skylder(til, k.fordelt, k.fordelt + belop) }
            if let fra { endreKategori(fra) { $0.fordelt -= belop; $0.tilgjengelig -= belop } } else { ov.klar_til_fordeling -= belop }
            if let til { endreKategori(til) { $0.fordelt += belop; $0.tilgjengelig += belop } } else { ov.klar_til_fordeling += belop }
        case "sett_kategori":
            let ids = Set(b["ids"] as? [String] ?? [])
            let ny = b["kategori_id"] as? String
            trekkFraGjennomgang(op, &ov)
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
            trekkFraGjennomgang(op, &ov)
        default:
            break
        }
    }

    private static func trekkFraGjennomgang(_ op: BudsjettOp, _ ov: inout Oversikt) {
        guard let n = ov.til_gjennomgang else { return }
        ov.til_gjennomgang = max(0, n - (op.fjernes ?? fjernes(op, blant: Mellomlager.alleTransaksjoner())))
    }

    /// Hvor mange rader endringen tar ut av «Til gjennomgang», ut fra radene slik de er FØR den. Macen sender «sett
    /// kategori» og så «godkjenn» for de samme radene: den andre skal da ikke trekke fra en gang til.
    static func fjernes(_ op: BudsjettOp, blant alle: [Transaksjon]) -> Int {
        let b = op.dict
        let ids = Set(b["ids"] as? [String] ?? [])
        let rader = alle.filter { ids.contains($0.id) }
        switch op.handling {
        case "sett_kategori":   // serveren godkjenner dem samtidig
            return rader.filter { t in
                var etter = t
                if (t.deler ?? []).isEmpty { etter.kategori_id = b["kategori_id"] as? String; etter.overforing_konto_id = nil }
                return (!t.godkjent || t.trengerKategori) && !etter.trengerKategori
            }.count
        case "godkjenn":        // en uten kategori blir stående; en rad som ikke er lagret på enheten, regnes med
            return ids.count - rader.filter { $0.godkjent || $0.trengerKategori }.count
        default:
            return 0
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
            else {
                alle[i].godkjent = true   // serveren godkjenner det som får kategori
                if (alle[i].deler ?? []).isEmpty { alle[i].kategori_id = b["kategori_id"] as? String; alle[i].kategori = nil }
            }
        }
        Mellomlager.lagreAlle(alle)
    }
}
