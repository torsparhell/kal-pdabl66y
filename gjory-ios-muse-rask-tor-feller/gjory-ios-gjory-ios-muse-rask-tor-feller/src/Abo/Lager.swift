import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private var historikk: [String: (sistGjort: Dag?, tur: Person)] = [:]
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        if let existing = synkTask { return await existing.value }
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
                innhold = hentet
                for e in ko { innhold = innhold.med(e) }
                if ko.isEmpty { return true }
            } catch { return false }
        }
    }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let rom = Rom(id: UUID().uuidString, navn: navn)
        innhold = innhold.med(.nyttRom(rom))
        ko.append(.nyttRom(rom))
        return rom
    }

    func nyOppgave(_ o: Oppgave) {
        innhold = innhold.med(.nyOppgave(o))
        ko.append(.nyOppgave(o))
    }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        if felt.isEmpty { return }
        innhold = innhold.med(.endreOppgave(id: id, felt: felt))
        ko.append(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        let oppgave = innhold.oppgaver.first { $0.id == oppgaveId }
        if let oppgave {
            historikk[g.id] = (oppgave.sistGjort, oppgave.tur)
        }
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        if let oppgave {
            var felt: [Felt] = []
            if oppgave.sistGjort == nil || dato > oppgave.sistGjort! { felt.append(.sistGjort(dato)) }
            if oppgave.hvem == .annenhver { felt.append(.tur(oppgave.tur == .anna ? .bjorn : .anna)) }
            if !felt.isEmpty {
                innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
                ko.append(.endreOppgave(id: oppgaveId, felt: felt))
            }
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let fjernet = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let oppgaveId = fjernet.oppgaveId
        let gjeldende = innhold.oppgaver.first { $0.id == oppgaveId }
        let snap = historikk.removeValue(forKey: gjortId)
        innhold = innhold.med(.slettGjort(id: gjortId))
        ko.append(.slettGjort(id: gjortId))
        guard let oppgave = gjeldende else { return }
        let gjenværende = innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        let nyereFinnes = gjenværende.contains { $0.dato > fjernet.dato }
        var felt: [Felt] = []
        let nySist: Dag? = nyereFinnes ? gjenværende.map(\.dato).max() : (snap?.sistGjort ?? gjenværende.map(\.dato).max())
        if nySist != oppgave.sistGjort { felt.append(.sistGjort(nySist)) }
        if oppgave.hvem == .annenhver && !nyereFinnes {
            let nyTur = snap?.tur ?? (oppgave.tur == .anna ? .bjorn : .anna)
            if nyTur != oppgave.tur { felt.append(.tur(nyTur)) }
        }
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
    }
}
