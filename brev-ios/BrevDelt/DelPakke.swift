import Foundation
import Security

/// Det som deles til Brev fra andre apper (Tor 2.12.2026). Delingsutvidelsen lagrer pakken i den delte
/// nøkkelringen (gruppen widgeten bruker), og Brev henter den når «brev://del?id=…» åpnes, og sletter den.
/// App-grupper kan ikke brukes: appen signeres i skyen ved opplasting. Filene deles derfor i små biter, for
/// nøkkelringen er laget for små verdier og kunne avvise 20 MB i ett (gk-brev-4-24). Innholdsfortegnelsen skrives
/// sist, så Brev aldri finner en halv pakke.
/// Fila ligger i BrevDelt og er med i både Brev og BrevShare (gk-brev-4-26).
struct DelPakke {
    struct Fil { var navn: String; var mime: String; var data: Data }
    var tekst: [String] = []
    var lenker: [String] = []
    var filer: [Fil] = []

    var erTom: Bool { tekst.isEmpty && lenker.isEmpty && filer.isEmpty }

    private struct Innhold: Codable {
        struct Fil: Codable { var navn: String; var mime: String; var biter: Int }
        var tekst: [String]
        var lenker: [String]
        var filer: [Fil]
    }

    private static let tjeneste = "no.sparhell.brev.del"
    private static let bitStørrelse = 512 * 1024

    private static func query(_ konto: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
         kSecAttrAccount as String: konto, kSecAttrAccessGroup as String: DeltNokkelring.gruppe]
    }

    private static func bit(_ id: String, _ fil: Int, _ nr: Int) -> String { "\(id)/\(fil)/\(nr)" }

    private static func skriv(_ data: Data, _ konto: String) -> OSStatus {
        var q = query(konto)
        q[kSecValueData as String] = data
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly   // ikke i sikkerhetskopi (feiljakt b12-11)
        return SecItemAdd(q as CFDictionary, nil)
    }

    private static func les(_ konto: String) -> Data? {
        var q = query(konto)
        q[kSecReturnData as String] = true
        var ut: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess ? ut as? Data : nil
    }

    /// errSecSuccess, eller feilkoden – da er alt som ble skrevet, ryddet bort igjen
    static func lagre(_ p: DelPakke, id: String) -> OSStatus {
        var filer: [Innhold.Fil] = []
        for (f, fil) in p.filer.enumerated() {
            var nr = 0
            var start = fil.data.startIndex
            while start < fil.data.endIndex {
                let slutt = min(start + bitStørrelse, fil.data.endIndex)
                let status = skriv(Data(fil.data[start..<slutt]), bit(id, f, nr))
                guard status == errSecSuccess else { slett(id); return status }
                start = slutt
                nr += 1
            }
            filer.append(Innhold.Fil(navn: fil.navn, mime: fil.mime, biter: nr))
        }
        guard let data = try? JSONEncoder().encode(Innhold(tekst: p.tekst, lenker: p.lenker, filer: filer)) else {
            slett(id)
            return errSecParam
        }
        let status = skriv(data, id)
        if status != errSecSuccess { slett(id) }
        return status
    }

    /// Henter pakken og sletter den fra nøkkelringen
    static func hent(_ id: String) -> DelPakke? {
        guard let data = les(id) else { return nil }
        defer { slett(id) }
        guard let innhold = try? JSONDecoder().decode(Innhold.self, from: data) else { return nil }
        var pakke = DelPakke(tekst: innhold.tekst, lenker: innhold.lenker)
        for (f, fil) in innhold.filer.enumerated() {
            var samlet = Data()
            for nr in 0..<fil.biter {
                guard let del = les(bit(id, f, nr)) else { return nil }
                samlet.append(del)
            }
            pakke.filer.append(Fil(navn: fil.navn, mime: fil.mime, data: samlet))
        }
        return pakke
    }

    /// Alt som ligger der nå: innholdsfortegnelser («id») og biter («id/fil/nr»)
    private static func alle() -> [(konto: String, dato: Date)] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: tjeneste,
                                kSecAttrAccessGroup as String: DeltNokkelring.gruppe, kSecMatchLimit as String: kSecMatchLimitAll,
                                kSecReturnAttributes as String: true]
        var ut: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &ut) == errSecSuccess, let liste = ut as? [[String: Any]] else { return [] }
        return liste.compactMap { a in
            guard let konto = a[kSecAttrAccount as String] as? String else { return nil }
            return (konto, a[kSecAttrCreationDate as String] as? Date ?? .distantPast)
        }
    }

    private static func slett(_ id: String) {
        for p in alle() where p.konto == id || p.konto.hasPrefix(id + "/") { SecItemDelete(query(p.konto) as CFDictionary) }
    }

    /// Pakker som ble delt, men der Brev ikke ble åpnet automatisk (Tor 8.12.2026). Henter den nyeste
    /// (delt siste 15 minutter) og sletter alle, så gamle delinger ikke dukker opp senere.
    static func hentVentende() -> DelPakke? {
        let grense = Date().addingTimeInterval(-15 * 60)
        let poster = alle()
        // Biter uten innholdsfortegnelse: utvidelsen ble stoppet midt i, eller den skriver akkurat nå (da er de ferske)
        let ider = Set(poster.map { $0.konto }.filter { !$0.contains("/") })
        for p in poster where p.konto.contains("/") && p.dato < grense && !ider.contains(String(p.konto.prefix { $0 != "/" })) {
            SecItemDelete(query(p.konto) as CFDictionary)
        }
        let pakker = poster.filter { !$0.konto.contains("/") }.sorted { $0.dato > $1.dato }
        guard let nyeste = pakker.first else { return nil }
        for p in pakker.dropFirst() { slett(p.konto) }
        let pakke = hent(nyeste.konto)
        return nyeste.dato > grense ? pakke : nil
    }
}
