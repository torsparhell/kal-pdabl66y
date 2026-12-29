import Foundation
import Observation

@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synker = false
    private var historikk: [String: (sistGjort: Dag?, tur: Person)] = [:]
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }
    private func leggIKo(_ e: Endring) { innhold = innhold.med(e); ko.append(e) }
    func synk() async -> Bool {
        while synker { try? await Task.sleep(for: .milliseconds(10)) }
        synker = true
        let svar = await synkKjerne()
        synker = false
        return svar
    }
    private func synkKjerne() async -> Bool {
        while !ko.isEmpty {
            let e = ko[0]
            do { try await tjener.send(e) } catch { return false }
            ko.removeFirst()
        }
        do {
            let hentet = try await tjener.hent()
            innhold = hentet
            for e in ko { innhold = innhold.med(e) }
            return true
        } catch { return false }
    }
    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        leggIKo(.nyttRom(r))
        return r
    }
    func nyOppgave(_ o: Oppgave) { leggIKo(.nyOppgave(o)) }
    func endreOppgave(_ id: String, _ felt: [Felt]) { leggIKo(.endreOppgave(id: id, felt: felt)) }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            leggIKo(.nyGjort(g)); return g
        }
        historikk[g.id] = (sistGjort: o.sistGjort, tur: o.tur)
        leggIKo(.nyGjort(g))
        var felt: [Felt] = []
        if o.sistGjort == nil || dato > o.sistGjort! { felt.append(.sistGjort(dato)) }
        if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
        if !felt.isEmpty { leggIKo(.endreOppgave(id: oppgaveId, felt: felt)) }
        return g
    }
    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else {
            leggIKo(.slettGjort(id: gjortId)); historikk.removeValue(forKey: gjortId); return
        }
        let igjen = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId && $0.id != gjortId }
        var kandidat: Dag? = historikk[gjortId]?.sistGjort
        for r in igjen { if kandidat == nil || r.dato > kandidat! { kandidat = r.dato } }
        var felt: [Felt] = []
        if kandidat != o.sistGjort { felt.append(.sistGjort(kandidat)) }
        if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
        leggIKo(.slettGjort(id: gjortId))
        historikk.removeValue(forKey: gjortId)
        if !felt.isEmpty { leggIKo(.endreOppgave(id: g.oppgaveId, felt: felt)) }
    }
}
