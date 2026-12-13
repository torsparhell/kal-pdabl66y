import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// Skisse 6 (Tor 12.12.2026): «Nytt bilag» nederst i søylen i Innboks. Ta bilde, velg fra Bilder eller velg en fil.
// Fila lastes opp til Fiken-innboksen med den samme edge-handlingen som resten av appen bruker (`last_opp`),
// og så åpnes den vanlige kjøpssiden (BokforView) for bilaget. Ingenting føres her.

/// Lag-ny-knappen i Innboks, med alt den trenger (kamera, bildevelger, filvelger og opplastingen)
@MainActor
struct NyttBilagKnapp: ViewModifier {
    @EnvironmentObject var store: Store
    @State private var visKamera = false
    @State private var visBilder = false
    @State private var visFiler = false
    @State private var bildeValg: PhotosPickerItem?
    @State private var lasterOpp = false
    /// Bilaget som nettopp ble lastet opp – åpner kjøpssiden
    @State private var nytt: Bilag?

    private struct Fil {
        let data: Data
        let type: String
        let endelse: String
    }

    private static let dato: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d.M.yyyy"
        return f
    }()

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .soyleBunn) {
                    Menu {
                        #if os(iOS)
                        Button { taBilde() } label: { Label("Ta bilde", systemImage: "camera") }
                        #endif
                        Button { visBilder = true } label: { Label("Velg fra Bilder", systemImage: "photo.on.rectangle") }
                        Button { visFiler = true } label: { Label("Velg fil", systemImage: "folder") }
                    } label: {
                        if lasterOpp { ProgressView() } else { Label("Nytt bilag", systemImage: "camera") }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(lasterOpp)
                    .accessibilityLabel(lasterOpp ? "Laster opp bilaget" : "Nytt bilag")
                }
            }
            .photosPicker(isPresented: $visBilder, selection: $bildeValg, matching: .images)
            .onChange(of: bildeValg) { _, valg in
                guard let valg else { return }
                bildeValg = nil
                Task { await lastOpp { try await bilde(valg) } }
            }
            .fileImporter(isPresented: $visFiler, allowedContentTypes: [.pdf, .image]) { resultat in
                switch resultat {
                case .success(let url): Task { await lastOpp { try fil(url) } }
                case .failure(let error): store.feil = norskFeil(error)
                }
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $visKamera) {
                KameraVelger { bilde in
                    visKamera = false
                    if let bilde { Task { await lastOpp { try jpeg(bilde) } } }
                }
                .ignoresSafeArea()
            }
            #else
            // Mac: slipp en PDF eller et bilde hvor som helst i Innboks
            .dropDestination(for: URL.self) { filer, _ in
                guard let url = filer.first else { return false }
                Task { await lastOpp { try fil(url) } }
                return true
            }
            #endif
            // Samme kjøpsside som når Tor trykker på et bilag i lista
            .navigationDestination(item: $nytt) { b in BokforView(kilde: Kilde.fiken(b)) }
    }

    #if os(iOS)
    private func taBilde() {
        if UIImagePickerController.isSourceTypeAvailable(.camera) {
            visKamera = true
        } else {
            store.feil = "Kameraet er ikke tilgjengelig på denne enheten."
        }
    }

    #endif

    // MARK: Fila

    private func jpeg(_ bilde: PlattformBilde) throws -> Fil {
        guard let data = bilde.jpegData(compressionQuality: 0.85) else { throw API.Feil(errorDescription: "Fikk ikke lagret bildet") }
        return Fil(data: data, type: "image/jpeg", endelse: "jpg")
    }

    private func bilde(_ valg: PhotosPickerItem) async throws -> Fil {
        guard let data = try await valg.loadTransferable(type: Data.self) else { throw API.Feil(errorDescription: "Fikk ikke tak i bildet") }
        let jpeg = PlattformBilde(data: data)?.jpegData(compressionQuality: 0.85) ?? data
        return Fil(data: jpeg, type: "image/jpeg", endelse: "jpg")
    }

    private func fil(_ url: URL) throws -> Fil {
        let apnet = url.startAccessingSecurityScopedResource()
        defer { if apnet { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        // «%PDF» først i fila
        if url.pathExtension.lowercased() == "pdf" || data.starts(with: [0x25, 0x50, 0x44, 0x46]) {
            return Fil(data: data, type: "application/pdf", endelse: "pdf")
        }
        guard let bilde = PlattformBilde(data: data) else { throw API.Feil(errorDescription: "Velg en PDF eller et bilde.") }
        return try jpeg(bilde)
    }

    // MARK: Opplasting

    /// Laster opp til Fiken-innboksen og åpner kjøpssiden for bilaget når Fiken har fått det
    private func lastOpp(_ hent: () async throws -> Fil) async {
        guard !lasterOpp else { return }
        lasterOpp = true
        defer { lasterOpp = false }
        // Logisk navn (Tor 11.12.2026). Tor kan gi det et annet navn etterpå med «Endre navn».
        let stamme = "Kvittering \(Self.dato.string(from: Date()))"
        let fra = Set(store.data.innboks.map(\.document_id))
        do {
            let f = try await hent()
            guard f.data.count <= 15_000_000 else { throw API.Feil(errorDescription: "Fila er for stor (over 15 MB).") }
            let navn = "\(stamme).\(f.endelse)"
            _ = try await API.funksjon("last_opp", ["navn": navn, "base64": f.data.base64EncodedString(), "type": f.type])
            store.melding = "Lastet opp til Fiken-innboksen. Henter bilaget."
            await store.oppdaterFraFiken()
            var ny = finn(stamme, ikke: fra)
            if ny == nil {
                // Fiken kan bruke noen sekunder på å vise et nytt bilag: ett forsøk til
                await store.oppdaterFraFiken()
                ny = finn(stamme, ikke: fra)
            }
            if let ny {
                nytt = ny
            } else {
                store.melding = "«\(navn)» er lastet opp til Fiken-innboksen. Dra ned i Innboks for å hente det."
            }
        } catch {
            // Tidsavbrudd: Fiken kan ha tatt imot fila likevel. Se etter den før feilen vises – ellers lastet neste
            // forsøk opp det samme bilaget en gang til (feiljakt 13.12.2026)
            if FikenWeb.uklart(error) || (error as? URLError)?.code == .timedOut {
                await store.oppdaterFraFiken()
                if let ny = finn(stamme, ikke: fra) { nytt = ny; return }
            }
            store.feil = "Fikk ikke lastet opp bilaget: \(norskFeil(error))"
        }
    }

    /// Det nye bilaget i innboksen: et som ikke var der før opplastingen, med navnet vi ga det
    private func finn(_ stamme: String, ikke fra: Set<Int>) -> Bilag? {
        store.data.innboks
            .filter { b in
                !fra.contains(b.document_id) && ((b.navn ?? "").hasPrefix(stamme) || (b.filnavn ?? "").hasPrefix(stamme))
            }
            .max { $0.document_id < $1.document_id }
    }
}

#if os(iOS)
/// Systemets kamera (SwiftUI har ikke noe eget). Gir bildet, eller nil når Tor avbryter.
struct KameraVelger: UIViewControllerRepresentable {
    let ferdig: (UIImage?) -> Void

    func makeCoordinator() -> Mottaker { Mottaker(ferdig: ferdig) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let k = UIImagePickerController()
        k.sourceType = .camera
        k.delegate = context.coordinator
        return k
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Mottaker: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let ferdig: (UIImage?) -> Void
        init(ferdig: @escaping (UIImage?) -> Void) { self.ferdig = ferdig }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            ferdig(info[.originalImage] as? UIImage)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            ferdig(nil)
        }
    }
}
#endif
