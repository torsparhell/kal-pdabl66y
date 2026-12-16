import Felles
import SwiftUI
import Observation

@main
struct MoteloggApp: App {
    @State private var store = SessionStore()
    @Environment(\.scenePhase) private var fase

    init() { Transkripsjon.registrerBakgrunn(); Krasjrapport.start(app: "referat") }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .task {
                    // Lyd som ikke er transkribert ennå (uten nett, eller appen ble lukket) sendes nå
                    GeminiNokkel.flyttFraInnstillinger()
                    if !store.opptakPagar { Recorder.ryddAktiviteter() }
                    Transkripsjon.shared.store = store
                    Transkripsjon.shared.start(nullstillStopp: true)
                }
                .onChange(of: fase) { _, ny in if ny == .background { store.lagreNa(); Transkripsjon.shared.iBakgrunnen() } }
                .onOpenURL { url in
                    if url.host == "record" { LaunchAction.shared.startRequested = true }
                }
        }
    }
}

// MARK: - Modell (samme JSON-format som nettappen, så de kan synke)

struct Seg: Codable, Hashable, Identifiable {
    var id: String
    var t: Double
    var text: String
    var status: String?
}

struct Note: Codable, Hashable, Identifiable {
    var id: String
    var t: Double
    var text: String
    var kind: String          // "note" eller "q"
    var answer: String?
}

struct TaskItem: Codable, Hashable { var who: String?; var what: String; var due: String? }
struct QA: Codable, Hashable { var q: String; var a: String? }

struct Summary: Codable, Hashable {
    var title: String?
    var type: String?
    var summary: String?
    var keyPoints: [String]?
    var decisions: [String]?
    var tasks: [TaskItem]?
    var qa: [QA]?
    var notes: [String]?
    var open: [String]?
}

func newId() -> String { String(UUID().uuidString.lowercased().prefix(12)) }
func nowMs() -> Double { Date().timeIntervalSince1970 * 1000 }

func stamp(_ t: Double) -> String {
    let s = max(0, Int(t))
    return String(format: "%02d:%02d", s / 60, s % 60)
}

struct RecSession: Codable, Hashable, Identifiable {
    var id: String = newId()
    var title: String = ""
    var created: String = ISO8601DateFormatter().string(from: Date())
    var dur: Double = 0
    var segments: [Seg] = []
    var notes: [Note] = []
    var summary: Summary?
    var updated: Double?

    init() {}

    // Tåler at nettappen har felt vi ikke kjenner, eller mangler noen
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        created = (try? c.decodeIfPresent(String.self, forKey: .created)) ?? ISO8601DateFormatter().string(from: Date())
        dur = (try? c.decodeIfPresent(Double.self, forKey: .dur)) ?? 0
        segments = (try? c.decodeIfPresent([Seg].self, forKey: .segments)) ?? []
        notes = (try? c.decodeIfPresent([Note].self, forKey: .notes)) ?? []
        summary = try? c.decodeIfPresent(Summary.self, forKey: .summary)
        updated = try? c.decodeIfPresent(Double.self, forKey: .updated)
    }

    /// Et opptak med lyd teller også før teksten er kommet: tatt opp uten nett og uten tittel fantes det ellers ikke
    /// i lista, og teksten ble kastet da den kom (feiljakt 13.12.2026)
    var hasContent: Bool { !segments.isEmpty || !notes.isEmpty || !title.isEmpty || dur >= 1 }

    var date: Date {
        Datoformat.medBrok.date(from: created) ?? Datoformat.utenBrok.date(from: created) ?? Date()
    }

    /// Tekst og notater gruppert per minutt.
    struct Block: Identifiable { let id: Int; var segs: [Seg]; var notes: [Note] }
    func blocks(live: Int? = nil) -> [Block] {
        var map: [Int: Block] = [:]
        for s in segments { let k = Int(s.t / 60); map[k, default: Block(id: k, segs: [], notes: [])].segs.append(s) }
        for n in notes { let k = Int(n.t / 60); map[k, default: Block(id: k, segs: [], notes: [])].notes.append(n) }
        if let live, map[live] == nil { map[live] = Block(id: live, segs: [], notes: []) }
        return map.values.sorted { $0.id < $1.id }
    }

    var transcriptForAI: String {
        blocks().map { b in
            var line = "[\(stamp(Double(b.id * 60)))] " + b.segs.map(\.text).filter { !$0.isEmpty }.joined(separator: " ")
            for n in b.notes {
                if n.kind == "q" {
                    let a = (n.answer ?? "").isEmpty ? " | (ubesvart)" : " | SVAR JEG FIKK: \(n.answer ?? "")"
                    line += "\n   [MITT SPØRSMÅL: \(n.text)\(a)]"
                } else {
                    line += "\n   [MITT NOTAT: \(n.text)]"
                }
            }
            return line
        }.joined(separator: "\n")
    }

    var exportText: String {
        var l: [String] = [title.isEmpty ? "Referat" : title, date.formatted(date: .long, time: .shortened), ""]
        if let m = summary {
            if let s = m.summary { l += ["SAMMENDRAG", s, ""] }
            func sec(_ h: String, _ a: [String]?) { if let a, !a.isEmpty { l.append(h); l += a.map { "– " + $0 }; l.append("") } }
            sec("HOVEDPUNKTER", m.keyPoints)
            sec("BESLUTNINGER", m.decisions)
            sec("OPPGAVER", m.tasks?.map { t in
                let who = (t.who ?? "").isEmpty ? "Uavklart" : (t.who ?? "")
                let due = (t.due ?? "").isEmpty ? "" : " (frist \(t.due ?? ""))"
                return "\(who): \(t.what)\(due)"
            })
            sec("SPØRSMÅL OG SVAR", m.qa?.map { "\($0.q) → \(($0.a ?? "").isEmpty ? "Ikke besvart" : ($0.a ?? ""))" })
            sec("MINE NOTATER", m.notes)
            sec("UAVKLART", m.open)
        }
        l += ["TRANSKRIPSJON", transcriptForAI]
        return l.joined(separator: "\n")
    }
}

