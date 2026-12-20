// FELLES KALENDER (felles/Kalender) – se felles/README.md.
import SwiftUI

/// Feilen som et banner øverst i stedet for en popup (designgjennomgang 20.12.2026, Tor 13.12.2026):
/// hvilken tjeneste som feilet, feilkoden, «Prøv igjen» og ×. Oransje, ikke rødt. Feilen er alt lagret i
/// feilloggen (`app_feil`) av `CalendarStore`, så Claude finner den igjen. iPhone og Mac.
struct KalenderFeilbanner: View {
    @ObservedObject var calendar: CalendarStore

    var body: some View {
        if let tekst = calendar.error {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text(calendar.feilTjeneste + (calendar.feilkode.map { " · feilkode \($0)" } ?? ""))
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tekst)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        Task { await calendar.provIgjen() }
                    } label: {
                        Label("Prøv igjen", systemImage: "arrow.clockwise")
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Button {
                    calendar.error = nil
                } label: {
                    Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Lukk feilmeldingen")
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .frame(maxWidth: 560)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

extension View {
    /// Legger feilbanneret øverst over skjermen
    func kalenderFeilbanner(_ calendar: CalendarStore) -> some View {
        overlay(alignment: .top) { KalenderFeilbanner(calendar: calendar) }
            .animation(.snappy, value: calendar.error)
    }
}
