import Foundation
import SwiftMail
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Kobler Brev til Gjøreliste: hvilke e-poster som har gjøremål, forslag som venter, og å lage nye.
@MainActor
final class TaskStore: ObservableObject {
    @Published var projects: [GjorelisteAPI.Project] = []
    @Published var contexts: [String] = []
    /// Gjøremål per e-post (nøkkel: Message-ID)
    @Published var linked: [String: GjorelisteAPI.LinkedTask] = [:]
    /// Forslag som venter, per e-post (nøkkel: Message-ID)
    @Published var suggestions: [String: GjorelisteAPI.Suggestion] = [:]
    /// Gjøremål per Gmail-tråd (fra den daglige kjøringen, som lagrer Gmail-lenken)
    @Published var linkedByThread: [String: GjorelisteAPI.LinkedTask] = [:]
    /// Gmail-tråd per e-post (nøkkel: MailItem.id)
    private var threadOf: [String: String] = [:]
    /// «Sendt · gjøremålet er huket av · Angre»
    @Published var doneBubble: (id: String, title: String)?
    /// Teksten i boblen: «Sendt · …» etter svar, «Gjort · +20 p» fra gjøremålslinja
    @Published var doneTekst = "Sendt · gjøremålet er huket av"
    @Published var error: String?

    let settings: SettingsStore
    private var autoChecked: Set<String>
    /// Samme som autoChecked, i rekkefølge, så det er de eldste som ryddes bort (feiljakt b09-06)
    private var autoCheckedListe: [String]
    private var scanning = false
    private static let checkedKey = "brev.taskAutoChecked"

    init(settings: SettingsStore) {
        self.settings = settings
        autoCheckedListe = UserDefaults.standard.stringArray(forKey: Self.checkedKey) ?? []
        autoChecked = Set(autoCheckedListe)
        NotificationCenter.default.addObserver(forName: .brevGjoremalFullfortStille, object: nil, queue: .main) { [weak self] note in
            guard let id = note.userInfo?["id"] as? String else { return }
            MainActor.assumeIsolated { self?.markLocal(id, done: true) }
        }
        NotificationCenter.default.addObserver(forName: .brevGjoremalFullfort, object: nil, queue: .main) { [weak self] note in
            guard let id = note.userInfo?["id"] as? String, let title = note.userInfo?["t"] as? String else { return }
            MainActor.assumeIsolated { self?.markLocal(id, done: true, title: title) }
        }
    }

    private func markLocal(_ id: String, done: Bool, title: String? = nil) {
        for (k, v) in linked where v.id == id { var n = v; n.done = done; linked[k] = n }
        for (k, v) in linkedByThread where v.id == id { var n = v; n.done = done; linkedByThread[k] = n }
        if done, let title { showDoneBubble(id: id, title: title) }
    }

    /// Ny tittel fra Gjøremål-arket: vises med en gang, og settes tilbake hvis lagringen feiler
    func rename(_ task: GjorelisteAPI.LinkedTask, to title: String) async {
        let ny = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ny.isEmpty, ny != task.t else { return }
        setTitle(task.id, ny)
        do {
            guard try await GjorelisteAPI.rename(taskID: task.id, title: ny) != nil else { throw GjorelisteAPI.APIError.server("fant ikke gjøremålet") }
        } catch {
            setTitle(task.id, task.t)
            self.error = "Fikk ikke endret gjøremålet: " + MailStore.describe(error)
        }
    }

    private func setTitle(_ id: String, _ title: String) {
        for (k, v) in linked where v.id == id { var n = v; n.t = title; linked[k] = n }
        for (k, v) in linkedByThread where v.id == id { var n = v; n.t = title; linkedByThread[k] = n }
    }

    /// Huket av fra gjøremålslinja øverst i innboksen (Tor 4.12.2026): boblen med Angre
    func visGjort(id: String, title: String, tekst: String) {
        markLocal(id, done: true)
        showDoneBubble(id: id, title: title, tekst: tekst)
    }

    private func showDoneBubble(id: String, title: String, tekst: String = "Sendt · gjøremålet er huket av") {
        doneTekst = tekst
        doneBubble = (id, title)
        Task {
            try? await Task.sleep(for: .seconds(6))
            if doneBubble?.id == id { doneBubble = nil }
        }
    }

