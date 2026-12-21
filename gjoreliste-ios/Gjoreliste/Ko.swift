import Foundation
import Felles

// MARK: - Kø for endringer uten nett (30.11.2026)
//
// Alt du gjør i appen (krysse av, utsette, legge til, hurtigknapper, slette) vises med en gang og legges i en kø
// på telefonen. Køen sendes i rekkefølge når det er nett: når appen åpnes, ved hver oppdatering og med en gang
// etter endringen. Den overlever at appen lukkes.
//
// Konflikt med Claude-kjøringene: en endring sender bare feltene du faktisk endret. Har Claude endret andre felt
// (viktighet, hast, tekst, dato) i mellomtiden, blir de stående. Endrer dere samme felt, vinner den som kom sist.

struct VentendeOp: Codable, Identifiable {
    enum Art: String, Codable { case settInn, oppdater, slett }
    var id = UUID()
    var art: Art
    var tabell: String
    var radId: String
    var felter: Data?
    var stempel: Bool?
    /// Sendt minst én gang. Kom svaret aldri tilbake, kan raden likevel finnes i databasen (feiljakt 2026-12-12-gk-gjore-12).
    var forsokt: Bool?

    static func settInn(_ tabell: String, _ id: String, _ f: [String: Any]) -> VentendeOp {
        VentendeOp(art: .settInn, tabell: tabell, radId: id, felter: try? JSONSerialization.data(withJSONObject: f))
    }
    static func oppdater(_ tabell: String, _ id: String, _ f: [String: Any], stempel: Bool = true) -> VentendeOp {
        VentendeOp(art: .oppdater, tabell: tabell, radId: id, felter: try? JSONSerialization.data(withJSONObject: f), stempel: stempel)
    }
    static func slett(_ tabell: String, _ id: String) -> VentendeOp {
        VentendeOp(art: .slett, tabell: tabell, radId: id)
    }

    var dict: [String: Any] {
        felter.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
}

extension Store {
    /// Sammenligner to JSON-verdier (for å finne feltene som er endret)
    static func lik(_ a: Any?, _ b: Any?) -> Bool {
        let wrap: (Any?) -> Data? = { v in try? JSONSerialization.data(withJSONObject: ["v": v ?? NSNull()], options: [.sortedKeys]) }
        return wrap(a) == wrap(b)
    }

    /// Tjenesten og koden til en feil, til feilbanneret
    nonisolated static func feilKode(_ e: Error) -> String {
        if let u = e as? URLError { return "Nettet · kode \(u.code.rawValue)" }
        if let a = e as? APIError, case .http(let k, _) = a { return "Databasen (Supabase) · kode \(k)" }
        if let s = e as? SupabaseFeil, case .http(let k, _) = s { return "Innloggingen (Supabase) · kode \(k)" }
        return "Gjøreliste · \(type(of: e))"
    }

    /// Endret Tor denne raden selv de siste 15 sekundene?
    func erEgenEndring(_ id: String) -> Bool {
        let naa = Date()
        egneEndringer = egneEndringer.filter { naa.timeIntervalSince($0.value) < 15 }
        return egneEndringer[id] != nil
    }

    /// Legger en endring i køen (slår sammen med en ventende oppdatering av samme rad) og sender den i bakgrunnen.
    func iKo(_ op: VentendeOp) async {
        egneEndringer[op.radId] = Date()
        if op.art == .oppdater,
           let i = ko.lastIndex(where: { $0.art != .slett && $0.tabell == op.tabell && $0.radId == op.radId }),
           // Bare inn i en ventende oppdatering – ikke i en innsetting: har den alt nådd databasen (svaret ble
           // borte), svelges neste forsøk som «finnes allerede», og endringen ville aldri blitt sendt
           ko[i].art == .oppdater,
           !(i == 0 && sender) {
            var samlet = ko[i].dict
            op.dict.forEach { samlet[$0.key] = $0.value }
            ko[i].felter = try? JSONSerialization.data(withJSONObject: samlet)
        } else if op.art == .slett, ko.contains(where: { $0.art == .settInn && $0.tabell == op.tabell && $0.radId == op.radId && $0.forsokt != true }),
                  !(sender && ko.first?.tabell == op.tabell && ko.first?.radId == op.radId) {
            // Laget og slettet uten nett: databasen trenger aldri vite om den. Er innsettingen alt forsøkt sendt
            // (svaret kan ha blitt borte), sendes slettingen også – ellers ble raden liggende i databasen.
            ko.removeAll { $0.tabell == op.tabell && $0.radId == op.radId }
        } else {
            ko.append(op)
        }
        saveCache()
        // Sendes i bakgrunnen, så appen aldri venter på nettet (Tor 3.12.2026: avkryssing skal lukke med en gang)
        if koTask == nil {
            koTask = Task { [weak self] in
                await self?.sendKo()
                self?.koTask = nil
            }
        }
    }

    /// Venter til en sending som allerede pågår i bakgrunnen er ferdig (før vi henter nytt fra databasen).
    func ventPaKo() async {
        await koTask?.value
    }

