import SwiftUI

/// Symbol + tekst i en knapp med ramme. Flyttet hit fra Gjøreliste 20.12.2026 (Tor 19.12: «du må fikse disse knappene
/// mer systemwide»): med Label i en .bordered/.borderedProminent-knapp viste SwiftUI bare symbolet i en høy, smal pille
/// når raden var trang. Her: egen Text (ikke Label), én linje i naturlig bredde, og FAST høyde – knappen kan aldri
/// strekkes på høykant. Bruk den i alle knapper med ramme i alle appene.
public struct KnappEtikett: View {
    let tekst: String
    let symbol: String?
    var hoyde: CGFloat
    /// Fyll bredden (knapper som skal dekke raden), ellers naturlig bredde
    var fyll: Bool

    public init(tekst: String, symbol: String?, hoyde: CGFloat = 36, fyll: Bool = false) {
        self.tekst = tekst; self.symbol = symbol; self.hoyde = hoyde; self.fyll = fyll
    }

    public var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol) }
            Text(tekst)   // én linje i full bredde via fixedSize under – kuttes aldri
        }
        .fixedSize()
        .frame(maxWidth: fyll ? .infinity : nil)
        .frame(height: hoyde)
    }
}
