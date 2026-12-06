import SwiftUI
import UIKit
import QuickLook
import UniformTypeIdentifiers

/// Forhåndsvisning av vedlegg (Quick Look) der bilder kan sveipes ned for å lukkes,
/// som i Bilder og Mail (Tor 6.12.2026). Erstatter SwiftUIs `.quickLookPreview`,
/// som ikke lar seg dra ned.
/// Dra ned virker når bildet ikke er zoomet inn; er det zoomet, ruller du i bildet som før.
/// PDF og andre filer oppfører seg som før (lukkes med Ferdig), så rullingen i dem ikke forstyrres.
extension View {
    func vedleggsvisning(_ url: Binding<URL?>) -> some View {
        background(VedleggsvisningAnker(url: url).frame(width: 0, height: 0).allowsHitTesting(false))
    }
}

private struct VedleggsvisningAnker: UIViewControllerRepresentable {
    @Binding var url: URL?

    func makeCoordinator() -> Koordinator { Koordinator() }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ vc: UIViewController, context: Context) {
        let k = context.coordinator
        let binding = $url
        k.lukket = { binding.wrappedValue = nil }
        if let url {
            guard k.vist == nil, !k.paVei else { return }
            k.paVei = true
            DispatchQueue.main.async { k.vis(url, fra: vc) }
        } else if let vist = k.vist {
            k.vist = nil
            vist.dismiss(animated: true)
        }
    }

    final class Koordinator: NSObject, QLPreviewControllerDataSource, QLPreviewControllerDelegate, UIGestureRecognizerDelegate {
        var lukket: (() -> Void)?
        var vist: QLPreviewController?
        var paVei = false
        private var fil: URL?

        func vis(_ url: URL, fra anker: UIViewController) {
            paVei = false
            guard let rot = anker.view.window?.rootViewController else { lukket?(); return }
            var topp = rot
            while let neste = topp.presentedViewController, !neste.isBeingDismissed { topp = neste }

            fil = url
            let ql = QLPreviewController()
            ql.dataSource = self
            ql.delegate = self
            // Over hele skjermen, men med e-posten under, så den synes mens bildet dras ned
            ql.modalPresentationStyle = .overFullScreen
            vist = ql
            topp.present(ql, animated: true) { [weak self] in
                guard let self, Self.erBilde(url) else { return }
                let dra = UIPanGestureRecognizer(target: self, action: #selector(self.dra(_:)))
                dra.delegate = self
                ql.view.addGestureRecognizer(dra)
            }
        }

        private static func erBilde(_ url: URL) -> Bool {
            UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) ?? false
        }

        private func ferdig() {
            vist = nil
            fil = nil
            lukket?()
        }

        // MARK: Quick Look

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { fil == nil ? 0 : 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            (fil ?? URL(fileURLWithPath: "/")) as NSURL
        }
        func previewControllerDidDismiss(_ controller: QLPreviewController) {
            if controller === vist { ferdig() }
        }

        // MARK: Dra ned for å lukke

        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer, let v = pan.view else { return false }
            let fart = pan.velocity(in: v)
            // Bare tydelig nedover, og ikke når bildet er zoomet inn (da skal det rulle)
            guard fart.y > 0, fart.y > abs(fart.x) * 1.2 else { return false }
            return !Self.scrollvisninger(i: v).contains { $0.zoomScale > $0.minimumZoomScale + 0.01 }
        }

        func gestureRecognizer(_ g: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        private static func scrollvisninger(i v: UIView) -> [UIScrollView] {
            var alle: [UIScrollView] = []
            if let s = v as? UIScrollView { alle.append(s) }
            for under in v.subviews { alle += scrollvisninger(i: under) }
            return alle
        }

        @objc private func dra(_ g: UIPanGestureRecognizer) {
            guard let v = g.view, let ql = vist else { return }
            let y = max(0, g.translation(in: v.window).y)
            let hoyde = max(v.bounds.height, 1)
            switch g.state {
            case .changed:
                v.transform = CGAffineTransform(translationX: 0, y: y)
                v.alpha = 1 - min(0.6, y / hoyde)
            case .ended, .cancelled, .failed:
                let fart = g.velocity(in: v.window).y
                if g.state == .ended, y > 110 || fart > 700 {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    let varighet = UIAccessibility.isReduceMotionEnabled ? 0.15 : 0.25
                    UIView.animate(withDuration: varighet, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
                        if !UIAccessibility.isReduceMotionEnabled {
                            v.transform = CGAffineTransform(translationX: 0, y: hoyde)
                        }
                        v.alpha = 0
                    } completion: { _ in
                        ql.dismiss(animated: false) { [weak self] in self?.ferdig() }
                    }
                } else {
                    UIView.animate(springDuration: 0.35, bounce: 0.15, options: [.beginFromCurrentState, .allowUserInteraction]) {
                        v.transform = .identity
                        v.alpha = 1
                    }
                }
            default:
                break
            }
        }
    }
}
