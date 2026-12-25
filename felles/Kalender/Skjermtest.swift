import Foundation
#if os(iOS)
import UIKit
#endif

/// Skjermbilderunde 25.12.2026 – finnes bare i grenen skjermbilder/almanakk. Startes med «-skjermbilde <navn>».
/// Bare oppdiktede data, ingen nett, ingen innlogging.
enum Skjermtest {
    static let navn: String = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), a.indices.contains(i + 1) else { return "" }
        return a[i + 1]
    }()
    static var på: Bool { !navn.isEmpty }
    static var bunn: Bool { navn.hasSuffix("-bunn") }
    static let dagVarsel = Notification.Name("skjermtest.dag")
    static let rullVarsel = Notification.Name("skjermtest.rull")
}

/// Alle nettkall stoppes i testen
final class SkjermtestIngenNett: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
    override func stopLoading() {}
}

enum SkjermtestTekst {
    static var sok: String { Skjermtest.navn == "sok-treff" ? "møte" : Skjermtest.navn == "sok-ingen" ? "xyzzy" : "" }
}

#if os(iOS)
extension Skjermtest {
    /// Ruller alle lister på skjermen til bunnen (defaultScrollAnchor virker ikke i Form og List)
    @MainActor static func rullTilBunn() {
        func gaa(_ v: UIView) {
            if let r = v as? UIScrollView, r.contentSize.height > r.bounds.height {
                r.setContentOffset(CGPoint(x: r.contentOffset.x, y: r.contentSize.height - r.bounds.height + r.adjustedContentInset.bottom), animated: false)
            }
            v.subviews.forEach(gaa)
        }
        for s in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            for w in s.windows {
                var c = w.rootViewController
                while let n = c?.presentedViewController { c = n }
                if let v = c?.view { v.endEditing(true); gaa(v) }
            }
        }
    }
}
#endif
