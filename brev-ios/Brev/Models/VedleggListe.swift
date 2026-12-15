import SwiftUI
import SwiftMail

/// Vedleggene i skrivevinduet (Tor 15.12.2026, skisse A): én linje «📎 5 vedlegg · 236 kB ⌄» som foldes ut
/// til en liste med én rad per fil. Erstatter raden med bobler som måtte rulles sidelengs og der navnene
/// ble kuttet. Samme grep som «N vedlegg» i leseren (9.12.2026). Felles for iPhone og Mac.
///
/// - Trykk på raden åpner fila (og du kan bla til de andre), × fjerner den.
/// - Hele filnavnet vises, brutt over flere linjer ved behov – aldri «…».
/// - Skrivevinduet folder lista sammen når du begynner å skrive i teksten (iPhone), og åpner den
///   når du legger ved noe nytt, så du ser at det kom med.
struct VedleggListe: View {
    @Binding var vedlegg: [Attachment]
    @Binding var åpen: Bool
    /// Åpner vedlegget med denne indeksen
    var vis: (Int) -> Void
    /// Kalles før et vedlegg fjernes (lukker forhåndsvisningen)
    var førFjern: () -> Void = {}

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { åpen.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "paperclip")
                    Text(oppsummering)
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .rotationEffect(.degrees(åpen ? 180 : 0))
                }
                .font(.subheadline)
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(oppsummering)
            .accessibilityHint(åpen ? "Skjul vedleggene" : "Vis vedleggene")

            if åpen {
                ForEach(VedleggRad.liste(vedlegg)) { rad in
                    Divider().padding(.leading, 28)
                    radVisning(rad)
                }
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .overlay(alignment: .bottom) { Divider() }
    }

    private var oppsummering: String {
        let sum = vedlegg.reduce(0) { $0 + $1.data.count }
        let størrelse = ByteCountFormatter.string(fromByteCount: Int64(sum), countStyle: .file)
        return "\(vedlegg.count) vedlegg · \(størrelse)"
    }

    private func radVisning(_ rad: VedleggRad) -> some View {
        let fil = rad.fil
        let bilde = fil.mimeType.hasPrefix("image/")
        return HStack(alignment: .center, spacing: 0) {
            Button { vis(rad.indeks) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: bilde ? "photo" : "doc")
                        .foregroundStyle(Theme.accent)
                        .frame(width: 18)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(fil.filename)
                            .font(.subheadline)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(fil.data.count), countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Vis \(fil.filename)")
            #if os(macOS)
            .help("Vis vedlegget")
            #endif

            Button {
                førFjern()
                VedleggRad.fjern(rad.id, fra: &vedlegg)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fjern \(fil.filename)")
            #if os(macOS)
            .help("Fjern vedlegget")
            #endif
        }
    }
}
