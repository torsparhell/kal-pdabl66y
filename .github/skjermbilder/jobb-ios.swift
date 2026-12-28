// Skjermbilder av Jobb uten jobbdata (se Motor.swift i samme mappe). Fila er ikke en del av appen.
// Nettvinduene laster aldri de ekte sidene her: hver innlasting byttes med en tom side. Bildene viser søylen og menyen.

import SwiftUI
import WebKit

@main
struct SkjermbildeApp: App {
    init() {
        if let a = class_getInstanceMethod(WKWebView.self, NSSelectorFromString("loadRequest:")),
           let b = class_getInstanceMethod(WKWebView.self, #selector(WKWebView.sbLast(_:))) { method_exchangeImplementations(a, b) }
    }
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "jobb", scener: SBJobb.scener) } }
}

extension WKWebView {
    @objc func sbLast(_ r: URLRequest) -> WKNavigation? {
        let vert = r.url?.host ?? ""
        return loadHTMLString("<meta name=viewport content='width=device-width'><body style='font:17px -apple-system;padding:16px;background:#1c1c1e;color:#fff'>Tom side<br>\(vert)</body>", baseURL: nil)
    }
}

@MainActor
enum SBJobb {
    static func side(_ s: Site) -> SBScene {
        SBScene(s.rawValue, sider: 1, etter: {
            NotificationCenter.default.post(name: JobbVarsler.visSide, object: s.rawValue)
            try? await Task.sleep(for: .seconds(1))
        }) { AnyView(ContentView()) }
    }
    static func finnSok(_ v: UIViewController?) -> UISearchController? {
        guard let v else { return nil }
        if v.viewIfLoaded?.window != nil, let s = v.navigationItem.searchController { return s }
        for b in v.children { if let s = finnSok(b) { return s } }
        return nil
    }
    static var scener: [SBScene] {
        [side(.dagsverk), side(.tog),
         SBScene("tog-sok", sider: 1, etter: {
             NotificationCenter.default.post(name: JobbVarsler.visSide, object: Site.tog.rawValue)
             try? await Task.sleep(for: .seconds(1))
             let rot = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow?.rootViewController }.first
             finnSok(rot)?.isActive = true
             try? await Task.sleep(for: .seconds(1))
         }) { AnyView(ContentView()) },
         side(.fido), side(.tpo), side(.gtps), side(.lok), side(.innstillinger),
         SBScene("innstillinger-lista", sider: 2) { AnyView(InnstillingerPage(store: WebStore())) }]
    }
}
