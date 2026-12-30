import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private var gjortFør: [String: (sistGjort: Dag?, tur: Person)] = [:]
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        if let t = synkTask { return await t.value }
        let task = Task { await self.synkInternal() }
        synkTask = task
        let result = await task.value
        if synkTask == task { synkTask = nil }
        return result
    }

    private func synkInternal() async -> Bool {
        let send = ko
        ko = []
        var usendt: [Endring] = []
        var okSend = true
        for e in send {
            do { try await tjener.send(e) } catch { okSend = false; usendt.append(e); break }
        }
        if !okSend {
            ko = usendt + ko
            return false
        }
        do {
            let hentet = try await tjener.hent()
            var ny = hentet
            for e in ko { ny = ny.med(e) }
            innhold = ny
            return true
        } catch {
            return false
        }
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
        innhold = innhold.med(.endreOppgave(id: id, felt: felt))
        ko.append(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        var felt: [Felt] = []
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            gjortFør[g.id] = (sistGjort: o.sistGjort, tur: o.tur)
            if o.sistGjort == nil || dato > o.sistGjort! {
                felt.append(.sistGjort(dato))
            }
            if o.hvem == .annenhver {
                felt.append(.tur(o.tur == .anna ? .bjorn : .anna))
            }
        }
        innhold = innhold.med(.nyGjort(g))
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
        }
        ko.append(.nyGjort(g))
        if !felt.isEmpty {
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let oppgaveId = g.oppgaveId
        let gjortEtter = innhold.gjort.filter { $0.id != gjortId && $0.oppgaveId == oppgaveId }
        var felt: [Felt] = []
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            var nySist: Dag?
            if let før = gjortFør[gjortId] {
                var maks: Dag? = før.sistGjort
                for e in gjortEtter { if maks == nil || e.dato > maks! { maks = e.dato } }
                nySist = maks
            } else {
                var maks: Dag?
                for e in gjortEtter { if maks == nil || e.dato > maks! { maks = e.dato } }
                nySist = maks
            }
            if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
            if o.hvem == .annenhver {
                let nyTur: Person = o.tur == .anna ? .bjorn : .anna
                if nyTur != o.tur { felt.append(.tur(nyTur)) }
            }
        }
        innhold = innhold.med(.slettGjort(id: gjortId))
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
        }
        gjortFør.removeValue(forKey: gjortId)
        ko.append(.slettGjort(id: gjortId))
        if !felt.isEmpty {
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
    }
}
