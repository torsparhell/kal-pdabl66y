import Felles
import Photos
import SwiftUI

// Bildeflisa i fullskjerm (Tor 27.12.2026): sveip mellom bildene, album som rutenett og selfie.
// Galleriet kjenner bare «Gallerikilde»; en ny bildekilde legges inn i `VeggFlis.gallerikilde`.

/// Ett bilde i galleriet. `hent` får ønsket lengste side i punkter.
struct Galleribilde: Identifiable {
    let id: String
    let hent: (CGFloat) async -> UIImage?
}

@MainActor
protocol Gallerikilde {
    /// Nyeste først
    func bilder() async -> [Galleribilde]
    /// Hvorfor det ikke er noe å vise
    func hvorforTomt() async -> String
    /// Lagrer en selfie. `melding` sier fra når den ikke kom inn i kilden.
    func lagre(_ foto: Data) async throws -> (bilde: Galleribilde, melding: String?)
}

extension VeggFlis {
    /// Her velges kilden til flisa
    @MainActor var gallerikilde: any Gallerikilde {
        if fraGoogle { return GoogleKilde() }
        if fraTelefon { return TelefonKilde() }
        return AlbumKilde(album: album ?? "")
    }
}

/// Bildene Tor eller Elisabeth har valgt i Google Foto, lagret på iPaden.
struct GoogleKilde: Gallerikilde {
    func bilder() async -> [Galleribilde] { GoogleFoto.bilder().reversed().map(Self.galleribilde) }

    func hvorforTomt() async -> String { "Velg bilder i Google Foto i flisas innstillinger." }

    /// Google lar ikke appen legge til i utvalget: selfien lagres i Bilder og som fil her
    func lagre(_ foto: Data) async throws -> (bilde: Galleribilde, melding: String?) {
        let fil = try GoogleFoto.leggTil(foto)
        _ = try await skrivBilde(foto, favoritt: false, samling: nil)
        return (Self.galleribilde(fil), "Selfien er lagret i Bilder på iPaden, ikke i Google Foto.")
    }

    private static func galleribilde(_ fil: URL) -> Galleribilde {
        Galleribilde(id: fil.lastPathComponent, hent: { side in await VeggBilde.fil(fil).last(side: side) })
    }
}

/// Albumet som er valgt på telefonen («Album til veggen»).
struct TelefonKilde: Gallerikilde {
    func bilder() async -> [Galleribilde] {
        // Det som alt er hentet, vises med en gang; er det tomt, ventes det på hentingen
        if TelefonBilder.bilder().isEmpty { await TelefonBilder.shared.oppdater() }
        return TelefonBilder.bilder().reversed().map(Self.galleribilde)
    }

    func hvorforTomt() async -> String {
        TelefonBilder.shared.feil ?? "Velg «Album til veggen» i Innstillinger i Hjem på telefonen."
    }

    /// Selfien sendes ikke til telefonen: den lagres i Bilder og som fil her
    func lagre(_ foto: Data) async throws -> (bilde: Galleribilde, melding: String?) {
        let fil = try TelefonBilder.leggTil(foto)
        _ = try await skrivBilde(foto, favoritt: false, samling: nil)
        return (Self.galleribilde(fil), "Selfien er lagret i Bilder på iPaden, ikke på telefonen.")
    }

    private static func galleribilde(_ fil: URL) -> Galleribilde {
        Galleribilde(id: fil.lastPathComponent, hent: { side in await VeggBilde.fil(fil).last(side: side) })
    }
}

/// Albumet flisa viser i Bilder på iPaden. Tomt = Favoritter.
struct AlbumKilde: Gallerikilde {
    let album: String

    func bilder() async -> [Galleribilde] {
        var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .readWrite) }
        guard status == .authorized || status == .limited else { return [] }
        return Album.bilder(album).reversed().map(Self.galleribilde)
    }

    func hvorforTomt() async -> String {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return "Gi Hjemme tilgang til Bilder i iPadens Innstillinger." }
        return Album.hvorforTomt(album, status: status)
    }

    func lagre(_ foto: Data) async throws -> (bilde: Galleribilde, melding: String?) {
        let samling = album.isEmpty ? nil : Album.samling(album)
        // Delte og synkroniserte album tar ikke imot nye bilder
        let iAlbum = samling?.canPerform(.addContent) ?? false
        let favoritt = album.isEmpty
        let id = try await skrivBilde(foto, favoritt: favoritt, samling: iAlbum ? samling : nil)
        let melding = favoritt || iAlbum ? nil : "Selfien er lagret i Bilder, men dette albumet kan ikke få nye bilder."
        if let asset = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject {
            return (Self.galleribilde(asset), melding)
        }
        // Med tilgang til bare utvalgte bilder kan det nye bildet ikke hentes fram igjen: vis det vi har
        let bilde = UIImage(data: foto)
        return (Galleribilde(id: UUID().uuidString, hent: { _ in bilde }), melding)
    }

    private static func galleribilde(_ b: PHAsset) -> Galleribilde {
        Galleribilde(id: b.localIdentifier, hent: { side in await Album.last(b, side: side) })
    }
}

/// Utenfor hovedtråden: Bilder kjører endringsblokka på sin egen kø
private func skrivBilde(_ foto: Data, favoritt: Bool, samling: PHAssetCollection?) async throws -> String {
    let ny = NyttBilde()
    try await PHPhotoLibrary.shared().performChanges {
        let lag = PHAssetCreationRequest.forAsset()
        lag.addResource(with: .photo, data: foto, options: nil)
        lag.isFavorite = favoritt
        guard let plass = lag.placeholderForCreatedAsset else { return }
        ny.id = plass.localIdentifier
        if let samling { PHAssetCollectionChangeRequest(for: samling)?.addAssets([plass] as NSArray) }
    }
    return ny.id
}

