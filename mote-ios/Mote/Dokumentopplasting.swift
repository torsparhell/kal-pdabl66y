import Felles
import SwiftUI
import UniformTypeIdentifiers

// Designgjennomgangen 20.12.2026 (ctx designgj-moter pkt. 1 og 3):
// «Legg til dokument» er ÉN felles funksjon – én filvelger, én opplasting og én feilbehandling – som brukes i
// møtet (MoteView), saken (SakView) og Magasin (MoteMagasin). Knappene står der de sto.
// Feil vises ikke lenger som popup, men som et banner øverst med tjeneste, feilkode, «Prøv igjen» og ×,
// og lagres i `app_feil` (Tor 13.12.2026).

// MARK: - Feilbanneret

/// Feilen som vises øverst i vinduet akkurat nå (én om gangen, den nyeste vinner).
@MainActor @Observable
final class Feilbanner {
    static let shared = Feilbanner()

    struct Feil: Identifiable {
        let id = UUID()
        let tekst: String
        let provIgjen: (@MainActor () -> Void)?
    }

    private(set) var feil: Feil?

    /// tjeneste: hva som feilet (f.eks. «Opplastingen til dokumentlageret»). Lagres i `app_feil`.
    func vis(tjeneste: String, feil e: Error?, melding: String? = nil, sted: String, provIgjen: (@MainActor () -> Void)? = nil) {
        let forklaring = melding ?? e.map(Feiltekst.tekst) ?? "Ukjent feil."
        var tekst = "\(tjeneste): \(forklaring)"
        if let e { tekst += " (feilkode \(Self.kode(e)))" }
        Feillogg.logg(sted, tekst, detaljer: e.map { ["feil": String(describing: $0)] } ?? [:])
        withAnimation(.spring(duration: 0.3)) { feil = Feil(tekst: tekst, provIgjen: provIgjen) }
    }

    func lukk() { withAnimation(.spring(duration: 0.3)) { feil = nil } }

    /// Feilkoden Tor (og Claude) kan kjenne igjen: HTTP-status, nettfeil eller systemkode.
    static func kode(_ e: Error) -> String {
        if case .http(let k, _)? = e as? APIError { return "HTTP \(k)" }
        if let u = e as? URLError { return "\(u.code.rawValue)" }
        let n = e as NSError
        return "\(n.domain) \(n.code)"
    }
}

/// Legger feilbanneret øverst. Brukes på hovedvisningen og på ark som viser saker.
struct FeilbannerVisning: ViewModifier {
    @State private var banner = Feilbanner.shared

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if let f = banner.feil {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(f.tekst).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                        if let prov = f.provIgjen {
                            Button {
                                banner.lukk()
                                prov()
                            } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                            .font(.subheadline.weight(.semibold))
                            .buttonStyle(.borderless)
                        }
                    }
                    Spacer(minLength: 0)
                    Button { banner.lukk() } label: {
                        Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Lukk")
                }
                .padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
                .padding(.horizontal, 12).padding(.top, 4)
                .frame(maxWidth: 560)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .contain)
            }
        }
    }
}

extension View {
    func feilbanner() -> some View { modifier(FeilbannerVisning()) }
}

// MARK: - Slett dokument

/// Synlig søppelbøtte på dokumentraden (designgjennomgang 20.12.2026 pkt. 4: før bare sveip og langt trykk).
/// Sletter med en gang med «Angre» i boblen, som sveipet.
struct SlettDokumentKnapp: View {
    @Environment(Store.self) private var store
    let dok: Dokument
    var body: some View {
        Button { store.slett(dok) } label: {
            // Color.secondary: .secondary alene følger aksentfargen i en borderless-knapp og ble blek indigo
            Image(systemName: "trash").foregroundStyle(Color.secondary)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("Slett dokumentet")
        .help("Slett dokumentet")
    }
}

// MARK: - Legg til dokument

/// Opplastingen som alle «Legg til dokument»-knappene, skanning og dra-og-slipp bruker.
@MainActor @Observable
final class Dokumentopplasting {
    static let shared = Dokumentopplasting()

    /// Filtypene filvelgeren godtar – de samme overalt.
    static let filtyper: [UTType] = [.pdf, .plainText, UTType("org.openxmlformats.wordprocessingml.document") ?? .data, .data]

    /// Møtene som har en opplasting på gang (for «Laster opp»-linja i dokumentlista).
    private(set) var laster: Set<String> = []

    func lasterOpp(_ moteId: String) -> Bool { laster.contains(moteId) }

    /// Laster opp filene til møtet (og saken), henter møtet på nytt og venter på at Claude leser dem inn.
    /// Feiler en fil: feilbanneret med «Prøv igjen» for akkurat de filene som feilet.
    func lastOpp(_ filer: [URL], store: Store, moteId: String, sakId: String? = nil, rolle: String? = nil, tekst: String? = nil) {
        guard !filer.isEmpty else { return }
        let rolle = rolle ?? (sakId == nil ? "sakspapir" : "eget")
        Task {
            laster.insert(moteId)
            var feilet: [URL] = []
            var sisteFeil: Error?
            for f in filer {
                do { try await store.lastOpp(fil: f, moteId: moteId, sakId: sakId, rolle: rolle, tekst: tekst) }
                catch { feilet.append(f); sisteFeil = error }
            }
            laster.remove(moteId)
            if let e = sisteFeil {
                let navn = feilet.count == 1 ? "«\(feilet[0].lastPathComponent)»" : "\(feilet.count) dokumenter"
                let igjen = feilet
                Feilbanner.shared.vis(tjeneste: "Fikk ikke lastet opp \(navn) til dokumentlageret", feil: e, sted: "Dokumentopplasting") { [weak self] in
                    self?.lastOpp(igjen, store: store, moteId: moteId, sakId: sakId, rolle: rolle, tekst: tekst)
                }
            }
            await store.lastMote(moteId)
            await store.ventPaaTolking(moteId)
        }
    }
}

/// Den ene filvelgeren for «Legg til dokument». moteId nil = ingenting å laste opp til ennå.
struct LeggTilDokument: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var vis: Bool
    let moteId: String?
    let sakId: String?

    func body(content: Content) -> some View {
        content.fileImporter(isPresented: $vis, allowedContentTypes: Dokumentopplasting.filtyper, allowsMultipleSelection: true) { res in
            guard let moteId else { return }
            switch res {
            case .success(let filer):
                Dokumentopplasting.shared.lastOpp(filer, store: store, moteId: moteId, sakId: sakId)
            case .failure(let e):
                Feilbanner.shared.vis(tjeneste: "Filvelgeren", feil: e, sted: "Dokumentopplasting filvelger")
            }
        }
    }
}

extension View {
    /// «Legg til dokument»: filvelger, opplasting og feilbanner – samme i møtet, saken og Magasin.
    func leggTilDokument(_ vis: Binding<Bool>, moteId: String?, sakId: String? = nil) -> some View {
        modifier(LeggTilDokument(vis: vis, moteId: moteId, sakId: sakId))
    }
}
