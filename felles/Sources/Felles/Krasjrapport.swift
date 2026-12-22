import Foundation
import MetricKit

/// Felles for alle appene (flyttet hit 3.12.2026). Krasjrapporter (01.12.2026): iOS/macOS samler krasj, heng og diskfeil (MetricKit) og leverer dem til appen
/// én gang i døgnet. De sendes til Supabase-tabellen `krasjrapporter` med den offentlige nøkkelen.
/// Rapportene inneholder bare stakkspor og enhetstype, ingen innhold fra appen.
/// Uten nett lagres de på enheten og sendes neste gang appen starter.
///
/// Måletall (22.12.2026): MetricKit leverer også ett sett tall per døgn – oppstartstid, hengetid, andel hakking ved
/// rulling og hvor ofte systemet avsluttet appen i bakgrunnen (og hvorfor). De lagres samme sted med
/// `data.type = "metrikk"`, så virkningen av ytelsesrettinger kan måles. Bare tall: posisjons-, nett- og
/// mobilnettdelene og appens egne målepunkter tas bort før sending. **Jobb bruker ikke denne klassen** (Tor 22.12.2026:
/// Jobb sender ingenting til Tors server) – databasen avviser også alt med app = jobb.
public final class Krasjrapport: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = Krasjrapport()
    private var app = ""
    /// Én sending om gangen: start() og didReceive() kunne sende den samme fila to ganger (gjennomgang 21.12.2026)
    private let sendeLas = NSLock()
    private var sender = false
    private static let url = URL(string: "https://oqdjxiokzjepznvhbvkn.supabase.co/rest/v1/krasjrapporter")!
    private static let nokkel = "sb_publishable_PxQBW9-6M1Xm3YKiSWI6ow_1XNsT0YH"

    private static var mappe: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("krasj-ventende", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Kalles når appen starter
    public static func start(app: String) {
        shared.app = app
        MXMetricManager.shared.add(shared)
        Task.detached(priority: .background) { await shared.sendLagrede() }
    }

    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for p in payloads {
            let data = p.jsonRepresentation()
            let fil = Self.mappe.appendingPathComponent(UUID().uuidString + ".json")
            try? data.write(to: fil, options: .atomic)
        }
        Task.detached(priority: .background) { await self.sendLagrede() }
    }

    /// Appene som aldri skal sende måletall (Jobb kaller ikke start() lenger; dette er et ekstra vern)
    private static let utenMaaletall: Set<String> = ["jobb"]
    /// Deler av måletallene som ikke trengs for å måle fart, og som sier noe om bruk (hvor lenge posisjon er
    /// brukt, hvor mye nett over wifi/mobil, mobildekning) eller har navn appen selv har satt
    private static let utelatt = ["locationActivityMetrics", "networkTransferMetrics", "cellularConditionMetrics", "signpostMetrics"]

    public func didReceive(_ payloads: [MXMetricPayload]) {
        guard !Self.utenMaaletall.contains(app) else { return }
        for p in payloads {
            guard var tall = (try? JSONSerialization.jsonObject(with: p.jsonRepresentation())) as? [String: Any] else { continue }
            for nokkel in Self.utelatt { tall[nokkel] = nil }
            if var meta = tall["metaData"] as? [String: Any] {
                meta["regionFormat"] = nil
                tall["metaData"] = meta
            }
            tall["type"] = "metrikk"
            guard let data = try? JSONSerialization.data(withJSONObject: tall) else { continue }
            let fil = Self.mappe.appendingPathComponent(UUID().uuidString + ".json")
            try? data.write(to: fil, options: .atomic)
        }
        Task.detached(priority: .background) { await self.sendLagrede() }
    }

    /// Resultatet av én sending. Avvist = serveren sa 4xx (f.eks. en tilgangsregel som ikke slipper raden inn).
    private enum Svar { case sendt, avvist, feilet }
    /// Rapporter som blir avvist, beholdes og prøves igjen (22.12.2026: før ble de slettet ved 4xx, og alle rapportene
    /// gikk tapt mens tilgangsregelen i databasen var feil). Tak, så ingenting blir liggende evig: høyst 10 forsøk per
    /// rapport, høyst ett forsøk hver 6. time etter en avvisning, og ingen rapport eldre enn 14 dager.
    private static let maksForsok = 10
    private static let maksAlder: TimeInterval = 14 * 86400
    private static let pauseEtterAvvist: TimeInterval = 6 * 3600
    private static let forsokNokkel = "krasjrapport-forsok"
    private static let pauseNokkel = "krasjrapport-pause-til"

    private func sendLagrede() async {
        sendeLas.lock()
        if sender { sendeLas.unlock(); return }
        sender = true
        sendeLas.unlock()
        defer { sendeLas.lock(); sender = false; sendeLas.unlock() }
        let lager = UserDefaults.standard
        var forsok = (lager.dictionary(forKey: Self.forsokNokkel) as? [String: Int]) ?? [:]
        let filer = (try? FileManager.default.contentsOfDirectory(at: Self.mappe, includingPropertiesForKeys: [.creationDateKey])) ?? []
        // Rydd først: for gamle rapporter, og tellere for filer som ikke finnes lenger
        var igjen: [URL] = []
        for fil in filer {
            let laget = (try? fil.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? Date()
            if Date().timeIntervalSince(laget) > Self.maksAlder {
                try? FileManager.default.removeItem(at: fil)
            } else {
                igjen.append(fil)
            }
        }
        let navn = Set(igjen.map(\.lastPathComponent))
        forsok = forsok.filter { navn.contains($0.key) }
        defer { lager.set(forsok, forKey: Self.forsokNokkel) }
        // Etter en avvisning: vent før neste forsøk, så appen ikke spør serveren ved hver oppstart
        if Date().timeIntervalSince1970 < lager.double(forKey: Self.pauseNokkel) { return }
        for fil in igjen {
            guard let data = try? Data(contentsOf: fil), let innhold = try? JSONSerialization.jsonObject(with: data) else {
                try? FileManager.default.removeItem(at: fil); continue
            }
            switch await send(innhold) {
            case .sendt:
                try? FileManager.default.removeItem(at: fil)
                forsok[fil.lastPathComponent] = nil
            case .avvist:
                let n = (forsok[fil.lastPathComponent] ?? 0) + 1
                if n >= Self.maksForsok {
                    try? FileManager.default.removeItem(at: fil)
                    forsok[fil.lastPathComponent] = nil
                } else {
                    forsok[fil.lastPathComponent] = n
                }
                lager.set(Date().timeIntervalSince1970 + Self.pauseEtterAvvist, forKey: Self.pauseNokkel)
                return
            case .feilet:
                return
            }
        }
    }

    private func send(_ innhold: Any) async -> Svar {
        #if os(macOS)
        let plattform = "mac"
        #else
        let plattform = "ios"
        #endif
        let info = Bundle.main.infoDictionary ?? [:]
        let versjon = "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))"
        var u = utsname(); uname(&u)
        let enhet = withUnsafeBytes(of: &u.machine) { buf in String(decoding: buf.prefix(while: { b in b != 0 }), as: UTF8.self) }
        let rad: [String: Any] = ["app": app, "plattform": plattform, "versjon": versjon, "enhet": enhet, "data": innhold]
        guard let body = try? JSONSerialization.data(withJSONObject: rad) else { return .sendt }   // kan ikke sendes: fjernes
        var req = URLRequest(url: Self.url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(Self.nokkel, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        req.httpBody = body
        guard let (_, resp) = try? await URLSession.shared.data(for: req) else { return .feilet }
        let kode = (resp as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(kode) { return .sendt }
        // 408 og 429 er forbigående (som 5xx). Andre 4xx: serveren avviser raden – behold den og prøv igjen senere.
        if (400..<500).contains(kode) && kode != 408 && kode != 429 { return .avvist }
        return .feilet
    }
}
