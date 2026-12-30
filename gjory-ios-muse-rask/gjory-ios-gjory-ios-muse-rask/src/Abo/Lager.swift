import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { ko.count }
    private let tjener: any Tjener
    private var ko: [Endring] = []
    private var synkKjører = false
    private var grunnSist: [String: Dag?] = [:]

    init(_ tjener: any Tjener) { self.tjener = tjener }

    private func legg(_ e: Endring) {
        innhold = innhold.med(e)
        ko.append(e)
    }

    func synk() async -> Bool {
        while synkKjører {
            try? await Task.sleep(for: .milliseconds(10))
        }
        synkKjører = true
        defer { synkKjører = false }
        let sendList = ko
        for e in sendList {
            do {
                try await tjener.send(e)
                if let idx = ko.firstIndex(where: { $0 == e }) {
                    ko.remove(at: idx)
                }
            } catch {
                return false
            }
        }
        do {
            let hentet = try await tjener.hent()
            for o in hentet.oppgaver where !grunnSist.keys.contains(o.id) {
                grunnSist[o.id] = nil
            }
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
        let r = Rom(id: UUID().uuidString, navn: navn)
        legg(.nyttRom(r))
        return r
    }

    func nyOppgave(_ o: Oppgave) {
        grunnSist[o.id] = o.sistGjort
        legg(.nyOppgave(o))
    }

    func endreOppgave(_ id: String, _ felt: [Felt]) {
        if felt.isEmpty { return }
        for f in felt {
            if case .sistGjort(let v) = f {
                grunnSist[id] = v
            }
        }
        legg(.endreOppgave(id: id, felt: felt))
    }

    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort {
        let g = Gjort(id: UUID().uuidString, oppgaveId: oppgaveId, person: person, dato: dato)
        var felt: [Felt] = []
        if let o = innhold.oppgaver.first(where: { $0.id == oppgaveId }) {
            if o.hvem == .annenhver {
                let nyTur: Person = o.tur == .anna ? .bjorn : .anna
                if nyTur != o.tur { felt.append(.tur(nyTur)) }
            }
            let nySist = o.sistGjort.map { max($0, dato) } ?? dato
            if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        }
        legg(.nyGjort(g))
        if !felt.isEmpty {
            legg(.endreOppgave(id: oppgaveId, felt: felt))
        }
        return g
    }

    func angre(_ gjortId: String) {
        guard let g = innhold.gjort.first(where: { $0.id == gjortId }) else { return }
        guard let o = innhold.oppgaver.first(where: { $0.id == g.oppgaveId }) else {
            legg(.slettGjort(id: gjortId))
            return
        }
        let gjenstår = innhold.gjort.filter { $0.id != gjortId && $0.oppgaveId == g.oppgaveId }
        let nySistFraGjort = gjenstår.map(\.dato).max()
        var felt: [Felt] = []
        let nySist: Dag?
        if grunnSist.keys.contains(o.id) {
            let grunn = grunnSist[o.id] ?? nil
            if let grunn, let nySistFraGjort { nySist = max(grunn, nySistFraGjort) }
            else if let grunn { nySist = grunn }
            else { nySist = nySistFraGjort }
        } else {
            nySist = nySistFraGjort
        }
        if nySist != o.sistGjort { felt.append(.sistGjort(nySist)) }
        if o.hvem == .annenhver {
            let nyTur: Person = o.tur == .anna ? .bjorn : .anna
            if nyTur != o.tur { felt.append(.tur(nyTur)) }
        }
        legg(.slettGjort(id: gjortId))
        if !felt.isEmpty {
            legg(.endreOppgave(id: o.id, felt: felt))
        }
    }
}
