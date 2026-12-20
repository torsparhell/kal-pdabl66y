import AppIntents
import CoreSpotlight
import Foundation
import Security
import WidgetKit

// Tor 20.12.2026 (svar på designgjennomgangen): widget med neste møte, Snarveier og Spotlight – likt på iPhone og Mac
// der det passer. Alt skjer på enheten: ingen server og ingen KI.

// MARK: - Neste møter, delt med widgeten

/// De neste møtene i en liten liste som widgeten leser. Ligger i en delt nøkkelring-gruppe (bare denne enheten),
/// ikke i en app-gruppe: appen signeres i skyen ved opplasting, og det tåler ikke app-grupper (som Hjem, 1.12.2026).
/// Samme definisjon ligger i MoteWidgets/MoteWidgets.swift – hold dem like.
struct NesteMoter: Codable, Equatable {
    struct Rad: Codable, Equatable, Identifiable {
        var id: String
        var tittel: String
        var organ: String
        var start: Date
        var sted: String?
        var heldag: Bool
    }
    var moter: [Rad] = []

    static let gruppe = "58JTXHRBED.no.sparhell.mote.widget"
    private static var sok: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "no.sparhell.mote.widget",
         kSecAttrAccount as String: "neste", kSecAttrAccessGroup as String: gruppe]
    }

    /// Skriver lista og ber widgeten tegne seg på nytt – bare når noe er endret. Feiler stille på Mac uten delt nøkkelring.
    static func skriv(_ moter: [Mote]) {
        let rader = moter.compactMap { m -> Rad? in
            guard let s = m.startDato else { return nil }
            return Rad(id: m.id, tittel: m.tittel, organ: m.organ, start: s, sted: m.sted, heldag: m.erHeldag)
        }
        let ny = NesteMoter(moter: Array(rader.prefix(6)))
        UserDefaults.standard.set(try? JSONEncoder().encode(ny), forKey: "nesteMoter")   // for Snarveier
        guard let d = try? JSONEncoder().encode(ny), d != lesData() else { return }
        let st = SecItemUpdate(sok as CFDictionary, [kSecValueData as String: d] as CFDictionary)
        if st == errSecItemNotFound {
            var q = sok; q[kSecValueData as String] = d; q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(q as CFDictionary, nil)
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func lesData() -> Data? {
        var q = sok; q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
        var r: AnyObject?
        return SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess ? r as? Data : nil
    }

    /// Det appen sist så (for Snarveier, som kjører i appen)
    static func lagret() -> NesteMoter {
        guard let d = UserDefaults.standard.data(forKey: "nesteMoter"),
              let v = try? JSONDecoder().decode(NesteMoter.self, from: d) else { return NesteMoter() }
        return v
    }
}

// MARK: - Spotlight

/// Møtene i Spotlight (iPhone og Mac): tittel, organ, tid og sted. Trykk åpner møtet (moter://mote/<id>).
enum MoteSpotlight {
    static let domene = "no.sparhell.mote.moter"
    private static var sist: Int = 0

    static func indekser(_ moter: [Mote]) {
        let utvalg = Array(moter.filter { !$0.erArkivert }.prefix(400))
        var h = Hasher()
        for m in utvalg { h.combine(m.id); h.combine(m.tittel); h.combine(m.organ); h.combine(m.start); h.combine(m.sted) }
        let n = h.finalize()
        guard n != sist else { return }
        sist = n
        let elementer = utvalg.map { m -> CSSearchableItem in
            let a = CSSearchableItemAttributeSet(contentType: .content)
            a.title = m.tittel
            a.contentDescription = [m.organ, m.tidLang, m.sted].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
            a.keywords = ["møte", m.organ].filter { !$0.isEmpty }
            a.startDate = m.startDato
            return CSSearchableItem(uniqueIdentifier: "moter://mote/\(m.id)", domainIdentifier: domene, attributeSet: a)
        }
        let indeks = CSSearchableIndex.default()
        indeks.deleteSearchableItems(withDomainIdentifiers: [domene]) { _ in
            indeks.indexSearchableItems(elementer) { _ in }
        }
    }

    /// Lenka til møtet Tor trykket på i Spotlight
    static func lenke(_ aktivitet: NSUserActivity) -> URL? {
        (aktivitet.userInfo?[CSSearchableItemActivityIdentifier] as? String).flatMap(URL.init(string:))
    }
}

// MARK: - Snarveier (App Intents)

struct MoteEntitet: AppEntity {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Møte" }
    static var defaultQuery: MoteSporring { MoteSporring() }
    let id: String
    let tittel: String
    let tid: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(tittel)", subtitle: "\(tid)") }

    init(_ r: NesteMoter.Rad) {
        id = r.id
        tittel = r.tittel
        tid = r.heldag ? r.start.formatted(.dateTime.weekday(.wide).day().month(.wide))
                       : r.start.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute())
    }
}

struct MoteSporring: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [MoteEntitet] {
        NesteMoter.lagret().moter.filter { identifiers.contains($0.id) }.map(MoteEntitet.init)
    }
    func entities(matching string: String) async throws -> [MoteEntitet] {
        let s = string.lowercased()
        return NesteMoter.lagret().moter.filter { $0.tittel.lowercased().contains(s) || $0.organ.lowercased().contains(s) }.map(MoteEntitet.init)
    }
    func suggestedEntities() async throws -> [MoteEntitet] { NesteMoter.lagret().moter.map(MoteEntitet.init) }
}

/// «Neste møte»: svarer uten å åpne appen
struct NesteMoteIntent: AppIntent {
    static var title: LocalizedStringResource { "Neste møte" }
    static var description: IntentDescription { IntentDescription("Sier hvilket møte som er det neste, når og hvor.") }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let m = NesteMoter.lagret().moter.first(where: { $0.start > Date().addingTimeInterval(-3600) }) else {
            return .result(dialog: "Du har ingen kommende møter.")
        }
        let e = MoteEntitet(m)
        let sted = m.sted.map { $0.isEmpty ? "" : ", \($0)" } ?? ""
        return .result(dialog: "\(m.tittel) – \(e.tid)\(sted).")
    }
}

/// «Åpne møte»: åpner møtet i appen
struct ApneMoteIntent: AppIntent {
    static var title: LocalizedStringResource { "Åpne møte" }
    static var openAppWhenRun: Bool { true }
    @Parameter(title: "Møte") var mote: MoteEntitet

    @MainActor
    func perform() async throws -> some IntentResult {
        SnarveiApning.apne(mote.id)
        return .result()
    }
}

/// Møtet en snarvei ba om, til møtelista er klar til å vise det (appen kan være kald)
@MainActor
enum SnarveiApning {
    static var venter: String?
    static func apne(_ id: String) {
        venter = id
        NotificationCenter.default.post(name: .visFane, object: "moter")
        NotificationCenter.default.post(name: .apneMote, object: id)
        // Startet appen kald, er møtelista kanskje ikke klar ennå: si fra igjen etter 1 og 3 sekunder
        Task {
            for v in [1.0, 2.0] {
                try? await Task.sleep(for: .seconds(v))
                if let id = venter { NotificationCenter.default.post(name: .apneMote, object: id) }
            }
            venter = nil
        }
    }
}

struct MoteSnarveier: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NesteMoteIntent(), phrases: ["Neste møte i \(.applicationName)", "Hva er neste møte i \(.applicationName)"],
                    shortTitle: "Neste møte", systemImageName: "calendar")
        AppShortcut(intent: ApneMoteIntent(), phrases: ["Åpne møte i \(.applicationName)"],
                    shortTitle: "Åpne møte", systemImageName: "doc.text")
    }
}
