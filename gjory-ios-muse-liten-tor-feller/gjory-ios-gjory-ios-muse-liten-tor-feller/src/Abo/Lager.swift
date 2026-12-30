import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    private var ko: [Endring] = []
    private var synkIgang = false
    private var grunn: [String: Dag?] = [:]

    init(_ tjener: any Tjener) { self.tjener = tjener }

    private static func andre(_ p: Person) -> Person { p == .anna ? .bjorn : .anna }
    private static func maks(_ a: Dag?, _ b: Dag?) -> Dag? {
        if let a, let b { return a > b ? a : b }
        return a ?? b
    }

    private func registrerGrunn(_ innhold: Innhold) {
        for o in innhold.oppgaver where grunn[o.id] == nil {
            let nyeste: Dag? = innhold.gjort.filter { $0.oppgaveId == o.id }.map { $0.dato }.max()
            if let sist = o.sistGjort, let nyesteDato = nyeste, sist <= nyesteDato {
                grunn[o.id] = nil
            } else {
                grunn[o.id] = o.sistGjort
            }
        }
    }

    func synk() async -> Bool {
        while synkIgang {
            try? await Task.sleep(for: .milliseconds(10))
        }
        synkIgang = true
        defer { synkIgang = false }
        while !ko.isEmpty {
            let snapshot = ko
            for e in snapshot {
                do {
                    try await tjener.send(e)
                } catch {
                    return false
                }
                if let i = ko.firstIndex(where: { $0 == e }) {
                    ko.remove(at: i)
                }
            }
        }
        do {
            let hentet = try await tjener.hent()
            registrerGrunn(hentet)
            innhold = hentet
            for e in ko {
                innhold = innhold.med(e)
            }
            return true
        } catch {
            return false
        }
    }

    @discardableResult func nyttRom(_ navn: String) -> Rom {
        let rom = Rom(id: UUID().uuidString, navn: navn)
        innhold = innhold.med(.nyttRom(rom))
        ko.append(.nyttRom(rom))
        return rom
    }

    func nyOppgave(_ o: Oppgave) {
        if grunn[o.id] == nil { grunn[o.id] = o.sistGjort }
        innhold = innhold.med(.nyOppgave(o))
        ko.append(.nyOppgave(o))
    }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        for f in felt {
            if case .sistGjort(let v) = f { grunn[id] = v }
        }
        innhold = innhold.med(.endreOppgave(id: id, felt: felt))
        ko.append(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        guard let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) else {
            innhold = innhold.med(.nyGjort(g))
            ko.append(.nyGjort(g))
            return g
        }
        if grunn[oppgaveId] == nil && !innhold.gjort.contains(where: { $0.oppgaveId == oppgaveId }) {
            grunn[oppgaveId] = o.sistGjort
        }
        var felt: [Felt] = []
        let nySist: Dag? = Self.maks(o.sistGjort, dato)
        if nySist != o.sistGjort {
            felt.append(.sistGjort(nySist))
        }
        if o.hvem == .annenhver {
            let nyTur = Self.andre(person)
            if nyTur != o.tur {
                felt.append(.tur(nyTur))
            }
        }
        innhold = innhold.med(.nyGjort(g))
        ko.append(.nyGjort(g))
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: oppgaveId, felt: felt))
            ko.append(.endreOppgave(id: oppgaveId, felt: felt))
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else {
            innhold = innhold.med(.slettGjort(id: gjortId))
            ko.append(.slettGjort(id: gjortId))
            return
        }
        innhold = innhold.med(.slettGjort(id: gjortId))
        ko.append(.slettGjort(id: gjortId))
        let resterende = innhold.gjort.filter { $0.oppgaveId == o.id }
        let nyesteDato: Dag? = resterende.map { $0.dato }.max()
        var felt: [Felt] = []
        let nySist: Dag? = Self.maks(grunn[o.id].flatMap { $0 }, nyesteDato)
        if nySist != o.sistGjort {
            felt.append(.sistGjort(nySist))
        }
        if o.hvem == .annenhver {
            let nyTur: Person
            if let nyeste = resterende.max(by: { $0.dato < $1.dato }) {
                nyTur = Self.andre(nyeste.person)
            } else {
                nyTur = g.person
            }
            if nyTur != o.tur {
                felt.append(.tur(nyTur))
            }
        }
        if !felt.isEmpty {
            innhold = innhold.med(.endreOppgave(id: o.id, felt: felt))
            ko.append(.endreOppgave(id: o.id, felt: felt))
        }
    }
}
