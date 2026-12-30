import Foundation
import Observation

@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    var antallIKo: Int { ko.count }

    func synk() async -> Bool {
        if let t = synkTask { return await t.value }
        let t = Task { await self.doSynk() }
        synkTask = t
        let r = await t.value
        if synkTask == t { synkTask = nil }
        return r
    }

    private func doSynk() async -> Bool {
        while !ko.isEmpty {
            let e = ko[0]
            do { try await tjener.send(e) } catch { return false }
            ko.removeFirst()
        }
        do { innhold = try await tjener.hent() } catch { return false }
        return true
    }

    private func leggIKo(_ e: Endring) {
        ko.append(e)
        innhold = innhold.med(e)
    }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        leggIKo(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) { leggIKo(.nyOppgave(o)) }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard let o = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        let endret = felt.filter { f in !erLik(f, o) }
        guard !endret.isEmpty else { return }
        leggIKo(.endreOppgave(id: id, felt: endret))
    }

    private func erLik(_ f: Felt, _ o: Oppgave) -> Bool {
        switch f {
        case .navn(let v): return o.navn == v
        case .intervallDager(let v): return o.intervallDager == v
        case .innsats(let v): return o.innsats == v
        case .hvem(let v): return o.hvem == v
        case .sistGjort(let v): return o.sistGjort == v
        case .pauset(let v): return o.pauset == v
        case .maaneder(let v): return o.maaneder == v
        case .tur(let v): return o.tur == v
        case .slettet(let v): return o.slettet == v
        case .romId(let v): return o.romId == v
        }
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        leggIKo(.nyGjort(g))
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else { return g }
        var felt: [Felt] = []
        let nySist = (o.sistGjort.map { max($0, dato) } ?? dato)
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if o.hvem == .annenhver {
            let nyTur: Person = o.tur == .anna ? .bjorn : .anna
            if nyTur != o.tur { felt.append(.tur(nyTur)) }
        }
        if !felt.isEmpty { leggIKo(.endreOppgave(id: oppgaveId, felt: felt)) }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let oppgaveId = g.oppgaveId
        let fjernetDato = g.dato
        leggIKo(.slettGjort(id: gjortId))
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else { return }
        var felt: [Felt] = []
        if fjernetDato == o.sistGjort {
            let gjenstaande = innhold.gjort.filter { $0.oppgaveId == oppgaveId }
            let nySist = gjenstaande.map { $0.dato }.max()
            if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        }
        if o.hvem == .annenhver {
            let nyTur: Person = o.tur == .anna ? .bjorn : .anna
            if nyTur != o.tur { felt.append(.tur(nyTur)) }
        }
        if !felt.isEmpty { leggIKo(.endreOppgave(id: oppgaveId, felt: felt)) }
    }
}