// MARK: - Lagring lokalt + synk med Supabase (samme som nettappen)

@MainActor
@Observable
final class SessionStore {
    var sessions: [RecSession] = []
    var syncStatus = ""
    var loggedIn = API.shared.isLoggedIn
    var activeRecordingId: String?

    // Opptakeren lever på appnivå, så opptaket går videre når du går tilbake til lista (Tor 1.12.2026).
    /// Opptaket som vises når du trykker «Nytt opptak» eller den røde raden
    var opptaker: Recorder?
    /// Stoppede opptak som venter på siste bit og referatet
    var ferdigstilles: [String: Recorder] = [:]
    var oppsummerer: Set<String> = []
    var oppsummeringsfeil: [String: String] = [:]

    /// Søketekst per opptak, laget på nytt bare når opptaket er endret (før: all tekst for hvert tastetrykk, feiljakt 7.12.2026)
    @ObservationIgnored private var sokCache: [String: (updated: Double, tekst: String)] = [:]
    func sokeTekst(_ s: RecSession) -> String {
        let u = s.updated ?? 0
        if let c = sokCache[s.id], c.updated == u { return c.tekst }
        let t = (s.title + " " + s.segments.map(\.text).joined(separator: " ") + " "
                 + s.notes.map { $0.text + " " + ($0.answer ?? "") }.joined(separator: " ")).lowercased()
        sokCache[s.id] = (u, t)
        return t
    }

    private let url = URL.documentsDirectory.appending(path: "referat.json")
    private var pushTasks: [String: Task<Void, Never>] = [:]

    init() {
        load()
        migrateOld()
    }

    func session(_ id: String) -> RecSession? { sessions.first { $0.id == id } }

    private func load() {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([RecSession].self, from: data) else { return }
        sessions = list
    }

