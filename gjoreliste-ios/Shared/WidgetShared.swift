import Foundation
import AppIntents
import WidgetKit
import SwiftUI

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
    /// Valgene for plakaten, så widgeter og klokke regner ut riktig dag selv, også uten at appen har vært åpnet.
    var plakat: PlakatValg? = nil
    /// «Ring meg»-oppgavene: de synes også på plakaten.
    var spesial: [WidgetItem]? = nil

    /// Plakaten som skal stå på tidspunktet `d`, eller nil.
    func plakaten(_ d: Date) -> Plakat? { loggedIn ? (plakat ?? PlakatValg()).oppe(ShortDate.iso(d)) : nil }
    func spesielle(_ d: Date) -> [WidgetItem] { (spesial ?? []).filter { $0.visible(at: d) } }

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
        if snap.spesial?.contains(where: { $0.id == taskId }) == true {
            snap.spesial?.removeAll { $0.id == taskId }
            if !snap.items.contains(where: { $0.id == taskId }) { Shared.saveSnapshot(snap) }
        }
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

// MARK: - Plakaten (Tor 24.12.2026, skisse A)

/// En fridag eller ferie: gjøremålene skjules bak en plakat. Bare «Ring meg»-oppgavene synes gjennom den.
struct Plakat: Equatable {
    var tittel: String
    var symbol: String
}

struct PlakatDag {
    let nokkel: String
    let navn: String
    let dato: String   // "MM-dd", tom for bursdagen (den ligger i databasen, aldri i koden)
    let plakat: Plakat

    static let alle: [PlakatDag] = [
        .init(nokkel: "julaften", navn: "Julaften", dato: "12-24", plakat: .init(tittel: "God jul!", symbol: "tree.fill")),
        .init(nokkel: "juledag", navn: "1. juledag", dato: "12-25", plakat: .init(tittel: "God jul!", symbol: "tree.fill")),
        .init(nokkel: "nyttarsaften", navn: "Nyttårsaften", dato: "12-31", plakat: .init(tittel: "Godt nyttår!", symbol: "sparkles")),
        .init(nokkel: "nyttarsdag", navn: "1. nyttårsdag", dato: "01-01", plakat: .init(tittel: "Godt nytt år!", symbol: "sparkles")),
        .init(nokkel: "mai1", navn: "1. mai", dato: "05-01", plakat: .init(tittel: "God 1. mai!", symbol: "flag.fill")),
        .init(nokkel: "mai17", navn: "17. mai", dato: "05-17", plakat: .init(tittel: "God 17. mai!", symbol: "flag.2.crossed.fill")),
        .init(nokkel: "bursdag", navn: "Bursdagen din", dato: "", plakat: .init(tittel: "Gratulerer med dagen!", symbol: "birthday.cake.fill")),
    ]
}

/// Ligger i listeinnstillingene (config «gjoreliste-innstillinger»), så iPhone, Mac og nettsiden er like.
struct PlakatValg: Codable, Equatable {
    var feriemodus = false
    /// Dager han har slått av
    var av: [String] = []
    /// "MM-dd"
    var bursdag = ""
    /// Datoen han sist tok ned plakaten ("yyyy-MM-dd")
    var nede = ""

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        feriemodus = try c.decodeIfPresent(Bool.self, forKey: .feriemodus) ?? false
        av = try c.decodeIfPresent([String].self, forKey: .av) ?? []
        bursdag = try c.decodeIfPresent(String.self, forKey: .bursdag) ?? ""
        nede = try c.decodeIfPresent(String.self, forKey: .nede) ?? ""
    }

    /// Plakaten som hører til datoen, også om den er tatt ned. Fridagen går foran ferien.
    func dagen(_ iso: String) -> Plakat? {
        let md = String(iso.dropFirst(5))
        if let d = PlakatDag.alle.first(where: { !av.contains($0.nokkel) && ($0.nokkel == "bursdag" ? bursdag : $0.dato) == md }) {
            return d.plakat
        }
        return feriemodus ? Plakat(tittel: "God ferie!", symbol: "beach.umbrella.fill") : nil
    }
    func oppe(_ iso: String) -> Plakat? { nede == iso ? nil : dagen(iso) }
}

