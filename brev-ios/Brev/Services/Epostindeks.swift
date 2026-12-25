import Foundation
import SQLite3
import SwiftMail

/// Søkeindeksen på enheten (Tor 22.12.2026): emne, avsender, mottakere, vedleggsnavn og brødtekst for all e-post i
/// innboks, arkiv, sendt og kladd, i alle kontoene. SQLite med FTS5, så et søk tar millisekunder og virker uten nett.
///
/// - Hver e-post har ÉN rad i `dok` (nøkkel = Message-ID) og én i `epost` for hvert sted den ligger (konto + mappe + UID).
///   Teksten lagres og søkes derfor bare én gang, og treffet vet om alle kopiene.
/// - Selve brødteksten lagres ikke, bare ordlista (contentless FTS5) – det halverer plassen.
/// - Fila ligger i Application Support, kryptert av iOS' filbeskyttelse og utenfor iCloud-kopien. På Mac: FileVault.
/// - To forbindelser (WAL): én som skriver og én som leser, hver på sin kø. Søket venter aldri på innhentingen.
final class Epostindeks: @unchecked Sendable {
    static let delt = Epostindeks(mappe: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("brev-indeks", isDirectory: true))

    /// Rollen til mappene Tor har laget selv
    static let egenRolle = "egen"

    /// En e-post på ett sted. `rolle`: "inbox", "archive", "sent", "drafts" eller egenRolle
    struct Post: Sendable {
        var item: MailItem
        var rolle: String
    }

    /// Hva søket skal lete i
    struct Filter: Sendable {
        var kontoer: Set<UUID>
        /// nil = alle mapper
        var roller: Set<String>?
        var bareUlest = false
        var bareFestet = false
        /// Bare denne mappa (en egen mappe)
        var mappe: String?
        /// Sendt og Kladd hos Gmail ligger i «Alle e-poster»: der er det avsenderen som avgjør (S17, 23.12.2026)
        var egne: Set<String> = []
        /// true = bare kladder, false = ingen kladder, nil = alt
        var kladder: Bool?
    }

    /// Hvor en side av treffene sluttet: neste side fortsetter etter denne
    struct Merke: Sendable, Equatable {
        var dato: Double
        var id: Int64
    }
    struct Side: Sendable {
        var treff: [MailItem] = []
        /// nil = det finnes ikke flere
        var neste: Merke?
    }

    /// Settes når et nyere søk har tatt over; spørringen stopper da midt i
    final class Avbrudd: @unchecked Sendable {
        private let lås = NSLock()
        private var satt = false
        var erSatt: Bool { lås.withLock { satt } }
        func sett() { lås.withLock { satt = true } }
    }

    private static let versjon: Int32 = 1
    private let mappe: URL
    private var fil: URL { mappe.appendingPathComponent("epost.sqlite") }
    private let skriveKø = DispatchQueue(label: "brev.indeks.skriv", qos: .utility)
    private let leseKø = DispatchQueue(label: "brev.indeks.les", qos: .userInitiated)
    private var skriveDB: OpaquePointer?
    private var leseDB: OpaquePointer?
    /// SQLite har meldt at fila er ødelagt
    private var ødelagt = Avbrudd()

    init(mappe: URL) { self.mappe = mappe }

    deinit {
        sqlite3_close_v2(skriveDB)
        sqlite3_close_v2(leseDB)
    }

    // MARK: Åpne

    private static let slipp = unsafeBitCast(-1, to: sqlite3_destructor_type.self)   // SQLITE_TRANSIENT

    /// Bare på skrivekøen
    private func skriver() -> OpaquePointer? {
        if let skriveDB { return skriveDB }
        for forsøk in 0..<2 {
            lagMappe()
            guard let db = åpne() else { return nil }
            switch klargjør(db) {
            case .klar:
                skrivMindre(db)
                skriveDB = db
                return db
            case .utilgjengelig:
                // Full telefon eller låst fil: indeksen er hel, så den blir liggende og prøves igjen ved neste kall. Før ble den
                // slettet, og søk uten nett fant lite til alt var hentet på nytt (feiljakt 25.12.2026)
                sqlite3_close_v2(db)
                return nil
            case .forkast:
                sqlite3_close_v2(db)
                // Ødelagt eller eldre utgave: indeksen er bare en kopi, så den bygges på nytt
                if forsøk == 0 { slettFilene() }
            }
        }
        return nil
    }

    /// Bare på lesekøen. Skriveren åpner først, så tabellene finnes.
    private func leser() -> OpaquePointer? {
        if let leseDB { return leseDB }
        guard skriveKø.sync(execute: { skriver() != nil }), let db = åpne() else { return nil }
        leseDB = db
        return db
    }

    private func lagMappe() {
        #if os(iOS)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        #else
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
        #endif
        mappe.utenforSikkerhetskopi()
    }

    private func åpne() -> OpaquePointer? {
        var db: OpaquePointer?
        var flagg = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX
        #if os(iOS)
        flagg |= SQLITE_OPEN_FILEPROTECTION_COMPLETEUNTILFIRSTUSERAUTHENTICATION
        #endif
        guard sqlite3_open_v2(fil.path, &db, flagg, nil) == SQLITE_OK else { sqlite3_close_v2(db); return nil }
        sqlite3_busy_timeout(db, 5000)
        // wal_autocheckpoint: loggen flyttes over i fila for hver 32 MB i stedet for hver 4 MB, så de samme sidene skrives færre ganger
        for p in ["journal_mode=WAL", "synchronous=NORMAL", "cache_size=-8000", "mmap_size=268435456", "temp_store=MEMORY",
                  "wal_autocheckpoint=8000"] {
            sqlite3_exec(db, "PRAGMA \(p)", nil, nil, nil)
        }
        return db
    }

    private enum Tilstand { case klar, forkast, utilgjengelig }