    /// Angre avhukingen fra boblen
    func undoDone() async {
        guard let bubble = doneBubble else { return }
        doneBubble = nil
        do {
            try await GjorelisteAPI.complete(taskID: bubble.id, done: false)
            markLocal(bubble.id, done: false)
            NotificationCenter.default.post(name: .brevGjoremalAngret, object: nil, userInfo: ["id": bubble.id])
        } catch {
            self.error = MailStore.describe(error)
        }
    }

    static func messageID(_ item: MailItem) -> String? {
        item.info.messageId?.description
    }

    func task(for item: MailItem) -> GjorelisteAPI.LinkedTask? {
        if let byMid = Self.messageID(item).flatMap({ linked[$0] }) { return byMid }
        return threadOf[item.id].flatMap { linkedByThread[$0] }
    }

    /// Åpent gjøremål som kan hukes av når du svarer på e-posten (ikke gjentakende)
    func replyTask(for item: MailItem) -> GjorelisteAPI.LinkedTask? {
        guard let t = task(for: item), t.isOpen, t.gjentar != true else { return nil }
        return t
    }

    func suggestion(for item: MailItem) -> GjorelisteAPI.Suggestion? {
        guard task(for: item) == nil else { return nil }
        return Self.messageID(item).flatMap { suggestions[$0] }
    }

    // MARK: Hente

