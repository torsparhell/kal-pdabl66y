#if os(iOS)
import QuickLook
import SwiftUI
import UIKit

// Markering i PDF (Tor sa ja 20.12.2026). Dokumentene åpnes i Apples egen forhåndsvisning som før, men nå med
// Apples markeringsverktøy (pennen øverst): marker, understrek og skriv i PDF-er og bilder. Endringen lagres i fila
// på telefonen med en gang og lastes opp til dokumentlageret, så den er med neste gang dokumentet hentes.
// Mac: Kvikkvisning som før (markering der er ikke bygget ennå).
@MainActor
enum Markering {
    /// Om dokumentet kan markeres (PDF og bilder)
    static func kanMarkere(_ dok: Dokument, fil: URL) -> Bool {
        let ext = fil.pathExtension.lowercased()
        return dok.sti != nil && (ext == "pdf" || ["jpg", "jpeg", "png", "heic"].contains(ext))
    }

    /// Åpner fila i forhåndsvisningen med markeringsverktøyet
    static func vis(_ fil: URL, dok: Dokument, store: Store) {
        let ql = QLPreviewController()
        let kilde = Kilde(fil: fil, dok: dok, store: store, kanMarkere: kanMarkere(dok, fil: fil))
        ql.dataSource = kilde
        ql.delegate = kilde
        objc_setAssociatedObject(ql, &Kilde.nokkel, kilde, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        guard let topp = toppKontroller() else { return }
        topp.present(ql, animated: true)
    }

    private static func toppKontroller() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive } ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var vc = scene?.keyWindow?.rootViewController
        while let p = vc?.presentedViewController { vc = p }
        return vc
    }

    final class Kilde: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate {
        nonisolated(unsafe) static var nokkel: UInt8 = 0
        let fil: URL
        let dok: Dokument
        let store: Store
        let kanMarkere: Bool
        init(fil: URL, dok: Dokument, store: Store, kanMarkere: Bool) {
            self.fil = fil; self.dok = dok; self.store = store; self.kanMarkere = kanMarkere
        }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem { fil as NSURL }
        func previewController(_ controller: QLPreviewController, editingModeFor previewItem: QLPreviewItem) -> QLPreviewItemEditingMode {
            kanMarkere ? .updateContents : .disabled
        }
        /// Markeringen er skrevet inn i fila: last den opp til dokumentlageret (samme sti)
        func previewController(_ controller: QLPreviewController, didUpdateContentsOf previewItem: QLPreviewItem) {
            let fil = fil, dok = dok, store = store
            Task { @MainActor in
                do { try await store.lagreMarkering(fil: fil, dok: dok) }
                catch {
                    Feilbanner.shared.vis(tjeneste: "Fikk ikke lagret markeringen i «\(dok.filnavn)» i dokumentlageret", feil: error,
                                          sted: "Markering") { Task { try? await store.lagreMarkering(fil: fil, dok: dok) } }
                }
            }
        }
    }
}

extension Store {
    /// Laster opp den markerte fila over originalen i dokumentlageret (samme sti), så markeringen følger dokumentet
    func lagreMarkering(fil: URL, dok: Dokument) async throws {
        guard let sti = dok.sti else { return }
        let data = try Data(contentsOf: fil)
        let mime = dok.mime ?? (fil.pathExtension.lowercased() == "pdf" ? "application/pdf" : "application/octet-stream")
        _ = try await API.shared.raw("storage/v1/object/mote/\(sti)", method: "PUT", body: data, contentType: mime, timeout: 300)
    }
}
#endif
