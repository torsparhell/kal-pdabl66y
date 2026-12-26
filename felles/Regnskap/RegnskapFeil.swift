import SwiftUI

struct BannerKnapp {
    let tekst: String
    let symbol: String
    let handling: () -> Void
}

/// Feilen som et banner øverst (Tor 13.12.2026): hva som feilet, Prøv igjen og lukk. Oransje, ikke rødt.
struct FeilBanner: View {
    let tekst: String
    /// En knapp til ved siden av «Prøv igjen», når Tor kan velge å gå videre likevel (22.12.2026)
    var ekstra: BannerKnapp? = nil
    /// Usant når det ikke finnes noe appen kan prøve på nytt (Tor må sjekke selv): da står bare krysset (kontroll 26.12.2026)
    var visProvIgjen = true
    let provIgjen: () -> Void
    let lukk: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                // Markdown, så lenker i feiltekstene (f.eks. «Slå på Google Disk-tilgang») kan trykkes
                Text((try? AttributedString(markdown: tekst)) ?? AttributedString(tekst)).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if visProvIgjen || ekstra != nil {
                    HStack(spacing: 20) {
                        if visProvIgjen { Button { provIgjen() } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") } }
                        if let ekstra {
                            Button { ekstra.handling() } label: { Label(ekstra.tekst, systemImage: ekstra.symbol) }
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            }
            Spacer(minLength: 0)
            Button { lukk() } label: { Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
                .buttonStyle(.borderless)
                .accessibilityLabel("Lukk")
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
    }
}


/// Lokal feil på en skjerm som banner øverst, i stedet for rød tekst inne i skjemaet (Tor 13.12.2026, gjennomgang 21.12.2026).
/// Feilen lagres i app_feil (via `API.loggFeil`) med en gang den vises, så Claude finner den igjen.
/// Teksten bør si hvilken tjeneste som feilet og feilkoden – `API`-feilene gjør det allerede.
/// Uten `provIgjen` viser banneret likevel «Prøv igjen», som da bare lukker det (Tor prøver handlingen på nytt selv).
private struct LokalFeilBanner: ViewModifier {
    @Binding var feil: String?
    let sted: String
    let ekstra: BannerKnapp?
    let visProvIgjen: Bool
    let provIgjen: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let f = feil, f != avbruttTekst {
                    FeilBanner(tekst: f, ekstra: ekstra, visProvIgjen: visProvIgjen) {
                        feil = nil
                        provIgjen?()
                    } lukk: { feil = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: feil)
            // Et avbrudd (Tor gikk videre) er ingen feil: ikke vis det, og ikke logg det (Tor 22.12.2026)
            .onChange(of: feil) { _, ny in
                if ny == avbruttTekst { feil = nil } else if let ny { API.loggFeil(ny, sted: sted) }
            }
    }
}

extension View {
    /// Viser `feil` som banner øverst med «Prøv igjen» og lagrer den i app_feil. Bruk denne i stedet for
    /// `Text(feil).foregroundStyle(.red)` i lister og skjemaer.
    /// `visProvIgjen: false` når ingenting kan prøves på nytt: da står meldingen til Tor lukker den selv.
    func feilBanner(_ feil: Binding<String?>, sted: String = "regnskap", ekstra: BannerKnapp? = nil, visProvIgjen: Bool = true, provIgjen: (() -> Void)? = nil) -> some View {
        modifier(LokalFeilBanner(feil: feil, sted: sted, ekstra: ekstra, visProvIgjen: visProvIgjen, provIgjen: provIgjen))
    }
}
