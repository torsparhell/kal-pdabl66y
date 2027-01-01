import Felles
import SwiftUI
import UniformTypeIdentifiers
#if os(iOS)
import Photos
#endif

/// Bildet bildemodellen laget, i samtalen, med «Del», «Lagre» og «Ny».
struct Bildesvar: View {
    let ramme: Ramme
    let id: String
    /// Laget i inkognito: bare i minnet, uten «Del» og «Lagre»
    let privat: Bool
    /// nil når det ikke kan bestilles et nytt nå
    let ny: (() -> Void)?
    @State private var bilde: PlattformBilde?
    @State private var feilet = false
    #if os(macOS)
    @State private var lagrer: Bildefil?
    #endif
    /// Holder bildet klart når raden tegnes på nytt, så høyden ikke endrer seg mens han ruller
    private static let kort: NSCache<NSString, PlattformBilde> = { let c = NSCache<NSString, PlattformBilde>(); c.countLimit = 12; return c }()
    init(ramme: Ramme, id: String, privat: Bool, ny: (() -> Void)?) { self.ramme = ramme; self.id = id; self.privat = privat; self.ny = ny }
    private var motor: Motor { ramme.motor }
    private var fil: URL { motor.lager.bildefil(id) }
    private var vises: PlattformBilde? { bilde ?? (privat ? motor.inkbilder[id].flatMap { PlattformBilde(data: $0) } : Self.kort.object(forKey: id as NSString)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let b = vises {
                Image(plattform: b).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .accessibilityLabel("Bildet modellen laget")
                HStack(spacing: 8) {
                    if !privat {
                        ShareLink(item: fil) { KnappEtikett(tekst: "Del", symbol: "square.and.arrow.up", hoyde: 28).font(.subheadline) }
                            .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        Liten("Lagre", "square.and.arrow.down", lagre)
                    }
                    if let ny { Liten("Ny", "arrow.clockwise", ny) }
                }
            } else {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.background.secondary).aspectRatio(1, contentMode: .fit)
                    .overlay {
                        if !motor.koblet { Text("Bildet hentes når PC-en svarer").font(.subheadline).foregroundStyle(.secondary) }
                        else if feilet { Liten("Hent bildet", "arrow.clockwise") { Task { await hent() } } }
                        else { Ring(framdrift: nil).frame(width: 22, height: 22) }
                    }
            }
        }
        .frame(maxWidth: 420, alignment: .leading)
        .task(id: "\(id)/\(motor.koblet)") { await hent() }
        #if os(macOS)
        .fileExporter(isPresented: Binding(get: { lagrer != nil }, set: { if !$0 { lagrer = nil } }), document: lagrer, contentType: .png, defaultFilename: "Bilde") { r in
            if case .success = r { ramme.boble = Boble(tekst: "Bildet er lagret") }
        }
        #endif
    }

    private func hent() async {
        if vises != nil { return }
        feilet = false
        if privat {
            guard motor.koblet, let t = motor.tjeneste, let d = try? await t.bilde(id), let b = PlattformBilde(data: d) else { feilet = motor.koblet && !Task.isCancelled; return }
            motor.inkbilder[id] = d
            bilde = b
            return
        }
        let f = fil
        var d = await Task.detached { try? Data(contentsOf: f) }.value
        if d == nil {
            guard motor.koblet, let t = motor.tjeneste else { return }
            d = try? await t.bilde(id)
            if let d, PlattformBilde(data: d) != nil { try? d.write(to: f, options: .atomic) }
        }
        guard let d, let b = PlattformBilde(data: d) else { feilet = !Task.isCancelled; return }
        Self.kort.setObject(b, forKey: id as NSString)
        bilde = b
    }

    private func lagre() {
        #if os(iOS)
        let f = fil
        Task {
            do {
                try await Bildefil.iBilder(f)
                ramme.boble = Boble(tekst: "Lagret i Bilder")
            } catch { ramme.boble = Boble(tekst: "Fikk ikke lagre i Bilder. Sjekk tilgangen i Innstillinger.") }
        }
        #else
        lagrer = (try? Data(contentsOf: fil)).map(Bildefil.init(data:))
        #endif
    }
}

#if os(iOS)
private enum Bildefil {
    /// Utenfor hovedtråden: Bilder kaller blokken på sin egen kø
    nonisolated static func iBilder(_ f: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges { @Sendable in PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: f) }
    }
}
#else
private struct Bildefil: FileDocument {
    static var readableContentTypes: [UTType] { [.png] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
#endif
