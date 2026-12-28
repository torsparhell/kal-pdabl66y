import Felles
import Photos
import SwiftUI

/// Bilde-flisa: bilder fra et album i Bilder-appen på iPaden (tomt valg = Favoritter), fra Google Foto
/// eller fra telefonen (TelefonBilder), i loop.
enum Album {
    static func alle() -> [PHAssetCollection] {
        var ut: [PHAssetCollection] = []
        PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
            .enumerateObjects { a, _, _ in ut.append(a) }
        return ut.sorted { ($0.localizedTitle ?? "") < ($1.localizedTitle ?? "") }
    }

    /// Album-id-ene er ulike på hver enhet. Mellom iPaden og iPhone Duo sendes derfor navnet, som «navn:Ferie».
    static let navnMerke = "navn:"
    static var harTilgang: Bool { [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .readWrite)) }

    static func samling(_ id: String) -> PHAssetCollection? {
        if id.hasPrefix(navnMerke) { return alle().first { $0.localizedTitle == String(id.dropFirst(navnMerke.count)) } }
        return PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [id], options: nil).firstObject
    }

    /// Albumet slik det sendes til den andre skjermen
    static func delt(_ id: String) -> String {
        guard !id.isEmpty, !id.hasPrefix(navnMerke), harTilgang, let navn = samling(id)?.localizedTitle else { return id }
        return navnMerke + navn
    }

    static func bilder(_ id: String) -> [PHAsset] {
        let samling: PHAssetCollection? = id.isEmpty
            ? PHAssetCollection.fetchAssetCollections(with: .smartAlbum, subtype: .smartAlbumFavorites, options: nil).firstObject
            : samling(id)
        guard let samling else { return [] }
        let valg = PHFetchOptions()
        valg.predicate = NSPredicate(format: "mediaType == %d", PHAssetMediaType.image.rawValue)
        valg.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        var ut: [PHAsset] = []
        PHAsset.fetchAssets(in: samling, options: valg).enumerateObjects { b, _, _ in ut.append(b) }
        return ut
    }

    /// Hvorfor flisa er tom. Loggen får bare antall, aldri noe fra bildene.
    static func hvorforTomt(_ id: String, status: PHAuthorizationStatus) -> String {
        let alt = PHAsset.fetchAssets(with: .image, options: nil).count
        // Flisa spør hvert minutt: logg bare når noe er endret (feiljakt 2026-12-27-hjem-bildeflis-logg)
        let tilstand = "Tom flis: tilgang \(status == .limited ? "utvalgte" : "full"), \(id.isEmpty ? "Favoritter" : "album"), \(alt) bilder synlige"
        if tilstand != UserDefaults.standard.string(forKey: "vegg.bilder.logget") {
            UserDefaults.standard.set(tilstand, forKey: "vegg.bilder.logget")
            Feillogg.logg("vegg.bilder", tilstand)
        }
        if status == .limited {
            return "Hjemme får bare se utvalgte bilder. Gi full tilgang i iPadens Innstillinger, under Hjemme og Bilder."
        }
        if alt == 0 { return "Det ligger ingen bilder på denne iPaden. Slå på iCloud-bilder i iPadens Innstillinger." }
        if id.isEmpty {
            return "Ingen favoritter på denne iPaden (\(alt) bilder totalt). Merk bilder med hjertet, eller hold på flisa og velg et album."
        }
        return "Albumet er tomt. Hold på flisa og velg et annet."
    }

    /// Ett ferdig bilde (ikke den uskarpe forhåndsvisningen). Henter fra iCloud ved behov.
    static func last(_ b: PHAsset, side: CGFloat) async -> UIImage? {
        await withCheckedContinuation { c in
            let valg = PHImageRequestOptions()
            valg.deliveryMode = .highQualityFormat
            valg.isNetworkAccessAllowed = true
            // Nøyaktig målet: ellers kan det komme større enn bedt om, og et panorama fylte minnet på iPaden
            valg.resizeMode = .exact
            PHImageManager.default().requestImage(for: b, targetSize: CGSize(width: side, height: side),
                                                  contentMode: .aspectFit, options: valg) { bilde, _ in
                c.resume(returning: bilde)
            }
        }
    }
}

