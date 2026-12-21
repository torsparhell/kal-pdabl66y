import SwiftUI
import SwiftMail
#if os(iOS)
import UIKit
#endif

/// Gir et element hel linje i MottakerLayout/FlytLayout (utvidet navneboble, Tor 7.12.2026)
struct HelLinje: LayoutValueKey {
    static let defaultValue = false
}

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
        Group {
            if erUtvidet { utvidetRad } else { boble }
        }
        // Utvidet boble tar en hel linje i Fra/Til/Kopi (Tor 7.12.2026, skisse A)
        .layoutValue(key: HelLinje.self, value: erUtvidet)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(erUtvidet ? "\(tekst), \(adresse.address)" : tekst)
    }

    private func veksle() {
        withAnimation(.snappy) { utvidet = erUtvidet ? nil : nøkkel }
    }

    private var boble: some View {
        Button(action: veksle) {
            Text(tekst)
                .fixedSize(horizontal: false, vertical: true)   // aldri ellipse (gk-brev-3-06)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(Theme.accent.opacity(0.15), in: Capsule())
        #if os(iOS)
        // Trykkflaten er høyere enn boblen ser ut (feiljakt b11-09), uten å endre utseendet
        .frame(minHeight: 36)
        .contentShape(Rectangle())
        #endif
    }

    /// Utvidet (skisse A): egen linje, grå bakgrunn, navnet i vanlig tekstfarge og litt større,
    /// adressen grå bak, kopier og endre navn til høyre. Trykk på linja lukker den.
    private var utvidetRad: some View {
        HStack(spacing: 4) {
            Button(action: veksle) {
                // Hele adressen på egen linje, aldri forkortet, med domenet tydelig –
                // så det går an å se om avsenderen er ekte (Tor 9.12.2026)
                VStack(alignment: .leading, spacing: 1) {
                    if tekst.lowercased() != nøkkel {
                        Text(tekst)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    adresseTekst
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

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
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .transition(.opacity)
    }

    /// «navn@» grå, «@domene.no» i vanlig tekstfarge og halvfet
    private var adresseTekst: Text {
        let a = adresse.address
        guard let i = a.lastIndex(of: "@") else { return Text(a).foregroundStyle(.secondary) }
        let navn = Text(a[..<i]).foregroundStyle(.secondary)
        let domene = Text(a[i...]).foregroundStyle(.primary).fontWeight(.semibold)
        return Text("\(navn)\(domene)")
    }

    private func ikon(_ navn: String, hjelp: String, handling: @escaping () -> Void) -> some View {
        Button(action: handling) {
            Image(systemName: navn)
                .font(.body)
                .foregroundStyle(Theme.accent)
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: 40, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(hjelp)
        .accessibilityLabel(hjelp)
        .transition(.opacity.combined(with: .scale(scale: 0.6)))
    }
}

/// «Fra:»/«Til:»/«Kopi:» med navnebobler. Samme rad i e-postkortene og i svar du nettopp har sendt
/// (Tor 7.12.2026: hodet i sendte svar kunne ikke utvides).
struct PersonRad: View {
    let etikett: String
    let adresser: [EmailAddress]
    @Binding var utvidet: String?
    var endreNavn: (EmailAddress) -> Void
    var nyEpost: (String) -> Void
    /// Når e-posten ble sendt – gir det eldre navnet på adresser som går på omgang (Tor 10.12.2026)
    var dato: Date? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(etikett):")
            MottakerLayout {
                ForEach(Array(adresser.enumerated()), id: \.offset) { _, a in
                    NavneBoble(adresse: a, tekst: NameBook.display(a, dato: dato), utvidet: $utvidet, endreNavn: endreNavn)
                        .font(.footnote)
                        .accessibilityHint("Trykk for å vise adressen. Hold for flere valg.")
                        // Langt trykk: kopier adressen, ny e-post, legg til i Kontakter (Tor 2.12.2026, som på Mac)
                        .contextMenu { PersonMeny(adresse: a, nyEpost: nyEpost) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 3)
    }
}
