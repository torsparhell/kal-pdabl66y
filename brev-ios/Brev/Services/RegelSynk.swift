import Foundation

/// Reglene og de smarte filtrene deles mellom iPhone og Mac via tabellen brev_push_oppsett
/// (kolonnene regler – som push-serveren også bruker – og filtre).
/// Endret her siden sist synk → lastes opp. Ellers, nyere på serveren → hentes ned (Tor 2.12.2026).
enum RegelSynk {
    private struct Rad: Decodable { let regler: [MailRule]?; let filtre: [SmartFilter]?; let oppdatert: String? }
    private static let endretNøkkel = "brev.reglerEndret"
    private static let synketNøkkel = "brev.reglerSynket"

    private static func hent() async -> (regler: [MailRule], filtre: [SmartFilter], oppdatert: Date)? {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let url = URL(string: Secrets.supabaseURL + "/rest/v1/brev_push_oppsett?select=regler,filtre,oppdatert&limit=1") else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        guard let (data, response) = try? await URLSession.shared.data(for: r),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let rad = (try? JSONDecoder().decode([Rad].self, from: data))?.first else { return nil }
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let tekst = (rad.oppdatert ?? "").replacingOccurrences(of: " ", with: "T")
        let dato = f.date(from: tekst) ?? f.date(from: tekst + ":00") ?? .distantPast
        return (rad.regler ?? [], rad.filtre ?? [], dato)
    }

    static func lastOpp(_ regler: [MailRule], _ filtre: [SmartFilter]) async {
        guard let r = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(regler)),
              let f = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(filtre)) else { return }
        // Tidspunktet fra før opplastingen: endres en regel mens den pågår, er den endringen nyere og lastes opp neste gang (feiljakt b09-09)
        let start = Date()
        let ok1 = (try? await PushAPI.rpc("brev_push_regler", ["p_regler": r])) != nil
        let ok2 = (try? await PushAPI.rpc("brev_push_filtre", ["p_filtre": f])) != nil
        if ok1 && ok2 { UserDefaults.standard.set(start, forKey: synketNøkkel) }
    }

    @MainActor
    static func synk(_ settings: SettingsStore) async {
        // Ble ikke serverens regler hentet (nettfeil), lastes ingenting opp nå – ellers ville den gamle lokale lista
        // skrive over nyere regler fra den andre enheten (gjennomgang 12.12.2026)
        guard await synkRegler(settings) else { return }
        // Nye regelpakker fra Supabase (f.eks. de gamle Gmail-filtrene) legges til etter at serverens regler
        // er hentet, og lastes så opp, så den andre enheten får dem (Tor 7.12.2026)
        if await RegelPakkeImport.hent(settings) { await lastOpp(settings.rules, settings.filters) }
    }

    @MainActor
    private static func synkRegler(_ settings: SettingsStore) async -> Bool {
        let d = UserDefaults.standard
        let synket = d.object(forKey: synketNøkkel) as? Date ?? .distantPast
        let endret = d.object(forKey: endretNøkkel) as? Date ?? .distantPast
        if endret > synket {
            await lastOpp(settings.rules, settings.filters)
            return true
        }
        guard let server = await hent() else { return false }
        // Filtrene ligger bare her og ikke på serveren ennå: last dem opp (første gang etter 0.49)
        if server.filtre.isEmpty, !settings.filters.isEmpty {
            await lastOpp(server.oppdatert > synket ? server.regler : settings.rules, settings.filters)
            if server.oppdatert > synket, server.regler != settings.rules { settings.rules = server.regler }
            d.set(Date(), forKey: synketNøkkel)
            return true
        }
        guard server.oppdatert > synket else { return true }
        if server.regler != settings.rules { settings.rules = server.regler }
        // Filtre fra serveren bare når den har noen (eldre versjoner lastet ikke opp filtre)
        if !server.filtre.isEmpty, server.filtre != settings.filters { settings.filters = server.filtre }
        d.set(Date(), forKey: synketNøkkel)
        return true
    }
}
