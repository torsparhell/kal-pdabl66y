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
            Task { @MainActor in Kilde.lagre(fil: fil, dok: dok, store: store) }
        }

        /// Prøv igjen viser feilen på nytt hvis den feiler igjen (gk-mote-1-16: før ble den svelget stille med try?)
        @MainActor private static var iGang: [String: Task<Void, Never>] = [:]
        @MainActor static func lagre(fil: URL, dok: Dokument, store: Store) {
            // Én opplasting per dokument om gangen: en ny lagring venter på den som går, og leser fila når det er
            // dens tur – så siste utgave alltid er den som blir liggende (feiljakt 2026-12-22-yt-mote-9)
            let forrige = iGang[dok.id]
            iGang[dok.id] = Task {
                await forrige?.value
                do { try await store.lagreMarkering(fil: fil, dok: dok) }
                catch {
                    Feilbanner.shared.vis(tjeneste: "Fikk ikke lagret markeringen i «\(dok.filnavn)» i dokumentlageret", feil: error,
                                          sted: "Markering") { lagre(fil: fil, dok: dok, store: store) }
                }
            }
        }
    }
}

extension Store {
    /// Laster opp den markerte fila over originalen i dokumentlageret (samme sti), så markeringen følger dokumentet
    /// Første gang et dokument markeres, tas en kopi av originalen (`<sti>.original`), og boblen nederst gir Angre
    /// som legger originalen tilbake (gk-mote-1-16: før ble originalen overskrevet uten kopi og uten Angre).
    func lagreMarkering(fil: URL, dok: Dokument) async throws {
        guard let sti = dok.sti else { return }
        let data = try await Task.detached(priority: .userInitiated) { try Data(contentsOf: fil) }.value   // ikke på hovedtråden
        let mime = dok.mime ?? (fil.pathExtension.lowercased() == "pdf" ? "application/pdf" : "application/octet-stream")
        let kopi = sti + ".original"
        do {
            let b = try JSONSerialization.data(withJSONObject: ["bucketId": "mote", "sourceKey": sti, "destinationKey": kopi])
            _ = try await API.shared.raw("storage/v1/object/copy", body: b, timeout: 120)
        } catch APIError.http(let kode, let svar) where (kode == 400 || kode == 409) && (svar.contains("exists") || svar.contains("Duplicate")) {
            // Kopien finnes fra en tidligere markering – den er originalen, ikke skriv over den
        }
        _ = try await API.shared.raw("storage/v1/object/mote/\(sti)", method: "PUT", body: data, contentType: mime, timeout: 300)
        angre = Angre(tekst: "Markeringen er lagret") { [weak self] in
            Task { await self?.leggTilbakeOriginal(fil: fil, dok: dok) }
        }
    }

    /// Angre: originalen fra kopien legges tilbake både i dokumentlageret og på telefonen
    func leggTilbakeOriginal(fil: URL, dok: Dokument) async {
        guard let sti = dok.sti else { return }
        do {
            let original = try await API.shared.raw("storage/v1/object/mote/\(sti).original", method: "GET", timeout: 300)
            _ = try await API.shared.raw("storage/v1/object/mote/\(sti)", method: "PUT", body: original,
                                         contentType: dok.mime ?? "application/octet-stream", timeout: 300)
            try original.write(to: fil, options: .atomic)
        } catch {
            Feilbanner.shared.vis(tjeneste: "Fikk ikke lagt tilbake originalen av «\(dok.filnavn)»", feil: error, sted: "Markering angre") {
                Task { await self.leggTilbakeOriginal(fil: fil, dok: dok) }
            }
        }
    }
}
#endif
