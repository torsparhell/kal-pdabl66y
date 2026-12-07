import SwiftUI
import SwiftMail
#if os(iOS)
import UIKit
#endif

/// Navneboble i Fra/Til/Kopi i leseren (Tor 7.12.2026, skisse A).
/// Ett trykk utvider boblen der den står og viser e-postadressen, med små ikoner for
/// å kopiere adressen og endre navnet. Nytt trykk (eller trykk på en annen boble) lukker den.
/// Samme boble på iPhone og Mac.
struct NavneBoble: View {
    let adresse: EmailAddress
    /// Teksten i boblen (navnet slik Brev viser det)
    let tekst: String
    /// Adressen til boblen som er utvidet nå – bare én om gangen
    @Binding var utvidet: String?
    var endreNavn: (EmailAddress) -> Void

    @State private var kopiert = false

    private var nøkkel: String { adresse.address.lowercased() }
    private var erUtvidet: Bool { utvidet == nøkkel }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                withAnimation(.snappy) { utvidet = erUtvidet ? nil : nøkkel }
            } label: {
                HStack(spacing: 4) {
                    Text(tekst)
                        .lineLimit(1)
                        .layoutPriority(1)
                    if erUtvidet, tekst.lowercased() != nøkkel {
                        Text("· \(adresse.address)")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if erUtvidet {
                ikon(kopiert ? "checkmark" : "doc.on.doc", hjelp: "Kopier adressen") {
                    Utklipp.kopier(adresse.address)
                    #if os(iOS)
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                    #endif
                    withAnimation(.snappy) { kopiert = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        withAnimation(.snappy) { kopiert = false }
                    }
                }
                ikon("pencil", hjelp: "Endre navn") { endreNavn(adresse) }
            }
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Theme.accent.opacity(erUtvidet ? 0.22 : 0.15), in: Capsule())
        .overlay {
            if erUtvidet { Capsule().strokeBorder(Theme.accent.opacity(0.5), lineWidth: 1) }
        }
        #if os(iOS)
        // Trykkflaten er høyere enn boblen ser ut (feiljakt b11-09), uten å endre utseendet
        .frame(minHeight: 36)
        .contentShape(Rectangle())
        #endif
        .accessibilityElement(children: .contain)
        .accessibilityLabel(erUtvidet ? "\(tekst), \(adresse.address)" : tekst)
    }

    private func ikon(_ navn: String, hjelp: String, handling: @escaping () -> Void) -> some View {
        Button(action: handling) {
            Image(systemName: navn)
                .font(.footnote.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 24, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(hjelp)
        .accessibilityLabel(hjelp)
        .transition(.opacity.combined(with: .scale(scale: 0.6)))
    }
}
