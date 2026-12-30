import Foundation
import Observation

@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var synking = false
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }

    func synk() async -> Bool {
        while synking { try? await Task.sleep(for: .milliseconds(10)) }
        synking = true
        let resultat = await utførSynk()
        synking = false
        return resultat
    }
    private func utførSynk() async -> Bool {
        let tilSend = ko
        ko = []
        var sendt = 0
        for e in tilSend {
            do { try await tjener.send(e); sendt += 1 }
            catch {
                if sendt < tilSend.count { ko.insert(contentsOf: Array(tilSend[sendt...]), at: 0) }
                return false
            }
        }
        do {
            let hentet = try await tjener.hent()
            var samlet = hentet
            for e in ko { samlet = samlet.med(e) }
            innhold = samlet
            return true
        } catch { return false }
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
        guard let o = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        let endret = felt.filter { f in
            switch f {
            case .navn(let v): return o.navn != v
            case .intervallDager(let v): return o.intervallDager != v
            case .innsats(let v): return o.innsats != v
            case .hvem(let v): return o.hvem != v
            case .sistGjort(let v): return o.sistGjort != v
            case .pauset(let v): return o.pauset != v
            case .maaneder(let v): return o.maaneder != v
            case .tur(let v): return o.tur != v
            case .slettet(let v): return o.slettet != v
            case .romId(let v): return o.romId != v
            }
        }
        guard !endret.isEmpty else { return }
        innhold = innhold.med(.endreOppgave(id: id, felt: endret))
        ko.append(.endreOppgave(id: id, felt: endret))
    }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            var felt: [Felt] = []
            if o.sistGjort == nil || dato > o.sistGjort! { felt.append(.sistGjort(dato)) }
            if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
            if !felt.isEmpty { endreOppgave(oppgaveId, felt) }
        }
        return g
    }
    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        let oppgaveId = g.oppgaveId
        innhold = innhold.med(.slettGjort(id: gjortId))
        ko.append(.slettGjort(id: gjortId))
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else { return }
        let igjen = innhold.gjort.filter { $0.oppgaveId == oppgaveId }
        var felt: [Felt] = []
        if let nyeste = igjen.max(by: { $0.dato < $1.dato }) {
            if o.sistGjort != nyeste.dato { felt.append(.sistGjort(nyeste.dato)) }
        } else if o.sistGjort != nil {
            felt.append(.sistGjort(nil))
        }
        if o.hvem == .annenhver {
            if let nyeste = igjen.max(by: { $0.dato < $1.dato }) {
                let ønsket: Person = nyeste.person == Person.anna ? Person.bjorn : Person.anna
                if o.tur != ønsket { felt.append(.tur(ønsket)) }
            } else {
                let byttet: Person = o.tur == Person.anna ? Person.bjorn : Person.anna
                if byttet != o.tur { felt.append(.tur(byttet)) }
            }
        }
        if !felt.isEmpty { endreOppgave(oppgaveId, felt) }
    }
}
