import Foundation

/// Regnestykkene. Signaturene kan ikke endres.
enum Regler {
    static func forfall(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Dag? { fatalError("TODO") }
    static func dagerIgjen(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> Int? { fatalError("TODO") }
    static func statusTekst(_ o: Oppgave, iDag: Dag, ferier: [Ferie] = []) -> String { fatalError("TODO") }
    static func aaGjore(_ oppgaver: [Oppgave], iDag: Dag, bare: Person? = nil, ferier: [Ferie] = []) -> [Oppgave] { fatalError("TODO") }
    static func perDag(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { fatalError("TODO") }
    static func samlet(_ gjort: [Gjort], aar: Int, maaned: Int) -> [DagSum] { fatalError("TODO") }
}
