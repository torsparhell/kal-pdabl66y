import Foundation
import Felles
import AVFoundation
import Speech
import Observation
import Security

// MARK: - Opptak og referat i Møter (2.12.2026, Tor: «slå sammen Referat inn i Møter»)
//
// Et opptak lagres i tabellen referat_sessions i samme format som Referat-appen og Møter-artefakten i Claude:
// segments (tekst med tidspunkt), notes (notater, spørsmål, «SAK …» og «TALER: …»-merker), summary, og i tillegg
// mote_id (møtet opptaket hører til) og talere (navnene Tor har lagt inn). Lyden tas opp i biter på 30 sekunder
// og gjøres om til tekst av taletjenesten Tor har valgt (Apple på enheten, Gemini eller OpenAI).

struct OpptakBit: Codable, Hashable, Identifiable {
    var id: String
    var t: Double
    var text: String
    var status: String?
    /// Taletjenesten som gjorde lyden om til tekst (Tor 10.12.2026: vis tydelig hvor det ble transkribert)
    var kilde: String? = nil
}

struct OpptakNotat: Codable, Hashable, Identifiable {
    var id: String
    var t: Double
    var text: String
    var kind: String          // "note" eller "q" (som i Referat)
    var answer: String?

    var erTaler: Bool { text.hasPrefix("TALER: ") }
    var erSak: Bool { text.hasPrefix("SAK ") }
}

struct OpptakOppgave: Codable, Hashable { var who: String?; var what: String; var due: String? }
struct OpptakQA: Codable, Hashable { var q: String; var a: String? }

struct OpptakReferat: Codable, Hashable {
    var title: String?
    var type: String?
    var summary: String?
    var keyPoints: [String]?
    var decisions: [String]?
    var tasks: [OpptakOppgave]?
    var qa: [OpptakQA]?
    var notes: [String]?
    var open: [String]?

    /// Første avsnitt av referatet, uten overskriften «KORT SAMMENDRAG»
    var kortSammendrag: String? {
        guard let s = summary else { return nil }
        let avsnitt = s.components(separatedBy: "\n\n").map { a in
            a.split(separator: "\n").filter { l in l.rangeOfCharacter(from: .lowercaseLetters) != nil }.joined(separator: " ")
        }
        return avsnitt.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }

    /// Hele referatet som lesbar tekst (Referat-appen lagrer det i deler, Møter og artefakten som én tekst)
    var somTekst: String {
        var d: [String] = []
        if let s = summary, !s.isEmpty { d.append(s) }
        func liste(_ navn: String, _ a: [String]?) { if let a, !a.isEmpty { d.append(navn + "\n" + a.map { "– " + $0 }.joined(separator: "\n")) } }
        liste("HOVEDPUNKTER", keyPoints); liste("BESLUTNINGER", decisions)
        liste("OPPGAVER", tasks?.map { [$0.who, $0.what, $0.due].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " – ") })
        liste("UAVKLART", open)
        return d.joined(separator: "\n\n")
    }

    /// Referatet delt opp etter overskriftene (KORT SAMMENDRAG, HOVEDPUNKTER, BESLUTNINGER …) for «Det som ble sagt»
    /// (Tor 16.12.2026: hele referatet på møtesiden, lesbart med overskrifter). Deler med bare «Ingen …» tas bort.
    var deler: [ReferatDel] {
        var ut: [ReferatDel] = []
        var tittel = ""
        var linjer: [ReferatLinje] = []
        func lukk() {
            let ekte = linjer.filter { !$0.tekst.isEmpty }
            let tom = ekte.isEmpty || ekte.allSatisfy { $0.tekst.lowercased().hasPrefix("ingen") }
            if !tom { ut.append(ReferatDel(tittel: tittel, linjer: ekte)) }
            linjer = []
        }
        for r in somTekst.components(separatedBy: "\n") {
            var l = r.trimmingCharacters(in: .whitespaces)
            l = l.replacingOccurrences(of: "**", with: "").trimmingCharacters(in: CharacterSet(charactersIn: "# "))
            if l.isEmpty { continue }
            // Overskrift: bare store bokstaver (minst tre), som «UAVKLART / TIL NESTE MØTE»
            if l.rangeOfCharacter(from: .lowercaseLetters) == nil, l.filter(\.isLetter).count >= 3 {
                lukk(); tittel = l.trimmingCharacters(in: CharacterSet(charactersIn: ":")); continue
            }
            if let f = l.first, "–-•*".contains(f) {
                linjer.append(ReferatLinje(tekst: String(l.dropFirst()).trimmingCharacters(in: .whitespaces), punkt: true))
            } else {
                linjer.append(ReferatLinje(tekst: l, punkt: false))
            }
        }
        lukk()
        return ut
    }
}

struct ReferatLinje: Hashable { var tekst: String; var punkt: Bool }
struct ReferatDel: Hashable {
    var tittel: String
    var linjer: [ReferatLinje]
    var erSammendrag: Bool { tittel.isEmpty || tittel.hasPrefix("KORT SAMMENDRAG") }
    /// Overskriften uten forklaringen i parentes: «HOVEDPUNKTER (punktliste …)» → «HOVEDPUNKTER»
    var visTittel: String {
        tittel.replacingOccurrences(of: #"\s*\(.*\)$"#, with: "", options: .regularExpression)
    }
}

struct Opptak: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString.lowercased()
    var title: String = ""
    var created: String = ISO8601DateFormatter().string(from: Date())
    var dur: Double = 0
    var segments: [OpptakBit] = []
    var notes: [OpptakNotat] = []
    var summary: OpptakReferat?
    var updated: Double?
    var mote_id: String?
    /// Saken opptaket ble tatt opp under (2.12.2026: vises rett under saken i sakslista)
    var sak_id: String?
    /// «Claude følger med»: sjekker det som sies mot Tors arkiv og legger lapper i opptaket (2.12.2026)
    var vakt: Bool?
    var talere: [String]?
    var kilde: String?

    init() {}

