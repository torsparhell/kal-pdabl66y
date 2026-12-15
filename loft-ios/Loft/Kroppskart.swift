import SwiftUI

/// Kroppen forfra og bakfra, farget etter hvor uthvilt hver muskel er (som Fitbods varmekart).
/// Mint = klar, mørk mint = nesten, brun = trenger hvile. Aldri rødt.
struct Kroppskart: View {
    var restitusjon: [String: Int]

    private func farge(_ m: String) -> Color {
        let v = restitusjon[m] ?? 100
        return v >= 80 ? Farge.kropp : v >= 50 ? Farge.kroppMork : Farge.kroppTrett
    }

    // (muskel, x, y, b, h) i et rutenett på 118 × 128
    private let forfra: [(String, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        ("skuldre", 14, 22, 10, 10), ("skuldre", 36, 22, 10, 10),
        ("bryst", 18, 24, 24, 18), ("mage", 20, 44, 20, 20),
        ("biceps", 8, 32, 8, 26), ("biceps", 44, 32, 8, 26),
        ("lår", 19, 66, 10, 30), ("lår", 31, 66, 10, 30),
        ("legger", 20, 98, 8, 22), ("legger", 32, 98, 8, 22),
    ]
    private let bakfra: [(String, CGFloat, CGFloat, CGFloat, CGFloat)] = [
        ("skuldre", 72, 22, 10, 10), ("skuldre", 94, 22, 10, 10),
        ("rygg", 76, 24, 24, 34), ("triceps", 66, 32, 8, 26), ("triceps", 102, 32, 8, 26),
        ("sete", 77, 58, 22, 12), ("hamstrings", 77, 72, 10, 26), ("hamstrings", 89, 72, 10, 26),
        ("legger", 78, 100, 8, 20), ("legger", 90, 100, 8, 20),
    ]

    var body: some View {
        Canvas { ctx, size in
            let skala = min(size.width / 118, size.height / 128)
            func rekt(_ x: CGFloat, _ y: CGFloat, _ b: CGFloat, _ h: CGFloat) -> Path {
                Path(roundedRect: CGRect(x: x * skala, y: y * skala, width: b * skala, height: h * skala), cornerRadius: 4 * skala)
            }
            for cx: CGFloat in [30, 88] {
                ctx.fill(Path(ellipseIn: CGRect(x: (cx - 8) * skala, y: 4 * skala, width: 16 * skala, height: 16 * skala)), with: .color(Farge.strek))
            }
            for (m, x, y, b, h) in forfra + bakfra { ctx.fill(rekt(x, y, b, h), with: .color(farge(m))) }
        }
        .aspectRatio(118 / 128, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("Kroppskart")
        .accessibilityValue(Lager.muskler.map { "\($0) \(restitusjon[$0] ?? 100) prosent" }.joined(separator: ", "))
    }
}
