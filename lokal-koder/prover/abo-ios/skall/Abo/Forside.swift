import SwiftUI

/// Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring.
struct Forside: View {
    let lagret: String, iDag: Dag, lagre: (String) -> Void
    var body: some View { Text("Tom app") }
}