    private func klargjør(_ db: OpaquePointer) -> Tilstand {
        guard let har = lestTall(db, "PRAGMA user_version") else { return ødelagt.erSatt ? .forkast : .utilgjengelig }
        if har == Int(Self.versjon) {
            guard let antall = lestTall(db, "SELECT count(*) FROM sqlite_master WHERE name='sok'") else { return ødelagt.erSatt ? .forkast : .utilgjengelig }
            return antall == 1 ? .klar : .forkast
        }
        guard har == 0 else { return .forkast }
        let laget = kjør(db, """
        BEGIN;
        CREATE TABLE dok(id INTEGER PRIMARY KEY, nokkel TEXT NOT NULL UNIQUE, dato REAL NOT NULL, tekst INTEGER NOT NULL DEFAULT 0);
        CREATE INDEX dok_tekst ON dok(tekst, dato DESC);
        CREATE TABLE hode(dato REAL NOT NULL, id INTEGER NOT NULL, emne TEXT, fra TEXT, til TEXT, vedlegg TEXT,
                          PRIMARY KEY(dato DESC, id)) WITHOUT ROWID;
        CREATE TABLE epost(id INTEGER PRIMARY KEY, dok INTEGER NOT NULL, konto TEXT NOT NULL, mappe TEXT NOT NULL,
                           rolle TEXT NOT NULL, uid INTEGER NOT NULL, fra TEXT, dato REAL NOT NULL,
                           sett INTEGER NOT NULL, festet INTEGER NOT NULL, info BLOB NOT NULL, UNIQUE(konto, mappe, uid));
        CREATE INDEX epost_dok ON epost(dok);
        CREATE INDEX epost_fra ON epost(fra);
        CREATE INDEX epost_dato ON epost(konto, dato DESC);
        CREATE TABLE mappe(konto TEXT NOT NULL, mappe TEXT NOT NULL, gyldighet INTEGER NOT NULL, full REAL NOT NULL DEFAULT 0,
                           PRIMARY KEY(konto, mappe));
        CREATE VIRTUAL TABLE sok USING fts5(emne, fra, til, vedlegg, tekst, content='', contentless_delete=1,
                                            tokenize="unicode61 remove_diacritics 0", prefix='2 3');
        PRAGMA user_version=\(Self.versjon);
        COMMIT;
        """)
        if laget { return .klar }
        let kode = sqlite3_errcode(db) & 0xff
        kjør(db, "ROLLBACK")
        return [SQLITE_ERROR, SQLITE_CORRUPT, SQLITE_NOTADB].contains(kode) ? .forkast : .utilgjengelig
    }

    /// Ordlista slås ikke sammen litt etter litt mens den fylles (automerge 0); SQLite samler den selv når det blir 16 biter på et nivå.
    /// Med 16 kom det fortsatt rapporter om for mye skriving (0.213 og 0.245). Simulert 25.12.2026 med 12 000 oppdiktede e-poster,
    /// 20 om gangen: 487 → 250 MB, og søket er like raskt. Ikke målt på telefon eller Mac. Sammen med wal_autocheckpoint halverer det det som skrives
    /// når indeksen fylles: iOS meldte 1 GB på et døgn 22.12.2026 (målt med 12 000 e-poster: 586 → 313 MB). Lagres i indeksen.
    private func skrivMindre(_ db: OpaquePointer) {
        guard heltall(db, "SELECT v FROM sok_config WHERE k='automerge'") != 0 else { return }
        kjør(db, "INSERT INTO sok(sok,rank) VALUES('automerge',0)")
    }

