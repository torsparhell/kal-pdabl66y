import SwiftUI
import UIKit
import VisionKit

/// «Skann dokument» og «Ta bilde» i skrivevinduet (Tor 12.12.2026): Apples egen dokumentskanner og kamera.
/// Skannet blir ÉN PDF med alle sidene; bildet legges ved som bilder fra «Bilder».
enum KameraVedlegg {
    /// Skanneren finnes bare på enheter med kamera
    static var kanSkanne: Bool { VNDocumentCameraViewController.isSupported }
    static var kanTaBilde: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    /// «Skannet dokument 12.12.2026.pdf»; «… 2.pdf» når navnet alt er brukt i e-posten
    static func skannNavn(opptatt: [String], dato: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = "d.M.yyyy"
        let stamme = "Skannet dokument \(f.string(from: dato))"
        var navn = stamme + ".pdf"
        var n = 2
        while opptatt.contains(navn) {
            navn = "\(stamme) \(n).pdf"
            n += 1
        }
        return navn
    }

    /// Alle sidene som én PDF. Sidene lagres som JPEG inni PDF-en, så fila ikke blir unødig stor.
    nonisolated static func pdf(av sider: [UIImage]) -> Data? {
        guard !sider.isEmpty else { return nil }
        let a4 = CGRect(x: 0, y: 0, width: 595, height: 842)
        let renderer = UIGraphicsPDFRenderer(bounds: a4)
        return renderer.pdfData { ctx in
            for side in sider {
                let bilde = side.jpegData(compressionQuality: 0.7).flatMap { UIImage(data: $0) } ?? side
                guard bilde.size.width > 0, bilde.size.height > 0 else { continue }
                // Siden får samme form som arket som ble skannet, med A4-bredde
                let høyde = 595 * bilde.size.height / bilde.size.width
                let rute = CGRect(x: 0, y: 0, width: 595, height: høyde)
                ctx.beginPage(withBounds: rute, pageInfo: [:])
                bilde.draw(in: rute)
            }
        }
    }
}

/// Apples dokumentskanner. `ferdig` får sidene i rekkefølge; tom liste når du avbryter eller skanningen feiler.
struct DokumentSkanner: UIViewControllerRepresentable {
    let ferdig: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(ferdig: ferdig) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let ferdig: ([UIImage]) -> Void
        init(ferdig: @escaping ([UIImage]) -> Void) { self.ferdig = ferdig }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            var sider: [UIImage] = []
            for i in 0..<scan.pageCount { sider.append(scan.imageOfPage(at: i)) }
            ferdig(sider)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
            ferdig([])
        }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            ferdig([])
        }
    }
}

/// Kameraet (ett bilde). `ferdig` får bildet, eller nil når du avbryter.
struct KameraBilde: UIViewControllerRepresentable {
    let ferdig: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(ferdig: ferdig) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let vc = UIImagePickerController()
        vc.sourceType = .camera
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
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