    func loadSetupIfNeeded() async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        guard projects.isEmpty else { return }
        do {
            let setup = try await GjorelisteAPI.setup()
            projects = setup.prosjekter
            contexts = setup.kontekster
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            self.error = MailStore.describe(error)
        }
    }

    private var henter = false
    private var ventendeHenting: (items: [MailItem], threads: [String: String])?

    /// Henter koblinger og forslag for e-postene i innboksen
    func refresh(for items: [MailItem], threads: [String: String] = [:]) async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        // Én henting om gangen: kommer det en ny mens en går (oppstart, dra-ned og bakgrunn samtidig), huskes den
        // siste og kjøres én gang etterpå – før gikk de samme kallene dobbelt
        if henter { ventendeHenting = (items, threads); return }
        henter = true
        defer {
            henter = false
            if let neste = ventendeHenting {
                ventendeHenting = nil
                Task { await self.refresh(for: neste.items, threads: neste.threads) }
            }
        }
        threadOf.merge(threads) { $1 }
        let thrs = Array(Set(items.prefix(80).compactMap { threads[$0.id] }))
        if !thrs.isEmpty, let found = try? await GjorelisteAPI.linkedTasks(gmailThreads: thrs) {
            // Et åpent gjøremål går foran et ferdig når samme tråd har flere
            var map: [String: GjorelisteAPI.LinkedTask] = [:]
            for t in found {
                guard let thr = t.thr else { continue }
                if let have = map[thr], have.isOpen, !t.isOpen { continue }
                map[thr] = t
            }
            linkedByThread.merge(map) { $1 }
        }
        // Hele lista, 80 om gangen: før ble bare de 80 øverste spurt om, og resten mistet gjøremålsmerket
        // (arkivering huket da ikke av gjøremålet)
        let ids = items.compactMap(Self.messageID)
        guard !ids.isEmpty else { return }
        do {
            var tasks: [GjorelisteAPI.LinkedTask] = []
            var pending: [GjorelisteAPI.Suggestion] = []
            // Alle bolkene samtidig, og gjøremål og forslag parallelt – før gikk det to kall etter hverandre per
            // 80 e-poster, og oppdatering og oppstart ventet på hele rekka (gk-brev-2-16)
            let bolker = stride(from: 0, to: ids.count, by: 80).map { Array(ids[$0..<min($0 + 80, ids.count)]) }
            try await withThrowingTaskGroup(of: ([GjorelisteAPI.LinkedTask], [GjorelisteAPI.Suggestion]).self) { gruppe in
                for bolk in bolker {
                    gruppe.addTask {
                        async let t = GjorelisteAPI.linkedTasks(messageIDs: bolk)
                        async let p = GjorelisteAPI.suggestions(messageIDs: bolk)
                        return (try await t, try await p)
                    }
                }
                for try await (t, p) in gruppe { tasks += t; pending += p }
            }
            linked = Dictionary(tasks.compactMap { t in t.mid.map { ($0, t) } }, uniquingKeysWith: { a, _ in a })
            suggestions = Dictionary(pending.map { ($0.message_id, $0) }, uniquingKeysWith: { a, _ in a })
        } catch where KalenderFeil.avbrutt(error) {   // Tor gikk videre: ikke en feil
        } catch {
            self.error = MailStore.describe(error)
        }
    }

    // MARK: Lage

    /// Kildeinfo som Gjøreliste viser under «Kilde», med Message-ID så e-posten og oppgaven er koblet
    func source(for item: MailItem, account: Account?) -> [String: Any] {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d.M 'kl.' HH:mm"
        var src: [String: Any] = [
            "k": "e-post",
            "t": "«\(item.subject)»",
            "at": f.string(from: item.date),
            "who": item.senderName,
            "q": String((item.preview ?? "").prefix(120))
        ]
        if let mid = Self.messageID(item) {
            src["mid"] = mid
            if let account, account.kind == .gmail {
                let bare = mid.trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
                let query = "rfc822msgid:" + bare
                src["url"] = "https://mail.google.com/mail/?authuser=\(account.email)#search/"
                    + (query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query)
            }
        }
        if let account { src["konto"] = account.email }
        return src
    }

    func create(_ draft: TaskDraft, from item: MailItem, account: Account?) async throws {
        var task: [String: Any] = [
            "t": draft.title,
            "w": draft.description,
            "p": draft.project,
            "src": [source(for: item, account: account)],
            "needs_triage": draft.letMorningSort
        ]
        if !draft.context.isEmpty { task["c"] = draft.context }
        let day = DateFormatter()
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        if let due = draft.due { task["d"] = day.string(from: due) }
        if let start = draft.start { task["s"] = day.string(from: start) }
        let created = try await GjorelisteAPI.createTask(task, suggestionID: draft.suggestionID)
        if let mid = Self.messageID(item) {
            linked[mid] = GjorelisteAPI.LinkedTask(mid: mid, id: created.id, t: created.t, done: false,
                                                   dropped: false, d: task["d"] as? String)
            suggestions[mid] = nil
        }
    }

    func reject(_ suggestion: GjorelisteAPI.Suggestion) async {
        suggestions[suggestion.message_id] = nil
        do { try await GjorelisteAPI.rejectSuggestion(suggestion.id) }
        catch { self.error = MailStore.describe(error) }
    }

    // MARK: Automatiske forslag (av som standard)

    /// Går gjennom nyere e-post og lager forslag med Apple-modellen på telefonen. Koster ingen tokens.
    func autoSuggest(items: [MailItem], accounts: AccountStore, body: (MailItem) -> String?) async {
        #if DEBUG
        if Skjermtest.på { return }
        #endif
        // Uten språkmodellen på enheten: ingenting merkes som sjekket, så e-posten får forslag senere (feiljakt b09-06)
        guard settings.suggestTasks, !scanning, TaskDrafter.modellKlar else { return }
        scanning = true
        defer { scanning = false }
        await loadSetupIfNeeded()
        let cutoff = Date().addingTimeInterval(-3 * 86400)
        for item in items.prefix(30) where item.date > cutoff {
            guard let mid = Self.messageID(item), !autoChecked.contains(mid),
                  linked[mid] == nil, suggestions[mid] == nil,
                  let text = body(item) else { continue }
            guard let drafted = await TaskDrafter.draft(subject: item.subject, body: text, sender: item.senderName,
                                                        received: item.date, projects: projects,
                                                        onlyIfActionable: true) else {
                merkSjekket(mid)   // ikke noe å gjøre
                continue
            }
            let proposal = GjorelisteAPI.Proposal(t: drafted.title, w: drafted.description, p: drafted.project,
                                                  c: drafted.context.isEmpty ? nil : drafted.context,
                                                  d: drafted.due.map { Self.dayString($0) })
            let account = accounts.account(item.accountID)?.email ?? ""
            if let id = try? await GjorelisteAPI.saveSuggestion(messageID: mid, account: account, subject: item.subject,
                                                                 from: item.senderName, received: item.date,
                                                                 proposal: proposal, source: "brev-lokal") {
                suggestions[mid] = GjorelisteAPI.Suggestion(id: id, message_id: mid, forslag: proposal, kilde: "brev-lokal")
                merkSjekket(mid)   // bare når forslaget faktisk er lagret
            }
        }
        if autoCheckedListe.count > 2000 { autoCheckedListe.removeFirst(autoCheckedListe.count - 2000) }
        autoChecked = Set(autoCheckedListe)
        UserDefaults.standard.set(autoCheckedListe, forKey: Self.checkedKey)
    }

    private func merkSjekket(_ mid: String) {
        guard autoChecked.insert(mid).inserted else { return }
        autoCheckedListe.append(mid)
    }

    nonisolated static func dayString(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    nonisolated static func parseDay(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: s)
    }
}

