import Foundation
import SwiftMail

// Regelpakker (Tor 7.12.2026): de 174 gamle Gmail-filtrene fra batblib ble til 138 regler i én pakke,
// delt i grupper. Pakken vises som én linje i Regler (iPhone og Mac). Felles med Mac.

/// En gruppe i en pakke, f.eks. «Nettbutikker»
struct RegelGruppe: Identifiable {
    let navn: String
    var regler: [MailRule]
    var id: String { navn }

    var ikon: String { RegelPakke.ikon(for: navn) }
    var treff: Int { regler.reduce(0) { $0 + ($1.treff ?? 0) } }

    /// «Elkjop, Komplett, H&M +6»
    var avsendere: String {
        let navn = regler.sorted { ($0.treff ?? 0) > ($1.treff ?? 0) }.map(\.name)
        let første = navn.prefix(3).joined(separator: ", ")
        return navn.count > 3 ? "\(første) +\(navn.count - 3)" : første
    }

    /// Det gruppen gjør nå: «Av», «Arkiver», «Slett» …
    var status: String {
        let på = regler.filter(\.pakkePa)
        if på.isEmpty { return "Av" }
        let tekster = Set(på.map { RegelPakke.handlingTekst($0.effectiveActions) })
        if tekster.count > 1 { return "Blandet" }
        return tekster.first ?? ""
    }
}

enum RegelPakke {
    static let treÅr: TimeInterval = 3 * 365 * 86_400
    static let testDager = 14

    struct Valg: Hashable {
        let tekst: String
        let handlinger: [RuleAction]
    }

    /// Valgene for hva en gruppe skal gjøre
    static let handlinger: [Valg] = [
        Valg(tekst: "Arkiver og merk som lest", handlinger: [.markRead, .archive]),
        Valg(tekst: "Arkiver", handlinger: [.archive]),
        Valg(tekst: "Merk som lest", handlinger: [.markRead]),
        Valg(tekst: "Slett", handlinger: [.trash]),
    ]

    static func handlingTekst(_ h: [RuleAction]) -> String {
        if h.contains(.trash) { return "Slett" }
        if h.contains(.archive) { return "Arkiver" }
        if h.contains(.markRead) { return "Merk lest" }
        return h.first?.title ?? ""
    }

    static func ikon(for gruppe: String) -> String {
        switch gruppe {
        case "Nettbutikker": return "cart"
        case "Bank og betaling": return "creditcard"
        case "Medier og film": return "newspaper"
        case "Spill": return "gamecontroller"
        case "Reise": return "airplane"
        case "Undersøkelser": return "checklist"
        case "Tjenester og varsler": return "bell"
        case "Politikk": return "building.columns"
        case "Sport og foreninger": return "figure.run"
        case "Døde filtre": return "archivebox"
        default: return "tray"
        }
    }

    /// Pakkene som finnes, i rekkefølgen de kom
    static func pakker(_ regler: [MailRule]) -> [String] {
        var sett = Set<String>()
        return regler.compactMap(\.pakke).filter { sett.insert($0).inserted }
    }

    /// Ingen treff på tre år (bare regler som er talt)
    static func erDød(_ r: MailRule) -> Bool {
        guard r.talt != nil else { return false }
        // Treff uten dato er ikke «død»
        guard let siste = r.sisteTreff else { return (r.treff ?? 0) == 0 }
        return siste < Date().addingTimeInterval(-treÅr)
    }

    /// Grupperer regler etter gruppe, i samme rekkefølge som de ligger
    static func grupper(_ regler: [MailRule]) -> [RegelGruppe] {
        var rekkefølge: [String] = []
        var map: [String: [MailRule]] = [:]
        for r in regler {
            let g = r.gruppe ?? "Andre"
            if map[g] == nil { rekkefølge.append(g) }
            map[g, default: []].append(r)
        }
        return rekkefølge.map { RegelGruppe(navn: $0, regler: map[$0] ?? []) }
    }

    static func testFra(_ regler: [MailRule], pakke: String) -> Date? {
        regler.filter { $0.pakke == pakke }.compactMap(\.pakkeTest).min()
    }

