import Felles
import SwiftUI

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
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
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
                        Task { await store.last() }
                    } lukk: { store.feil = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: store.feil)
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

extension View {
    func feilBanner(_ store: Store) -> some View { modifier(FeilBannerOverlay(store: store)) }
    func angreBoble() -> some View { modifier(AngreBoble()) }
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
