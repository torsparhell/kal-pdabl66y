import SwiftUI

/// Øverst i e-posten mens Claude leser den for møter (Tor 21.12.2026: «e-posten kommer først, så tar
/// møtescanningen noen ekstra sekunder … et spinnende ikon øverst i mailen»). Forsvinner når svaret kommer:
/// da står kalenderforslaget her, eller ingenting. Felles for iPhone og Mac.
struct MoteLeserLinje: View {
    var body: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text("Ser etter møter i e-posten")
                .font(.footnote)
                .foregroundStyle(.secondary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .transition(.opacity)
    }
}