    // Tåler felt vi ikke kjenner, eller som mangler (Referat-appen og artefakten skriver samme tabell)
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        created = (try? c.decodeIfPresent(String.self, forKey: .created)) ?? ISO8601DateFormatter().string(from: Date())
        dur = (try? c.decodeIfPresent(Double.self, forKey: .dur)) ?? 0
        segments = (try? c.decodeIfPresent([OpptakBit].self, forKey: .segments)) ?? []
        notes = (try? c.decodeIfPresent([OpptakNotat].self, forKey: .notes)) ?? []
        summary = try? c.decodeIfPresent(OpptakReferat.self, forKey: .summary)
        updated = try? c.decodeIfPresent(Double.self, forKey: .updated)
        mote_id = try? c.decodeIfPresent(String.self, forKey: .mote_id)
        sak_id = try? c.decodeIfPresent(String.self, forKey: .sak_id)
        vakt = try? c.decodeIfPresent(Bool.self, forKey: .vakt)
        talere = try? c.decodeIfPresent([String].self, forKey: .talere)
        kilde = try? c.decodeIfPresent(String.self, forKey: .kilde)
    }

    var dato: Date { Dato.les(created) ?? Date() }

    /// Hører opptaket til saken? Satt direkte, eller merket med «Vi er her» under opptaket.
    func gjelder(_ sak: Sak) -> Bool {
        if sak_id == sak.id { return true }
        // Sak uten nummer merkes «SAK <tittel>» av «Vi er her» – før ble opptaket aldri vist under saken
        guard let nr = sak.nr, !nr.isEmpty else { return notes.contains { $0.erSak && $0.text == "SAK " + sak.tittel } }
        return notes.contains { $0.erSak && $0.text.hasPrefix("SAK \(nr): ") }
    }
    /// Opptaket er knyttet til minst én sak i lista
    func gjelderEn(av saker: [Sak]) -> Bool { saker.contains { gjelder($0) } }

    var harInnhold: Bool { !segments.isEmpty || !notes.isEmpty }

    /// Alt i tidsrekkefølge: tekstbiter og notater/merker
    var linjer: [OpptakLinje] {
        (segments.filter { !$0.text.isEmpty && $0.status != "fail" }.map { OpptakLinje(id: $0.id, t: $0.t, tekst: $0.text, art: .tale, kilde: $0.kilde) }
         + notes.map { n in
            if n.erTaler { return OpptakLinje(id: n.id, t: n.t, tekst: String(n.text.dropFirst(7)), art: .taler) }
            if n.erSak { return OpptakLinje(id: n.id, t: n.t, tekst: n.text, art: .sak) }
            if n.kind == "vakt" { return OpptakLinje(id: n.id, t: n.t, tekst: n.text, art: .vakt) }
            return OpptakLinje(id: n.id, t: n.t, tekst: n.text, art: n.kind == "q" ? .sporsmal : .notat)
         })
        .sorted { $0.t == $1.t ? $0.art.rekke < $1.art.rekke : $0.t < $1.t }
    }

    /// Teksten slik KI-en får den til referatet
    var tekstForReferat: String {
        linjer.filter { $0.art != .vakt }.map { l in
            let tid = Opptak.tid(l.t)
            switch l.art {
            case .tale: return "[\(tid)] \(l.tekst)"
            case .taler: return "[\(tid)] (Nå snakker: \(l.tekst))"
            case .sak: return "[\(tid)] --- \(l.tekst) ---"
            case .notat: return "[\(tid)] NOTAT: \(l.tekst)"
            case .sporsmal: return "[\(tid)] SPØRSMÅL: \(l.tekst)"
            case .vakt: return ""
            }
        }.joined(separator: "\n")
    }

    static func tid(_ s: Double) -> String { String(format: "%02d:%02d", Int(s) / 60, Int(s) % 60) }
}

struct OpptakLinje: Identifiable, Hashable {
    enum Art: Hashable { case taler, sak, tale, notat, sporsmal, vakt
        var rekke: Int {
            switch self {
            case .sak: return 0
            case .taler: return 1
            case .tale: return 2
            case .notat: return 3
            case .sporsmal: return 4
            case .vakt: return 5
            }
        }
    }
    let id: String; let t: Double; let tekst: String; let art: Art
    var kilde: String? = nil
}

// MARK: - Taletjenester

enum Taletjeneste: String, CaseIterable, Identifiable {
    case apple, gemini, openai
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .apple: "Apple (på enheten, gratis)"
        case .gemini: "Gemini"
        case .openai: "OpenAI (Whisper)"
        }
    }
    /// Kort navn på merket ved hver tekstbit
    var kort: String {
        switch self {
        case .apple: "Apple"
        case .gemini: "Gemini"
        case .openai: "OpenAI"
        }
    }
    static var valgt: Taletjeneste {
        get { Taletjeneste(rawValue: UserDefaults.standard.string(forKey: "taletjeneste") ?? "") ?? .gemini }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "taletjeneste") }
    }
}

struct TaleFeil: LocalizedError {
    let melding: String
    /// Tjenesten er opptatt eller nede (408/429/5xx, ikke svar): biten skal vente, ikke telles som ødelagt
    var midlertidig = false
    /// HTTP-status fra Gemini/Supabase (0 = ukjent). 408 = rakk ikke svare innen fristen
    var kode = 0
    var errorDescription: String? { melding }
}