/// Bærer id-en ut av endringsblokka til Bilder
private final class NyttBilde: @unchecked Sendable {
    var id = ""
}

struct BildeGalleri<Knapper: View>: View {
    let flis: VeggFlis
    /// Lås, Lukk eller Lås opp, til høyre i samme linje
    @ViewBuilder var knapper: Knapper
    @State private var bilder: [Galleribilde]?
    @State private var valgt: String?
    @State private var album = false
    @State private var selfie = false
    @State private var tomt = ""
    @State private var melding: String?
    @ObservedObject private var telefon = TelefonBilder.shared

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                if !selfie {
                    Button { album.toggle() } label: {
                        KnappEtikett(tekst: album ? "Ett bilde" : "Album", symbol: album ? "photo" : "square.grid.3x3")
                    }
                    Button { melding = nil; selfie = true } label: { KnappEtikett(tekst: "Selfie", symbol: "camera") }
                }
                Spacer(minLength: 0)
                knapper
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            if let melding {
                Text(melding).font(.callout).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
            }
            ZStack {
                Color.black
                if selfie {
                    SelfieKamera { foto in
                        selfie = false
                        if let foto { Task { await lagre(foto) } }
                    }
                } else if let bilder, !bilder.isEmpty {
                    if album { rutenett(bilder) } else { sveip(bilder) }
                } else if bilder != nil {
                    Text(tomt).font(.title3).foregroundStyle(.white).multilineTextAlignment(.center).padding()
                } else {
                    ProgressView().tint(.white)
                }
            }
            .clipShape(.rect(cornerRadius: 28))
        }
        .task(id: "\(flis.bildeNøkkel)|\(flis.fraTelefon ? telefon.utgave : 0)") { await last() }
        // Nye bilder fra telefonen kommer med mens galleriet står framme
        .task(id: flis.fraTelefon) {
            while flis.fraTelefon && !Task.isCancelled {
                await telefon.oppdater(eldreEnn: 60)
                try? await Task.sleep(for: .seconds(300))
            }
        }
        // Bildene går videre av seg selv som på veggen; et sveip starter ventetiden på nytt
        .task(id: "\(valgt ?? "")|\(album)|\(selfie)") { await videre() }
    }

    private func sveip(_ bilder: [Galleribilde]) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(bilder) { b in
                    GalleriRute(bilde: b, side: 2000, fyll: false)
                        .containerRelativeFrame([.horizontal, .vertical])
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $valgt)
        .scrollIndicators(.hidden)
    }

    private func rutenett(_ bilder: [Galleribilde]) -> some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: 3)], spacing: 3) {
                ForEach(bilder) { b in
                    Button { valgt = b.id; album = false } label: {
                        GalleriRute(bilde: b, side: 400, fyll: true).aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Vis bildet")
                }
            }
        }
        .refreshable { await last() }
    }

    private func last() async {
        let kilde = flis.gallerikilde
        let liste = await kilde.bilder()
        if liste.isEmpty { tomt = await kilde.hvorforTomt() }
        bilder = liste
        // Det som står på flisa, også i fullskjerm
        let vist = BildeForrad.vist(flis.bildeNøkkel)?.id
        valgt = (liste.first { $0.id == vist } ?? ((flis.tilfeldig ?? true) ? liste.randomElement() : liste.first))?.id
    }

    private func videre() async {
        guard !album, !selfie else { return }
        let sekunder = max(10, flis.sekunder ?? 20), vist = BildeForrad.vist(flis.bildeNøkkel)
        if let valgt, valgt != vist?.id { BildeForrad.noter(flis.bildeNøkkel, valgt) }
        try? await Task.sleep(for: .seconds(vist?.id == valgt ? max(1, vist?.igjen(sekunder: sekunder, nå: .now) ?? 0) : Double(sekunder)))
        guard !Task.isCancelled, let bilder, bilder.count > 1 else { return }
        let i = bilder.firstIndex { $0.id == valgt } ?? 0
        var neste = (i + 1) % bilder.count
        if flis.tilfeldig ?? true { neste = (i + Int.random(in: 1..<bilder.count)) % bilder.count }
        withAnimation(.easeInOut) { valgt = bilder[neste].id }
    }

    private func lagre(_ foto: Data) async {
        do {
            let ny = try await flis.gallerikilde.lagre(foto)
            bilder = [ny.bilde] + (bilder ?? [])
            melding = ny.melding
            album = false
            valgt = ny.bilde.id
        } catch {
            melding = "Fikk ikke lagret selfien: \(error.localizedDescription)"
            Feillogg.logg("vegg.selfie", "\(error)")
        }
    }
}

private struct GalleriRute: View {
    let bilde: Galleribilde
    let side: CGFloat
    let fyll: Bool
    @State private var ferdig: UIImage?
    @State private var feilet = false

    var body: some View {
        Color.clear
            .overlay {
                if let ferdig {
                    Image(uiImage: ferdig).resizable().aspectRatio(contentMode: fyll ? .fill : .fit)
                } else if feilet {
                    Image(systemName: "exclamationmark.icloud").font(.title).foregroundStyle(.white)
                } else {
                    ProgressView().tint(.white)
                }
            }
            .clipped()
            .contentShape(.rect)
            .task(id: bilde.id) {
                ferdig = await bilde.hent(side)
                feilet = ferdig == nil
            }
            // Lista husker rutene, men bildene slippes når de er ute av syne: ellers fylte et kvarter med bytter minnet
            .onDisappear { ferdig = nil }
    }
}
