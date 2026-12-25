import Foundation
import Contacts

/// Adresseforslag når du skriver i Til/Kopi (som Spark): kontakter på telefonen, Google-kontaktene
/// (inkl. «Andre kontakter» – folk du har skrevet med) og alle avsendere/mottakere i e-posten.
@MainActor
final class ContactDirectory: ObservableObject {
    struct Contact: Codable, Hashable, Sendable {
        var name: String
        var address: String
    }

    static let shared = ContactDirectory()

    /// Fra telefonen og Google (lagres på disk så forslagene er klare med en gang)
    @Published var stored: [Contact] = [] { didSet { storedOppslagLager = nil } }
    /// Adresse (små bokstaver) → navnet på den første kontakten med adressen. Før lette `navn(for:)` og
    /// `harSkrevetMed` gjennom alle kontaktene med lowercased() per kontakt – for hver adresseboble, hver gang
    /// Til-feltet ble tegnet (yt-brev-20)
    private var storedOppslagLager: [String: String]?
    var storedOppslag: [String: String] {
        if let ferdig = storedOppslagLager { return ferdig }
        let ny = Dictionary(stored.map { ($0.address.lowercased(), $0.name) }, uniquingKeysWith: { første, _ in første })
        storedOppslagLager = ny
        return ny
    }
    @Published var googleNeedsSignIn: [UUID] = []
    private var loadedAt: Date?

