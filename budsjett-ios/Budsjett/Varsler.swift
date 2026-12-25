import Felles
import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

// Feilbanner og angre-boble for Budsjett (designgjennomgangen 20.12.2026). Deles av iPhone- og Mac-appen.
// Ingen «Noe gikk galt»-boks som må trykkes bort, og ingen «Slette …?»-bokser: handlingen gjøres med en gang,
// og boblen nederst gir Angre i 6 sekunder (design/IOS-DESIGNREGLER.md punkt 7b).

/// Feilen som et banner øverst (Tor 13.12.2026): hva som feilet, hvilken tjeneste og koden, «Prøv igjen» og lukk.
/// Oransje, ikke rødt. Samme utseende som i Regnskap.
struct FeilBanner: View {
    let tekst: String
    let kode: String?
    let provIgjen: () -> Void
    let lukk: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 6) {
                Text(tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                if let kode {
                    Text(kode).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                Button { provIgjen() } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
            }
            Spacer(minLength: 0)
            Button { lukk() } label: { Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary) }
                .buttonStyle(.borderless)
                .accessibilityLabel("Lukk")
        }
        .padding(12)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .frame(maxWidth: 560)
    }
}

/// Banneret øverst i vinduet. Brukes én gang, rundt hele appen.
struct FeilBannerOverlay: ViewModifier {
    @ObservedObject var store: Store

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if let f = store.feil {
                    FeilBanner(tekst: f, kode: store.feilKode) {
                        store.feil = nil
                        // Gjør handlingen som feilet på nytt; uten en slik handling hentes tallene (gk-budsjett-03)
                        let p = store.provIgjen
                        store.provIgjen = nil
                        Task { if let p { await p() } else { await store.last() } }
                    } lukk: { store.feil = nil; store.provIgjen = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: store.feil)
    }
}

/// Banneret inni et ark. Ark ligger over rotvisningen, så feil som skjer i arket ble før vist bak det (gk-budsjett-04).
struct ArkFeilBanner: ViewModifier {
    @EnvironmentObject var store: Store
    func body(content: Content) -> some View { content.modifier(FeilBannerOverlay(store: store)) }
}

/// Siden fikk ikke hentet tallene sine og har ingenting lagret å vise: en setning og «Prøv igjen», ikke et evig hjul.
struct IkkeHentet: View {
    let provIgjen: () -> Void
    var body: some View {
        VStack(spacing: 8) {
            Text("Fikk ikke hentet tallene.").foregroundStyle(.secondary)
            Button("Prøv igjen") { provIgjen() }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Navn til venstre og beløp til høyre. Med de største skriftene står beløpet under navnet i stedet: side om side
/// ble enten beløpet eller navnet delt bokstav for bokstav.
struct NavnOgBelop<Navn: View, Belop: View>: View {
    @Environment(\.dynamicTypeSize) private var skrift
    @ViewBuilder var navn: () -> Navn
    @ViewBuilder var belop: () -> Belop
    var body: some View {
        if skrift.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) { navn(); belop().fixedSize() }
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: 8) { navn(); Spacer(minLength: 0); belop().fixedSize() }
        }
    }
}

/// En graf uten noe å tegne
struct IngenTall: View {
    var body: some View {
        ContentUnavailableView("Ingen tall å vise", systemImage: "chart.xyaxis.line",
                               description: Text("Grafen fylles når det finnes transaksjoner for det du har valgt."))
    }
}

/// Feltet bryter over flere linjer når teksten er lang (`axis: .vertical`), men er fortsatt én linje tekst:
/// linjeskift lukker tastaturet, som i et vanlig felt.
private struct UtenLinjeskift: ViewModifier {
    @Binding var tekst: String
    @FocusState private var fokus: Bool
    func body(content: Content) -> some View {
        content.focused($fokus).onChange(of: tekst) { _, ny in
            guard fokus, ny.contains(where: \.isNewline) else { return }
            tekst = ny.split(whereSeparator: \.isNewline).joined(separator: " ")
            fokus = false
        }
    }
}

/// «Transaksjon slettet  Angre» nederst, som i Mail.
struct AngreBoble: ViewModifier {
    @EnvironmentObject var store: Store

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            if let a = store.angreTilbud {
                HStack(spacing: 12) {
                    Text(a.tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    Button { store.angre() } label: { Label("Angre", systemImage: "arrow.uturn.backward") }
                        .font(.subheadline.bold())
                        .frame(minHeight: 44)
                        .buttonStyle(.borderless)
                }
                .padding(.horizontal, 18)
                .glassEffect(.regular.interactive(), in: .capsule)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .id(a.id)
            }
        }
    }
}

extension BudsjettKategori.Status {
    /// Fargen på statusen (felles for iPhone og Mac – før skrevet to ganger, gk-budsjett-38)
    var farge: Color {
        switch self {
        case .negativ: return .orange
        case .kreditt: return .orange
        case .underfinansiert: return .yellow
        case .ok: return .green
        case .null: return .secondary
        }
    }
}

extension View {
    /// Feilbanneret. Legges på rotvisningen OG inni hvert ark, så feil i et ark synes (gk-budsjett-04).
    func feilBanner(_ store: Store) -> some View { modifier(FeilBannerOverlay(store: store)) }
    func angreBoble() -> some View { modifier(AngreBoble()) }
    func utenLinjeskift(_ tekst: Binding<String>) -> some View { modifier(UtenLinjeskift(tekst: tekst)) }
    func feilBannerIArk() -> some View { modifier(ArkFeilBanner()) }
}

/// Animasjoner som tar hensyn til «Reduser bevegelse» (gk-budsjett-32).
enum Bevegelse {
    @MainActor static var redusert: Bool {
        #if os(iOS)
        UIAccessibility.isReduceMotionEnabled
        #else
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #endif
    }
    @MainActor static var snappy: Animation? { redusert ? nil : .snappy }
}

/// Det som venter på at angre-tiden skal gå ut.
struct AngreTilbud: Identifiable, Equatable {
    let id: UUID
    let tekst: String
}

extension Store {
    /// Hvilken tjeneste som feilet, og koden – vises under feilteksten i banneret.
    nonisolated static func feilkode(_ e: Error) -> String {
        if let u = e as? URLError { return "Nettet · kode \(u.code.rawValue)" }
        if let s = e as? SupabaseFeil, case .http(let kode, _) = s { return "Innloggingen (Supabase) · kode \(kode)" }
        if let a = e as? APIError, case .http(let kode, _) = a {
            let tekst = a.localizedDescription
            if tekst.range(of: #"^Enable Banking \d{3}"#, options: .regularExpression) != nil {
                return "Banken (Enable Banking) · kode \(kode)"
            }
            return "Budsjett-tjenesten · kode \(kode)"
        }
        if e is DecodingError { return "Budsjett-tjenesten · uventet svar" }
        return "Budsjett · \(type(of: e))"
    }

    /// Viser feilen i banneret og lagrer den i `app_feil`, så Claude finner den igjen.
    func settFeil(_ tekst: String, kode: String, detaljer: String? = nil) {
        feilKode = kode
        feil = tekst
        var d = ["kode": kode]
        if let detaljer { d["feil"] = detaljer }
        Feillogg.logg("banner", tekst, detaljer: d)
    }
}