/// Nøkler Tor selv legger inn (OpenAI). Ligger bare i nøkkelringen på enheten.
enum Nokkel {
    private static func base(_ navn: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.mote.nokkel", kSecAttrAccount as String: navn]
    }
    static func hent(_ navn: String) -> String {
        var q = base(navn); q[kSecReturnData as String] = true
        var r: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data else { return "" }
        return String(data: d, encoding: .utf8) ?? ""
    }
    static func lagre(_ navn: String, _ verdi: String) {
        SecItemDelete(base(navn) as CFDictionary)
        guard !verdi.isEmpty else { return }
        var q = base(navn); q[kSecValueData as String] = Data(verdi.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

enum Tale {
    /// `kontekst`: møtet, sakene, navnene og det som ble sagt rett før (Tor 10.12.2026: Whisper bommet på navn og ord
    /// og fagord som «sporjustering»). Gis til Gemini og OpenAI, så de skriver navn og fagord riktig.
    @MainActor static func gjorOmTilTekst(_ fil: URL, tjeneste: Taletjeneste, kontekst: String = "") async throws -> String {
        switch tjeneste {
        case .apple: return try await apple(fil)
        case .gemini: return try await gemini(fil, kontekst: kontekst)
        case .openai: return try await openai(fil, kontekst: kontekst)
        }
    }

    // Apple: talegjenkjenning på enheten (norsk bokmål). Gratis og uten nett når enheten støtter det.
    @MainActor private static func apple(_ fil: URL) async throws -> String {
        let status: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { k in
            SFSpeechRecognizer.requestAuthorization { k.resume(returning: $0) }
        }
        guard status == .authorized else { throw TaleFeil(melding: "Talegjenkjenning er ikke tillatt. Slå den på i Innstillinger.") }
        guard let r = SFSpeechRecognizer(locale: Locale(identifier: "nb-NO")), r.isAvailable else {
            throw TaleFeil(melding: "Apples talegjenkjenning for norsk er ikke tilgjengelig nå")
        }
        let req = SFSpeechURLRecognitionRequest(url: fil)
        req.requiresOnDeviceRecognition = r.supportsOnDeviceRecognition
        req.addsPunctuation = true
        req.shouldReportPartialResults = false
        // Tidsgrense (feiljakt b29-06): kommer det aldri svar fra Apple, ble køen stående for alltid
        let engang = Engang()
        return try await withCheckedThrowingContinuation { k in
            let oppgave = r.recognitionTask(with: req) { res, err in
                if let res, res.isFinal {
                    if engang.ta() { k.resume(returning: res.bestTranscription.formattedString) }
                } else if let err, engang.ta() {
                    // «Ingen tale» er ikke en feil
                    if (err as NSError).code == 1110 { k.resume(returning: "") } else { k.resume(throwing: err) }
                }
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(60))
                guard engang.ta() else { return }
                oppgave.cancel()
                k.resume(throwing: TaleFeil(melding: "Apples talegjenkjenning svarte ikke", midlertidig: true))
            }
        }
    }

    /// Sørger for at svaret bare leveres én gang, uansett hvem som kommer først (svar eller tidsgrense)
    private final class Engang: @unchecked Sendable {
        private let laas = NSLock()
        private var brukt = false
        func ta() -> Bool {
            laas.lock(); defer { laas.unlock() }
            if brukt { return false }
            brukt = true
            return true
        }
    }

    @MainActor private static func gemini(_ fil: URL, kontekst: String = "") async throws -> String {
        let data = try Data(contentsOf: fil)
        let bakgrunn = kontekst.isEmpty ? "" : "\n\nBakgrunn (bruk den bare til å skrive navn, steder og fagord riktig, ikke skriv den ut):\n" + kontekst
        return try await geminiKall(deler: [
            ["text": "Transkriber talen i dette lydklippet på norsk. Skriv det som blir sagt så ordrett som mulig, med riktig tegnsetting. Svar kun med teksten. Er det ingen tydelig tale, svar med en tom streng. Finn aldri på tekst som ikke blir sagt." + bakgrunn],
            ["inline_data": ["mime_type": "audio/mp4", "data": data.base64EncodedString()]]
        ])
    }

    /// Gemini går via Edge-funksjonen mote-gemini (Tor 16.12.2026): nøkkelen ligger bare i Supabase, ikke på enheten.
    static func geminiKall(deler: [[String: Any]]) async throws -> String {
        struct Svar: Decodable { let tekst: String?; let feil: String?; let status: Int? }
        let body = try JSONSerialization.data(withJSONObject: ["deler": deler])
        let data: Data
        do {
            data = try await API.shared.raw("functions/v1/mote-gemini", body: body, timeout: 180)
        } catch let APIError.http(kode, melding) {
            // Norsk tekst til Tor, rå serversvar bare i loggen (gk-mote-1-01)
            let feil = APIError.http(kode, melding)
            Feillogg.logg("Opptak Gemini", "Gemini via Supabase svarte \(kode)", detaljer: ["svar": String(melding.prefix(500))])
            throw TaleFeil(melding: "Gemini (feilkode \(kode)): " + (feil.errorDescription ?? "Ukjent feil."), midlertidig: kode == 408 || kode == 429 || kode >= 500, kode: kode)
        } catch let e as URLError {
            throw TaleFeil(melding: "Gemini: " + Feiltekst.tekst(e), midlertidig: true)
        } catch APIError.notLoggedIn {
            // Utløpt innlogging: biten skal bli liggende til Tor har logget inn igjen (feiljakt 2026-12-16)
            throw TaleFeil(melding: "Logg inn igjen for å få tekst av opptaket.", midlertidig: true)
        }
        let s = try JSONDecoder().decode(Svar.self, from: data)
        if let tekst = s.tekst { return tekst }
        let status = s.status ?? 0
        if let f = s.feil { Feillogg.logg("Opptak Gemini", "Google svarte \(status)", detaljer: ["svar": String(f.prefix(500))]) }
        let midl = status == 408 || status == 429 || status >= 500
        throw TaleFeil(melding: "Gemini (feilkode \(status)): " + (midl ? "Tjenesten svarer ikke akkurat nå. Prøver igjen om litt." : "Google avviste lydbiten."), midlertidig: midl, kode: status)
    }

    // OpenAI: gpt-4o-transcribe (Whisper-familien). Nøkkelen legges inn i appen.
    @MainActor private static func openai(_ fil: URL, kontekst: String = "") async throws -> String {
        let nokkel = Nokkel.hent("openai")
        guard !nokkel.isEmpty else { throw TaleFeil(melding: "Legg inn OpenAI-nøkkelen i Innstillinger først") }
        let grense = "mote-" + UUID().uuidString
        var body = Data()
        func felt(_ navn: String, _ verdi: String) {
            body.append(Data("--\(grense)\r\nContent-Disposition: form-data; name=\"\(navn)\"\r\n\r\n\(verdi)\r\n".utf8))
        }
        felt("model", "gpt-4o-transcribe")
        felt("language", "no")
        if !kontekst.isEmpty { felt("prompt", String(kontekst.suffix(900))) }
        felt("response_format", "json")
        body.append(Data("--\(grense)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"bit.m4a\"\r\nContent-Type: audio/mp4\r\n\r\n".utf8))
        body.append(try Data(contentsOf: fil))
        body.append(Data("\r\n--\(grense)--\r\n".utf8))
        var req = URLRequest(url: URL(string: "https://api.openai.com/v1/audio/transcriptions")!)
        req.httpMethod = "POST"
        req.timeoutInterval = 180
        req.setValue("Bearer \(nokkel)", forHTTPHeaderField: "Authorization")
        req.setValue("multipart/form-data; boundary=\(grense)", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, resp) = try await URLSession.shared.data(for: req)
        let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
        let j = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard status == 200 else {
            let midl = status == 408 || status == 429 || status >= 500
            Feillogg.logg("Opptak OpenAI", "OpenAI svarte \(status)", detaljer: ["svar": ((j?["error"] as? [String: Any])?["message"] as? String) ?? ""])
            throw TaleFeil(melding: "OpenAI (feilkode \(status)): " + (status == 401 ? "Nøkkelen virker ikke. Sjekk OpenAI-nøkkelen i Innstillinger." : midl ? "Tjenesten svarer ikke akkurat nå. Prøver igjen om litt." : "OpenAI avviste lydbiten."),
                           midlertidig: midl)
        }
        return (j?["text"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Opptakene (lagring, synk og selve opptaket)

@MainActor @Observable
final class OpptakStore {
    static let shared = OpptakStore()

    var alle: [Opptak] = []
    /// Vises som banner øverst med Prøv igjen og lagres i app_feil (gk-mote-1-02) – før var det rød tekst som ikke ble logget.
    var feil: String? {
        didSet {
            guard feil != oldValue else { return }
            if let f = feil {
                Feilbanner.shared.vis(tjeneste: "Opptaket", feil: nil, melding: f, sted: "Opptak") { [weak self] in
                    self?.provIgjen()
                }
            } else if let gammel = oldValue, Feilbanner.shared.feil?.tekst.hasSuffix(gammel) == true {
                Feilbanner.shared.lukk()
            }
        }
    }
    /// Opptaket som tas opp nå (eller sist ble vist)
    var aktivt: Opptak?
    var tarOpp = false
    var sekunder: Double = 0
    var taler: String?
    var venter = 0
    var lagerReferat = false
    var tjeneste: Taletjeneste = Taletjeneste.valgt { didSet { Taletjeneste.valgt = tjeneste } }
    /// Live-tekst fra Apple mens opptaket går (Tor 10.12.2026)
    let live = LiveTale()

    @ObservationIgnored private var opptaker: AVAudioRecorder?
    @ObservationIgnored private var bitStart: Double = 0
    @ObservationIgnored private var bitFil: URL?
    @ObservationIgnored private var bitTimer: Timer?
    @ObservationIgnored private var klokke: Timer?
    @ObservationIgnored private var startTid: Date?
    @ObservationIgnored private var forTid: Double = 0
    @ObservationIgnored private var ko: [(opptak: String, t: Double, fil: URL)] = []
    @ObservationIgnored private var arbeider = false
    /// Antall mislykte forsøk per lydfil (feiljakt gj-35): en bit som stadig feiler, slipper de andre forbi
    @ObservationIgnored private var forsok: [String: Int] = [:]
    /// Ganger en bit har ventet på en opptatt taletjeneste (se arbeid())
    @ObservationIgnored private var ventetPaTjenesten: [String: Int] = [:]
    /// Minst én bit er gjort om til tekst siden oppstart – da er feilen i selve biten, ikke i nøkkel/tillatelse
    @ObservationIgnored private var enLyktes = false
    private static let koNokkel = "mote-opptak-ko"
    /// Opptak med biter som aldri ble tekst: lyden slettes ikke av ryddLyd
    private static let beholdLydNokkel = "mote-opptak-behold-lyd"
    /// Én lagring per opptak, så et annet opptak som lagres rett etter ikke avbryter denne (feiljakt gj-36)
    @ObservationIgnored private var lagreOppgaver: [String: Task<Void, Never>] = [:]
    /// Opptak som er lagret på enheten men ikke i skyen ennå; sendes på nytt ved neste hent()
    /// Opptak som ikke er i skyen ennå (Logg ut spør når noe venter, gk-mote-1-25)
    var antallUsynket: Int { usynket.count }
    func kastUsynket() { usynket = [] }

    @ObservationIgnored private var usynket = Set(UserDefaults.standard.stringArray(forKey: "mote-opptak-usynket") ?? []) {
        didSet { UserDefaults.standard.set(Array(usynket), forKey: "mote-opptak-usynket") }
    }
    static let bitLengde: TimeInterval = 30

    private static var lagerFil: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("mote-opptak.json")
    }
    static var lydmappe: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var dir = base.appendingPathComponent("mote-lyd", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var v = URLResourceValues(); v.isExcludedFromBackup = true
        try? dir.setResourceValues(v)
        return dir
    }

    private init() {
        if let d = try? Data(contentsOf: Self.lagerFil), let l = try? JSONDecoder().decode([Opptak].self, from: d) {
            alle = l
            if let s = UserDefaults.standard.object(forKey: "opptakSistEndret") as? Date, s > Date().addingTimeInterval(-7 * 86400) {
                sistEndret = s
            }
        }
        // Biter som ventet på tekst da appen ble drept, tas opp igjen (feiljakt gj-35)
        lastKo()
        // Slettet før appen ble lukket: lydfilene tas bort nå, og slettingen sendes ved neste hent() (gj-b29-09)
        for id in slettet { fjernLyd(id) }
        alle.removeAll { slettet.contains($0.id) }
        if !ko.isEmpty { Task { await self.arbeid() } }
    }

    /// Køen lagres med filnavn, ikke full sti (stien til appen endres mellom oppstarter)
    private func lagreKo() {
        UserDefaults.standard.set(ko.map { ["opptak": $0.opptak, "t": $0.t, "fil": $0.fil.lastPathComponent] as [String: Any] },
                                  forKey: Self.koNokkel)
    }

    private func lastKo() {
        let rader = UserDefaults.standard.array(forKey: Self.koNokkel) as? [[String: Any]] ?? []
        ko = rader.compactMap { r -> (opptak: String, t: Double, fil: URL)? in
            guard let id = r["opptak"] as? String, let t = r["t"] as? Double, let navn = r["fil"] as? String else { return nil }
            let fil = Self.lydmappe.appendingPathComponent(id, isDirectory: true).appendingPathComponent(navn)
            return FileManager.default.fileExists(atPath: fil.path) ? (opptak: id, t: t, fil: fil) : nil
        }
        venter = ko.count
    }

    /// Skriver alle opptakene til fila utenfor hovedtråden, og venter 1 sekund så et tastetrykk i
    /// «Navn på opptaket» ikke skriver hele fila hver gang (feiljakt b29-03). Siste kall vinner.
    @ObservationIgnored private var lokalOppgave: Task<Void, Never>?
    private func lagreLokalt(straks: Bool = true) {
        let forrige = lokalOppgave
        forrige?.cancel()
        let kopi = alle, hentetTil = sistEndret
        let fil = Self.lagerFil
        lokalOppgave = Task.detached(priority: .utility) {
            if !straks {
                try? await Task.sleep(for: .seconds(1))
                if Task.isCancelled { return }
            }
            await forrige?.value   // eldre skriving først, så en gammel kopi aldri havner sist
            guard let d = try? JSONEncoder().encode(kopi) else { return }
            do { try d.write(to: fil, options: .atomic) } catch { return }
            if let hentetTil { UserDefaults.standard.set(hentetTil, forKey: "opptakSistEndret") }
        }
    }

    func opptak(forMote id: String) -> [Opptak] { alle.filter { $0.mote_id == id }.sorted { $0.dato > $1.dato } }
    var utenMote: [Opptak] { alle.filter { $0.mote_id == nil }.sorted { $0.dato > $1.dato } }
    func erAktivt(forMote id: String?) -> Bool { tarOpp && aktivt?.mote_id == id }
    func opptak(forSak sak: Sak) -> [Opptak] { opptak(forMote: sak.mote_id).filter { $0.gjelder(sak) } }

    // MARK: Synk med referat_sessions

    private struct Rad: Decodable { let id: String; let data: Opptak?; let deleted: Bool?; let updated_at: String?; let lagret_at: String? }

    /// Siste endring hentet fra serveren. Første henting etter oppstart henter alt, deretter bare det som er
    /// endret siden (med 10 minutters slark for klokker som går feil), i sider på 200 (feiljakt b29-02).
    /// Huskes mellom oppstarter (gk-mote-1-04): før ble alle opptak med full tekst hentet på nytt ved hver oppstart.
    /// Lageret på disken har resten. Mangler lageret, eller er det over en uke siden sist, hentes alt.
    /// Huskes først når opptakene er skrevet til disken (lagreLokalt) – ellers kunne tidspunktet stå igjen uten opptakene,
    /// og de ble aldri hentet på nytt (kontroll 2026-12-22-ko-mote-5).
    @ObservationIgnored private var sistEndret: Date?
    @ObservationIgnored private var henter = false

    func hent() async {
        guard !henter else { return }
        henter = true
        defer { henter = false }
        do {
            // Etter lagret_at (når serveren fikk raden), ikke updated_at (når opptaket ble endret): et opptak tatt opp
            // uten nett og lastet opp timer senere kom ellers ikke med før appen startet på nytt
            // (feiljakt 2026-12-13-mote-opptak-sent)
            var query = [URLQueryItem(name: "select", value: "id,data,deleted,updated_at,lagret_at"),
                         URLQueryItem(name: "order", value: "lagret_at.asc,id.asc")]
            if let fra = sistEndret {
                query.append(URLQueryItem(name: "lagret_at", value: "gte." + Dato.skriv(fra.addingTimeInterval(-600))))
            }
            let side = 200
            var rader: [Rad] = []
            while true {
                let data = try await API.shared.rest("GET", "referat_sessions", query: query + [
                    URLQueryItem(name: "limit", value: String(side)), URLQueryItem(name: "offset", value: String(rader.count))])
                let del = try JSONDecoder().decode([Rad].self, from: data)
                rader += del
                if del.count < side { break }
            }
            if let maks = rader.compactMap({ Dato.les($0.lagret_at ?? $0.updated_at) }).max() { sistEndret = max(maks, sistEndret ?? maks) }
            var nye = alle
            for r in rader {
                if r.deleted == true {
                    nye.removeAll { $0.id == r.id }
                    if venterSletting[r.id] == nil {
                        slettet.remove(r.id)   // serveren har bekreftet slettingen
                        // Slettet på en annen enhet: lyden her og id-en i «behold lyden» tas også bort (feiljakt 16.12.2026)
                        if !(tarOpp && aktivt?.id == r.id),
                           FileManager.default.fileExists(atPath: Self.lydmappe.appendingPathComponent(r.id, isDirectory: true).path)
                            || (UserDefaults.standard.stringArray(forKey: Self.beholdLydNokkel) ?? []).contains(r.id) {
                            fjernLyd(r.id)
                        }
                    }
                    continue
                }
                if slettet.contains(r.id) { continue }   // slettet her, men ikke sendt ennå (gj-b29-09)
                guard let o = r.data, o.id == r.id else { continue }
                if tarOpp, o.id == aktivt?.id { continue }
                if let i = nye.firstIndex(where: { $0.id == o.id }) {
                    if (o.updated ?? 0) > (nye[i].updated ?? 0) { nye[i] = o }
                } else { nye.append(o) }
            }
            alle = nye
            if let a = aktivt, !tarOpp, let ny = alle.first(where: { $0.id == a.id }) { aktivt = ny }
            lagreLokalt()
            // Meldingen om biter som mangler tekst blir stående til køen er tom (ellers forsvant «Prøv igjen»)
            if ko.isEmpty { feil = nil }
            for id in usynket { sendTilSky(id, vent: 0) }
            sendSlettinger()
            // Køen startes også her – før sto «Gjør om N bit(er) til tekst» i det uendelige etter et nettbrudd
            if !ko.isEmpty { Task { await arbeid() } }
            ryddLyd()
        } catch { feil = "Kunne ikke hente opptakene: \(Feiltekst.norsk(error))" }
    }

    /// Lagrer opptaket lokalt med en gang og i databasen like etter
    func lagre(_ o: Opptak, straks: Bool = false) {
        var o = o
        o.updated = Date().timeIntervalSince1970 * 1000
        o.kilde = o.kilde ?? "møter"
        if let i = alle.firstIndex(where: { $0.id == o.id }) { alle[i] = o } else { alle.append(o) }
        if aktivt?.id == o.id { aktivt = o }
        lagreLokalt(straks: straks)
        usynket.insert(o.id)
        sendTilSky(o.id, vent: straks ? 0 : 2)
    }

    /// Sender opptaket slik det ligger på enheten nå. Feiler det, står det i `usynket` og sendes ved neste hent().
    private func sendTilSky(_ id: String, vent: Double) {
        lagreOppgaver[id]?.cancel()
        lagreOppgaver[id] = Task {
            if vent > 0 { try? await Task.sleep(for: .seconds(vent)) }
            guard !Task.isCancelled else { return }
            guard let kopi = alle.first(where: { $0.id == id }) else { usynket.remove(id); return }
            do {
                let body = try JSONSerialization.data(withJSONObject: [[
                    "id": kopi.id,
                    "data": try JSONSerialization.jsonObject(with: JSONEncoder().encode(kopi)),
                    "deleted": false,
                    // Når opptaket ble endret (som Referat skriver), ikke sendetiden: ellers så Referat det som endret
                    // ved hver sjekk og hentet hele teksten hvert 10. sekund (feiljakt 2026-12-13-mote-opptak-updated)
                    "updated_at": ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: (kopi.updated ?? Date().timeIntervalSince1970 * 1000) / 1000)),
                ]])
                _ = try await API.shared.rest("POST", "referat_sessions", query: [URLQueryItem(name: "on_conflict", value: "id")],
                                              body: body, prefer: "resolution=merge-duplicates,return=minimal")
                // Ble det endret igjen mens det ble sendt, står det fortsatt som usynket
                if alle.first(where: { $0.id == id })?.updated == kopi.updated { usynket.remove(id) }
                if ko.isEmpty { feil = nil }
            } catch { if !Task.isCancelled { feil = "Lagret på enheten, men ikke i skyen ennå" } }
        }
    }

    // MARK: Sletting med angre (feiljakt 2026-12-07-gj-b29-09, Tor valgte B 12.12.2026)
    // Opptaket forsvinner fra lista med en gang og «Angre» står i boblen nederst i 6 sekunder. Først når boblen er
    // borte (eller appen går i bakgrunnen) slettes det i skyen og lydfilene tas bort, så Angre henter alt tilbake.
    // Id-en huskes til serveren har bekreftet slettingen, så et opptak slettet uten nett ikke kommer tilbake.

    /// Slettet her, men ikke bekreftet av serveren ennå
    @ObservationIgnored private var slettet = Set(UserDefaults.standard.stringArray(forKey: "mote-opptak-slettet") ?? []) {
        didSet { UserDefaults.standard.set(Array(slettet), forKey: "mote-opptak-slettet") }
    }
    /// Slettinger som venter på at angre-boblen er borte
    @ObservationIgnored private var venterSletting: [String: (oppgave: Task<Void, Never>, angreId: UUID)] = [:]
    /// Lydbiter som skulle gjøres om til tekst for et opptak som venter på sletting (tas opp igjen ved Angre)
    @ObservationIgnored private var pausetKo: [String: [(opptak: String, t: Double, fil: URL)]] = [:]
    @ObservationIgnored private weak var angreStore: Store?

    func slett(_ o: Opptak, store: Store) {
        guard !(tarOpp && aktivt?.id == o.id) else { return }
        let id = o.id
        let varUsynket = usynket.contains(id)
        lagreOppgaver[id]?.cancel()
        usynket.remove(id)
        let plass = alle.firstIndex { $0.id == id }
        alle.removeAll { $0.id == id }
        slettet.insert(id)
        lagreLokalt()
        let angre = Store.Angre(tekst: "Opptaket er slettet") { [weak self] in
            self?.angreSletting(o, plass: plass, varUsynket: varUsynket)
        }
        venterSletting[id]?.oppgave.cancel()
        venterSletting[id] = (Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.fullforSletting(id)
        }, angre.id)
        angreStore = store
        store.angre = angre
    }

    private func angreSletting(_ o: Opptak, plass: Int?, varUsynket: Bool) {
        // Er slettingen alt fullført, er det for sent (boblen skal da være borte)
        guard let v = venterSletting.removeValue(forKey: o.id) else { return }
        v.oppgave.cancel()
        slettet.remove(o.id)
        if !alle.contains(where: { $0.id == o.id }) { alle.insert(o, at: min(plass ?? alle.count, alle.count)) }
        lagreLokalt()
        if varUsynket { usynket.insert(o.id); sendTilSky(o.id, vent: 0) }
        if let biter = pausetKo.removeValue(forKey: o.id), !biter.isEmpty {
            ko += biter
            lagreKo()
            venter = ko.count
            Task { await arbeid() }
        }
    }

    /// Sletter med en gang det som venter på angre-boblen (appen går i bakgrunnen)
    func fullforSlettinger() {
        for id in Array(venterSletting.keys) { fullforSletting(id) }
    }

    private func fullforSletting(_ id: String) {
        guard let v = venterSletting.removeValue(forKey: id) else { return }
        v.oppgave.cancel()
        if let s = angreStore, s.angre?.id == v.angreId { s.angre = nil }
        pausetKo[id] = nil
        fjernLyd(id)
        sendSlettinger()
    }

    /// Lydbitene som venter i køen og lydfilene på enheten
    private func fjernLyd(_ id: String) {
        // Holder arbeid() på med køen, tar den selv ut bitene til slettede opptak (se arbeid())
        if !arbeider {
            ko.removeAll { $0.opptak == id }
            lagreKo()
            venter = ko.count
        }
        try? FileManager.default.removeItem(at: Self.lydmappe.appendingPathComponent(id, isDirectory: true))
        // Opptaket er borte: id-en skal ikke ligge igjen i «behold lyden» for alltid (feiljakt 16.12.2026)
        var beholdt = Set(UserDefaults.standard.stringArray(forKey: Self.beholdLydNokkel) ?? [])
        if beholdt.remove(id) != nil { UserDefaults.standard.set(Array(beholdt), forKey: Self.beholdLydNokkel) }
    }

    /// Lydfilene brukes bare til å lage tekst (ca. 14 MB per time). Er et opptak ferdig gjort om til tekst og lagret
    /// i skyen, tas lyden bort (feiljakt gk-mote-13). Aldri for opptaket som pågår, opptak med biter som venter på
    /// tekst, opptak som ikke er lagret i skyen ennå, eller som venter på angre-boblen – og først et døgn etter siste
    /// endring, så det er noe å falle tilbake på.
    private func ryddLyd() {
        guard !arbeider else { return }
        let fm = FileManager.default
        guard let mapper = try? fm.contentsOfDirectory(at: Self.lydmappe, includingPropertiesForKeys: nil) else { return }
        let venterTekst = Set(ko.map(\.opptak)).union(pausetKo.keys)
            .union(UserDefaults.standard.stringArray(forKey: Self.beholdLydNokkel) ?? [])
        let grense = (Date().timeIntervalSince1970 - 86400) * 1000
        for mappe in mapper {
            let id = mappe.lastPathComponent
            if tarOpp && aktivt?.id == id { continue }
            if venterTekst.contains(id) || usynket.contains(id) || venterSletting[id] != nil || slettet.contains(id) { continue }
            guard let o = alle.first(where: { $0.id == id }), let endret = o.updated, endret < grense else { continue }
            try? fm.removeItem(at: mappe)
        }
    }

    /// Sender slettingene som ikke er bekreftet ennå. Feiler det (uten nett), prøves det igjen ved neste hent().
    @ObservationIgnored private var sender: Set<String> = []
    private func sendSlettinger() {
        for id in slettet where venterSletting[id] == nil && !sender.contains(id) {
            sender.insert(id)
            Task {
                defer { sender.remove(id) }
                do {
                    let body = try JSONSerialization.data(withJSONObject: [
                        "deleted": true, "updated_at": ISO8601DateFormatter().string(from: Date())])
                    _ = try await API.shared.rest("PATCH", "referat_sessions", query: [URLQueryItem(name: "id", value: "eq.\(id)")],
                                                   body: body, prefer: "return=minimal")
                    slettet.remove(id)
                } catch {}
            }
        }
    }

    // MARK: Åpne og endre

    /// Viser siste opptak for møtet (eller uten møte), eller et nytt. Et pågående opptak vises alltid.
    func aapne(moteId: String?, tittel: String, opptakId: String? = nil, sak: Sak? = nil) {
        if tarOpp { return }
        if let opptakId, let o = alle.first(where: { $0.id == opptakId }) { aktivt = o; return }
        if let sak {
            // Opptaket som alt gjelder saken, ellers møtets siste opptak (saken merkes når opptaket starter), ellers et nytt
            if let a = aktivt, a.mote_id == moteId, a.gjelder(sak) { return }
            let liste = moteId.map { opptak(forMote: $0) } ?? []
            if let o = liste.first(where: { $0.gjelder(sak) }) ?? liste.first { aktivt = o; return }
            nytt(moteId: moteId, tittel: tittel); return
        }
        if let a = aktivt, a.mote_id == moteId, a.harInnhold || alle.contains(where: { $0.id == a.id }) { return }
        if let o = (moteId.map { opptak(forMote: $0) } ?? utenMote).first { aktivt = o; return }
        nytt(moteId: moteId, tittel: tittel)
    }

    func nytt(moteId: String?, tittel: String) {
        guard !tarOpp else { return }
        var o = Opptak(); o.mote_id = moteId; o.title = tittel
        aktivt = o
        live.nullstill()
    }

    func velg(_ o: Opptak) { if !tarOpp { aktivt = o; live.nullstill() } }

    private func endre(_ f: (inout Opptak) -> Void) {
        guard var o = aktivt else { return }
        f(&o)
        aktivt = o
        lagre(o)
    }

    var naa: Double { tarOpp ? sekunder : (aktivt?.dur ?? 0) }

    func leggTilNotat(_ tekst: String, sporsmal: Bool = false) {
        let t = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        let tid = naa
        endre { $0.notes.append(OpptakNotat(id: UUID().uuidString, t: tid, text: t, kind: sporsmal ? "q" : "note")) }
    }

    /// Merker saken i opptaket hvis det ikke alt er saken som sist ble merket
    func merkSak(_ sak: Sak) {
        let tekst = "SAK " + (sak.nr.map { $0 + ": " } ?? "") + sak.tittel
        if aktivt?.notes.last(where: { $0.erSak })?.text == tekst { return }
        viErHer(sak)
    }

    func viErHer(_ sak: Sak) {
        // Ny sak: lag kort referat av saken møtet var på (Tor 9.12.2026)
        if tarOpp, aktivt?.notes.contains(where: { $0.erSak }) == true { bestillSakReferat(aktivt) }
        let tid = naa
        let tekst = "SAK " + (sak.nr.map { $0 + ": " } ?? "") + sak.tittel
        endre { $0.notes.append(OpptakNotat(id: UUID().uuidString, t: tid, text: tekst, kind: "note")) }
    }

    func velgTaler(_ navn: String?) {
        taler = navn
        guard let navn else { return }
        let tid = naa
        endre { $0.notes.append(OpptakNotat(id: UUID().uuidString, t: tid, text: "TALER: " + navn, kind: "note")) }
    }

    func leggTilTaler(_ navn: String) {
        let n = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty else { return }
        endre { o in var t = o.talere ?? []; t.removeAll { $0 == n }; t.append(n); o.talere = t }
        velgTaler(n)
    }

    func fjernTaler(_ navn: String) {
        endre { o in o.talere = (o.talere ?? []).filter { $0 != navn } }
        if taler == navn { taler = nil }
    }

    func settTittel(_ t: String) { endre { $0.title = t } }

    // MARK: Opptak

    @ObservationIgnored private var starter = false

    func start() async {
        // Dobbelttrykk på Ta opp mens mikrofon-tillatelsen hentes kunne starte to opptak (samme feil som i Referat)
        guard !tarOpp, !starter, aktivt != nil else { return }
        starter = true
        defer { starter = false }
        feil = nil
        guard await AVAudioApplication.requestRecordPermission() else {
            feil = "Mikrofonen er ikke tillatt. Slå den på i Innstillinger → Møter."
            return
        }
        #if os(iOS)
        do {
            let s = AVAudioSession.sharedInstance()
            try s.setCategory(.record, mode: .default)
            try s.setActive(true)
        } catch { feil = "Kunne ikke starte lyd: \(Feiltekst.norsk(error))"; return }
        #endif
        // Lengden fra bitene som alt er tatt opp, også om appen ble drept før stopp (feiljakt gj-35)
        let sisteBit = (aktivt?.segments.map(\.t).max()).map { $0 + Self.bitLengde } ?? 0
        forTid = max(aktivt?.dur ?? 0, sisteBit)
        sekunder = forTid
        startTid = Date()
        tarOpp = true
        #if os(iOS)
        lyttPaAvbrudd()
        #endif
        nyBit()
        live.nullstill()
        Task { await live.start(klokke: { [weak self] in self?.sekunder ?? 0 }) }
        klokke = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let s = self.startTid else { return }
                self.sekunder = self.forTid + Date().timeIntervalSince(s)
            }
        }
        if let t = taler { velgTaler(t) }
    }