    /// Slår testmodus av eller på for hele pakken
    @MainActor
    static func settTest(_ på: Bool, pakke: String, settings: SettingsStore) {
        let nå = Date()
        var regler = settings.rules
        for i in regler.indices where regler[i].pakke == pakke {
            if på, regler[i].pakkeTest == nil {
                regler[i].pakkeOnsketPa = regler[i].enabled
                regler[i].pakkeTest = nå
                regler[i].enabled = false
            } else if !på, regler[i].pakkeTest != nil {
                regler[i].enabled = regler[i].pakkeOnsketPa ?? false
                regler[i].pakkeTest = nil
                regler[i].pakkeOnsketPa = nil
            }
        }
        settings.rules = regler
    }

    /// Slår reglene av eller på (i testmodus: det de skal være når testen er over)
    @MainActor
    static func settPå(_ på: Bool, ids: Set<UUID>, settings: SettingsStore) {
        var regler = settings.rules
        for i in regler.indices where ids.contains(regler[i].id) {
            if regler[i].pakkeTest != nil { regler[i].pakkeOnsketPa = på } else { regler[i].enabled = på }
        }
        settings.rules = regler
    }

    @MainActor
    static func settHandling(_ h: [RuleAction], ids: Set<UUID>, settings: SettingsStore) {
        guard !h.isEmpty else { return }
        var regler = settings.rules
        for i in regler.indices where ids.contains(regler[i].id) {
            regler[i].actions = h
            regler[i].action = h.first { $0.removesFromInbox } ?? h[0]
        }
        settings.rules = regler
    }

    /// Fjerner reglene. Gir tilbake det som trengs for å angre (regelen og plassen den hadde).
    @MainActor
    static func fjern(ids: Set<UUID>, settings: SettingsStore) -> [(Int, MailRule)] {
        let fjernet = settings.rules.enumerated().filter { ids.contains($0.element.id) }.map { ($0.offset, $0.element) }
        settings.rules.removeAll { ids.contains($0.id) }
        return fjernet
    }

    @MainActor
    static func angre(_ fjernet: [(Int, MailRule)], settings: SettingsStore) {
        var regler = settings.rules
        for (plass, regel) in fjernet.sorted(by: { $0.0 < $1.0 }) where !regler.contains(where: { $0.id == regel.id }) {
            regler.insert(regel, at: min(plass, regler.count))
        }
        settings.rules = regler
    }
}

// MARK: Treffteller

/// Teller hvor mange e-poster hver regel i en pakke passer på, i alle kontoene og så langt bakover de går.
/// Gratis: bare IMAP-søk, ingen KI. Lagrer underveis, så et avbrudd ikke mister det som er talt.
@MainActor
final class TreffTeller: ObservableObject {
    static let shared = TreffTeller()

    @Published private(set) var kjører = false
    @Published private(set) var ferdige = 0
    @Published private(set) var totalt = 0
    @Published private(set) var feil: String?

    func tell(pakke: String, settings: SettingsStore, mail: MailStore) {
        guard !kjører else { return }
        let regler = settings.rules.filter { $0.pakke == pakke }
        let tjenester = mail.accounts.active.map { (navn: $0.label, tjeneste: mail.service(for: $0)) }
        guard !regler.isEmpty, !tjenester.isEmpty else { return }
        kjører = true
        ferdige = 0
        totalt = regler.count
        feil = nil
        Task {
            var resultat: [UUID: (Int, Date?)] = [:]
            var feilet = Set<String>()
            for regel in regler {
                let kriterier = regel.søkekriterier
                var sum = 0
                var siste: Date?
                // Regler som ikke ble talt riktig (en konto svarte ikke, eller regelen kan ikke søkes etter) lagres
                // ikke – ellers ble de stående som «ingen treff på 3 år» og kunne fjernes selv om de virker
                // (gjennomgang 12.12.2026)
                var usikker = kriterier.isEmpty
                if !kriterier.isEmpty {
                    await withTaskGroup(of: (Int, Date?, String?).self) { gruppe in
                        for t in tjenester {
                            gruppe.addTask {
                                do {
                                    let svar = try await t.tjeneste.tellTreff(kriterier)
                                    return (svar.antall, svar.siste, nil)
                                } catch {
                                    return (0, nil, t.navn)
                                }
                            }
                        }
                        for await (n, dato, galt) in gruppe {
                            sum += n
                            if let dato, dato > (siste ?? .distantPast) { siste = dato }
                            if let galt { feilet.insert(galt); usikker = true }
                        }
                    }
                }
                if !usikker { resultat[regel.id] = (sum, siste) }
                ferdige += 1
                if resultat.count >= 15 || ferdige == totalt {
                    lagre(resultat, settings: settings)
                    resultat = [:]
                }
            }
            if !feilet.isEmpty {
                feil = "Fikk ikke søkt i \(feilet.sorted().joined(separator: ", ")). Tallene kan være for lave – logg inn på nytt og tell igjen."
            }
            kjører = false
            await RegelSynk.synk(settings)
        }
    }

