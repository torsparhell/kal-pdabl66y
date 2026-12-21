import Foundation
import AppIntents
import WidgetKit

/// Felles for appen og widgetene. Appen skriver et øyeblikksbilde av lista til App Group-en,
/// widgetene leser det. Avkrysninger i en widget legges i en kø som appen sender til Supabase.
enum Shared {
    static let appGroup = "group.no.sparhell.gjoreliste"
    static var defaults: UserDefaults { UserDefaults(suiteName: appGroup) ?? .standard }
    private static let snapshotKey = "widgetSnapshot"
    private static let pendingKey = "pendingDone"

    static func loadSnapshot() -> WidgetSnapshot {
        guard let data = defaults.data(forKey: snapshotKey),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return .empty }
        return snap
    }

    static func saveSnapshot(_ s: WidgetSnapshot) {
        if let data = try? JSONEncoder().encode(s) { defaults.set(data, forKey: snapshotKey) }
    }
    /// Øyeblikksbildet slik det ligger lagret, så appen kan la være å skrive og tegne widgetene når ingenting er endret
    static func lagretSnapshotData() -> Data? { defaults.data(forKey: snapshotKey) }

    static func pending() -> [String] { defaults.stringArray(forKey: pendingKey) ?? [] }

    /// Widget og app kan skrive i køen samtidig (to prosesser). En fillås i App Group-en gjør les-endre-skriv
    /// til én operasjon, så ingen avkrysning forsvinner (feiljakt gj-b20-01).
    private static func medLaas<T>(_ arbeid: () -> T) -> T {
        guard let mappe = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup) else { return arbeid() }
        let fd = open(mappe.appendingPathComponent("pendingDone.lock").path, O_CREAT | O_RDWR, 0o644)
        guard fd >= 0 else { return arbeid() }
        defer { close(fd) }
        flock(fd, LOCK_EX)
        defer { flock(fd, LOCK_UN) }
        return arbeid()
    }

    /// Når hver avkrysning i widgeten ble gjort, så appen fører den på riktig dag (feiljakt 2026-12-12-gk-gjore-12)
    private static let pendingTidKey = "pendingDoneAt"
    static func pendingTid(_ id: String) -> Date? {
        (defaults.dictionary(forKey: pendingTidKey)?[id] as? Double).map { Date(timeIntervalSince1970: $0) }
    }

    static func addPending(_ id: String) {
        medLaas {
            var p = pending()
            if !p.contains(id) {
                p.append(id)
                var tider = defaults.dictionary(forKey: pendingTidKey) ?? [:]
                tider[id] = Date().timeIntervalSince1970
                defaults.set(tider, forKey: pendingTidKey)
            }
            defaults.set(p, forKey: pendingKey)
        }
    }

    /// Tar en avkrysning ut av køen først når appen har lagt den i sin egen kø (eller den ikke trengs lenger),
    /// så den ikke går tapt hvis lista ikke er lastet eller sendingen feiler (feiljakt gj-b20-01).
    static func removePending(_ id: String) {
        medLaas {
            var p = pending()
            p.removeAll { $0 == id }
            if p.isEmpty { defaults.removeObject(forKey: pendingKey) } else { defaults.set(p, forKey: pendingKey) }
            var tider = defaults.dictionary(forKey: pendingTidKey) ?? [:]
            tider.removeValue(forKey: id)
            tider = tider.filter { p.contains($0.key) }
            if tider.isEmpty { defaults.removeObject(forKey: pendingTidKey) } else { defaults.set(tider, forKey: pendingTidKey) }
        }
    }

    // «Del til Gjøreliste» (skisse 8, Tor 12.12.2026): del-utvidelsen legger nye oppgaver her,
    // og appen lager dem gjennom den vanlige køen neste gang den åpnes. Utvidelsen trenger verken nett eller innlogging.
    private static let deltKey = "deltOppgaver"

    static func delte() -> [DeltOppgave] {
        guard let data = defaults.data(forKey: deltKey),
              let liste = try? JSONDecoder().decode([DeltOppgave].self, from: data) else { return [] }
        return liste
    }

    /// Med samme fillås som avkrysningskøen, så to raske delinger ikke overskriver hverandre (gk-gjoreliste-2-18)
    static func addDelt(_ d: DeltOppgave) {
        medLaas {
            var liste = delte()
            liste.append(d)
            if let data = try? JSONEncoder().encode(liste) { defaults.set(data, forKey: deltKey) }
        }
    }

    /// Fjerner de delte oppgavene appen har lagt i sin egen kø – først etterpå, så en krasj underveis ikke
    /// mister resten (gk-gjoreliste-1-17)
    static func fjernDelte(_ ider: Set<String>) {
        medLaas {
            let rest = delte().filter { !ider.contains($0.id) }
            if rest.isEmpty { defaults.removeObject(forKey: deltKey) }
            else if let data = try? JSONEncoder().encode(rest) { defaults.set(data, forKey: deltKey) }
        }
    }

    /// Henter og tømmer køen med delte oppgaver (brukes av appen).
    /// Fjerner bare de oppgavene som ble lest – en som utvidelsen la til i mellomtiden, blir liggende til neste gang
    /// (feiljakt 2026-12-13-gjoreliste-delt-ko: før ble hele lista slettet, og en delt oppgave kunne forsvinne).
    static func takeDelt() -> [DeltOppgave] {
        medLaas {
            let liste = delte()
            guard !liste.isEmpty else { return [] }
            let lest = Set(liste.map(\.id))
            let rest = delte().filter { !lest.contains($0.id) }
            if rest.isEmpty { defaults.removeObject(forKey: deltKey) }
            else if let data = try? JSONEncoder().encode(rest) { defaults.set(data, forKey: deltKey) }
            return liste
        }
    }
}

