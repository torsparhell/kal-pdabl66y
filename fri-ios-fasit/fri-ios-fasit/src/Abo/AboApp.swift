import SwiftUI

// LÅST FIL: starter appen. NY=1 i en skjermtest tømmer det som er lagret.
@main struct AboApp: App {
    init() { if ProcessInfo.processInfo.environment["NY"] != nil, let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) } }
    var body: some Scene { WindowGroup { Forside() } }
}
