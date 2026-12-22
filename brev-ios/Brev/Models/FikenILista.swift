import SwiftUI

/// Fiken på emnelinja i e-postlista. Vises bare med innstillingen «Fiken-knapp i innboksen», som er av fra start
/// (Tor 22.12.2026: det holder at den er inne i e-posten). Står på emnelinja, så det er tydelig hvilken e-post den
/// tilhører, og raden blir ikke høyere. Delt mellom iPhone og Mac.
struct FikenILista: View {
    enum Tilstand: Equatable { case kan, sender, sendt(Date), hytte(String) }
    let tilstand: Tilstand
    var send: () -> Void = {}

    /// Mørkere enn systemets grønne, så den lille hvite teksten kan leses
    static let bunn = Color(red: 0.09, green: 0.50, blue: 0.25)

    var body: some View {
        switch tilstand {
        case .kan, .sender:
            // Trykkflaten er 44 × 44 på iPhone, men stikker utenfor pillen i stedet for å gjøre raden høyere. Den ligger
            // midt i raden, så den når ikke naboradene.
            pille.hidden().overlay {
                Button(action: send) {
                    pille
                        #if os(iOS)
                        .frame(minWidth: 44, minHeight: 44)
                        #endif
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(tilstand == .sender)
                .fixedSize()
                .accessibilityLabel(tilstand == .sender ? "Sender til Fiken" : "Send til Fiken")
                .help("Send til Fiken")
            }
        case .sendt(let dato):
            merke("Sendt til Fiken", "checkmark.circle.fill", .green)
                .accessibilityLabel("Sendt til Fiken \(DateText.list(dato))")
                .help("Sendt til Fiken \(DateText.list(dato))")
        case .hytte(let navn):
            merke("Til \(navn)", "house", .teal)
        }
    }

    private var pille: some View {
        HStack(spacing: 4) {
            if tilstand == .sender {
                ProgressView().controlSize(.mini).tint(.white)
                Text("Sender")
            } else {
                Image(systemName: "arrow.right")
                Text("Fiken")
            }
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, 9)
        .padding(.vertical, 2)
        .background(Self.bunn.opacity(tilstand == .sender ? 0.7 : 1), in: Capsule())
        .fixedSize()
    }

    private func merke(_ tekst: String, _ symbol: String, _ farge: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
            Text(tekst)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(farge)
        .fixedSize()
        .accessibilityElement(children: .combine)
    }
}
