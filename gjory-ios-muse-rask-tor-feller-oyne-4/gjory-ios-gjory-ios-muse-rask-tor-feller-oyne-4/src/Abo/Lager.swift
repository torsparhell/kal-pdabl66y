import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>? = nil
    private var historikk: [String: (sistGjort: Dag?, tur: Person)] = [:]

    var antallIKo: Int { ko.count }

    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        if let task = synkTask {
            let result = await task.value
            if ko.isEmpty { return result }
        }
        let task = Task { await self.doSynk() }
        synkTask = task
        let result = await task.value
        synkTask = nil
        return result
    }

    private func doSynk() async -> Bool {
        while true {
            while !ko.isEmpty {
                let e = ko[0]
                do { try await tjener.send(e) } catch { return false }
                ko.removeFirst()
            }
            do {
                let hentet = try await tjener.hent()
                // Kun bruk hentet innhold når køen er tom; ellers send igjen og hent på nytt.
                if ko.isEmpty {
                    innhold = hentet
                    return true
                } else {
                    continue
                }
            } catch { return false }
        }
    }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        innhold = innhold.med(.nyttRom(r))
        ko.append(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) {
        guard !innhold.oppgaver.contains(where: { $0.id == o.id }) else { return }
        innhold = innhold.med(.nyOppgave(o))
        ko.append(.nyOppgave(o))
    }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard let nå = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        let endret = felt.filter { f in
            switch f {
            case .navn(let v): return nå.navn != v
            case .intervallDager(let v): return nå.intervallDager != v
            case .innsats(let v): return nå.innsats != v
            case .hvem(let v): return nå.hvem != v
            case .sistGjort(let v): return nå.sistGjort != v
            case .pauset(let v): return nå.pauset != v
            case .maaneder(let v): return nå.maaneder != v
            case .tur(let v): return nå.tur != v
            case .slettet(let v): return nå.slettet != v
            case .romId(let v): return nå.romId != v
            }
        }
        guard !endret.isEmpty else { return }
        innhold = innhold.med(.endreOppgave(id: id, felt: endret))
        ko.append(.endreOppgave(id: id, felt: endret))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        let nå = innhold.oppgaver.first(where: { $0.id == oppgaveId })
        if let nå {
            historikk[g.id] = (sistGjort: nå.sistGjort, tur: nå.tur)
        }
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        if let nå {
            var felt: [Felt] = []
            if nå.sistGjort == nil || dato > nå.sistGjort! {
                felt.append(.sistGjort(dato))
            }
            if nå.hvem == .annenhver {
                felt.append(.tur(nå.tur == .anna ? .bjorn : .anna))
            }
            if !felt.isEmpty {
                innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
                ko.append(.endreOppgave(id: oppgaveId, felt: felt))
            }
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let fjernet = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let hist = historikk[fjernet.id]
        historikk.removeValue(forKey: fjernet.id)
        let oppgaveId = fjernet.oppgaveId
        let nå = innhold.oppgaver.first(where: { $0.id == oppgaveId })
        innhold = innhold.med(.slettGjort(id: gjortId))
        ko.append(.slettGjort(id: gjortId))
        guard let nå else { return }
        let gjenstående = innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        let harNyere = gjenstående.contains { $0.dato > fjernet.dato }
        var felt: [Felt] = []
        if harNyere {
            if let nyeste = gjenstående.max(by: { $0.dato < $1.dato }), nå.sistGjort != nyeste.dato {
                felt.append(.sistGjort(nyeste.dato))
            }
        } else if let hist {
            if nå.sistGjort != hist.sistGjort { felt.append(.sistGjort(hist.sistGjort)) }
            if nå.tur != hist.tur { felt.append(.tur(hist.tur)) }
        } else {
            if let nyeste = gjenstående.max(by: { $0.dato < $1.dato }) {
                if nå.sistGjort != nyeste.dato { felt.append(.sistGjort(nyeste.dato)) }
            } else if nå.sistGjort != nil {
                felt.append(.sistGjort(nil))
            }
            if nå.hvem == .annenhver {
                felt.append(.tur(nå.tur == .anna ? .bjorn : .anna))
            }
        }
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
    }
}
