import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    private var ko: [Endring] = []
    private var synker = false
    private var venter: [CheckedContinuation<Void, Never>] = []
    private struct ForrigeTilstand { var sistGjort: Dag?, tur: Person }
    private var forrige: [String: ForrigeTilstand] = [:]
    init(_ tjener: any Tjener) { self.tjener = tjener }

    /// Sender hele køen og henter det authoritative innholdet. Flere kalt synk kjøres etter tur.
    func synk() async -> Bool {
        while synker { await withCheckedContinuation { venter.append($0) } }
        synker = true
        defer {
            synker = false
            let v = venter
            venter = []
            for k in v { k.resume() }
        }
        var ok = true
        outer: while true {
            while !ko.isEmpty {
                let e = ko.removeFirst()
                do { try await tjener.send(e) } catch { ko.insert(e, at: 0); ok = false; break outer }
            }
            do { innhold = try await tjener.hent() } catch { ok = false }
            if ko.isEmpty { break }
        }
        return ok
    }

    @discardableResult
    func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        leggTil(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) { leggTil(.nyOppgave(o)) }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard !felt.isEmpty, innhold.oppgaver.contains(where: { $0.id == id }) else { return }
        leggTil(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult
    func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            leggTil(.nyGjort(g))
            return g
        }
        forrige[oppgaveId] = ForrigeTilstand(sistGjort: o.sistGjort, tur: o.tur)
        leggTil(.nyGjort(g))
        var felt: [Felt] = []
        if o.sistGjort == nil || dato > o.sistGjort! { felt.append(.sistGjort(dato)) }
        if o.hvem == .annenhver { felt.append(.tur(motpart(person))) }
        if !felt.isEmpty { leggTil(.endreOppgave(id: oppgaveId, felt: felt)) }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let gammel = forrige.removeValue(forKey: g.oppgaveId)
        leggTil(.slettGjort(id: gjortId))
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else { return }
        let nyeste = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId }.map(\.dato).max()
        var felt: [Felt] = []
        if let gammel {
            let nySistGjort = [gammel.sistGjort, nyeste].compactMap { $0 }.max()
            if nySistGjort != o.sistGjort { felt.append(.sistGjort(nySistGjort)) }
            if o.hvem == .annenhver && gammel.tur != o.tur { felt.append(.tur(gammel.tur)) }
        } else {
            let nySistGjort = nyeste ?? o.sistGjort
            if nySistGjort != o.sistGjort { felt.append(.sistGjort(nySistGjort)) }
        }
        if !felt.isEmpty { leggTil(.endreOppgave(id: g.oppgaveId, felt: felt)) }
    }

    private func motpart(_ p: Person) -> Person { p == .anna ? .bjorn : .anna }

    private func leggTil(_ e: Endring) {
        innhold = innhold.med(e)
        ko.append(e)
        Task { await synk() }
    }
}