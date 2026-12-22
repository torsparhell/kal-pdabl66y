// FELLES KALENDER (felles/Kalender) – se felles/README.md.
import SwiftUI

/// Feilen som et banner øverst i stedet for en popup (designgjennomgang 20.12.2026, Tor 13.12.2026):
/// hvilken tjeneste som feilet, feilkoden, «Prøv igjen» og ×. Oransje, ikke rødt. Feilen er alt lagret i
/// feilloggen (`app_feil`) av `CalendarStore`, så Claude finner den igjen. iPhone og Mac.
struct KalenderFeilbanner: View {
    let calendar: CalendarStore
    @ObservedObject var melding: KalenderMelding

    init(calendar: CalendarStore) {
        self.calendar = calendar
        melding = calendar.melding
    }

    var body: some View {
        ZStack(alignment: .top) {
            if let tekst = melding.error {
                FeilbannerInnhold(tittel: melding.feilTjeneste + (melding.feilkode.map { " · feilkode \($0)" } ?? ""),
                                  tekst: tekst, provIgjen: { await calendar.provIgjen() }, lukk: { calendar.error = nil })
            }
        }
        .animation(.snappy, value: melding.error)
    }
}

/// Selve banneret, delt av kalenderkøen og de andre feilene i appene (gjennomgang 21.12.2026: Finn et tidspunkt,
/// synk, vær og innlogging viste liten rød tekst i stedet)
struct FeilbannerInnhold: View {
    let tittel: String
    let tekst: String
    var provIgjen: (() async -> Void)?
    let lukk: () -> Void

    var body: some View {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 4) {
                    Text(tittel)
                        .font(.subheadline.weight(.semibold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(tekst)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    if let provIgjen {
                        Button {
                            // provIgjen lukker selv (kalenderkøen må lese den avviste endringen før feilen nulles)
                            Task { await provIgjen() }
                        } label: {
                            Label("Prøv igjen", systemImage: "arrow.clockwise")
                        }
                        .font(.subheadline.weight(.semibold))
                        .buttonStyle(.borderless)
                        .padding(.top, 2)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    lukk()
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

/// Banner for en feil som ligger i en egen tekst (ikke kalenderkøen). Feilen lagres i feilloggen (`app_feil`)
/// når den kommer, så Claude finner den igjen.
private struct EnkeltFeilbanner: ViewModifier {
    @Binding var tekst: String?
    let tjeneste: String
    let sted: String
    let provIgjen: (() async -> Void)?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let t = tekst {
                    FeilbannerInnhold(tittel: tjeneste + (Self.kode(i: t).map { " · feilkode \($0)" } ?? ""),
                                      tekst: t, provIgjen: provIgjen.map { p in { tekst = nil; await p() } },
                                      lukk: { tekst = nil })
                }
            }
            .animation(.snappy, value: tekst)
            .onChange(of: tekst) { _, ny in
                if let ny { KalenderFeil.logg(sted, ny, detaljer: ["tjeneste": tjeneste]) }
            }
    }

    /// «(feilkode 503)» eller «HTTP 403» i teksten
    static func kode(i t: String) -> String? {
        for m in ["feilkode ", "HTTP "] {
            if let r = t.range(of: m) {
                let tall = t[r.upperBound...].prefix { $0.isNumber || $0 == "-" }
                if !tall.isEmpty { return (m == "HTTP " ? "HTTP " : "") + tall }
            }
        }
        return nil
    }
}

extension View {
    /// Legger feilbanneret øverst over skjermen
    func kalenderFeilbanner(_ calendar: CalendarStore) -> some View {
        overlay(alignment: .top) { KalenderFeilbanner(calendar: calendar) }
    }

    /// Feilbanner for en egen feiltekst: tjeneste, feilkode (hvis teksten har en), «Prøv igjen» og ×
    func feilbanner(_ tekst: Binding<String?>, tjeneste: String, sted: String,
                    provIgjen: (() async -> Void)? = nil) -> some View {
        modifier(EnkeltFeilbanner(tekst: tekst, tjeneste: tjeneste, sted: sted, provIgjen: provIgjen))
    }
}
