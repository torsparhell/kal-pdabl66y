import Foundation
import Observation

@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private var forgjort: [String: (sistGjort: Dag?, tur: Person)] = [:]
    private let tjener: any Tjener

    var antallIKo: Int { ko.count }

    init(_ tjener: any Tjener) { self.tjener = tjener }

    private func leggTil(_ e: Endring) {
        innhold = innhold.med(e)
        ko.append(e)
    }

    private func sendKo() async -> Bool {
        while !ko.isEmpty {
            let e = ko[0]
            do {
                try await tjener.send(e)
                ko.removeFirst()
            } catch {
                return false
            }
        }
        do {
            let hentet = try await tjener.hent()
            var resultat = hentet
            for e in ko { resultat = resultat.med(e) }
            innhold = resultat
            return true
        } catch {
            return false
        }
    }

    func synk() async -> Bool {
        if let task = synkTask {
            _ = await task.value
            return await synk()
        }
        let task = Task { () async -> Bool in
            let svar = await self.sendKo()
            self.synkTask = nil
            return svar
        }
        synkTask = task
        return await task.value
    }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        leggTil(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) {
        leggTil(.nyOppgave(o))
    }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard !felt.isEmpty else { return }
        leggTil(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            forgjort[g.id] = (sistGjort: o.sistGjort, tur: o.tur)
            leggTil(.nyGjort(g))
            var felt: [Felt] = []
            if o.sistGjort == nil || dato > o.sistGjort! {
                felt.append(.sistGjort(dato))
            }
            if o.hvem == .annenhver {
                felt.append(.tur(o.tur == .anna ? .bjorn : .anna))
            }
            if !felt.isEmpty { leggTil(.endreOppgave(id: oppgaveId, felt: felt)) }
        } else {
            leggTil(.nyGjort(g))
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        leggTil(.slettGjort(id: gjortId))
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else { return }
        let igjen = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId && $0.id != gjortId }
        let nyere = igjen.contains { $0.dato > g.dato }
        var felt: [Felt] = []
        let nySist: Dag?
        if nyere {
            nySist = igjen.map { $0.dato }.max()
        } else if let før = forgjort[gjortId] {
            nySist = før.sistGjort
        } else {
            nySist = igjen.map { $0.dato }.max()
        }
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if o.hvem == .annenhver {
            let nyTur: Person
            if nyere {
                nyTur = o.tur
            } else if let før = forgjort[gjortId] {
                nyTur = før.tur
            } else {
                nyTur = o.tur == .anna ? .bjorn : .anna
            }
            if nyTur != o.tur { felt.append(.tur(nyTur)) }
        }
        forgjort.removeValue(forKey: gjortId)
        if !felt.isEmpty { leggTil(.endreOppgave(id: g.oppgaveId, felt: felt)) }
    }
}