    /// Sender køen i rekkefølge. Stopper ved første nettfeil; andre feil hoppes over så køen ikke låser seg.
    func sendKo() async {
        guard !sender else { return }
        sender = true
        defer { sender = false }
        while let op = ko.first {
            if op.forsokt != true, let i = ko.firstIndex(where: { $0.id == op.id }) { ko[i].forsokt = true; saveCache() }
            do {
                switch op.art {
                case .settInn:
                    do { try await API.shared.insert(op.tabell, op.dict) }
                    catch APIError.http(let code, _) where code == 409 { /* finnes allerede (sendt før nettet falt) */ }
                case .oppdater:
                    try await API.shared.update(op.tabell, id: op.radId, op.dict, stamp: op.stempel ?? true)
                case .slett:
                    try await API.shared.delete(op.tabell, id: op.radId)
                }
                ko.removeAll { $0.id == op.id }
                sendtUnderLasting?.append(op)
                saveCache()
            } catch APIError.notLoggedIn {
                loggedIn = false; return
            } catch APIError.http(let code, _) where code == 401 {
                // Innloggingen gikk ut også etter fornying: endringen blir liggende til Tor er inne igjen (gk-gjoreliste-1-02)
                self.error = "Innloggingen har gått ut. Endringene venter og sendes når du er logget inn."
                self.errorKode = "Innloggingen (Supabase) · kode 401"
                return
            } catch is URLError {
                return   // uten nett: prøves igjen ved neste oppdatering
            } catch APIError.http(let code, _) where code == 408 || code == 429 || code >= 500 {
                return   // Supabase nede et øyeblikk: behold endringen og prøv igjen (gjennomgangen 7.12.2026)
            } catch is SupabaseFeil {
                return   // fornyingen av innloggingen svarte ikke: behold endringen
            } catch {
                ko.removeAll { $0.id == op.id }
                saveCache()
                self.error = "En endring kunne ikke lagres. \(norskFeil(error))"
                self.errorKode = Self.feilKode(error)
            }
        }
    }

    /// Legger endringene som venter, oppå det som er hentet fra databasen, så de ikke forsvinner fra skjermen.
    /// Køen pluss det som ble sendt mens lista ble hentet (svaret kan være eldre enn de endringene).
    var koMedSendt: [VentendeOp] { (sendtUnderLasting ?? []) + ko }

    func medKo(_ fraDb: [TaskRow]) -> [TaskRow] {
        let ops = koMedSendt
        guard ops.contains(where: { $0.tabell == "tasks" }) else { return fraDb }
        var liste = fraDb
        for op in ops where op.tabell == "tasks" {
            switch op.art {
            case .settInn:
                if !liste.contains(where: { $0.id == op.radId }), let lokal = tasks.first(where: { $0.id == op.radId }) { liste.append(lokal) }
            case .slett:
                liste.removeAll { $0.id == op.radId }
            case .oppdater:
                guard let i = liste.firstIndex(where: { $0.id == op.radId }),
                      let data = try? JSONEncoder().encode(liste[i]),
                      var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
                op.dict.forEach { obj[$0.key] = $0.value is NSNull ? nil : $0.value }
                if let ny = try? JSONSerialization.data(withJSONObject: obj), let rad = try? JSONDecoder().decode(TaskRow.self, from: ny) {
                    liste[i] = rad
                }
            }
        }
        return liste
    }

    /// Venter-endringer (Har svart, Purr senere, Angre) som ikke har nådd databasen, legges oppå det som er hentet.
    func medKoWaiting(_ fraDb: [WaitRow]) -> [WaitRow] {
        let ops = koMedSendt.filter { $0.tabell == "waiting" && $0.art == .oppdater }
        guard !ops.isEmpty else { return fraDb }
        var liste = fraDb
        for op in ops {
            guard let i = liste.firstIndex(where: { $0.id == op.radId }),
                  let data = try? JSONEncoder().encode(liste[i]),
                  var obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            op.dict.forEach { obj[$0.key] = $0.value is NSNull ? nil : $0.value }
            if let ny = try? JSONSerialization.data(withJSONObject: obj), let rad = try? JSONDecoder().decode(WaitRow.self, from: ny) {
                liste[i] = rad
            }
        }
        return liste
    }

    func medKoChores(_ fraDb: [ChoreEntry]) -> [ChoreEntry] {
        var liste = fraDb
        for op in koMedSendt where op.tabell == "chore_log" {
            switch op.art {
            case .settInn: if !liste.contains(where: { $0.id == op.radId }), let lokal = chores.first(where: { $0.id == op.radId }) { liste.insert(lokal, at: 0) }
            case .slett: liste.removeAll { $0.id == op.radId }
            case .oppdater: break
            }
        }
        return liste
    }

    /// Bonuspoeng (gull, kombo) lagt til eller angret lokalt mens lista ble hentet, forsvinner ikke (feiljakt gj-b19-02).
    func medKoWins(_ fraDb: [Win]) -> [Win] {
        var liste = fraDb
        for op in koMedSendt where op.tabell == "wins" {
            switch op.art {
            case .settInn: if !liste.contains(where: { $0.id == op.radId }), let lokal = wins.first(where: { $0.id == op.radId }) { liste.append(lokal) }
            case .slett: liste.removeAll { $0.id == op.radId }
            case .oppdater: break
            }
        }
        return liste
    }
}