    nonisolated private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("brev-kontakter.json")
    }

    init() {
        if let data = try? Data(contentsOf: Self.fileURL),
           let list = try? JSONDecoder().decode([Contact].self, from: data) {
            stored = list
        }
    }

    /// Henter kontaktene på nytt (høyst hver 6. time, eller når du ber om det)
    func refresh(accounts: [Account], force: Bool = false) async {
        if !force, let loadedAt, Date().timeIntervalSince(loadedAt) < 6 * 3600 { return }
        loadedAt = Date()
        var all: [Contact] = await Self.phoneContacts()
        var needsSignIn: [UUID] = []
        var noeFeilet = false
        for account in accounts where account.usesGoogleLogin {
            switch await Self.googleContacts(account.id) {
            case .success(let list): all += list
            case .failure(let feil):
                noeFeilet = true
                // Dårlig nett er ikke «logg inn på nytt» (gj-b06-04)
                if !(feil is URLError) { needsSignIn.append(account.id) }
            }
        }
        googleNeedsSignIn = needsSignIn
        if noeFeilet {
            // Feilet Google-hentingen, beholdes kontaktene fra forrige gang, og det prøves igjen neste gang
            // i stedet for om 6 timer (før forsvant Google-kontaktene fra forslagene, gj-b06-04)
            all += stored
            loadedAt = nil
        }
        var seen = Set<String>()
        let unique = all.filter { seen.insert($0.address.lowercased()).inserted }
        guard !unique.isEmpty else { return }
        stored = unique
        if let data = try? JSONEncoder().encode(unique) {
            try? data.write(to: Self.fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    private var forrigeSøk: (needle: String, treff: Set<String>, grunnlag: Int)?

    /// Forslag for det siste ordet i feltet. Folk du ofte har e-post med kommer først.
    func suggestions(for fieldText: String, history: [(name: String, address: String)], exclude: Set<String>,
                     limit: Int = 8) -> [Contact] {
        let needle = Self.lastToken(fieldText).lowercased()
        guard !needle.isEmpty else { return [] }

        // Skriver du videre på samme ord, letes det bare blant forrige treff – ikke hele kontaktlista per
        // tastetrykk (gk-brev-1-12). Navnene leses fra minnet (NameBook er bufret).
        let grunnlag = history.count &* 31 &+ stored.count
        let fraForrige: Set<String>? = forrigeSøk.flatMap { needle.hasPrefix($0.needle) && $0.grunnlag == grunnlag
            && !needle.contains(where: { "@._-+".contains($0) }) ? $0.treff : nil }
        var treff = Set<String>()
        var score: [String: (contact: Contact, points: Int)] = [:]
        func add(_ name: String, _ address: String, points: Int) {
            let key = address.lowercased()
            if let fraForrige, !fraForrige.contains(key) { return }
            guard key.contains("@") else { return }
            // Ditt eget navn på adressen går foran (Tor 5.12.2026)
            let clean = NameBook.name(for: key) ?? name.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            guard Self.matches(needle, name: clean, address: key) else { return }
            treff.insert(key)
            guard !exclude.contains(key) else { return }
            if var existing = score[key] {
                existing.points += points
                if existing.contact.name.isEmpty || existing.contact.name.lowercased() == key { existing.contact.name = clean }
                score[key] = existing
            } else {
                score[key] = (Contact(name: clean.lowercased() == key ? "" : clean, address: address), points)
            }
        }
        for person in history { add(person.name, person.address, points: 3) }
        for contact in stored { add(contact.name, contact.address, points: 1) }
        forrigeSøk = (needle, treff, grunnlag)
        // Folk du selv har skrevet til, kommer alltid først (Tor 15.12.2026: en kontakt ble ikke foreslått,
        // mens avsendere fra søppelpost ble det)
        lastKjente()
        for (key, var verdi) in score {
            if let k = kjente[key], k.points >= 5 { verdi.points += 100 + k.points; score[key] = verdi }
        }

        return score.values
            .sorted {
                if $0.points != $1.points { return $0.points > $1.points }
                return $0.contact.name.localizedCaseInsensitiveCompare($1.contact.name) == .orderedAscending
            }
            .prefix(limit)
            .map(\.contact)
    }

    /// Treff på starten av et ord i navnet, eller hvor som helst i adressen («sty» → styret@…)
    /// I adressen bare på starten av en del (oresta_… og styret@… treffer, men ikke «rukoresto» midt i et ord).
    private static func matches(_ needle: String, name: String, address: String) -> Bool {
        if address.hasPrefix(needle) { return true }
        let deler = address.split(whereSeparator: { "._-@+".contains($0) })
        if deler.contains(where: { $0.hasPrefix(needle) }) { return true }
        // Også bindestrek, understrek og pluss: «nlf-o» skal treffe domenet (feiljakt 2026-12-16)
        if needle.contains(where: { "@._-+".contains($0) }), address.contains(needle) { return true }
        let lower = name.lowercased()
        if lower.hasPrefix(needle) { return true }
        return lower.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "." }).contains { $0.hasPrefix(needle) }
    }

    /// Det som skrives nå: teksten etter siste komma/semikolon
    static func lastToken(_ text: String) -> String {
        let parts = text.split(separator: ",", omittingEmptySubsequences: false)
            .flatMap { $0.split(separator: ";", omittingEmptySubsequences: false) }
        return (parts.last.map(String.init) ?? "").trimmingCharacters(in: .whitespaces)
    }

    /// Bytter ut det som skrives nå med den valgte adressen
    static func complete(_ text: String, with contact: Contact) -> String {
        // Samme skilletegn som lastToken (komma og semikolon), ellers forsvant adressen før «;» (feiljakt b06-08)
        var parts = text.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "," || $0 == ";" }).map(String.init)
        if !parts.isEmpty { parts.removeLast() }
        let kept = parts.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (kept + [contact.address]).joined(separator: ", ") + ", "
    }

    // MARK: Folk du har hatt e-post med (huskes mellom gangene)

    /// Alle du har fått e-post fra, sendt til eller sett på kopi, med poeng (sendt til teller mest).
    /// Tor 2.12.2026: mottakere i en tråd fra kasserer-kontoen ble ikke foreslått neste gang,
    /// fordi forslagene bare kom fra e-posten som tilfeldigvis var lastet.
    @Published var kjente: [String: Kjent] = [:] { didSet { kjenteListeLager = nil } }
    /// `kjenteListe` sortert én gang per endring, ikke ved hvert kall (yt-brev-20)
    private var kjenteListeLager: [(name: String, address: String)]?
    struct Kjent: Codable, Sendable { var name: String; var address: String; var points: Int }
    private var lagreKjente: Task<Void, Never>?

    nonisolated private static var kjenteURL: URL {
        fileURL.deletingLastPathComponent().appendingPathComponent("brev-kjente.json")
    }

    private func lastKjente() {
        guard kjente.isEmpty, let data = try? Data(contentsOf: Self.kjenteURL),
              let liste = try? JSONDecoder().decode([Kjent].self, from: data) else { return }
        kjente = Dictionary(liste.map { ($0.address.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
    }

    /// Husker folk fra e-post. `poeng` 1 for avsendere/kopi, høyere for folk du selv har skrevet til.
    func husk(_ folk: [(name: String, address: String, points: Int)]) {
        lastKjente()
        var endret = false
        // I en kopi, og satt én gang til slutt: før ble @Published `kjente` skrevet én gang per person (også uten
        // endring), og hvert Til/Kopi/Bcc-felt fikk like mange varsler om å tegne seg på nytt (yt-brev-20)
        var kopi = kjente
        for f in folk {
            let key = f.address.lowercased()
            guard key.contains("@") else { continue }
            let navn = f.name.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
            if var k = kopi[key] {
                var denne = false
                if k.points < f.points { k.points = f.points; denne = true }
                if (k.name.isEmpty || k.name.lowercased() == key), !navn.isEmpty, navn.lowercased() != key { k.name = navn; denne = true }
                if denne { kopi[key] = k; endret = true }
            } else {
                kopi[key] = Kjent(name: navn.lowercased() == key ? "" : navn, address: f.address, points: f.points)
                endret = true
            }
        }
        guard endret else { return }
        kjente = kopi
        lagreKjente?.cancel()
        let liste = Array(kjente.values)
        lagreKjente = Task.detached(priority: .utility) {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled, let data = try? JSONEncoder().encode(liste) else { return }
            try? data.write(to: Self.kjenteURL, options: .atomic)
        }
    }

    /// Avsendere i Søppelpost glemmes, med mindre du selv har skrevet til dem (Tor 15.12.2026)
    func glemSpam(_ adresser: Set<String>) {
        lastKjente()
        let før = kjente.count
        kjente = kjente.filter { key, k in k.points >= 5 || !adresser.contains(key) }
        guard kjente.count != før else { return }
        let liste = Array(kjente.values)
        lagreKjente?.cancel()
        lagreKjente = Task.detached(priority: .utility) {
            guard let data = try? JSONEncoder().encode(liste) else { return }
            try? data.write(to: Self.kjenteURL, options: .atomic)
        }
    }

    /// Folk du har hatt e-post med, til forslagene
    var kjenteListe: [(name: String, address: String)] {
        lastKjente()
        if let ferdig = kjenteListeLager { return ferdig }
        let ny = kjente.values.sorted { $0.points > $1.points }.map { (name: $0.name, address: $0.address) }
        kjenteListeLager = ny
        return ny
    }

    /// De samme med poengene, til kontaktforslagene i søket
    var kjenteMedPoeng: [Kjent] {
        lastKjente()
        return Array(kjente.values)
    }

    /// Adressene (små bokstaver) `harSkrevetMed` svarer ja på – til utregninger utenfor hovedtråden (yt-brev-14)
    func skrevetMedAdresser() -> Set<String> {
        lastKjente()
        var ut = Set(storedOppslag.keys)
        for (nøkkel, k) in kjente where k.points >= 5 { ut.insert(nøkkel) }
        return ut
    }

    /// Har du skrevet med denne adressen? Kontakter (telefon og Google, med «Andre kontakter»)
    /// eller noen du selv har sendt e-post til. Brukes til «Hent bilder på forhånd» (Tor 12.12.2026).
    func harSkrevetMed(_ adresse: String) -> Bool {
        let nøkkel = adresse.lowercased()
        guard nøkkel.contains("@") else { return false }
        lastKjente()
        if let k = kjente[nøkkel], k.points >= 5 { return true }
        return storedOppslag[nøkkel] != nil
    }

    /// Lagt i Kontakter fra Brev: med i forslagene med en gang
    func lagtTilKontakter(_ c: Contact) {
        guard !stored.contains(where: { $0.address.lowercased() == c.address.lowercased() }) else { return }
        stored.append(c)
        if let data = try? JSONEncoder().encode(stored) { try? data.write(to: Self.fileURL, options: .atomic) }
    }

    /// Nytt navn lagt i Kontakter/Google fra Brev: forslagene viser det med en gang (Tor 5.12.2026)
    func oppdaterNavn(_ navn: String, for adresse: String) {
        let nøkkel = adresse.lowercased()
        var funnet = false
        for i in stored.indices where stored[i].address.lowercased() == nøkkel {
            stored[i].name = navn
            funnet = true
        }
        if !funnet { stored.append(Contact(name: navn, address: adresse)) }
        if let data = try? JSONEncoder().encode(stored) { try? data.write(to: Self.fileURL, options: .atomic) }
        lastKjente()
        if var k = kjente[nøkkel] { k.name = navn; kjente[nøkkel] = k }
    }

    // MARK: Telefonens kontakter

    nonisolated private static func phoneContacts() async -> [Contact] {
        #if DEBUG
        if Skjermtest.på { return [] }
        #endif
        // Også på Mac (Tor 2.12.2026: Mac-appen foreslo ikke folk fra Kontakter)
        let store = CNContactStore()
        let status = CNContactStore.authorizationStatus(for: .contacts)
        if status == .notDetermined {
            guard (try? await store.requestAccess(for: .contacts)) == true else { return [] }
        } else if !Kontakter.harTilgang(status) {
            return []
        }
        return await Task.detached(priority: .utility) {
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey,
                        CNContactEmailAddressesKey] as [CNKeyDescriptor]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var list: [Contact] = []
            try? store.enumerateContacts(with: request) { contact, _ in
                let full = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                let name = full.isEmpty ? contact.organizationName : full
                for email in contact.emailAddresses {
                    list.append(Contact(name: name, address: email.value as String))
                }
            }
            return list
        }.value
    }

    // MARK: Google-kontakter (People API)

    private struct PeopleResponse: Decodable {
        struct Person: Decodable {
            struct Name: Decodable { let displayName: String? }
            struct Email: Decodable { let value: String? }
            let names: [Name]?
            let emailAddresses: [Email]?
        }
        let connections: [Person]?
        let otherContacts: [Person]?
        let nextPageToken: String?
    }

    private enum GoogleContactsError: Error { case noAccess }

    /// Kontakter + «Andre kontakter» (alle du har sendt e-post til fra Gmail)
    nonisolated private static func googleContacts(_ accountID: UUID) async -> Result<[Contact], Error> {
        do {
            let token = try await GoogleAuth.shared.accessToken(for: accountID)
            var list: [Contact] = []
            list += try await peoplePages(token: token, path: "people/me/connections",
                                          fields: [URLQueryItem(name: "personFields", value: "names,emailAddresses")])
            list += try await peoplePages(token: token, path: "otherContacts",
                                          fields: [URLQueryItem(name: "readMask", value: "names,emailAddresses")])
            return .success(list)
        } catch {
            return .failure(error)
        }
    }

    nonisolated private static func peoplePages(token: String, path: String, fields: [URLQueryItem]) async throws -> [Contact] {
        var list: [Contact] = []
        var pageToken: String?
        for _ in 0..<10 {
            var components = URLComponents(string: "https://people.googleapis.com/v1/" + path)!
            components.queryItems = fields + [URLQueryItem(name: "pageSize", value: "1000")]
                + (pageToken.map { [URLQueryItem(name: "pageToken", value: $0)] } ?? [])
            var request = URLRequest(url: components.url!)
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw GoogleContactsError.noAccess }
            let page = try JSONDecoder().decode(PeopleResponse.self, from: data)
            for person in (page.connections ?? []) + (page.otherContacts ?? []) {
                let name = person.names?.first?.displayName ?? ""
                for email in person.emailAddresses ?? [] {
                    if let value = email.value { list.append(Contact(name: name, address: value)) }
                }
            }
            pageToken = page.nextPageToken
            if pageToken == nil { break }
        }
        return list
    }
}
