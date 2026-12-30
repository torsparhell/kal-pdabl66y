import Foundation
import Observation
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    @ObservationIgnored private var foer: [String: Oppgave] = [:]
    @ObservationIgnored private var paagaar: Task<Bool, Never>?
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }
    func synk() async -> Bool { while let p = paagaar { _ = await p.value }; let t = Task { defer { paagaar = nil }; return await kjor() }; paagaar = t; return await t.value }
    private func kjor() async -> Bool { do { while let e = ko.first { try await tjener.send(e); ko.removeFirst() }; let h = try await tjener.hent(); innhold = ko.reduce(h) { $0.med($1) }; return true } catch { return false } }
    private func gjor(_ e: Endring) { innhold = innhold.med(e); ko.append(e) }
    @discardableResult func nyttRom(_ navn: String) -> Rom { let r = Rom(id: UUID().uuidString, navn: navn); gjor(.nyttRom(r)); return r }
    func nyOppgave(_ o: Oppgave) { gjor(.nyOppgave(o)) }
    func endreOppgave(_ id: String, _ felt: [Felt]) { gjor(.endreOppgave(id: id, felt: felt)) }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato); guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else { return g }; foer[g.id] = o; gjor(.nyGjort(g))
        var f: [Felt] = []; if o.sistGjort == nil || dato > o.sistGjort! { f.append(.sistGjort(dato)) }; if o.hvem == .annenhver { f.append(.tur(person == .anna ? .bjorn : .anna)) }; if !f.isEmpty { gjor(.endreOppgave(id: oppgaveId, felt: f)) }; return g
    }
    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }; gjor(.slettGjort(id: gjortId)); let b = foer[gjortId], siste = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId }.map(\.dato).max()
        var f: [Felt] = [.sistGjort([siste, b?.sistGjort].compactMap { $0 }.max())]; if let b { f.append(.tur(b.tur)) }; gjor(.endreOppgave(id: g.oppgaveId, felt: f))
    }
}