    private func slettFilene() {
        ødelagt = Avbrudd()   // ellers ble den nye, tomme fila også kastet
        for e in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: fil.path + e) }
    }

    // MARK: Hjelpere for SQLite

    private enum Verdi { case tekst(String), tall(Int64), desimal(Double), data(Data) }

    @discardableResult
    private func kjør(_ db: OpaquePointer, _ sql: String) -> Bool { sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK }

    /// Kjører en spørring og leser hver rad. Svarer false når den feilet eller ble avbrutt.
    @discardableResult
    private func spør(_ db: OpaquePointer, _ sql: String, _ verdier: [Verdi] = [], rad: (OpaquePointer) -> Void = { _ in }) -> Bool {
        var s: OpaquePointer?
        let klar = sqlite3_prepare_v2(db, sql, -1, &s, nil)
        guard klar == SQLITE_OK, let s else {
            if klar == SQLITE_CORRUPT || klar == SQLITE_NOTADB { ødelagt.sett() }
            return false
        }
        defer { sqlite3_finalize(s) }
        for (n, v) in verdier.enumerated() {
            let i = Int32(n + 1)
            switch v {
            case .tekst(let t): sqlite3_bind_text(s, i, t, -1, Self.slipp)
            case .tall(let t): sqlite3_bind_int64(s, i, t)
            case .desimal(let d): sqlite3_bind_double(s, i, d)
            case .data(let d): _ = d.withUnsafeBytes { sqlite3_bind_blob(s, i, $0.baseAddress, Int32(d.count), Self.slipp) }
            }
        }
        while true {
            switch sqlite3_step(s) {
            case SQLITE_ROW: rad(s)
            case SQLITE_DONE: return true
            case SQLITE_CORRUPT, SQLITE_NOTADB: ødelagt.sett(); return false
            default: return false
            }
        }
    }

    private func heltall(_ db: OpaquePointer, _ sql: String, _ v: [Verdi] = []) -> Int {
        var ut = -1
        spør(db, sql, v) { ut = Int(sqlite3_column_int64($0, 0)) }
        return ut
    }

    /// Som `heltall`, men nil når spørringen feilet – «vet ikke» skal ikke leses som et tall
    private func lestTall(_ db: OpaquePointer, _ sql: String) -> Int? {
        var ut: Int?
        return spør(db, sql) { ut = Int(sqlite3_column_int64($0, 0)) } ? ut : nil
    }

    private static func tekst(_ s: OpaquePointer, _ i: Int32) -> String {
        sqlite3_column_text(s, i).map { String(cString: $0) } ?? ""
    }
    private static func data(_ s: OpaquePointer, _ i: Int32) -> Data {
        guard let p = sqlite3_column_blob(s, i) else { return Data() }
        return Data(bytes: p, count: Int(sqlite3_column_bytes(s, i)))
    }

    private func skriv<T: Sendable>(_ reserve: T, _ jobb: @escaping @Sendable (OpaquePointer) -> T) async -> T {
        await withCheckedContinuation { c in
            skriveKø.async { [self] in
                guard let db = skriver() else { c.resume(returning: reserve); return }
                kjør(db, "BEGIN IMMEDIATE")
                let svar = jobb(db)
                let ok = kjør(db, "COMMIT")
                if !ok { kjør(db, "ROLLBACK") }
                if ødelagt.erSatt { byggPåNytt() }
                c.resume(returning: ok ? svar : reserve)
            }
        }
    }

    private func skriv(_ jobb: @escaping @Sendable (OpaquePointer) -> Void) async {
        _ = await skriv(false) { db in
            jobb(db)
            return true
        }
    }

    private func les<T: Sendable>(_ reserve: T, avbrudd: Avbrudd? = nil, _ jobb: @escaping @Sendable (OpaquePointer) -> T) async -> T {
        await withCheckedContinuation { c in
            leseKø.async { [self] in
                guard avbrudd?.erSatt != true, let db = leser() else { c.resume(returning: reserve); return }
                if let avbrudd {
                    sqlite3_progress_handler(db, 4000, { p in
                        Unmanaged<Avbrudd>.fromOpaque(p!).takeUnretainedValue().erSatt ? 1 : 0
                    }, Unmanaged.passUnretained(avbrudd).toOpaque())
                }
                let svar = withExtendedLifetime(avbrudd) { jobb(db) }
                sqlite3_progress_handler(db, 0, nil, nil)
                if ødelagt.erSatt { skriveKø.async { [self] in if ødelagt.erSatt { byggPåNytt() } } }
                c.resume(returning: avbrudd?.erSatt == true ? reserve : svar)
            }
        }
    }

    /// Bare på skrivekøen: indeksen er ødelagt og bygges opp igjen fra serveren
    private func byggPåNytt() {
        sqlite3_close_v2(skriveDB)
        skriveDB = nil
        slettFilene()
        leseKø.async { [self] in sqlite3_close_v2(leseDB); leseDB = nil }
    }

    // MARK: MailItem ↔ rad

    private static func pakk(_ item: MailItem) -> Data? {
        var i = item
        i.preview = nil
        guard let d = try? JSONEncoder().encode(i) else { return nil }
        return (try? (d as NSData).compressed(using: .lzfse) as Data) ?? d
    }
    private static func pakkUt(_ d: Data, sett: Bool, festet: Bool) -> MailItem? {
        let rå = (try? (d as NSData).decompressed(using: .lzfse) as Data) ?? d
        guard var i = try? JSONDecoder().decode(MailItem.self, from: rå) else { return nil }
        i.isSeen = sett
        i.isFlagged = festet
        return i
    }

    private struct Hode {
        let emne: String, fra: String, til: String, vedlegg: String
        init(_ item: MailItem) {
            emne = Søketekst.normaliser(item.subject)
            // Både navnet i e-posten og adressen. Tors egne navn slås opp når han søker (NameBook), så et nytt navn virker med en gang
            fra = Søketekst.normaliser([item.sender?.name, item.senderAddress].compactMap { $0 }.joined(separator: " "))
            til = Søketekst.normaliser((MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses))
                .prefix(60).map { ($0.name ?? "") + " " + $0.address }.joined(separator: " "))
            vedlegg = Søketekst.normaliser(item.info.parts.compactMap(\.filename).filter { !$0.isEmpty }.prefix(40).joined(separator: " "))
        }
    }

    // MARK: Fylle

    /// Legger inn eller oppdaterer overskriftene. Det som alt ligger der, får bare nye flagg.
    func leggTil(_ poster: [Post]) async {
        guard !poster.isEmpty else { return }
        await skriv { [self] db in for p in poster { leggInn(db, p) } }
    }

    private func leggInn(_ db: OpaquePointer, _ p: Post) {
        let item = p.item
        guard let info = Self.pakk(item) else { return }
        let nøkkel = Søketreff.nøkkel(item)
        let dato = item.date.timeIntervalSince1970
        var dok = heltall(db, "SELECT id FROM dok WHERE nokkel=?", [.tekst(nøkkel)])
        if dok < 0 {
            spør(db, "INSERT INTO dok(nokkel,dato) VALUES(?,?)", [.tekst(nøkkel), .desimal(dato)])
            dok = Int(sqlite3_last_insert_rowid(db))
            let h = Hode(item)
            spør(db, "INSERT INTO hode(dato,id,emne,fra,til,vedlegg) VALUES(?,?,?,?,?,?)",
                 [.desimal(dato), .tall(Int64(dok)), .tekst(h.emne), .tekst(h.fra), .tekst(h.til), .tekst(h.vedlegg)])
            spør(db, "INSERT INTO sok(rowid,emne,fra,til,vedlegg,tekst) VALUES(?,?,?,?,?,'')",
                 [.tall(Int64(dok)), .tekst(h.emne), .tekst(h.fra), .tekst(h.til), .tekst(h.vedlegg)])
        }
        spør(db, """
        INSERT INTO epost(dok,konto,mappe,rolle,uid,fra,dato,sett,festet,info) VALUES(?,?,?,?,?,?,?,?,?,?)
        ON CONFLICT(konto,mappe,uid) DO UPDATE SET dok=excluded.dok, rolle=CASE excluded.rolle WHEN '\(Self.egenRolle)' THEN epost.rolle ELSE excluded.rolle END, fra=excluded.fra, dato=excluded.dato,
                                                   sett=excluded.sett, festet=excluded.festet, info=excluded.info
        """, [.tall(Int64(dok)), .tekst(item.accountID.uuidString), .tekst(item.folder), .tekst(p.rolle), .tall(Int64(item.uid)),
              .tekst(item.senderAddress.lowercased()), .desimal(dato), .tall(item.isSeen ? 1 : 0), .tall(item.isFlagged ? 1 : 0), .data(info)])
    }

    /// Teksten i e-posten. nil = hentet, men e-posten har ingen tekst (den hentes da ikke igjen).
    func settTekst(_ tekster: [(item: MailItem, tekst: String?)]) async {
        guard !tekster.isEmpty else { return }
        await skriv { [self] db in
            for (item, tekst) in tekster {
                let dok = heltall(db, "SELECT id FROM dok WHERE nokkel=? AND tekst<>1", [.tekst(Søketreff.nøkkel(item))])
                guard dok > 0 else { continue }
                let id = Verdi.tall(Int64(dok))
                if let tekst, !tekst.isEmpty {
                    let h = Hode(item)
                    spør(db, "DELETE FROM sok WHERE rowid=?", [id])
                    spør(db, "INSERT INTO sok(rowid,emne,fra,til,vedlegg,tekst) VALUES(?,?,?,?,?,?)",
                         [id, .tekst(h.emne), .tekst(h.fra), .tekst(h.til), .tekst(h.vedlegg), .tekst(Søketekst.brødtekst(tekst))])
                    spør(db, "UPDATE dok SET tekst=1 WHERE id=?", [id])
                } else {
                    spør(db, "UPDATE dok SET tekst=2 WHERE id=?", [id])
                }
            }
        }
    }

    /// De nyeste e-postene i kontoen som mangler tekst. `før`: fortsett bakover fra denne datoen.
    func manglerTekst(konto: UUID, siden: Date? = nil, før: Double = .greatestFiniteMagnitude, høyst: Int) async -> [MailItem] {
        await les([]) { [self] db in
            var ut: [MailItem] = []
            var sett = Set<Int64>()
            spør(db, """
            SELECT p.info,p.sett,p.festet,p.dok FROM epost p JOIN dok d ON d.id=p.dok
            WHERE p.konto=? AND d.tekst=0 AND p.dato>=? AND p.dato<? ORDER BY p.dato DESC LIMIT ?
            """, [.tekst(konto.uuidString), .desimal(siden?.timeIntervalSince1970 ?? -.greatestFiniteMagnitude), .desimal(før), .tall(Int64(høyst))]) { s in
                guard sett.insert(sqlite3_column_int64(s, 3)).inserted else { return }
                if let i = Self.pakkUt(Self.data(s, 0), sett: sqlite3_column_int(s, 1) == 1, festet: sqlite3_column_int(s, 2) == 1) { ut.append(i) }
            }
            return ut
        }
    }

    // MARK: Holde ved like

    /// UID-ene indeksen har i en mappe (mellom to grenser), med flaggene
    func uider(konto: UUID, mappe: String, fra: UInt32 = 0, til: UInt32 = .max) async -> [UInt32: (sett: Bool, festet: Bool)] {
        await les([:]) { [self] db in
            var ut: [UInt32: (sett: Bool, festet: Bool)] = [:]
            spør(db, "SELECT uid,sett,festet FROM epost WHERE konto=? AND mappe=? AND uid BETWEEN ? AND ?",
                 [.tekst(konto.uuidString), .tekst(mappe), .tall(Int64(fra)), .tall(Int64(til))]) { s in
                ut[UInt32(clamping: sqlite3_column_int64(s, 0))] = (sqlite3_column_int(s, 1) == 1, sqlite3_column_int(s, 2) == 1)
            }
            return ut
        }
    }

    func settFlagg(konto: UUID, mappe: String, _ flagg: [(uid: UInt32, sett: Bool, festet: Bool)]) async {
        guard !flagg.isEmpty else { return }
        await skriv { [self] db in
            for f in flagg {
                spør(db, "UPDATE epost SET sett=?, festet=? WHERE konto=? AND mappe=? AND uid=?",
                     [.tall(f.sett ? 1 : 0), .tall(f.festet ? 1 : 0), .tekst(konto.uuidString), .tekst(mappe), .tall(Int64(f.uid))])
            }
        }
    }

    /// E-poster som ikke lenger ligger i mappa (slettet eller flyttet)
    func fjern(konto: UUID, mappe: String, uider: [UInt32]) async {
        guard !uider.isEmpty else { return }
        await skriv { [self] db in
            for u in uider {
                let dok = heltall(db, "SELECT dok FROM epost WHERE konto=? AND mappe=? AND uid=?",
                                  [.tekst(konto.uuidString), .tekst(mappe), .tall(Int64(u))])
                guard dok > 0 else { continue }
                spør(db, "DELETE FROM epost WHERE konto=? AND mappe=? AND uid=?",
                     [.tekst(konto.uuidString), .tekst(mappe), .tall(Int64(u))])
                ryddDok(db, dok)
            }
        }
    }

    /// Slettet av Tor: alle kopiene ut av søket med en gang
    func fjern(_ item: MailItem) async {
        let nøkkel = Søketreff.nøkkel(item)
        await skriv { [self] db in
            let dok = heltall(db, "SELECT id FROM dok WHERE nokkel=?", [.tekst(nøkkel)])
            guard dok > 0 else { return }
            spør(db, "DELETE FROM epost WHERE dok=?", [.tall(Int64(dok))])
            ryddDok(db, dok)
        }
    }

    /// Ligger e-posten ingen steder lenger, slettes også teksten
    private func ryddDok(_ db: OpaquePointer, _ dok: Int) {
        let id = Verdi.tall(Int64(dok))
        guard heltall(db, "SELECT count(*) FROM epost WHERE dok=?", [id]) == 0 else { return }
        spør(db, "DELETE FROM sok WHERE rowid=?", [id])
        spør(db, "DELETE FROM hode WHERE id=? AND dato=(SELECT dato FROM dok WHERE id=?)", [id, id])
        spør(db, "DELETE FROM dok WHERE id=?", [id])
    }

    private func ryddForeldreløse(_ db: OpaquePointer) {
        var foreldreløse: [Int] = []
        spør(db, "SELECT id FROM dok WHERE id NOT IN (SELECT dok FROM epost)") { foreldreløse.append(Int(sqlite3_column_int64($0, 0))) }
        for d in foreldreløse { ryddDok(db, d) }
    }

    /// Serveren har gitt mappa nye UID-er (UIDVALIDITY): alt i den hentes på nytt. Svarer når hele mappa sist ble gått gjennom.
    func klargjør(konto: UUID, mappe: String, gyldighet: UInt32) async -> Date {
        await skriv(.distantPast) { [self] db in
            let k = Verdi.tekst(konto.uuidString), m = Verdi.tekst(mappe)
            let før = heltall(db, "SELECT gyldighet FROM mappe WHERE konto=? AND mappe=?", [k, m])
            if før == Int(gyldighet) {
                return Date(timeIntervalSince1970: Double(heltall(db, "SELECT CAST(full AS INTEGER) FROM mappe WHERE konto=? AND mappe=?", [k, m])))
            }
            // før < 0: første gang (kan ha rader fra den gamle indeksen, som beholdes og kontrolleres)
            if før >= 0 {
                spør(db, "DELETE FROM epost WHERE konto=? AND mappe=?", [k, m])
                ryddForeldreløse(db)
            }
            spør(db, "INSERT OR REPLACE INTO mappe(konto,mappe,gyldighet,full) VALUES(?,?,?,0)", [k, m, .tall(Int64(gyldighet))])
            return Date(timeIntervalSince1970: 0)
        }
    }

    func merkFull(konto: UUID, mappe: String) async {
        await skriv { [self] db in
            spør(db, "UPDATE mappe SET full=? WHERE konto=? AND mappe=?",
                 [.desimal(Date().timeIntervalSince1970), .tekst(konto.uuidString), .tekst(mappe)])
        }
    }

    /// Kontoen er slettet fra Brev: alt den hadde i indeksen slettes, også fra selve fila
    func behold(kontoer: Set<UUID>) async {
        let fjernet = await skriv(false) { [self] db in
            var har: [String] = []
            spør(db, "SELECT DISTINCT konto FROM epost UNION SELECT konto FROM mappe") { har.append(Self.tekst($0, 0)) }
            let bort = har.filter { k in !kontoer.contains { $0.uuidString == k } }
            guard !bort.isEmpty else { return false }
            for k in bort {
                spør(db, "DELETE FROM epost WHERE konto=?", [.tekst(k)])
                spør(db, "DELETE FROM mappe WHERE konto=?", [.tekst(k)])
            }
            ryddForeldreløse(db)
            return true
        }
        guard fjernet else { return }
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            skriveKø.async { [self] in
                if let db = skriver() {
                    kjør(db, "INSERT INTO sok(sok) VALUES('optimize')")
                    kjør(db, "VACUUM")
                    kjør(db, "PRAGMA wal_checkpoint(TRUNCATE)")
                }
                c.resume()
            }
        }
    }

    // MARK: Søke

    /// E-postene som passer, nyeste først, med ALLE kopiene av hver (Søketreff.slåSammen velger hvilken som vises).
    /// `navn`: adressene som har fått et eget navn i Brev, per søkeord (NameBook).
    func søk(_ spørring: MailSearchQuery, i filter: Filter, egneNavn: [String: [String]] = [:], høyst: Int, avbrudd: Avbrudd? = nil) async -> [MailItem] {
        await side(spørring, i: filter, egneNavn: egneNavn, høyst: høyst, avbrudd: avbrudd).treff
    }

    /// Som `søk`, én side om gangen: `etter` er merket fra forrige side.
    func side(_ spørring: MailSearchQuery, i filter: Filter, egneNavn: [String: [String]] = [:], høyst: Int, etter: Merke? = nil,
              avbrudd: Avbrudd? = nil) async -> Side {
        guard !spørring.isEmpty, !filter.kontoer.isEmpty else { return Side() }
        var ledd: [String] = []
        var v: [Verdi] = []
        /// Verdiene legges i `v` i samme rekkefølge som leddene settes sammen
        func ledd1(_ ord: String, kolonner: [String], fts: String?) -> String? {
            let n = Søketekst.normaliser(ord)
            guard !n.isEmpty else { return nil }
            var deler: [String] = []
            // Ordene treffes fra starten, også i overskriftene: «leder» finner ikke «nestleder» (Tor 23.12.2026).
            // Ett tegn treffer nesten alt; da holder overskriftene. Et søk uten bokstaver og tall finnes ikke i ordlista
            if n.count == 1 || !n.contains(where: { $0.isLetter || $0.isNumber }) {
                let ordstart = n.first.map { $0.isLetter || $0.isNumber } ?? false
                deler = kolonner.map { ordstart ? "instr(' '||h.\($0),' '||?)>0" : "instr(h.\($0),?)>0" }
                v += kolonner.map { _ in .tekst(n) }
            } else {
                deler.append("h.id IN (SELECT rowid FROM sok WHERE sok MATCH ?)")
                v.append(.tekst((fts.map { $0 + " : " } ?? "") + "\"" + n.replacingOccurrences(of: "\"", with: " ") + "\"*"))
            }
            if kolonner.contains("fra"), let adresser = egneNavn[ord], !adresser.isEmpty {
                deler.append("h.id IN (SELECT dok FROM epost WHERE fra IN (\(adresser.map { _ in "?" }.joined(separator: ","))))")
                v += adresser.map { .tekst($0) }
            }
            return "(" + deler.joined(separator: " OR ") + ")"
        }
        func avsender(_ o: String) -> String? {
            guard MailSearchQuery.erAdresse(o) else { return ledd1(o, kolonner: ["fra"], fts: "fra") }
            v.append(.tekst(o.lowercased()))
            return "h.id IN (SELECT dok FROM epost WHERE fra=?)"
        }
        func enAv(_ d: [String]) { if !d.isEmpty { ledd.append("(" + d.joined(separator: " OR ") + ")") } }
        let overalt = ["emne", "fra", "til", "vedlegg"]
        ledd += (spørring.words + spørring.phrases).compactMap { ledd1($0, kolonner: overalt, fts: nil) }
        // Flere av samme slag: en av dem (S27)
        enAv(spørring.from.compactMap(avsender))
        enAv(spørring.to.compactMap { ledd1($0, kolonner: ["til"], fts: "til") })
        ledd += spørring.subject.compactMap { ledd1($0, kolonner: ["emne"], fts: "emne") }
        ledd += spørring.filnavn.compactMap { ledd1($0, kolonner: ["vedlegg"], fts: "vedlegg") }
        for u in spørring.uten {
            let l: String?
            switch u.felt {
            case nil: l = ledd1(u.tekst, kolonner: overalt, fts: nil)
            case .fra: l = avsender(u.tekst)
            case .til: l = MailSearchQuery.erAdresse(u.tekst) ? nil : ledd1(u.tekst, kolonner: ["til"], fts: "til")   // hel adresse: hodetPasser under
            case .emne: l = ledd1(u.tekst, kolonner: ["emne"], fts: "emne")
            case .vedlegg: l = ledd1(u.tekst, kolonner: ["vedlegg"], fts: "vedlegg")
            }
            if let l { ledd.append("NOT " + l) } else if u.felt == .til { ledd.append("1") }
        }
        if spørring.harVedlegg { ledd.append("h.vedlegg<>''") }
        if let e = spørring.etter { ledd.append("h.dato>=?"); v.append(.desimal(e.timeIntervalSince1970)) }
        if let f = spørring.før { ledd.append("h.dato<?"); v.append(.desimal(f.timeIntervalSince1970)) }
        guard !ledd.isEmpty else { return Side() }
        if let m = etter {
            ledd.append("h.dato<=? AND (h.dato<? OR h.id>?)")
            v += [.desimal(m.dato), .desimal(m.dato), .tall(m.id)]
        }

        var sted = "p.konto IN (\(filter.kontoer.map { "'\($0.uuidString)'" }.joined(separator: ",")))"
        func liste(_ s: some Sequence<String>) -> String { s.map { "'" + $0.replacingOccurrences(of: "'", with: "''") + "'" }.joined(separator: ",") }
        if let r = filter.roller {
            let iArkivet = filter.egne.isEmpty ? "" : " OR p.rolle='archive' AND p.fra IN (\(liste(filter.egne)))"
            sted += " AND (p.rolle IN (\(liste(r)))\(iArkivet))"
        }
        if let m = filter.mappe { sted += " AND p.mappe IN (\(liste([m])))" }
        if filter.bareUlest { sted += " AND p.sett=0" }
        if filter.bareFestet { sted += " AND p.festet=1" }
        let sql = """
        WITH treff AS MATERIALIZED (
          SELECT h.id AS id, h.dato AS dato FROM hode h
          WHERE \(ledd.joined(separator: " AND ")) AND EXISTS(SELECT 1 FROM epost p WHERE p.dok=h.id AND \(sted))
          ORDER BY h.dato DESC, h.id LIMIT \(høyst))
        SELECT p.info,p.sett,p.festet,t.dato,t.id FROM treff t CROSS JOIN epost p ON p.dok=t.id WHERE \(sted) ORDER BY t.dato DESC, t.id, p.id
        """
        let verdier = v
        let sil = spørring.harAdresse || spørring.harAvgrensning, kladder = filter.kladder
        return await les(Side(), avbrudd: avbrudd) { [self] db in
            var ut: [MailItem] = []
            var antall = 0, siste: Merke?
            spør(db, sql, verdier) { s in
                let m = Merke(dato: sqlite3_column_double(s, 3), id: sqlite3_column_int64(s, 4))
                if m != siste { antall += 1; siste = m }
                if let i = Self.pakkUt(Self.data(s, 0), sett: sqlite3_column_int(s, 1) == 1, festet: sqlite3_column_int(s, 2) == 1) { ut.append(i) }
            }
            if sil { ut = ut.filter(spørring.hodetPasser) }   // til: skal også være hele adressen
            // Kladdmappa på andre servere merker ikke alltid kladdene
            if let kladder { ut = ut.filter { $0.erKladd == kladder || (kladder && !MailStore.isArchived($0)) } }
            return Side(treff: ut, neste: antall == høyst ? siste : nil)
        }
    }

    // MARK: Slå opp

    private func items(_ hvor: String, _ v: [Verdi]) async -> [MailItem] {
        await les([]) { [self] db in
            var ut: [MailItem] = []
            spør(db, "SELECT info,sett,festet FROM epost WHERE " + hvor, v) { s in
                if let i = Self.pakkUt(Self.data(s, 0), sett: sqlite3_column_int(s, 1) == 1, festet: sqlite3_column_int(s, 2) == 1) { ut.append(i) }
            }
            return ut
        }
    }

    func poster(konto: UUID, mappe: String, uider: [UInt32]) async -> [MailItem] {
        guard !uider.isEmpty else { return [] }
        return await items("konto=? AND mappe=? AND uid IN (\(uider.map(String.init).joined(separator: ",")))",
                           [.tekst(konto.uuidString), .tekst(mappe)])
    }

    /// Treff fra en annen søkekilde: e-postene med disse Message-ID-ene
    func poster(messageIDer: [String], kontoer: Set<UUID>) async -> [MailItem] {
        let nøkler = messageIDer.prefix(500).compactMap { Søketreff.messageID($0).map { "m:" + $0 } }
        guard !nøkler.isEmpty else { return [] }
        let alle = await items("dok IN (SELECT id FROM dok WHERE nokkel IN (\(nøkler.map { _ in "?" }.joined(separator: ","))))", nøkler.map { .tekst($0) })
        return alle.filter { kontoer.contains($0.accountID) }
    }

    /// Tidligere e-poster i en samtale. Aldri slettede, søppelpost eller kladder
    func posterISamtale(messageIDer: [String], konto: UUID) async -> [MailItem] {
        let nøkler = messageIDer.prefix(100).compactMap { Søketreff.messageID($0).map { "m:" + $0 } }
        guard !nøkler.isEmpty else { return [] }
        let spørsmål = nøkler.map { _ in "?" }.joined(separator: ",")
        return await items("konto=? AND rolle NOT IN ('trash','junk','drafts') AND dok IN (SELECT id FROM dok WHERE nokkel IN (\(spørsmål)))",
                           [.tekst(konto.uuidString)] + nøkler.map { .tekst($0) })
    }

    /// Alle som har sendt e-post, med antall, siste dato og navnet de oftest bruker. Navnene pakkes ut litt om gangen, så et
    /// søk aldri venter på dette
    func avsendere() async -> [(adresse: String, navn: String?, antall: Int, sist: Date)] {
        struct Rad: Sendable { var dok: Int64; var antall: Int; var flest: Int; var sist: Double }
        let rader: [String: Rad] = await les([:]) { [self] db in
            var ut: [String: Rad] = [:]
            // h.id hører til raden med max(dato)
            spør(db, "SELECT fra, count(*), max(dato), id FROM hode GROUP BY fra") { s in
                guard let adresse = Self.tekst(s, 0).split(separator: " ").last.map(String.init), adresse.contains("@") else { return }
                let n = Int(sqlite3_column_int64(s, 1)), sist = sqlite3_column_double(s, 2), dok = sqlite3_column_int64(s, 3)
                guard var r = ut[adresse] else { ut[adresse] = Rad(dok: dok, antall: n, flest: n, sist: sist); return }
                if n > r.flest { r.flest = n; r.dok = dok }
                r.antall += n
                r.sist = max(r.sist, sist)
                ut[adresse] = r
            }
            return ut
        }
        var ut: [(adresse: String, navn: String?, antall: Int, sist: Date)] = []
        let alle = Array(rader)
        for start in stride(from: 0, to: alle.count, by: 50) {
            let bit = Array(alle[start..<min(start + 50, alle.count)])
            ut += await les([]) { [self] db in
                bit.map { adresse, r in
                    var sender: EmailAddress?
                    spør(db, "SELECT info FROM epost WHERE dok=? LIMIT 1", [.tall(r.dok)]) { s in
                        sender = Self.pakkUt(Self.data(s, 0), sett: true, festet: false)?.sender
                    }
                    return (adresse: sender?.address ?? adresse, navn: sender.flatMap { NameBook.headerName($0) },
                            antall: r.antall, sist: Date(timeIntervalSince1970: r.sist))
                }
            }
        }
        return ut
    }

    func poster(fra adresse: String) async -> [MailItem] {
        await items("fra=? ORDER BY dato DESC LIMIT 3000", [.tekst(adresse.lowercased())])
    }

    /// De nyeste e-postene i en konto (uten kladder), én per e-post
    func nyeste(konto: UUID, høyst: Int) async -> [MailItem] {
        let alle = await items("konto=? AND rolle<>'drafts' ORDER BY dato DESC LIMIT ?", [.tekst(konto.uuidString), .tall(Int64(høyst * 2))])
        var sett = Set<String>()
        return Array(alle.filter { sett.insert(Søketreff.nøkkel($0)).inserted }.prefix(høyst))
    }

    /// De av e-postene som mangler tekst i indeksen
    func utenTekst(_ alle: [MailItem]) async -> [MailItem] {
        await les([]) { [self] db in
            alle.filter { heltall(db, "SELECT tekst FROM dok WHERE nokkel=?", [.tekst(Søketreff.nøkkel($0))]) == 0 }
        }
    }

    /// Hvilke av e-postene som har et av ordene de ikke skal ha, og hvilke som mangler tekst i indeksen
    func medUtelatte(_ spørring: MailSearchQuery, _ items: [MailItem]) async -> (har: Set<String>, ukjent: Set<String>) {
        let ledd = spørring.utenOrd.map { "\"" + Søketekst.normaliser($0).replacingOccurrences(of: "\"", with: " ") + "\"*" }
        guard !ledd.isEmpty, !items.isEmpty else { return ([], []) }
        let fts = ledd.joined(separator: " OR ")
        return await les(([], Set(items.map(\.id)))) { [self] db in
            var har = Set<String>(), ukjent = Set<String>()
            for i in items {
                let dok = heltall(db, "SELECT id FROM dok WHERE nokkel=?", [.tekst(Søketreff.nøkkel(i))])
                guard dok > 0 else { ukjent.insert(i.id); continue }
                if heltall(db, "SELECT count(*) FROM sok WHERE sok MATCH ? AND rowid=?", [.tekst(fts), .tall(Int64(dok))]) > 0 {
                    har.insert(i.id)
                } else if heltall(db, "SELECT tekst FROM dok WHERE id=?", [.tall(Int64(dok))]) == 0 { ukjent.insert(i.id) }
            }
            return (har, ukjent)
        }
    }

    /// E-postene i mappa der teksten er lagt inn: der vet indeksen alt om hva som passer
    func medTekst(konto: UUID, mappe: String) async -> Set<UInt32> {
        await les([]) { [self] db in
            var ut = Set<UInt32>()
            spør(db, "SELECT p.uid FROM epost p JOIN dok d ON d.id=p.dok WHERE p.konto=? AND p.mappe=? AND d.tekst<>0",
                 [.tekst(konto.uuidString), .tekst(mappe)]) { ut.insert(UInt32(clamping: sqlite3_column_int64($0, 0))) }
            return ut
        }
    }

    /// Er alt lagt inn: hver mappe gått gjennom, og teksten hentet (S25)
    func ferdig() async -> Bool {
        await les(false) { [self] db in
            heltall(db, "SELECT count(*) FROM mappe") > 0
                && heltall(db, "SELECT count(*) FROM mappe WHERE full=0 AND mappe<>'INBOX'") == 0
                && heltall(db, "SELECT count(*) FROM (SELECT 1 FROM dok WHERE tekst=0 LIMIT 1)") == 0
        }
    }

    /// Egne mapper som er slettet eller har fått nytt navn på serveren, tas ut av søket
    func beholdEgne(konto: UUID, mapper: [String]) async {
        await skriv { [self] db in
            let k = Verdi.tekst(konto.uuidString)
            var har: [String] = []
            spør(db, "SELECT DISTINCT mappe FROM epost WHERE konto=? AND rolle=?", [k, .tekst(Self.egenRolle)]) { har.append(Self.tekst($0, 0)) }
            let bort = Set(har).subtracting(mapper)
            guard !bort.isEmpty else { return }
            for m in bort {
                spør(db, "DELETE FROM epost WHERE konto=? AND mappe=?", [k, .tekst(m)])
                spør(db, "DELETE FROM mappe WHERE konto=? AND mappe=?", [k, .tekst(m)])
            }
            ryddForeldreløse(db)
        }
    }

    /// Hvilke av e-postene som har ordene i emne, navn, filnavn eller brødtekst, og hvilke som mangler tekst i indeksen
    func iTeksten(_ spørring: MailSearchQuery, _ items: [MailItem]) async -> (treff: Set<String>, ukjent: Set<String>) {
        let ledd = (spørring.words + spørring.phrases).map { "\"" + Søketekst.normaliser($0).replacingOccurrences(of: "\"", with: " ") + "\"*" }
        guard !ledd.isEmpty else { return ([], []) }
        let fts = ledd.joined(separator: " AND ")
        return await les(([], Set(items.map(\.id)))) { [self] db in
            var treff = Set<String>(), ukjent = Set<String>()
            for i in items {
                let dok = heltall(db, "SELECT id FROM dok WHERE nokkel=?", [.tekst(Søketreff.nøkkel(i))])
                guard dok > 0 else { ukjent.insert(i.id); continue }
                if heltall(db, "SELECT count(*) FROM sok WHERE sok MATCH ? AND rowid=?", [.tekst(fts), .tall(Int64(dok))]) > 0 {
                    treff.insert(i.id)
                } else if heltall(db, "SELECT tekst FROM dok WHERE id=?", [.tall(Int64(dok))]) == 0 { ukjent.insert(i.id) }
            }
            return (treff, ukjent)
        }
    }

    /// Antall e-poster, og hvor mange av dem som har teksten med
    func antall() async -> (alle: Int, medTekst: Int) {
        await les((0, 0)) { [self] db in
            (max(0, heltall(db, "SELECT count(*) FROM dok")), max(0, heltall(db, "SELECT count(*) FROM dok WHERE tekst<>0")))
        }
    }

    /// Plassen indeksen tar
    var byte: Int64 {
        ["", "-wal"].reduce(0) { sum, e in
            sum + (((try? FileManager.default.attributesOfItem(atPath: fil.path + e))?[.size] as? NSNumber)?.int64Value ?? 0)
        }
    }

    // MARK: Den gamle indeksen

    /// Flytter det som lå i de gamle JSON-filene (overskrifter siste år og tekst fra 30 dager/1000 e-poster) over,
    /// så søket er minst like godt fra første sekund. Filene slettes etterpå.
    func flyttGamle(fra støtte: URL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]) async {
        struct GammelPost: Decodable { var item: MailItem; var role: String }
        struct GammelFil: Decodable { var entries: [GammelPost] }
        struct GammelTekst: Decodable { var t: String }
        let hoder = støtte.appendingPathComponent("brev-sokeindeks.json"), tekst = støtte.appendingPathComponent("brev-tekstindeks.json")
        let fm = FileManager.default
        if let d = try? Data(contentsOf: hoder), let f = try? JSONDecoder().decode(GammelFil.self, from: d) {
            var tekster: [String: GammelTekst] = [:]
            if let d = try? Data(contentsOf: tekst) { tekster = (try? JSONDecoder().decode([String: GammelTekst].self, from: d)) ?? [:] }
            for start in stride(from: 0, to: f.entries.count, by: 200) {
                let bit = f.entries[start..<min(start + 200, f.entries.count)]
                await leggTil(bit.map { Post(item: $0.item, rolle: $0.role) })
                await settTekst(bit.compactMap { p in
                    guard let mid = p.item.info.messageId?.description, let t = tekster["m:" + mid]?.t, !t.isEmpty else { return nil }
                    return (p.item, t)
                })
            }
        }
        for u in [hoder, tekst] where fm.fileExists(atPath: u.path) { try? fm.removeItem(at: u) }
    }
}
