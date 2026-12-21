// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Hurtigbuffer med én liten fil per måned (Tor 7.12.2026): alt du har sett lagres på telefonen og vises
// med en gang neste gang, også uten nett, mens Google oppdaterer i bakgrunnen. Oppstarten leser bare
// månedene rundt i dag, så den blir ikke tregere av at du har rullet mange år tilbake.
import Foundation

/// Lagrer og leser hendelser per måned i `kalender-maaneder/` i appens egen mappe.
/// En hendelse som går over flere måneder ligger i hver av dem (de slås sammen på id når de leses).
actor Maanedslager {
    static let shared = Maanedslager()

    /// Det som sist ble skrevet for hver måned (sjekksum), så bare måneder som er endret skrives på nytt
    private var skrevet: [String: Int] = [:]
    /// Hendelsene som sist ble sett for hver måned (sjekksum i minnet). Er de uendret, kodes ikke måneden på nytt
    /// bare for å sammenlikne – før ble alle kjente måneder JSON-kodet ved hver endring (feiljakt gk-felles-1-17).
    private var sett: [String: Int] = [:]

    nonisolated static var mappe: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("kalender-maaneder", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    nonisolated private static func fil(_ maaned: String) -> URL { mappe.appendingPathComponent(maaned + ".json") }
    nonisolated private static var kalenderFil: URL { mappe.appendingPathComponent("kalendere.json") }

    /// Den gamle hurtigbufferen (én stor fil, før 7.12.2026). Leses én gang og slettes.
    nonisolated static var gammelFil: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("almanakk-cache.json")
    }

    /// Månedene en hendelse dekker (maks to år, så en feil sluttdato ikke gir tusenvis av filer)
    nonisolated static func maaneder(for e: CalEvent) -> [String] {
        let sisteØyeblikk = max(e.start, e.end.addingTimeInterval(-1))
        var m = CalendarMath.startOfMonth(e.start)
        let slutt = CalendarMath.startOfMonth(sisteØyeblikk)
        var ut: [String] = []
        while m <= slutt && ut.count < 24 {
            ut.append(CalendarMath.monthKey(m))
            m = CalendarMath.add(.month, 1, to: m)
        }
        return ut
    }

    // MARK: Lesing (trygt fra hvilken som helst tråd)

    nonisolated static func lesKalendere() -> [GCalendar]? {
        guard let d = try? Data(contentsOf: kalenderFil) else { return nil }
        return try? JSONDecoder().decode([GCalendar].self, from: d)
    }

    struct Lest: Sendable {
        var hendelser: [CalEvent] = []
        /// Månedene som fantes på disk
        var funnet: Set<String> = []
        /// Sjekksum per måned, så de ikke skrives på nytt uten at noe er endret
        var summer: [String: Int] = [:]
    }

    /// Hendelsene i månedene som finnes på disk
    nonisolated static func les(_ maaneder: [String]) -> Lest {
        let dekoder = JSONDecoder()
        var ut = Lest()
        for m in maaneder {
            guard let d = try? Data(contentsOf: fil(m)),
                  let liste = try? dekoder.decode([CalEvent].self, from: d) else { continue }
            ut.hendelser += liste
            ut.funnet.insert(m)
            ut.summer[m] = sum(d)
        }
        return ut
    }

    /// Sjekksum av hele innholdet (Data.hashValue ser bare på starten)
    nonisolated static func sum(_ d: Data) -> Int {
        var h = Hasher()
        d.withUnsafeBytes { h.combine(bytes: $0) }
        return h.finalize()
    }

    /// Husker hva som ligger på disk fra før
    func husk(_ summer: [String: Int]) {
        for (m, s) in summer where skrevet[m] == nil { skrevet[m] = s }
    }

    // MARK: Skriving

    /// Skriver månedene som er endret siden sist. `maaneder` er månedene appen har et fullstendig bilde av
    /// (hentet fra Google eller lest fra disk) – bare de skrives, så en halvt hentet måned aldri overskriver en hel.
    func skriv(hendelser: [CalEvent], maaneder: Set<String>, kalendere: [GCalendar]) {
        if Task.isCancelled { return }
        var perMaaned: [String: [CalEvent]] = [:]
        for e in hendelser {
            for m in Self.maaneder(for: e) where maaneder.contains(m) { perMaaned[m, default: []].append(e) }
        }
        let koder = JSONEncoder()
        koder.outputFormatting = .sortedKeys
        let vern: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        for m in maaneder {
            if Task.isCancelled { return }
            let liste = (perMaaned[m] ?? []).sorted { ($0.start, $0.id) < ($1.start, $1.id) }
            var h = Hasher()
            h.combine(liste)
            let innhold = h.finalize()
            if sett[m] == innhold, skrevet[m] != nil { continue }
            guard let d = try? koder.encode(liste) else { continue }
            let sum = Self.sum(d)
            if skrevet[m] == sum { sett[m] = innhold; continue }
            if (try? d.write(to: Self.fil(m), options: vern)) != nil { skrevet[m] = sum; sett[m] = innhold }
        }
        if let d = try? koder.encode(kalendere), skrevet["kalendere"] != Self.sum(d),
           (try? d.write(to: Self.kalenderFil, options: vern)) != nil {
            skrevet["kalendere"] = Self.sum(d)
        }
        // Den gamle store fila trengs ikke lenger når de nye er skrevet
        try? FileManager.default.removeItem(at: Self.gammelFil)
    }
}