    func stopp() {
        guard tarOpp else { return }
        bitTimer?.invalidate(); klokke?.invalidate()
        avbrutt = false
        avsluttBit()
        live.stopp()
        tarOpp = false
        endre { $0.dur = sekunder }
        #if os(iOS)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        #endif
        lagre(aktivt!, straks: true)
        bestillSakReferat(aktivt)
    }

    /// Ber Edge-funksjonen mote-sakreferat lage kort referat for sakene i opptaket (Tor 9.12.2026). Den venter selv ca. 50 s
    /// så siste bit rekker å bli tekst, og lager bare referat der teksten er ny, så det er trygt å kalle ofte.
    func bestillSakReferat(_ o: Opptak?) {
        guard let o, o.mote_id != nil, o.notes.contains(where: { $0.erSak }) else { return }
        let id = o.id
        Task {
            guard let body = try? JSONSerialization.data(withJSONObject: ["opptak_id": id]) else { return }
            _ = try? await API.shared.raw("functions/v1/mote-sakreferat", body: body, timeout: 30)
        }
    }

    private func nyBit() {
        guard let o = aktivt else { return }
        let dir = Self.lydmappe.appendingPathComponent(o.id, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let fil = dir.appendingPathComponent(UUID().uuidString + ".m4a")
        let innst: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
                                    AVEncoderBitRateKey: 32000, AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue]
        do {
            let r = try AVAudioRecorder(url: fil, settings: innst)
            guard r.record() else { bitFeilet("Opptaket startet ikke"); return }
            if bitFeil > 0 || avbrutt { bitFeil = 0; avbrutt = false; feil = nil }
            opptaker = r; bitFil = fil; bitStart = sekunder
            bitTimer = Timer.scheduledTimer(withTimeInterval: Self.bitLengde, repeats: false) { [weak self] _ in
                Task { @MainActor in guard let self, self.tarOpp else { return }; self.avsluttBit(); self.nyBit() }
            }
        } catch { bitFeilet("Kunne ikke ta opp: \(Feiltekst.norsk(error))") }
    }

