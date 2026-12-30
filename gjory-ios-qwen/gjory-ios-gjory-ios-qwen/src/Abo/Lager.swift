import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { kø.count }
    private let tjener: any Tjener
    private var kø: [Endring] = []
    private var synkOppgave: Task<Bool, Never>?
    private var førGjort: [String: (sistGjort: Dag?, tur: Person)] = [:]

    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        var ok = true
        repeat { ok = await syncEnRunde() } while ok && !kø.isEmpty
        return ok
    }

    func synkIBaggrunnen() { Task { _ = await synk() } }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        apply(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) { apply(.nyOppgave(o)) }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard let o = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        let faktiske = felt.filter { !uendret(o, $0) }
        guard !faktiske.isEmpty else { return }
        apply(.endreOppgave(id: id, felt: faktiske))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            apply(.nyGjort(g))
            return g
        }
        førGjort[g.id] = (o.sistGjort, o.tur)
        let nySist = o.sistGjort.map { $0 > dato ? $0 : dato } ?? dato
        var felt: [Felt] = []
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if o.hvem == .annenhver {
            let nyTur: Person = o.tur == .anna ? .bjorn : .anna
            if nyTur != o.tur { felt.append(.tur(nyTur)) }
        }
        apply(.nyGjort(g))
        if !felt.isEmpty { apply(.endreOppgave(id: oppgaveId, felt: felt)) }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }),
              let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else { return }
        let resterende = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId && $0.id != gjortId }
        let nyeste = resterende.max { $0.dato < $1.dato }
        let før = førGjort[gjortId]
        let nySist: Dag?
        if let nyeste, nyeste.dato > g.dato { nySist = nyeste.dato }
        else if let før { nySist = før.sistGjort }
        else { nySist = nyeste?.dato ?? o.sistGjort }
        let nyTur = før?.tur ?? o.tur
        var felt: [Felt] = []
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if nyTur != o.tur { felt.append(.tur(nyTur)) }
        apply(.slettGjort(id: gjortId))
        if !felt.isEmpty { apply(.endreOppgave(id: g.oppgaveId, felt: felt)) }
        førGjort.removeValue(forKey: gjortId)
    }

    private func syncEnRunde() async -> Bool {
        if let pågår = synkOppgave { return await pågår.value }
        let oppgave = Task<Bool, Never> { [self] in
            defer { self.synkOppgave = nil }
            return await self.syncJobb()
        }
        synkOppgave = oppgave
        return await oppgave.value
    }

    private func syncJobb() async -> Bool {
        let batch = kø
        kø = []
        for (i, e) in batch.enumerated() {
            do { try await tjener.send(e) }
            catch {
                kø = Array(batch[i...]) + kø
                return false
            }
        }
        do { innhold = try await tjener.hent() }
        catch { return false }
        for e in kø { innhold = innhold.med(e) }
        return true
    }

    private func apply(_ e: Endring) {
        innhold = innhold.med(e)
        kø.append(e)
    }

    private func uendret(_ o: Oppgave, _ f: Felt) -> Bool {
        var k = o
        k.sett(f)
        return k == o
    }
}