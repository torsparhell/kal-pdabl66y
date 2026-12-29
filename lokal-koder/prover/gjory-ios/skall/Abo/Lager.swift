import Foundation
import Observation

/// Telefonens kopi av dataene, og køen til tjeneren. Signaturene kan ikke endres, men mer kan legges til.
@MainActor @Observable final class Lager {
    private(set) var innhold = Innhold()
    var antallIKo: Int { fatalError("TODO") }
    private let tjener: any Tjener
    init(_ tjener: any Tjener) { self.tjener = tjener }
    func synk() async -> Bool { fatalError("TODO") }
    @discardableResult func nyttRom(_ navn: String) -> Rom { fatalError("TODO") }
    func nyOppgave(_ o: Oppgave) { fatalError("TODO") }
    func endreOppgave(_ id: String, _ felt: [Felt]) { fatalError("TODO") }
    @discardableResult func gjort(_ oppgaveId: String, _ person: Person, _ dato: Dag) -> Gjort { fatalError("TODO") }
    func angre(_ gjortId: String) { fatalError("TODO") }
}