/// En oppgave laget fra systemets Del-ark. Lenken blir første kilde under «Hvor kommer dette fra».
struct DeltOppgave: Codable, Hashable {
    var id: String
    var t: String
    var url: String? = nil
    var domene: String? = nil
    var notat: String? = nil
    var at: String? = nil     // «12.12 kl. 13:30», som de andre kildene
}

struct WidgetItem: Codable, Hashable, Identifiable {
    var id: String
    var t: String
    var dueDate: String      // YYYY-MM-DD
    var star: Bool
    var minutes: Int
    var context: String      // PC, Telefon, Hjemme …
    var pts: Int
    var kl: String? = nil   // "HH:MM": vises ikke før dette klokkeslettet den dagen den skal gjøres

    /// Tidspunktet oppgaven dukker opp på dagen `d`, hvis den har klokkeslett og skal gjøres da.
    func appears(on d: Date) -> Date? {
        guard let kl, dueDate == ShortDate.iso(d) else { return nil }
        let hm = kl.split(separator: ":").compactMap { Int($0) }
        guard hm.count == 2 else { return nil }
        return Calendar.current.date(bySettingHour: hm[0], minute: hm[1], second: 0, of: d)
    }
    func visible(at d: Date) -> Bool { appears(on: d).map { $0 <= d } ?? true }
    var urgent: Bool { dueDate <= ShortDate.today }
    var dueLabel: String { ShortDate.label(dueDate) }
}

/// Datoer som "YYYY-MM-DD" i lokal tid, og korte etiketter som i appen.
enum ShortDate {
    private static let f: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static var today: String { f.string(from: Date()) }
    static func iso(_ d: Date) -> String { f.string(from: d) }
    static func label(_ s: String) -> String {
        guard let d = f.date(from: String(s.prefix(10))), let t = f.date(from: today) else { return "" }
        let k = Calendar.current.dateComponents([.day], from: t, to: d).day ?? 0
        if k <= 0 { return "i dag" }
        if k == 1 { return "i morgen" }
        let wd = ["søn", "man", "tir", "ons", "tor", "fre", "lør"][Calendar.current.component(.weekday, from: d) - 1]
        return "\(wd) \(Calendar.current.component(.day, from: d)).\(Calendar.current.component(.month, from: d))"
    }
}

struct WidgetSnapshot: Codable {
    var points: Int
    var goal: Int
    var doneToday: Int
    var urgentLeft: Int
    var items: [WidgetItem]
    var day: String          // datoen øyeblikksbildet gjelder (YYYY-MM-DD)
    var loggedIn: Bool
    /// Dagsmålet «mer ut enn inn» (Tor 3.12.2026): gjøremål unna i dag og målet. nil = dagsmålet er av (100 poeng).
    var lukket: Int? = nil
    var mal: Int? = nil
    /// «Ajour 21. des», eller nil når ajour-datoen er slått av.
    var ajour: String? = nil

    /// Det widgeten skal vise på et gitt tidspunkt: oppgaver med klokkeslett dukker opp når tiden er inne.
    func visible(at d: Date) -> WidgetSnapshot {
        var s = self
        // urgentLeft regnes med oppgavene som venter på klokkeslett; trekk fra dem som ikke er synlige ennå.
        s.items = items.filter { $0.visible(at: d) }
        s.urgentLeft = max(0, urgentLeft - items.filter { !$0.visible(at: d) && $0.urgent }.count)
        return s
    }

    static let empty = WidgetSnapshot(points: 0, goal: 100, doneToday: 0, urgentLeft: 0, items: [], day: "", loggedIn: false)

    static let preview = WidgetSnapshot(
        points: 45, goal: 100, doneToday: 3, urgentLeft: 4,
        items: [
            WidgetItem(id: "a", t: "Svar Remi om kasserermøtene 2027", dueDate: "2000-01-01", star: true, minutes: 5, context: "Melding", pts: 30),
            WidgetItem(id: "b", t: "Send styreprotokollene til signering", dueDate: "2000-01-01", star: false, minutes: 30, context: "PC", pts: 30),
            WidgetItem(id: "c", t: "Kjøp adventskalenderbokser", dueDate: "2000-01-01", star: false, minutes: 5, context: "Ute", pts: 22),
            WidgetItem(id: "d", t: "Ring Henning om kronikken", dueDate: "2999-01-01", star: false, minutes: 15, context: "Telefon", pts: 25),
            WidgetItem(id: "e", t: "Les sakspapirene til styremøtet", dueDate: "2999-01-02", star: false, minutes: 15, context: "PC", pts: 15)
        ],
        day: "", loggedIn: true)
}

/// Krysser av en oppgave rett fra widgeten. Appen sender det til databasen neste gang den åpnes.
struct CompleteTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Merk som gjort"
    static var isDiscoverable: Bool = false

    @Parameter(title: "Oppgave")
    var taskId: String

    init() {}
    init(taskId: String) { self.taskId = taskId }

    func perform() async throws -> some IntentResult {
        Shared.addPending(taskId)
        var snap = Shared.loadSnapshot()
        if let i = snap.items.firstIndex(where: { $0.id == taskId }) {
            let item = snap.items.remove(at: i)
            snap.points += item.pts
            snap.doneToday += 1
            if let l = snap.lukket { snap.lukket = l + 1 }
            if item.urgent { snap.urgentLeft = max(0, snap.urgentLeft - 1) }
            Shared.saveSnapshot(snap)
        }
        return .result()
    }
}


/// Åpner appen. Brukes av knappen på låst skjerm (kontrollsenteret og låseskjermen).
struct OpenGjorelisteIntent: AppIntent {
    static var title: LocalizedStringResource = "Åpne Gjøreliste"
    static var description = IntentDescription("Åpner gjørelista.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult { .result() }
}
