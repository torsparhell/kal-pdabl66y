import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    private var ko: [Endring] = []
    private var historikk: [String: (sist: Dag?, tur: Person)] = [:]
    private var aktivSynk: Task<Bool, Never>? = nil
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }
    func synk() async -> Bool {
        if let aktiv = aktivSynk { return await aktiv.value }
        let oppgave = Task { await synkInterne() }
        aktivSynk = oppgave
        let resultat = await oppgave.value
        aktivSynk = nil
        return resultat
    }
    private func synkInterne() async -> Bool {
        while true {
            var batch = ko; ko = []
            var sendt = 0
            do {
                for e in batch { try await tjener.send(e); sendt += 1 }
                let hentet = try await tjener.hent()
                innhold = hentet
                for e in ko { innhold = innhold.med(e) }
                if ko.isEmpty { return true }
            } catch {
                ko = Array(batch.dropFirst(sendt)) + ko
                return false
            }
        }
    }
    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let r = Rom(id: UUID().uuidString, navn: navn)
        innhold = innhold.med(.nyttRom(r)); ko.append(.nyttRom(r)); return r
    }
    func nyOppgave(_ o: Oppgave) {
        guard !innhold.oppgaver.contains(where: { $0.id == o.id }) else { return }
        innhold = innhold.med(.nyOppgave(o)); ko.append(.nyOppgave(o))
    }
    func endreOppgave(_ id: String, _ felt: [Felt]) {
        guard let o = innhold.oppgaver.first(where: { $0.id == id }) else { return }
        let filtrert = felt.filter { f in
            switch f {
            case .navn(let v): return v != o.navn
            case .intervallDager(let v): return v != o.intervallDager
            case .innsats(let v): return v != o.innsats
            case .hvem(let v): return v != o.hvem
            case .sistGjort(let v): return v != o.sistGjort
            case .pauset(let v): return v != o.pauset
            case .maaneder(let v): return v != o.maaneder
            case .tur(let v): return v != o.tur
            case .slettet(let v): return v != o.slettet
            case .romId(let v): return v != o.romId
            }
        }
        guard !filtrert.isEmpty else { return }
        let e = Endring.endreOppgave(id: id, felt: filtrert)
        innhold = innhold.med(e); ko.append(e)
    }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            innhold = innhold.med(.nyGjort(g)); ko.append(.nyGjort(g)); return g
        }
        historikk[g.id] = (sist: o.sistGjort, tur: o.tur)
        var felt: [Felt] = []
        let nySist = o.sistGjort.map { max($0, dato) } ?? dato
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
        innhold = innhold.med(.nyGjort(g)); ko.append(.nyGjort(g))
        if !felt.isEmpty {
            let e = Endring.endreOppgave(id: oppgaveId, felt: felt)
            innhold = innhold.med(e); ko.append(e)
        }
        return g
    }
    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        innhold = innhold.med(.slettGjort(id: gjortId)); ko.append(.slettGjort(id: gjortId))
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else { historikk.removeValue(forKey: gjortId); return }
        let igjen = innhold.gjort.filter { $0.oppgaveId == g.oppgaveId }
        var felt: [Felt] = []
        if igjen.contains(where: { $0.dato > g.dato }) {
            if let nyeste = igjen.max(by: { $0.dato < $1.dato }), nyeste.dato != o.sistGjort { felt.append(.sistGjort(nyeste.dato)) }
        } else if let hist = historikk[gjortId] {
            if hist.sist != o.sistGjort { felt.append(.sistGjort(hist.sist)) }
            if hist.tur != o.tur { felt.append(.tur(hist.tur)) }
        } else {
            let nySist = igjen.max(by: { $0.dato < $1.dato })?.dato
            if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
            if o.hvem == .annenhver { felt.append(.tur(o.tur == .anna ? .bjorn : .anna)) }
        }
        historikk.removeValue(forKey: gjortId)
        if !felt.isEmpty {
            let e = Endring.endreOppgave(id: o.id, felt: felt)
            innhold = innhold.med(e); ko.append(e)
        }
    }
}