/// Ett bilde fra flisas kilde, uansett hvor det ligger.
enum VeggBilde: Hashable {
    case ipad(PHAsset)
    case fil(URL)

    func last(side: CGFloat) async -> UIImage? {
        switch self {
        case .ipad(let b): await Album.last(b, side: side)
        // Filene fra Google er alt skalert ned (høyst 2048 × 1536). Små ruter får små bilder, ellers går minnet fullt.
        case .fil(let url):
            await Task.detached { () -> UIImage? in
                guard let hel = UIImage(contentsOfFile: url.path) else { return nil }
                let lengst = max(hel.size.width * hel.scale, hel.size.height * hel.scale)
                guard lengst > side else { return hel.preparingForDisplay() }
                let k = side / lengst
                return hel.preparingThumbnail(of: CGSize(width: hel.size.width * hel.scale * k, height: hel.size.height * hel.scale * k))
            }.value
        }
    }
}

extension VeggFlis {
    var fraGoogle: Bool { kilde == "google" }
    var fraTelefon: Bool { kilde == "telefon" }
    /// Bare da trengs tilgang til Bilder
    var fraIpad: Bool { !fraGoogle && !fraTelefon }
    var bildeNøkkel: String { fraGoogle ? "google" : fraTelefon ? "telefon" : album ?? "" }

    /// Alle bildene i flisas kilde, i fast rekkefølge (også til fullskjermgalleriet).
    @MainActor
    func bilder() -> [VeggBilde] {
        if fraGoogle { return GoogleFoto.bilder().map(VeggBilde.fil) }
        if fraTelefon { return TelefonBilder.bilder().map(VeggBilde.fil) }
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return [] }
        return Album.bilder(album ?? "").map(VeggBilde.ipad)
    }
}

/// Ett bilde ligger klart per bildeflis, så «Borte» ikke venter når den kommer fram (Tor 27.12.2026)
@MainActor
enum BildeForrad {
    static var siste: [String: UIImage] = [:]
    /// Lengste side: så stor som skjermen på iPaden (2160 × 1620)
    static let side: CGFloat = 2160
    static func hent(_ fliser: [VeggFlis]) async {
        for f in fliser {
            // Spør aldri om tilgang her; det gjør flisa selv
            guard !f.fraIpad || PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized,
                  siste[f.bildeNøkkel] == nil else { continue }
            let liste = f.bilder()
            guard let b = (f.tilfeldig ?? true) ? liste.randomElement() : liste.first else { continue }
            siste[f.bildeNøkkel] = await b.last(side: Self.side)
        }
    }
}

struct BilderInnhold: View {
    let flis: VeggFlis
    @State private var bilde: UIImage?
    @State private var melding: String?
    @State private var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @ObservedObject private var google = GoogleFoto.shared
    @ObservedObject private var telefon = TelefonBilder.shared

    var body: some View {
        GeometryReader { g in
            ZStack {
                (flis.full ? Color.black : Color(.secondarySystemGroupedBackground))
                if let bilde = bilde ?? BildeForrad.siste[flis.bildeNøkkel] {
                    Image(uiImage: bilde).resizable()
                        .aspectRatio(contentMode: flis.full ? .fit : .fill)
                        .frame(width: g.size.width, height: g.size.height)
                        .id(bilde)
                        .transition(.opacity)
                } else if let melding {
                    Text(melding).font(.title3).foregroundStyle(.secondary).multilineTextAlignment(.center).padding()
                }
            }
            .clipShape(.rect(cornerRadius: 28))
        }
        .task(id: omstart) { await loop() }
        // Nye bilder fra telefonen hentes hvert femte minutt
        .task(id: flis.fraTelefon) {
            while flis.fraTelefon && !Task.isCancelled {
                await telefon.oppdater(eldreEnn: 60)
                try? await Task.sleep(for: .seconds(300))
            }
        }
    }