    private func lagre(_ resultat: [UUID: (Int, Date?)], settings: SettingsStore) {
        let nå = Date()
        var regler = settings.rules
        for i in regler.indices {
            guard let svar = resultat[regler[i].id] else { continue }
            regler[i].treff = svar.0
            regler[i].sisteTreff = svar.1
            regler[i].talt = nå
        }
        settings.rules = regler
    }
}

// MARK: Import fra Supabase (tabellen brev_regelpakker)

/// Henter regelpakker som er lagt i Supabase (av Claude) og legger dem til reglene, i testmodus.
/// Raden merkes som importert før reglene legges til, så bare én enhet (iPhone eller Mac) importerer;
/// den andre får dem med vanlig regelsynk.
enum RegelPakkeImport {
    private struct Rad: Decodable { let id: String; let navn: String; let regler: [Kort] }
    /// n = navn, g = gruppe, c = [felt, op, verdi], a = handlinger, b = bør sjekkes
    private struct Kort: Decodable { let n: String; let g: String; let c: [[String]]; let a: [String]; let b: Bool? }
    private struct Id: Decodable { let id: String }

    private static func forespørsel(_ sti: String, tilgang: String) -> URLRequest? {
        guard let url = URL(string: Secrets.supabaseURL + "/rest/v1/" + sti) else { return nil }
        var r = URLRequest(url: url)
        r.timeoutInterval = 20
        r.setValue(Secrets.supabaseAnonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer " + tilgang, forHTTPHeaderField: "Authorization")
        return r
    }

    /// Gir true når noe ble lagt til
    @MainActor
    @discardableResult
    static func hent(_ settings: SettingsStore) async -> Bool {
        guard let tilgang = await GjorelisteInnlogging.tilgang(),
              let r = forespørsel("brev_regelpakker?importert=eq.false&select=id,navn,regler", tilgang: tilgang),
              let (data, svar) = try? await URLSession.shared.data(for: r),
              (svar as? HTTPURLResponse)?.statusCode == 200,
              let rader = try? JSONDecoder().decode([Rad].self, from: data), !rader.isEmpty else { return false }
        var lagtTil = false
        for rad in rader {
            // Krev pakken først (bare én enhet får raden tilbake)
            guard var krav = forespørsel("brev_regelpakker?id=eq.\(rad.id)&importert=eq.false", tilgang: tilgang) else { continue }
            krav.httpMethod = "PATCH"
            krav.setValue("application/json", forHTTPHeaderField: "Content-Type")
            krav.setValue("return=representation", forHTTPHeaderField: "Prefer")
            krav.httpBody = Data(#"{"importert":true}"#.utf8)
            guard let (svarData, svar) = try? await URLSession.shared.data(for: krav),
                  (svar as? HTTPURLResponse).map({ (200..<300).contains($0.statusCode) }) == true,
                  let fått = try? JSONDecoder().decode([Id].self, from: svarData), !fått.isEmpty else { continue }
            let nå = Date()
            let nye = rad.regler.map { k -> MailRule in
                var regel = MailRule()
                regel.name = k.n
                regel.enabled = false
                regel.match = .all
                regel.conditions = k.c.compactMap { c in
                    guard c.count == 3, let felt = RuleField(rawValue: c[0]), let op = RuleOperator(rawValue: c[1]) else { return nil }
                    return RuleCondition(field: felt, op: op, value: c[2])
                }
                let h = k.a.compactMap(RuleAction.init(rawValue:))
                regel.actions = h.isEmpty ? nil : h
                regel.action = h.first { $0.removesFromInbox } ?? h.first ?? .archive
                regel.note = "Importert fra de gamle Gmail-filtrene"
                regel.pakke = rad.navn
                regel.gruppe = k.g
                regel.pakkeTest = nå
                regel.pakkeOnsketPa = !(k.b ?? false)
                regel.borSjekkes = k.b == true ? true : nil
                return regel
            }
            settings.rules += nye
            lagtTil = true
        }
        // Reglene lagres også på serveren med en gang (regelsynken), så pakken ikke kan bli borte om appen
        // avsluttes rett etter at den ble merket importert (gk-brev-3-01)
        if lagtTil { await RegelSynk.synk(settings) }
        return lagtTil
    }
}
