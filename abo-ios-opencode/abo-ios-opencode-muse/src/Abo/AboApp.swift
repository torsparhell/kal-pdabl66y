import SwiftUI

// LÅST FIL: starter appen. Testene gir den oppdiktede data.
@main struct AboApp: App {
    private let i = ProcessInfo.processInfo.environment
    private var iDag: Dag { if let t = i["ABO_IDAG"], let d = Dag(t) { return d }; let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: .now); return Dag(c.year!, c.month!, c.day!) }
    private var lagret: String { if let t = i["ABO_LAGRET"] { return t }; return UserDefaults.standard.string(forKey: "alle") ?? "" }
    var body: some Scene { WindowGroup { if NSClassFromString("XCTestCase") == nil { Forside(lagret: lagret, iDag: iDag) { UserDefaults.standard.set($0, forKey: "alle") } } } }
}
