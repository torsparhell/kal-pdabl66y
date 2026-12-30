import SwiftUI

// LÅST FIL: starter appen med den falske tjeneren. Den husker det som er sendt, også når appen lukkes.
@main struct AboApp: App {
    private let iDag: Dag
    @State private var lager: Lager?
    init() {
        let i = ProcessInfo.processInfo.environment, c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now), d = i["GJ_IDAG"].flatMap { Dag($0) } ?? Dag(c.year!, c.month!, c.day!); iDag = d
        if i["GJ_NY"] != nil { UserDefaults.standard.removeObject(forKey: "tjener") }
        let sist = UserDefaults.standard.data(forKey: "tjener").flatMap { try? JSONDecoder().decode(Innhold.self, from: $0) }
        _lager = State(initialValue: NSClassFromString("XCTestCase") == nil ? Lager(MinneTjener(sist ?? Eksempel.innhold(d), nokkel: "tjener")) : nil)
    }
    var body: some Scene { WindowGroup { if let lager { Forside(lager: lager, iDag: iDag, meg: .anna) } } }
}