    /// Bildeløkka starter på nytt når noe av dette endres
    private var omstart: String {
        var deler = [flis.bildeNøkkel, "\(flis.sekunder ?? 20)", "\(flis.tilfeldig ?? true)", "\(status.rawValue)", "\(google.utgave)"]
        if flis.fraGoogle { deler.append(google.feil ?? "") }
        if flis.fraTelefon { deler += ["\(telefon.utgave)", telefon.feil ?? ""] }
        return deler.joined(separator: "|")
    }

    private func loop() async {
        if flis.fraIpad {
            if status == .notDetermined { status = await PHPhotoLibrary.requestAuthorization(for: .readWrite); return }
            guard status == .authorized || status == .limited else {
                bilde = nil
                melding = "Gi Hjemme tilgang til Bilder i iPadens Innstillinger."
                return
            }
        }
        while !Task.isCancelled {
            var liste = flis.bilder()
            if flis.tilfeldig ?? true { liste.shuffle() }
            if liste.isEmpty {
                bilde = nil
                BildeForrad.siste[flis.bildeNøkkel] = nil
                if flis.fraGoogle {
                    melding = google.feil ?? "Ingen bilder fra Google Foto ennå. Hold på flisa, trykk blyanten og velg bilder."
                } else if flis.fraTelefon {
                    melding = telefon.feil ?? "Ingen bilder fra telefonen ennå. Velg «Album til veggen» i Innstillinger i Hjem på telefonen."
                } else {
                    melding = Album.hvorforTomt(flis.album ?? "", status: status)
                }
                try? await Task.sleep(for: .seconds(60))
                continue
            }
            melding = nil
            var vist = 0
            for b in liste {
                guard !Task.isCancelled else { return }
                guard let ny = await b.last(side: BildeForrad.side) else { continue }
                guard !Task.isCancelled else { return }
                vist += 1
                BildeForrad.siste[flis.bildeNøkkel] = ny
                withAnimation(.easeInOut(duration: 1)) { bilde = ny }
                try? await Task.sleep(for: .seconds(flis.sekunder ?? 20))
            }
            // Ingen av bildene kunne hentes: ikke spinn
            // Heller ikke når et bilde alt står framme og nettet er borte: da gikk løkka rundt uten pause
            if vist == 0 { try? await Task.sleep(for: .seconds(60)) }
        }
    }
}

struct BilderValg: View {
    @Binding var kilde: String
    @Binding var album: String
    @Binding var sekunder: Int
    @Binding var tilfeldig: Bool
    @State private var albumene: [PHAssetCollection] = []

    var body: some View {
        // Feilen står øverst, der valget tas
        if kilde == "google" { GoogleFotoFeil() }
        if kilde == "telefon" { TelefonFeil() }
        Section("Bilder") {
            Picker("Kilde", selection: $kilde) {
                Text("Bilder på iPaden").tag("ipad")
                Text("Google Foto").tag("google")
                Text("Telefonen").tag("telefon")
            }
            if kilde != "google" && kilde != "telefon" {
                Picker("Album", selection: $album) {
                    Text("Favoritter").tag("")
                    ForEach(albumene, id: \.localIdentifier) { Text($0.localizedTitle ?? "Uten navn").tag($0.localIdentifier) }
                }
            }
            Picker("Hvert bilde vises", selection: $sekunder) {
                Text("10 sekunder").tag(10)
                Text("20 sekunder").tag(20)
                Text("1 minutt").tag(60)
                Text("5 minutter").tag(300)
                Text("1 time").tag(3600)
            }
            Toggle("Tilfeldig rekkefølge", isOn: $tilfeldig)
        }
        .task {
            albumene = Album.alle()
            // Valgt på den andre skjermen: finn albumet med samme navn her
            if album.hasPrefix(Album.navnMerke), let a = Album.samling(album) { album = a.localIdentifier }
        }
        if kilde == "google" { GoogleFotoValg() }
        if kilde == "telefon" { TelefonValg() }
    }
}
