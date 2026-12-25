import Felles
import SwiftUI

@main
struct Ny1App: App {
    init() { Krasjrapport.start(app: "ny1") }

    var body: some Scene {
        WindowGroup { Start() }
    }
}
