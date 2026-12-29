import Felles
import Photos
import SwiftUI
import Vision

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

    /// Hjerte på et bilde i biblioteket, som i Bilder
    nonisolated static func favoritt(_ id: String, _ på: Bool) async -> Bool {
        let b = PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil)
        guard b.firstObject != nil else { return false }
        return (try? await PHPhotoLibrary.shared().performChanges { b.enumerateObjects { a, _, _ in PHAssetChangeRequest(for: a).isFavorite = på } }) != nil
    }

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

    /// Det samme etter omstart
    var id: String {
        switch self {
        case .ipad(let b): b.localIdentifier
        case .fil(let url): url.lastPathComponent
        }
    }
    /// Et bilde som er beskåret eller endret, får nytt utsnitt
    var motivId: String {
        switch self {
        case .ipad(let b): "\(b.localIdentifier) \(Int(b.modificationDate?.timeIntervalSince1970 ?? 0))"
        case .fil(let url): url.lastPathComponent
        }
    }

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

/// Det bildeflisene viser. Deles av alle flisene med samme kilde, og huskes når appen starter på nytt (Tor 28.12.2026):
/// et bilde som skal stå i en time, står i en time, også når han bytter app eller veggen tegnes på nytt.
@MainActor
enum BildeForrad {
    /// Et bilde som er lest inn, og det viktigste i det. Det ligger klart, så «Borte» ikke venter når den kommer fram (27.12.2026).
    struct Klar { let id: String; let bilde: UIImage; let motiv: Bildemotiv }
    static var siste: [String: Klar] = [:]
    /// Lengste side: så stor som skjermen på iPaden (2160 × 1620)
    static let side: CGFloat = 2160
    /// Bildene som ikke er vist i denne runden, så ingen kommer to ganger før alle er vist. `gjelder`: utvalget de er trukket fra.
    private static var poser: [String: (gjelder: String, ider: [String])] = [:]

    private static func plass(_ nøkkel: String) -> String { "vegg.bilder.vist." + nøkkel }
    static func vist(_ nøkkel: String) -> BildeVist? {
        UserDefaults.standard.data(forKey: plass(nøkkel)).flatMap { try? JSONDecoder().decode(BildeVist.self, from: $0) }
    }
    /// Et nytt bilde er framme. Tiden regnes fra nå.
    static func noter(_ nøkkel: String, _ id: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(BildeVist(id: id, byttet: .now)), forKey: plass(nøkkel))
    }

    /// Neste bilde i runden. nil: runden er ferdig.
    static func trekk(_ nøkkel: String, gjelder: String) -> String? {
        guard var p = poser[nøkkel], p.gjelder == gjelder, !p.ider.isEmpty else { return nil }
        let id = p.ider.removeFirst()
        poser[nøkkel] = p
        return id
    }
    static func nyRunde(_ nøkkel: String, gjelder: String, _ ider: [String], tilfeldig: Bool) {
        if let p = poser[nøkkel], p.gjelder == gjelder, !p.ider.isEmpty { return }
        let nå = vist(nøkkel)?.id
        poser[nøkkel] = (gjelder, BildeVist.neste(ider, etter: nå, tilfeldig: tilfeldig).filter { ider.count == 1 || $0 != nå })
    }

    static func last(_ b: VeggBilde) async -> Klar? {
        guard let bilde = await b.last(side: side) else { return nil }
        return Klar(id: b.id, bilde: bilde, motiv: await Motivfinner.shared.finn(b.motivId, bilde))
    }

    static func hent(_ fliser: [VeggFlis]) async {
        for f in fliser {
            // Spør aldri om tilgang her; det gjør flisa selv
            guard !f.fraIpad || PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized,
                  siste[f.bildeNøkkel] == nil else { continue }
            let liste = f.bilder(), nå = vist(f.bildeNøkkel)
            guard let b = liste.first(where: { $0.id == nå?.id }) ?? ((f.tilfeldig ?? true) ? liste.randomElement() : liste.first),
                  let klar = await last(b), siste[f.bildeNøkkel] == nil else { continue }
            siste[f.bildeNøkkel] = klar
            if vist(f.bildeNøkkel) == nå, klar.id != nå?.id { noter(f.bildeNøkkel, klar.id) }
        }
    }
}

