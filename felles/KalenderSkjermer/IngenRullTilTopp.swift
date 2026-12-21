// Slår av Apples «trykk på toppen av skjermen for å rulle til toppen» for rullelista den legges i.
// Månedsvisningen starter i 1970, så trykket sendte Tor dit (Tor 21.12.2026: «ikke ha noen trykk på
// toppen for å scrolle funksjon»). Brukes i kalenderens månedsvisning, liste og dagstidslinje.
#if canImport(UIKit)
import SwiftUI
import UIKit

extension View {
    /// Legg på innholdet INNE i en ScrollView. Finner rullevisningen rundt og slår av rull-til-toppen.
    func ingenRullTilTopp() -> some View {
        background(IngenRullTilTopp())
    }
}

private struct IngenRullTilTopp: UIViewRepresentable {
    func makeUIView(context: Context) -> Finner { Finner() }
    func updateUIView(_ uiView: Finner, context: Context) { uiView.slaaAv() }

    final class Finner: UIView {
        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            backgroundColor = .clear
        }
        required init?(coder: NSCoder) { fatalError() }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            slaaAv()
            // SwiftUI kan henge inn rullevisningen litt senere
            DispatchQueue.main.async { [weak self] in self?.slaaAv() }
        }

        func slaaAv() {
            var v = superview
            while let n = v {
                if let s = n as? UIScrollView { s.scrollsToTop = false; return }
                v = n.superview
            }
        }
    }
}
#endif
