import Felles
import SwiftUI

@main
struct Ny2App: App {
    init() { Krasjrapport.start(app: "ny2") }

    var body: some Scene {
        WindowGroup { Start() }
    }
}