    /// Et nytt bit kunne ikke startes (f.eks. etter en telefonsamtale). Før sto det «Tar opp» uten at noe ble tatt opp
    /// (gjennomgangen 7.12.2026). Nå prøves det to ganger til; går det ikke, stoppes opptaket synlig med melding.
    @ObservationIgnored private var bitFeil = 0
    /// Telefonsamtale eller alarm pågår (feiljakt gj-36): da telles ikke feil, opptaket venter til lyden er tilbake
    @ObservationIgnored private var avbrutt = false
    private func bitFeilet(_ tekst: String) {
        #if os(iOS)
        if avbrutt, tarOpp {
            // Prøv hvert 5. sekund; dekker også at iOS ikke alltid sender «avbrudd over»
            feil = "Opptaket står på vent mens telefonen brukes til noe annet. Det fortsetter av seg selv."
            bitTimer?.invalidate()
            bitTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
                Task { @MainActor in
                    guard let self, self.tarOpp else { return }
                    try? AVAudioSession.sharedInstance().setActive(true)
                    self.nyBit()
                }
            }
            return
        }
        #endif
        bitFeil += 1
        guard tarOpp else { feil = tekst; return }
        guard bitFeil < 3 else {
            bitFeil = 0
            stopp()
            feil = tekst + ". Opptaket er stoppet. Det som ble tatt opp før, er tatt vare på."
            return
        }
        feil = tekst + ". Prøver igjen"
        bitTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.tarOpp else { return }
                #if os(iOS)
                try? AVAudioSession.sharedInstance().setActive(true)
                #endif
                self.nyBit()
            }
        }
    }

    #if os(iOS)
    /// Lydavbrudd (telefonsamtale, alarm): når avbruddet er over, startes et nytt bit med en gang.
    @ObservationIgnored private var avbruddVakt: NSObjectProtocol?
    private func lyttPaAvbrudd() {
        guard avbruddVakt == nil else { return }
        avbruddVakt = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification,
                                                             object: nil, queue: .main) { [weak self] n in
            guard let raw = n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
            Task { @MainActor in
                guard let self, self.tarOpp else { return }
                self.bitTimer?.invalidate()
                self.avsluttBit()                   // det som er tatt opp til nå, blir tekst
                self.avbrutt = (type == .began)
                if type == .began {
                    self.live.stopp()   // lydmotoren står uansett stille under avbruddet (gk-mote-1-18)
                    self.bitFeilet("Venter")
                } else {
                    try? AVAudioSession.sharedInstance().setActive(true)
                    self.nyBit()
                    Task { await self.live.start(klokke: { [weak self] in self?.sekunder ?? 0 }) }
                }
            }
        }
    }
    #endif

    private func avsluttBit() {
        opptaker?.stop(); opptaker = nil
        guard let fil = bitFil, let o = aktivt else { return }
        bitFil = nil
        // Tom eller manglende lydfil (full lagring o.l.): si fra i stedet for at biten forsvinner stille
        let storrelse = (try? fil.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        if storrelse == 0 {
            feil = "Lyden fra \(Opptak.tid(bitStart)) ble ikke lagret. Sjekk at det er ledig plass på enheten."
            return
        }
        ko.append((opptak: o.id, t: bitStart, fil: fil))
        lagreKo()
        venter = ko.count
        // Lengden overlever at appen drepes midt i opptaket (feiljakt gj-35)
        if tarOpp { let s = sekunder; endre { $0.dur = max($0.dur, s) } }
        Task { await arbeid() }
    }

    /// Gjør bitene om til tekst, én om gangen. Feiler en bit, blir lyden liggende og kan prøves igjen.
    private func arbeid() async {
        guard !arbeider else { return }
        arbeider = true
        defer { arbeider = false; venter = ko.count }
        var feiletPaRad = 0
        while let jobb = ko.first {
            // Opptaket er slettet (gj-b29-09): biten tas ut. Venter slettingen på angre-boblen, legges den til side.
            if slettet.contains(jobb.opptak) || !FileManager.default.fileExists(atPath: jobb.fil.path) {
                ko.removeFirst()
                lagreKo()
                venter = ko.count
                if venterSletting[jobb.opptak] != nil, slettet.contains(jobb.opptak) { pausetKo[jobb.opptak, default: []].append(jobb) }
                continue
            }
            do {
                let brukt = tjeneste
                let tekst = try await Tale.gjorOmTilTekst(jobb.fil, tjeneste: brukt, kontekst: kontekst(for: jobb.opptak, t: jobb.t))
                ko.removeFirst()
                lagreKo()
                venter = ko.count
                feiletPaRad = 0
                enLyktes = true
                if !tekst.isEmpty { leverTekst(tekst, opptak: jobb.opptak, t: jobb.t, kilde: brukt.kort) }
                // Den ferdige teksten for biten er her: live-teksten for den tiden trengs ikke lenger
                if aktivt?.id == jobb.opptak { live.ferdigTil(ko.first?.t ?? (jobb.t + Self.bitLengde)) }
            } catch {
                // Nettet: behold køen som den er og prøv igjen senere
                if error is URLError { feil = "Tekst mangler for \(ko.count) bit(er): \(Feiltekst.norsk(error))"; return }
                // Taletjenesten er opptatt eller nede (429/5xx): også da venter køen som den er. Før ble biten tatt ut
                // etter fem forsøk – et par minutter med «opptatt» var nok til at teksten manglet for godt.
                // Etter 20 ganger regnes biten likevel som ødelagt, så den ikke sperrer for resten.
                if (error as? TaleFeil)?.midlertidig == true {
                    let v = (ventetPaTjenesten[jobb.fil.lastPathComponent] ?? 0) + 1
                    ventetPaTjenesten[jobb.fil.lastPathComponent] = v
                    if v <= 20 { feil = "Tekst mangler for \(ko.count) bit(er): \(Feiltekst.norsk(error))"; return }
                }
                // Annen feil (tom fil, avvist av tjenesten): la de andre bitene slippe forbi (feiljakt gj-35)
                ko.removeFirst()
                let navn = jobb.fil.lastPathComponent
                let n = (forsok[navn] ?? 0) + 1
                forsok[navn] = n
                // Prøves igjen sist i køen. Tas bare ut etter 5 forsøk når andre biter går gjennom
                // (mangler nøkkel eller tillatelse, skal ingen bit forsvinne). Lydfila blir liggende uansett.
                if n < 5 || !enLyktes { ko.append(jobb) }
                else {
                    // Gitt opp: behold lyden for dette opptaket, så teksten kan lages senere (ryddLyd sletter den ikke).
                    // Før ble lydfila slettet etter et døgn, og teksten for biten var borte for godt
                    // (feiljakt 2026-12-13-mote-lyd-slettet).
                    var beholdt = Set(UserDefaults.standard.stringArray(forKey: Self.beholdLydNokkel) ?? [])
                    beholdt.insert(jobb.opptak)
                    UserDefaults.standard.set(Array(beholdt), forKey: Self.beholdLydNokkel)
                }
                lagreKo()
                venter = ko.count
                feiletPaRad += 1
                feil = "Tekst mangler for en bit ved \(Opptak.tid(jobb.t)): \(Feiltekst.norsk(error))"
                if feiletPaRad >= ko.count { return }   // alle som er igjen har feilet i denne runden
            }
        }
    }

    func provIgjen() { Task { await arbeid() } }

    /// Bakgrunn til taletjenesten: møtet, sakene som er merket, navnene og slutten av det som ble sagt rett før
    private func kontekst(for id: String, t: Double) -> String {
        guard let o = (aktivt?.id == id ? aktivt : alle.first(where: { $0.id == id })) else { return "" }
        var deler: [String] = []
        if !o.title.isEmpty { deler.append("Møte: " + o.title) }
        let saker = o.notes.filter(\.erSak).map { String($0.text.dropFirst(4)) }
        if !saker.isEmpty { deler.append("Saker: " + Array(Set(saker)).sorted().joined(separator: "; ")) }
        if let n = o.talere, !n.isEmpty { deler.append("Navn: " + n.joined(separator: ", ")) }
        let for_ = o.segments.filter { $0.t < t && $0.status != "fail" }.sorted { $0.t < $1.t }.map(\.text).joined(separator: " ")
        if !for_.isEmpty { deler.append("Sagt rett før: " + String(for_.suffix(400))) }
        return deler.joined(separator: "\n")
    }

    private func leverTekst(_ tekst: String, opptak id: String, t: Double, kilde: String? = nil) {
        let bit = OpptakBit(id: UUID().uuidString, t: t, text: tekst, kilde: kilde)
        if aktivt?.id == id { endre { $0.segments.append(bit) } }
        else if var o = alle.first(where: { $0.id == id }) { o.segments.append(bit); lagre(o) }
        // Siste bit etter at opptaket er stoppet: oppdater det korte referatet av saken
        if !tarOpp && venter <= 1 { bestillSakReferat(aktivt?.id == id ? aktivt : alle.first(where: { $0.id == id })) }
        if let o = (aktivt?.id == id ? aktivt : alle.first(where: { $0.id == id })), o.vakt == true {
            Task { await sjekk(o, t: t) }
        }
    }

    // MARK: Claude følger med (Edge-funksjonen mote-vakt: Haiku vakter, Sonnet sjekker funn)

    func settVakt(_ på: Bool) { endre { $0.vakt = på } }

    private struct VaktSvar: Decodable {
        struct Lapp: Decodable { let lapp: String?; let pastand: String?; let status: String? }
        let lapper: [Lapp]
    }

    /// Sender de siste bitene (ca. ett minutt) til vakta og legger lappene den gir i opptaket
    private func sjekk(_ o: Opptak, t: Double) async {
        let biter = o.segments.filter { $0.t >= t - 45 && $0.status != "fail" }.map(\.text).joined(separator: " ")
        guard biter.count > 60 else { return }
        let sak = o.notes.last(where: { $0.erSak && $0.t <= t })?.text.replacingOccurrences(of: "SAK ", with: "")
        var b: [String: Any] = ["tekst": biter]
        if let m = o.mote_id { b["mote_id"] = m }
        if let sak { b["sak"] = sak }
        do {
            let data = try await API.shared.raw("functions/v1/mote-vakt", body: try JSONSerialization.data(withJSONObject: b), timeout: 90)
            let svar = try JSONDecoder().decode(VaktSvar.self, from: data)
            for l in svar.lapper {
                guard let tekst = l.lapp, !tekst.isEmpty else { continue }
                let notat = OpptakNotat(id: UUID().uuidString, t: t, text: tekst, kind: "vakt")
                let f: (inout Opptak) -> Void = { op in
                    // Samme påstand to ganger på rad gir bare én lapp
                    if !op.notes.contains(where: { $0.kind == "vakt" && $0.text == tekst }) { op.notes.append(notat) }
                }
                if aktivt?.id == o.id { endre(f) } else if var x = alle.first(where: { $0.id == o.id }) { f(&x); lagre(x) }
            }
        } catch { /* vakta er et tillegg – opptaket går videre uansett */ }
    }

    // MARK: Referat (Gemini, som i Referat-appen)

    func lagReferat(saker: [Sak], mote: Mote?) async {
        guard let o = aktivt, o.harInnhold else { return }
        lagerReferat = true
        defer { lagerReferat = false }
        do {
            let liste = saker.map { "– " + ($0.nr.map { $0 + " " } ?? "") + $0.tittel }.joined(separator: "\n")
            let prompt = """
            Du lager referat av et møte på norsk bokmål for Tor Sparhell. Transkripsjonen er automatisk og kan ha feilhørte ord.
            «(Nå snakker: X)» viser hvem som snakket fra det tidspunktet (markert for hånd, kan mangle). «--- SAK … ---» viser når møtet gikk over til en sak.
            NOTAT og SPØRSMÅL er Tors egne notater. Ikke finn på noe.

            Skriv uten markdown-tegn, med disse delene:
            KORT SAMMENDRAG (3–5 setninger)
            \(saker.isEmpty ? "HOVEDPUNKTER (punktliste med «–»)" : "PER SAK (for hver sak som ble behandlet: hva som ble sagt, av hvem, og hva som ble bestemt)")
            BESLUTNINGER (eller «Ingen tydelige»)
            OPPGAVER (hvem gjør hva, frist hvis nevnt)
            MINE NOTATER (Tors notater, renskrevet og satt i sammenheng)
            UAVKLART / TIL NESTE MØTE

            Møte: \(mote?.tittel ?? o.title)
            \(saker.isEmpty ? "" : "Saksliste:\n" + liste)

            TRANSKRIPSJON:
            \(o.tekstForReferat)
            """
            let tekst = try await Tale.geminiKall(deler: [["text": prompt]])
            // Referatet skal på opptaket det ble bedt om – Gemini kan bruke minutter, og åpnet du et annet opptak
            // imens, havnet det der og skrev over referatet som sto der
            let ref = OpptakReferat(title: mote?.tittel, summary: tekst)
            if aktivt?.id == o.id {
                endre { $0.summary = ref }
                if let a = aktivt { lagre(a, straks: true) }
            } else if var x = alle.first(where: { $0.id == o.id }) {
                x.summary = ref
                lagre(x, straks: true)
            }
        } catch let f as TaleFeil where f.kode == 408 || f.kode == 504 || f.kode == 546 {
            // Edge-funksjonen har to minutter og prøver ikke igjen av seg selv – si hvorfor i stedet for å vente i det uendelige
            feil = "Kunne ikke lage referat: Gemini rakk ikke å lese hele opptaket på to minutter. Prøv igjen litt senere – er opptaket svært langt, kan det hende det ikke går."
        } catch { feil = "Kunne ikke lage referat: \(Feiltekst.norsk(error))" }
    }
}
