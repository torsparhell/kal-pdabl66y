import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    private var ko: [Endring] = []
    private var synkTask: Task<Bool, Never>?
    private var historikk: [String: (sistGjort: Dag?, tur: Person)] = [:]
    init(_ tjener: any Tjener) { self.tjener = tjener }
    private func legg(_ e: Endring) {
        innhold = innhold.med(e)
        ko.append(e)
    }
    func synk() async -> Bool {
        while let task = synkTask {
            let r = await task.value
            if ko.isEmpty { return r }
            if synkTask == nil { break }
        }
        let task = Task { await self.synkPass() }
        synkTask = task
        let r = await task.value
        if synkTask == task { synkTask = nil }
        return r
    }
    private func synkPass() async -> Bool {
        while !ko.isEmpty {
            let e = ko[0]
            do { try await tjener.send(e) } catch { return false }
            ko.removeFirst()
        }
        do {
            let hentet = try await tjener.hent()
            var merged = hentet
            for e in ko { merged = merged.med(e) }
            innhold = merged
            return true
        } catch { return false }
    }
    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        legg(.nyttRom(r))
        return r
    }
    func nyOppgave(_ o: Oppgave) { legg(.nyOppgave(o)) }
    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard !felt.isEmpty else { return }
        legg(.endreOppgave(id: id, felt: felt))
    }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            historikk[g.id] = (sistGjort: o.sistGjort, tur: o.tur)
            legg(.nyGjort(g))
            var felt: [Felt] = []
            if o.sistGjort == nil || dato > o.sistGjort! { felt.append(.sistGjort(dato)) }
            if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
            if !felt.isEmpty { legg(.endreOppgave(id: oppgaveId, felt: felt)) }
        } else {
            legg(.nyGjort(g))
        }
        return g
    }
    func angre(_ gjortId: String) {
        guard let indeks = innhold.gjort.firstIndex(where: { $0.id == gjortId }) else { return }
        let fjernet = innhold.gjort[indeks]
        let oppgave = innhold.oppgaver.first(where: { $0.id == fjernet.oppgaveId })
        let gjenstaande = innhold.gjort.filter { $0.oppgaveId == fjernet.oppgaveId && $0.id != gjortId }
        let senere = innhold.gjort.dropFirst(indeks + 1).filter { $0.oppgaveId == fjernet.oppgaveId }
        let hist = historikk[gjortId]
        legg(.slettGjort(id: gjortId))
        historikk.removeValue(forKey: gjortId)
        guard let o = oppgave else { return }
        let nySist: Dag?
        let maksGjenstående = gjenstaande.map(\.dato).max()
        if let hist {
            if let m = maksGjenstående, hist.sistGjort == nil || m > hist.sistGjort! { nySist = m } else { nySist = hist.sistGjort }
        } else { nySist = (fjernet.dato == o.sistGjort) ? maksGjenstående : o.sistGjort }
        let nyTur: Person?
        if o.hvem == .annenhver {
            if let hist {
                var t = hist.tur
                for _ in senere { t = (t == .anna ? .bjorn : .anna) }
                nyTur = t
            } else {
                nyTur = senere.isEmpty ? (o.tur == .anna ? .bjorn : .anna) : nil
            }
        } else { nyTur = nil }
        var felt: [Felt] = []
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if let t = nyTur, t != o.tur { felt.append(.tur(t)) }
        if !felt.isEmpty { legg(.endreOppgave(id: o.id, felt: felt)) }
    }
}
