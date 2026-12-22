import AppKit
import SwiftUI

/// Fargene fra skissen (22.12.2026), lys og mørk.
enum HandleFarge {
    static let bunn = farge(0xF4F5F4, 0x1F2120)
    static let kort = farge(0xFFFFFF, 0x2B2E2C)
    static let linje = farge(0xE4E5E4, 0x3B3F3C)
    static let valgt = farge(0xDFF1E6, 0x2B4A38)
    static let brikke = farge(0xE3F2E9, 0x2A4335)
    static let gronnTekst = farge(0x23794A, 0x7ADBA3)
    static let topp = farge(0x246B44, 0x1A4A30)
    /// Fylte knapper med hvit tekst, lik i lys og mørk
    static let knapp = farge(0x23794A, 0x23794A)

    private static func farge(_ lys: UInt32, _ mork: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { utseende in
            let t = utseende.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? mork : lys
            return NSColor(srgbRed: CGFloat((t >> 16) & 255) / 255, green: CGFloat((t >> 8) & 255) / 255,
                           blue: CGFloat(t & 255) / 255, alpha: 1)
        })
    }
}

/// Lys grønn brikke («+ Brød», «+ På lista»).
struct HandleBrikkestil: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.medium)
            .foregroundStyle(HandleFarge.gronnTekst)
            .padding(.horizontal, 12)
            .background(HandleFarge.brikke, in: .capsule)
            .contentShape(.capsule)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Fylt grønn hovedknapp («Logg inn»).
struct HandleHovedknapp: ButtonStyle {
    @Environment(\.isEnabled) private var paa

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .background(HandleFarge.knapp, in: .capsule)
            .contentShape(.capsule)
            .opacity(!paa ? 0.45 : configuration.isPressed ? 0.7 : 1)
    }
}

extension View {
    /// Hvitt kort med runde hjørner rundt radene.
    func handleKort() -> some View {
        background(HandleFarge.kort)
            .clipShape(.rect(cornerRadius: 13))
    }
}

/// Overskriften over en del av vinduet («På lista», «Pleier å kjøpe», «Handlet»).
struct HandleDeltittel: View {
    let tekst: String

    var body: some View {
        Text(tekst)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