    private func saveLocal() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        // Full telefon: si fra der opptaket vises i stedet for å miste endringene stille (feiljakt 13.12.2026)
        do { try data.write(to: url, options: .atomic) }
        catch {
            print("Referat lagring:", error)
            Transkripsjon.shared.sisteFeil = "Fikk ikke lagret opptakene på telefonen. Er lagringen full?"
        }
    }

    func upsert(_ s: RecSession) {
        var s = s
        s.updated = nowMs()
        if let i = sessions.firstIndex(where: { $0.id == s.id }) { sessions[i] = s } else { sessions.append(s) }
        lagreSnart()
        schedulePush(s)
    }

    // Hvert tastetrykk skrev hele referat.json; nå samles skrivingen med en kort utsettelse (feiljakt 7.12.2026)
    private var lagreTask: Task<Void, Never>?
    private func lagreSnart() {
        lagreTask?.cancel()
        lagreTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(0.8))
            if Task.isCancelled { return }
            self?.saveLocal()
        }
    }

    /// Skriver med en gang (når appen legges ned), så ingenting som er skrevet går tapt
    func lagreNa() {
        lagreTask?.cancel(); lagreTask = nil
        saveLocal()
    }

    /// Slettet her, men ikke bekreftet av serveren ennå – skal ikke skrives tilbake av opptakeren
    func erSlettet(_ id: String) -> Bool { slettesPaaServer.contains(id) }

    func delete(ids: [String]) {
        // Sletter Tor opptaket som går eller gjøres ferdig, stoppes det først – ellers skrev opptakeren det tilbake
        if let r = opptaker, ids.contains(r.session.id) {
            if r.isRecording { r.stop() }
            r.frakoble()
            opptaker = nil
            if let a = activeRecordingId, ids.contains(a) { activeRecordingId = nil }
        }
        for id in ids { ferdigstilles[id]?.frakoble(); ferdigstilles[id] = nil }
        for id in ids {
            pushTasks[id]?.cancel(); pushTasks[id] = nil
            Transkripsjon.shared.slett(opptak: id)   // lyd, arkiv og ventende biter (bekreftelsen lover det)
        }
        sessions.removeAll { ids.contains($0.id) }
        saveLocal()
        // Husk slettingen på disk til serveren har bekreftet den, ellers kommer opptaket tilbake ved neste pull()
        slettesPaaServer.formUnion(ids)
        Task { await sendSlettinger() }
    }

    /// Opptak som er slettet her, men som serveren ikke har bekreftet slettet ennå (uten nett, appen lukket)
    private var slettesPaaServer: Set<String> {
        get { Set(UserDefaults.standard.stringArray(forKey: "slettesPaaServer") ?? []) }
        set { UserDefaults.standard.set(Array(newValue), forKey: "slettesPaaServer") }
    }

    private func sendSlettinger() async {
        guard loggedIn else { return }
        for id in slettesPaaServer {
            do {
                try await API.shared.markerSlettet(id)
                slettesPaaServer.remove(id)
            } catch { syncStatus = "Synk feilet"; return }
        }
    }

    private func schedulePush(_ s: RecSession) {
        guard loggedIn, s.hasContent else { return }
        pushTasks[s.id]?.cancel()
        pushTasks[s.id] = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            if Task.isCancelled { return }
            await self?.pushNow(s)
        }
    }

    private func pushNow(_ s: RecSession) async {
        guard session(s.id) != nil else { return }   // slettet i mellomtiden: ikke skriv det tilbake over slettemerket
        do { try await API.shared.upsertSession(s); syncStatus = "Synket" }
        catch { syncStatus = "Synk feilet" }
    }

    func pull() async {
        guard loggedIn else { return }
        await sendSlettinger()
        do {
            // Først bare id og tidspunkt for alle opptak; innholdet hentes bare for det som er nytt eller endret
            // (før: hele transkripsjonen for alle opptak hvert 10. sekund, feiljakt 7.12.2026)
            let hoder = try await API.shared.fetchSessionHeads()
            let ventendeSlettet = slettesPaaServer
            let trengs = hoder.filter { h in
                guard !h.deleted, !ventendeSlettet.contains(h.id), h.id != activeRecordingId, ferdigstilles[h.id] == nil else { return false }
                guard let lokal = session(h.id) else { return true }
                return h.updatedMs > (lokal.updated ?? 0) + 1
            }.map(\.id)
            var fulle: [String: SessionRow] = [:]
            if !trengs.isEmpty {
                for r in try await API.shared.fetchSessions(ids: trengs) { fulle[r.id] = r }
            }
            var remoteUpdated: [String: Double] = [:]
            var deletedIds = Set<String>()
            for hode in hoder {
                if ventendeSlettet.contains(hode.id) { deletedIds.insert(hode.id); continue }   // slettet her, venter på serveren
                // Uendret på serveren: bruk tidspunktet fra hodet, innholdet har vi allerede
                guard let row = fulle[hode.id] ?? (hode.deleted ? hode : nil) else {
                    remoteUpdated[hode.id] = hode.updatedMs
                    continue
                }
                if row.deleted || ventendeSlettet.contains(row.id) { deletedIds.insert(row.id) }
                if ventendeSlettet.contains(row.id) { continue }   // slettet her, serveren har ikke fått det med seg ennå
                if row.id == activeRecordingId || ferdigstilles[row.id] != nil { continue }   // opptaket pågår her
                let i = sessions.firstIndex { $0.id == row.id }
                if row.deleted {
                    if let i { sessions.remove(at: i) }
                    Transkripsjon.shared.slett(opptak: row.id)
                    continue
                }
                guard var r = row.data else { continue }
                if r.updated == nil { r.updated = row.updatedMs }
                remoteUpdated[r.id] = r.updated ?? 0
                if let i {
                    if (r.updated ?? 0) > (sessions[i].updated ?? 0) { sessions[i] = r }
                } else {
                    sessions.append(r)
                }
            }
            // Last opp lokale opptak som mangler eller er nyere enn på serveren
            for s in sessions where s.hasContent && !deletedIds.contains(s.id) && (s.updated ?? 0) > (remoteUpdated[s.id] ?? -2) + 1 {
                schedulePush(s)
            }
            saveLocal()
            syncStatus = "Synket"
        } catch APIError.notLoggedIn {
            loggedIn = false
        } catch {
            syncStatus = "Synk feilet"
        }
    }

    func pullSettings() async {
        guard loggedIn else { return }
        let d = UserDefaults.standard
        if let s = try? await API.shared.fetchSettings() {
            if GeminiNokkel.verdi.isEmpty, let k = s.gemini_key, !k.isEmpty { GeminiNokkel.verdi = k; Transkripsjon.shared.start(nullstillStopp: true) }
            if (d.string(forKey: "vocab") ?? "").isEmpty, let v = s.vocab, !v.isEmpty { d.set(v, forKey: "vocab") }
            if (s.vocab ?? "").isEmpty { await pushSettings() }
        } else {
            await pushSettings()
        }
    }

    /// Sender bare ordlista. Gemini-nøkkelen sendes ikke lenger til serveren (feiljakt 16.12.2026): den ligger i
    /// nøkkelringen her, og i Supabase bare som hemmelighet for Møter – Referat skrev den ellers tilbake i tabellen.
    func pushSettings() async {
        guard loggedIn else { return }
        let vocab = UserDefaults.standard.string(forKey: "vocab") ?? ""
        guard !vocab.isEmpty else { return }
        try? await API.shared.upsertSettings(vocab: vocab)
    }

    func signIn(email: String, password: String) async throws {
        try await API.shared.signIn(email: email, password: password)
        loggedIn = true
        await pullSettings()
        await pull()
    }

    func signOut() { API.shared.signOut(); loggedIn = false }

    /// Flytter opptak fra den første versjonen av appen (Møtelogg) over til nytt format.
    private func migrateOld() {
        let old = URL.documentsDirectory.appending(path: "meetings.json")
        guard let data = try? Data(contentsOf: old),
              let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
        for m in list {
            var s = RecSession()
            s.id = (m["id"] as? String)?.lowercased() ?? newId()
            if session(s.id) != nil { continue }
            s.title = m["title"] as? String ?? ""
            let transcript = m["transcript"] as? String ?? ""
            for line in transcript.split(separator: "\n") {
                let str = String(line)
                if str.hasPrefix("["), let end = str.firstIndex(of: "]") {
                    let ts = str[str.index(after: str.startIndex)..<end].split(separator: ":").compactMap { Double($0) }
                    let t = ts.count == 2 ? ts[0] * 60 + ts[1] : 0
                    let rest = String(str[str.index(after: end)...]).trimmingCharacters(in: .whitespaces)
                    s.segments.append(Seg(id: newId(), t: t, text: rest))
                } else {
                    s.segments.append(Seg(id: newId(), t: 0, text: str))
                }
            }
            if let sum = m["summary"] as? String, !sum.isEmpty { s.summary = Summary(summary: sum) }
            s.dur = s.segments.last?.t ?? 0
            s.updated = nowMs()
            if s.hasContent { sessions.append(s) }
        }
        saveLocal()
        try? FileManager.default.moveItem(at: old, to: URL.documentsDirectory.appending(path: "meetings-migrert.json"))
    }
}