/// Et gjøremål som er under utfylling i skjemaet
struct TaskDraft {
    var title = ""
    var description = ""
    var project = "inn"
    var context = ""
    var due: Date?
    var start: Date?
    var letMorningSort = false
    var suggestionID: UUID?
}

/// Fyller ut et gjøremål fra en e-post med Apples språkmodell på telefonen (gratis, ingenting sendes ut).
enum TaskDrafter {
    /// Er Apples språkmodell klar på denne enheten?
    static var modellKlar: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    static func draft(subject: String, body: String, sender: String, received: Date,
                      projects: [GjorelisteAPI.Project], onlyIfActionable: Bool = false) async -> TaskDraft? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability {
                return await draftWithModel(subject: subject, body: String(body.prefix(3500)), sender: sender,
                                            received: received, projects: projects, onlyIfActionable: onlyIfActionable)
            }
        }
        #endif
        if onlyIfActionable { return nil }
        return TaskDraft(title: "Følg opp: \(subject)",
                         description: "E-post fra \(sender).")
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, *)
    private static func draftWithModel(subject: String, body: String, sender: String, received: Date,
                                       projects: [GjorelisteAPI.Project], onlyIfActionable: Bool) async -> TaskDraft? {
        let day = DateFormatter()
        day.locale = Locale(identifier: "nb_NO")
        day.dateFormat = "EEEE d. MMMM yyyy (yyyy-MM-dd)"
        let projectList = projects.map { "\($0.k): \($0.n)" }.joined(separator: "\n")
        let instructions = """
        Du er sekretær for Tor og lager gjøremål fra e-post til gjørelista hans. \
        Tittelen er en kort, konkret handling i imperativ på norsk (f.eks. «Svar Kari om møtetidspunkt»). \
        Beskrivelsen er 1–3 korte setninger med det Tor trenger for å gjøre oppgaven: hvem, hva, frister, beløp. \
        Velg prosjektnøkkel fra lista; bruk «inn» hvis ingen passer. \
        actionable er false for nyhetsbrev, reklame, kvitteringer og e-post som bare er til orientering.
        """
        let prompt = """
        I dag er \(day.string(from: Date())). E-posten ble sendt \(day.string(from: received)).
        Prosjekter (nøkkel: navn):
        \(projectList)

        Fra: \(sender)
        Emne: \(subject)

        \(body)
        """
        do {
            let session = LanguageModelSession(instructions: instructions)
            let r = try await session.respond(to: prompt, generating: DraftedTask.self).content
            if onlyIfActionable && !r.actionable { return nil }
            let keys = Set(projects.map(\.k))
            return TaskDraft(title: r.title.trimmingCharacters(in: .whitespacesAndNewlines),
                             description: r.description.trimmingCharacters(in: .whitespacesAndNewlines),
                             project: keys.contains(r.projectKey) ? r.projectKey : "inn",
                             context: r.context,
                             due: TaskStore.parseDay(r.dueDate))
        } catch {
            return onlyIfActionable ? nil : TaskDraft(title: "Følg opp: \(subject)", description: "E-post fra \(sender).")
        }
    }
    #endif
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
@Generable
struct DraftedTask {
    @Guide(description: "true hvis e-posten krever at Tor gjør noe (svare, ordne, betale, møte, bestemme)")
    var actionable: Bool
    @Guide(description: "Kort tittel i imperativ på norsk")
    var title: String
    @Guide(description: "1–3 korte setninger med det som trengs for å gjøre oppgaven")
    var description: String
    @Guide(description: "Prosjektnøkkel fra lista, eller inn")
    var projectKey: String
    @Guide(description: "Hvor oppgaven gjøres: PC, E-post, Telefon, Melding, Hjemme, Ute eller tom tekst")
    var context: String
    @Guide(description: "Frist i formatet yyyy-MM-dd hvis e-posten nevner en, ellers tom tekst")
    var dueDate: String
}
#endif
