import SwiftUI

/// «↓ Nytt svar fra Remi Filiberto» nederst i samtalen når et svar kommer mens samtalen står åpen
/// (Tor 8.12.2026). Svaret legges inn nederst med en gang; boblen sier fra og ruller ned til det.
/// Forsvinner når svaret er synlig eller boblen trykkes. Felles for iPhone og Mac.
struct NyeSvarBoble: View {
    let nye: [MailItem]
    let trykk: () -> Void

    private var tekst: String {
        if nye.count == 1, let n = nye.first {
            let navn = n.senderName.trimmingCharacters(in: .whitespaces)
            return navn.isEmpty ? "Nytt svar" : "Nytt svar fra " + navn
        }
        return "\(nye.count) nye svar"
    }

    var body: some View {
        Button(action: trykk) {
            HStack(spacing: 8) {
                Image(systemName: "arrow.down")
                Text(tekst).fixedSize(horizontal: false, vertical: true)   // aldri ellipse (gk-brev-3-06)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.tint)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(.regularMaterial, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .padding(.bottom, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .accessibilityLabel(tekst)
        .accessibilityHint("Ruller ned til svaret")
    }

    /// Svar som kom inn etter at samtalen ble åpnet, og som ikke er dine egne
    static func erNyttSvar(_ m: MailItem) -> Bool {
        !MailItem.egneAdresser.contains(m.senderAddress.lowercased())
    }
}