/// Finner det viktigste i et bilde, på enheten: folk (også de som er snudd bort), katt og hund, ellers det øyet ser på først.
/// Regnes ut én gang per bilde, ett om gangen og i liten størrelse, så iPad 9 (3 GB) har plass. Bare rutene lagres.
actor Motivfinner {
    static let shared = Motivfinner()
    /// Nytt navn når det letes etter noe nytt, så alle bildene regnes ut igjen
    private static let fil = URL.applicationSupportDirectory.appending(path: "bildemotiv2.json")
    private var minne: [String: Bildemotiv]?
    private var skriver = false
    private var logget = false

    /// Leses fra fila første gang, også når det bare spørres (29.12.2026: etter omstart ble kjente bilder klippet på midten)
    private func alle() -> [String: Bildemotiv] {
        if let minne { return minne }
        let lest = (try? Data(contentsOf: Self.fil)).flatMap { try? JSONDecoder().decode([String: Bildemotiv].self, from: $0) } ?? [:]
        minne = lest
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: "bildemotiv.json"))
        return lest
    }

    func finn(_ id: String, _ bilde: UIImage) -> Bildemotiv {
        if let m = alle()[id] { return m }
        do {
            let m = try Self.les(bilde)
            var ny = alle()
            if ny.count > 4000 { for n in Array(ny.keys.prefix(1000)) { ny[n] = nil } }
            ny[id] = m
            minne = ny
            skrivSnart()
            return m
        } catch {
            // Bildet midtstilles som før, og prøves igjen neste gang
            if !logget { logget = true; Feillogg.logg("vegg.bilder.motiv", "\(error)") }
            return .ingen
        }
    }

    /// Flere bilder på rad skrives samlet, og det siste blir alltid med
    private func skrivSnart() {
        guard !skriver else { return }
        skriver = true
        Task {
            try? await Task.sleep(for: .seconds(3))
            skriver = false
            try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
            try? JSONEncoder().encode(alle()).write(to: Self.fil, options: .atomic)
        }
    }

    /// Det som alt er regnet ut
    func kjent(_ id: String) -> Bildemotiv? { alle()[id] }

    static func les(_ bilde: UIImage) throws -> Bildemotiv {
        try autoreleasepool {
            let piksler = max(bilde.size.width, bilde.size.height) * bilde.scale, k = bilde.scale * 1024 / max(1, piksler)
            let lite = piksler > 1024 ? bilde.preparingThumbnail(of: CGSize(width: bilde.size.width * k, height: bilde.size.height * k)) ?? bilde : bilde
            guard let cg = lite.cgImage else { return .ingen }
            let leser = VNImageRequestHandler(cgImage: cg, orientation: retning(lite.imageOrientation))
            // Vision regner fra nederste venstre hjørne
            func snu(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: 1 - r.maxY, width: r.width, height: r.height) }
            func største(_ r: [CGRect]) -> [CGRect] { Array(r.sorted { $0.width * $0.height > $1.width * $1.height }.prefix(12)) }
            let ansikt = VNDetectFaceRectanglesRequest(), folk = VNDetectHumanRectanglesRequest(), dyr = VNRecognizeAnimalsRequest()
            folk.upperBodyOnly = true
            try leser.perform([ansikt])
            // Ett og ett, så minnet holder. Feiler de to siste, brukes ansiktene.
            try? leser.perform([folk])
            try? leser.perform([dyr])
            func sikre(_ r: [VNDetectedObjectObservation]?) -> [CGRect] { (r ?? []).filter { $0.confidence > 0.5 }.map { snu($0.boundingBox) } }
            let hoder = Bildeutsnitt.hoder(ansikter: sikre(ansikt.results), overkropper: sikre(folk.results)), katter = sikre(dyr.results)
            if !hoder.isEmpty || !katter.isEmpty { return Bildemotiv(ruter: største(hoder + katter), ansikter: !hoder.isEmpty, viktig: true) }
            let blikk = VNGenerateAttentionBasedSaliencyImageRequest()
            try leser.perform([blikk])
            return Bildemotiv(ruter: største((blikk.results?.first?.salientObjects ?? []).map { snu($0.boundingBox) }))
        }
    }

    private static func retning(_ o: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch o {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}

/// Bildet fyller flisa, med det viktigste innenfor. Følger med når flisa skifter form.
struct UtsnittBilde: View {
    let klar: BildeForrad.Klar

    var body: some View {
        GeometryReader { g in
            let r = Bildeutsnitt.ramme(bilde: klar.bilde.size, flis: g.size, motiv: klar.motiv)
            Image(uiImage: klar.bilde).resizable()
                .frame(width: r.width, height: r.height)
                .offset(x: r.minX, y: r.minY)
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
                .clipped()
        }
    }
}

struct BilderInnhold: View {
    let flis: VeggFlis
    @State private var bilde: BildeForrad.Klar?
    @State private var melding: String?
    @State private var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    @ObservedObject private var google = GoogleFoto.shared
    @ObservedObject private var telefon = TelefonBilder.shared

    var body: some View {
        GeometryReader { g in
            ZStack {
                (flis.full ? Color.black : Color(.secondarySystemGroupedBackground))
                if let klar = bilde ?? BildeForrad.siste[flis.bildeNøkkel] {
                    Group {
                        if flis.full { Image(uiImage: klar.bilde).resizable().aspectRatio(contentMode: .fit) } else { UtsnittBilde(klar: klar) }
                    }
                    .frame(width: g.size.width, height: g.size.height)
                    .id(klar.id)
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
        let nøkkel = flis.bildeNøkkel, sekunder = max(1, flis.sekunder ?? 20), gjelder = omstart
        while !Task.isCancelled {
            let liste = flis.bilder()
            if liste.isEmpty {
                bilde = nil
                BildeForrad.siste[nøkkel] = nil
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
            let finnes = Dictionary(liste.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            BildeForrad.nyRunde(nøkkel, gjelder: gjelder, liste.map(\.id), tilfeldig: flis.tilfeldig ?? true)
            // Runden går til alle er vist; så leses albumet på nytt
            while !Task.isCancelled {
                let vist = BildeForrad.vist(nøkkel)
                if let vist, let b = finnes[vist.id], vist.igjen(sekunder: sekunder, nå: .now) > 0, await vis(b, nøkkel) {
                    try? await Task.sleep(for: .seconds(max(0.05, vist.igjen(sekunder: sekunder, nå: .now))))
                    continue
                }
                guard !Task.isCancelled else { return }
                if await !bytt(nøkkel, gjelder: gjelder, finnes, etter: vist) { break }
            }
        }
    }

    private func sett(_ klar: BildeForrad.Klar) {
        guard bilde?.id != klar.id else { return }
        withAnimation(bilde == nil ? nil : .easeInOut(duration: 1)) { bilde = klar }
    }

    /// Bildet som alt gjelder. Er det framme fra før, skjer det ingenting.
    private func vis(_ b: VeggBilde, _ nøkkel: String) async -> Bool {
        if let klar = BildeForrad.siste[nøkkel], klar.id == b.id { sett(klar); return true }
        guard let klar = await BildeForrad.last(b), !Task.isCancelled else { return false }
        BildeForrad.siste[nøkkel] = klar
        sett(klar)
        return true
    }

    /// Neste bilde i runden som lar seg hente. false: ingen igjen.
    private func bytt(_ nøkkel: String, gjelder: String, _ finnes: [String: VeggBilde], etter vist: BildeVist?) async -> Bool {
        var prøvd = false
        while !Task.isCancelled, let id = BildeForrad.trekk(nøkkel, gjelder: gjelder) {
            prøvd = true
            guard let b = finnes[id], let klar = await BildeForrad.last(b) else { continue }
            guard !Task.isCancelled else { return false }
            // En annen flis med samme kilde byttet imens: da gjelder det bildet
            guard BildeForrad.vist(nøkkel) == vist else { return true }
            BildeForrad.siste[nøkkel] = klar
            BildeForrad.noter(nøkkel, id)
            sett(klar)
            return true
        }
        // Ingen av bildene kunne hentes (nettet er borte): ikke spinn
        if prøvd { try? await Task.sleep(for: .seconds(60)) }
        return false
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
