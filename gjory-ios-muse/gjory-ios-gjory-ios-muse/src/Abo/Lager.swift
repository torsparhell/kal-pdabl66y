import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private var forGjort: [String: (sistGjort: Dag?, tur: Person)] = [:]
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        if let existing = synkTask {
            let result = await existing.value
            if ko.isEmpty { return result }
        }
        let task = Task { await self.doSynk() }
        synkTask = task
        return await task.value
    }

    private func doSynk() async -> Bool {
        var ok = true
        while true {
            var sendOk = true
            while !ko.isEmpty {
                let e = ko[0]
                do { try await tjener.send(e) } catch { sendOk = false; break }
                ko.removeFirst()
            }
            if !sendOk { ok = false; break }
            do { innhold = try await tjener.hent() } catch { ok = false; break }
            ok = true
            if ko.isEmpty { break }
        }
        synkTask = nil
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
        guard let task = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        var endret: [Felt] = []
        for f in felt {
            let skilt: Bool
            switch f {
            case .navn(let v): skilt = v != task.navn
            case .intervallDager(let v): skilt = v != task.intervallDager
            case .innsats(let v): skilt = v != task.innsats
            case .hvem(let v): skilt = v != task.hvem
            case .sistGjort(let v): skilt = v != task.sistGjort
            case .pauset(let v): skilt = v != task.pauset
            case .maaneder(let v): skilt = v != task.maaneder
            case .tur(let v): skilt = v != task.tur
            case .slettet(let v): skilt = v != task.slettet
            case .romId(let v): skilt = v != task.romId
            }
            if skilt { endret.append(f) }
        }
        guard !endret.isEmpty else { return }
        innhold = innhold.med(.endreOppgave(id: id, felt: endret))
        ko.append(.endreOppgave(id: id, felt: endret))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let task = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            innhold = innhold.med(.nyGjort(g))
            ko.append(.nyGjort(g))
            return g
        }
        forGjort[g.id] = (task.sistGjort, task.tur)
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        var felt: [Felt] = []
        if task.sistGjort == nil || dato > task.sistGjort! { felt.append(.sistGjort(dato)) }
        if task.hvem == .annenhver { felt.append(.tur(task.tur == .anna ? .bjorn : .anna)) }
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        innhold.gjort.removeAll { $0.id == gjortId }
        ko.append(.slettGjort(id: gjortId))
        guard let task = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else {
            forGjort.removeValue(forKey: gjortId)
            return
        }
        let igjen = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId }
        var felt: [Felt] = []
        if let før = forGjort[g.id] {
            if igjen.contains(where: { $0.dato >= g.dato }) {
                let nySist = igjen.map { $0.dato }.max()
                if nySist != task.sistGjort { felt.append(.sistGjort(nySist)) }
            } else if før.sistGjort != task.sistGjort {
                felt.append(.sistGjort(før.sistGjort))
            }
        } else {
            let nySist = igjen.map { $0.dato }.max()
            if nySist != task.sistGjort { felt.append(.sistGjort(nySist)) }
        }
        if task.hvem == .annenhver { felt.append(.tur(task.tur == .anna ? .bjorn : .anna)) }
        forGjort.removeValue(forKey: gjortId)
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: task.id, felt: felt))
            ko.append(.endreOppgave(id: task.id, felt: felt))
        }
    }
}