let plakatGronn = Color(red: 0.06, green: 0.43, blue: 0.34)

/// Plakaten i appen (iPhone og Mac): hele flaten, med «Ring meg»-oppgavene og «Ta ned plakaten».
struct PlakatView: View {
    let plakat: Plakat
    let oppgaver: [(id: String, tittel: String)]
    let gjort: (String) -> Void
    /// Trykk på teksten: åpner oppgaven i arket over plakaten (samme ark som en lenke åpner)
    let apne: (String) -> Void
    let taNed: () -> Void

    var body: some View {
        GeometryReader { g in
            ScrollView {
                VStack(spacing: 8) {
                    Image(systemName: plakat.symbol).font(.largeTitle).imageScale(.large).accessibilityHidden(true)
                    Text(plakat.tittel).font(.system(.largeTitle, design: .rounded).weight(.heavy)).multilineTextAlignment(.center)
                    Text("Gjøremålene har fri").font(.subheadline)
                    // Sirkelen krysser av, resten av raden åpner oppgaven, som i widgeten og ellers i appen (Tor 26.12.2026)
                    ForEach(oppgaver, id: \.id) { o in
                        HStack(alignment: .top, spacing: 0) {
                            Button { gjort(o.id) } label: {
                                Image(systemName: "circle").font(.title3)
                                    .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 12)
                                    .frame(minWidth: 44, minHeight: 44, alignment: .top)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Merk «\(o.tittel)» som gjort")
                            Button { apne(o.id) } label: {
                                HStack(spacing: 0) {
                                    Text(o.tittel).font(.headline).multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                                .padding(.trailing, 12).padding(.vertical, 12)
                                .frame(minHeight: 44, alignment: .top)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(o.tittel)
                            .accessibilityHint("Åpner oppgaven")
                        }
                        .background(.white.opacity(0.18), in: .rect(cornerRadius: 14))
                    }
                    .padding(.top, 6)
                    Button(action: taNed) {
                        Text("Ta ned plakaten").padding(.horizontal, 16).padding(.vertical, 8)
                            .overlay(Capsule().stroke(.white, lineWidth: 1))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 10)
                }
                .padding(16)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity, minHeight: g.size.height)
            }
        }
        .foregroundStyle(.white)
        .background(plakatGronn.gradient, in: .rect(cornerRadius: 22))
        .padding(8)
    }
}

#if !os(watchOS)
/// Innstillingene for plakaten, like på iPhone og Mac.
struct PlakatInnstillinger: View {
    @Binding var valg: PlakatValg

    private func dag(_ k: String) -> Binding<Bool> {
        Binding(get: { !valg.av.contains(k) }, set: { på in
            var v = valg
            v.av.removeAll { $0 == k }
            if !på { v.av.append(k) } else { v.nede = "" }
            valg = v
        })
    }
    private var bursdag: Binding<Date> {
        Binding(get: {
            let md = valg.bursdag.split(separator: "-").compactMap { Int($0) }
            var c = Calendar.current.dateComponents([.year], from: Date())
            c.month = md.count == 2 ? md[0] : 1
            c.day = md.count == 2 ? md[1] : 1
            return Calendar.current.date(from: c) ?? Date()
        }, set: { valg.bursdag = String(ShortDate.iso($0).dropFirst(5)) })
    }

    var body: some View {
        Section("Plakat") {
            Toggle(isOn: Binding(get: { valg.feriemodus }, set: { på in
                var v = valg
                v.feriemodus = på
                if på { v.nede = "" }
                valg = v
            })) { Label("Feriemodus", systemImage: "beach.umbrella") }
            DisclosureGroup {
                ForEach(PlakatDag.alle, id: \.nokkel) { d in Toggle(d.navn, isOn: dag(d.nokkel)) }
                DatePicker("Bursdagsdato", selection: bursdag, displayedComponents: .date)
            } label: { Label("Fridager med plakat", systemImage: "calendar") }
        }
    }
}
#endif
