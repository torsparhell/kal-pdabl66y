import Felles
import SwiftUI

@main
struct Ny2MacApp: App {
    init() { Krasjrapport.start(app: "ny2") }

    var body: some Scene {
        // Window (ikke WindowGroup): ett vindu, og macOS husker størrelsen og plassen til neste gang.
        Window(Start.navn, id: "hoved") {
            Start().frame(minWidth: 480, minHeight: 360)
        }
        .defaultSize(width: 820, height: 600)
        .windowResizability(.contentMinSize)
    }
}
