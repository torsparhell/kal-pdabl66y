import Foundation
import Observation

@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkPågår = false
    private var førGjort: [String: (sist: Dag?, tur: Person)] = [:]
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }
    func synk() async -> Bool {
        while synkPågår { try? await Task.sleep(for: .milliseconds(10)) }
        synkPågår = true
        var ok = true
        while true {
            while !ko.isEmpty {
                let e = ko[0]
                do { try await tjener.send(e) } catch { ok = false; break }
                ko.removeFirst()
            }
            if !ok { break }
            do {
                let hentet = try await tjener.hent()
                var ny = hentet
                for e in ko { ny = ny.med(e) }
                innhold = ny
            } catch { ok = false; break }
            if ko.isEmpty { break }
        }
        synkPågår = false
        return ok
    }
    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        innhold = innhold.med(.nyttRom(r))
        ko.append(.nyttRom(r))
        return r
    }
    func nyOppgave(_ o: Oppgave) {
        innhold = innhold.med(.nyOppgave(o))
        ko.append(.nyOppgave(o))
    }
    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard let nå = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        var endret: [Felt] = []
        for f in felt {
            switch f {
            case .navn(let v): if nå.navn != v { endret.append(f) }
            case .intervallDager(let v): if nå.intervallDager != v { endret.append(f) }
            case .innsats(let v): if nå.innsats != v { endret.append(f) }
            case .hvem(let v): if nå.hvem != v { endret.append(f) }
            case .sistGjort(let v): if nå.sistGjort != v { endret.append(f) }
            case .pauset(let v): if nå.pauset != v { endret.append(f) }
            case .maaneder(let v): if nå.maaneder != v { endret.append(f) }
            case .tur(let v): if nå.tur != v { endret.append(f) }
            case .slettet(let v): if nå.slettet != v { endret.append(f) }
            case .romId(let v): if nå.romId != v { endret.append(f) }
            }
        }
        guard !endret.isEmpty else { return }
        let e = Endring.endreOppgave(id: id, felt: endret)
        innhold = innhold.med(e)
        ko.append(e)
    }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        if let nå = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            førGjort[g.id] = (nå.sistGjort, nå.tur)
        }
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        if let nå = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            var felt: [Felt] = []
            if nå.sistGjort == nil || dato > nå.sistGjort! { felt.append(.sistGjort(dato)) }
            if nå.hvem == .annenhver { felt.append(.tur(nå.tur == .anna ? .bjorn : .anna)) }
            if !felt.isEmpty { endreOppgave(oppgaveId, felt) }
        }
        return g
    }
    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let oppgaveId = g.oppgaveId
        innhold = innhold.med(.slettGjort(id: gjortId))
        ko.append(.slettGjort(id: gjortId))
        guard let nå = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else { return }
        let igjen = innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        var felt: [Felt] = []
        let nyere = igjen.filter { $0.dato > g.dato }
        if !nyere.isEmpty {
            if let nyest = nyere.max(by: { $0.dato < $1.dato })?.dato, nå.sistGjort != nyest { felt.append(.sistGjort(nyest)) }
        } else if let før = førGjort[gjortId] {
            if nå.sistGjort != før.sist { felt.append(.sistGjort(før.sist)) }
            if nå.tur != før.tur { felt.append(.tur(før.tur)) }
        } else {
            let nyest = igjen.max(by: { $0.dato < $1.dato })?.dato
            if nå.sistGjort != nyest { felt.append(.sistGjort(nyest)) }
        }
        if !felt.isEmpty { endreOppgave(oppgaveId, felt) }
        førGjort.removeValue(forKey: gjortId)
    }
}
