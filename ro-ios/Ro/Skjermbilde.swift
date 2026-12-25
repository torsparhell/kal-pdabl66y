// Bare grenen skjermbilder/ro: viser appens ekte skjermer med OPPDIKTEDE data. Startes med -skjermbilde <navn>.
import SwiftUI
import WebKit

@MainActor
enum Skjermbilde {
    private static let raa = UserDefaults.standard.string(forKey: "skjermbilde") ?? ""
    /// «inn-…»: samme skjerm i den indre skjermens mål (669 × 951 pt, bred), krympet så den får plass på den ytre.
    static let indreMaal = raa.hasPrefix("inn-")
    static let navn = indreMaal ? String(raa.dropFirst(4)) : raa
    static let langt = navn.hasSuffix("-vanlig") ? "eksempelavisa.no" : navn.hasSuffix("-middels") ? "jernbaneeksempelet.no" : "norgesstorstenettavisforoppdiktedeeksempler.no"
    static let nettsider = ["meny", "meny-feil", "meny-ingen", "meny-vanlig", "meny-middels", "meny-ned", "plukk-uten-cover", "blokkert-vanlig", "blokkert", "blokkert-klar", "plukk", "plukk-valgt", "rulling", "webfeil"]
    static var nettside: String? { nettsider.contains(navn) ? navn : nil }
    static var anker: UnitPoint? { nil }
    /// Ruller den største lista helt ned (navn som slutter på -ned).
    static func rull() async {
        guard navn.hasSuffix("-ned"), nettside == nil else { return }
        for _ in 0..<3 {
            try? await Task.sleep(for: .milliseconds(700))
            var best: UIScrollView?
            func let_(_ v: UIView) {
                if let s = v as? UIScrollView, s.window != nil, s.bounds.height > 200, s.contentSize.height > s.bounds.height * 0.8,
                   s.bounds.height * s.bounds.width >= (best.map { $0.bounds.height * $0.bounds.width } ?? 0) { best = s }
                v.subviews.forEach(let_)
            }
            UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.windows }.joined().forEach { let_($0) }
            if let b = best { b.setContentOffset(CGPoint(x: 0, y: max(-b.adjustedContentInset.top, b.contentSize.height + b.adjustedContentInset.bottom - b.bounds.height)), animated: false) }
        }
    }
    static var stiFokus: [String] {
        if navn.hasPrefix("blokk-alltid") { return [langt] }
        if navn.hasPrefix("blokk-tider") { return ["eksempelavisa.no"] }
        return []
    }
    static var stiNett: [String] { navn == "nettsted" || navn == "nettsted-ned" ? [langt] : [] }
    static var adresse: String { navn == "blokk-ny-feil" ? "tiktok" : "" }
    static var utkast: Blokkering {
        var b = Blokkering(side: "")
        if navn == "blokk-ny-tider" { b.modus = "tider" }
        return b
    }

    static func klargjor() {
        guard !navn.isEmpty else { return }
        var i = RoInnstillinger()
        i.endret = 1
        func blokk(_ s: String, _ f: (inout Blokkering) -> Void = { _ in }) { var b = Blokkering(side: s); b.pusterom = true; f(&b); i.blokkert.append(b) }
        if navn != "fokus-tom" {
            blokk("kortvideo.example")
            blokk("eksempelavisa.no") { $0.modus = "tider"; $0.dager = [1, 2, 4, 6, 7] }
            blokk(langt) { $0.pusterom = false }
            blokk("sladder.example") { $0.modus = "tider"; $0.dager = []; $0.pusterom = false }
            blokk("doegn.example") { $0.modus = "tider"; $0.dager = [5]; $0.fra = 480; $0.til = 480; $0.pusterom = false }
            if navn.hasPrefix("fokus-mange") { for n in 1...18 { blokk("eksempel\(n).example") { $0.modus = n % 2 == 0 ? "tider" : "alltid" } } }
        }
        if navn != "nettsteder-tom" {
            var a = Justering(); a.mork = "mork"; a.pauset = true; a.indre = "zoom"
            a.fjernet = ["#nyhetsbrev", "img.topp", "aside.sidefelt-anbefalt", "div:nth-of-type(3)"]
            a.navn = ["#nyhetsbrev": "Boks: Meld deg på det oppdiktede nyhetsbrevet vårt i dag", "img.topp": "Bilde: Annonse"]
            i.sider[langt] = a
            var b = Justering(); b.mork = "lys"; i.sider["eksempelavisa.no"] = b
            var c = Justering(); c.fjernet = ["#a"]; i.sider["oppskrifter.example"] = c
        }
        RoLager.prove = i
        RoLager.proveSett = !navn.hasPrefix("forste")
        UserDefaults.standard.set(false, forKey: "forbiForsteStart")
        let fane = navn.hasPrefix("fokus") || navn.hasPrefix("blokk") || navn == "angre" ? "fokus" : navn.hasPrefix("nettsted") ? "nettsteder" : "verktoy"
        UserDefaults.standard.set(fane, forKey: "fane")
    }

    /// Reserve når simctl ikke gir et bilde: appen tegner vinduet sitt selv.
    static func tegn() async {
        try? await Task.sleep(for: .seconds(3))
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.windows.first }).first else { return }
        let f = UIGraphicsImageRendererFormat(); f.scale = 2
        let b = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
        let dok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        try? b.jpegData(compressionQuality: 0.8)?.write(to: dok.appendingPathComponent("app.jpg"), options: .atomic)
    }

    static func etter(_ lager: Lager) {
        if navn == "angre" { lager.endre("\(langt) er fjernet") { $0.blokkert.removeAll { $0.side == langt } } }
        if navn == "feil" { lager.feil = "Nøkkelringen: lagring feilet (-34018)" }
    }
}

struct ProveIndre: ViewModifier {
    @State private var vis = Skjermbilde.navn.hasPrefix("indre")
    func body(content: Content) -> some View { content.navigationDestination(isPresented: $vis) { IndreSkjerm() } }
}

/// Utvidelsens ekte sider (meny, blokkert side, linjer og bobler) med et liksom-Safari foran.
struct ProveNettside: UIViewRepresentable {
    let side: String
    func makeUIView(context: Context) -> WKWebView {
        let fm = FileManager.default
        let mappe = fm.temporaryDirectory.appendingPathComponent("web")
        try? fm.removeItem(at: mappe)
        try? fm.copyItem(at: Bundle.main.bundleURL.appendingPathComponent("PlugIns/RoUtvidelse.appex"), to: mappe)
        let feil = side == "meny-feil"
        let adresse = side == "meny-ingen" ? "about:blank" : "https://\(Skjermbilde.langt)/sak"
        let stubb = """
        window.browser={runtime:{sendMessage:async m=>(\(feil)&&m.ro!=='synk'?{feil:'nøkkelringen: lagring feilet (-34018)'}:{ok:true}),getURL:x=>x,onMessage:{addListener:f=>{window._plukk=f}}},
        storage:{local:{get:async()=>({ro:{blokkert:[{side:'\(Skjermbilde.langt)',modus:'tider',dager:[1,2,4,6,7],fra:480,til:960,pusterom:true}],sider:{}},
          roNyBlokk:\(side == "blokkert" ? "{side:'\(Skjermbilde.langt)',tid:Date.now()}" : "undefined")}),set:async()=>{},remove:async()=>{}},onChanged:{addListener(){}}},
        tabs:{query:async()=>[{id:1,url:'\(adresse)'}],sendMessage:async()=>{},reload(){},create(){}}};
        \(side == "blokkert-klar" ? "const _s=window.setInterval;window.setInterval=(f,t)=>_s(f,t/10);" : "")
        """
        let etter = switch side {
        case "meny-feil": "setTimeout(()=>document.querySelector('[data-valg=mork]').click(),1500)"
        case "plukk", "plukk-uten-cover": "setTimeout(()=>_plukk({ro:'plukk'}),500)"
        case "plukk-valgt": "setTimeout(()=>{_plukk({ro:'plukk'});const r=document.getElementById('boks').getBoundingClientRect();document.elementFromPoint(r.left+40,r.top+30).dispatchEvent(new MouseEvent('click',{bubbles:true,composed:true,clientX:r.left+40,clientY:r.top+30}))},500)"
        case "meny-ned": "setTimeout(()=>scrollTo(0,99999),1800)"
        case "rulling": "RO.boble('Du har rullet i 10 minutter',[['Last mer',()=>{}],['Til toppen',()=>{}]],null,Infinity)"
        case "webfeil": "RO.feilbanner('Ro','ikke lagret (nøkkelringen: lagring feilet (-34018))',()=>{})"
        default: ""
        }
        let oppsett = WKWebViewConfiguration()
        oppsett.userContentController.addUserScript(WKUserScript(source: stubb, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        oppsett.userContentController.addUserScript(WKUserScript(source: etter, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let v = WKWebView(frame: .zero, configuration: oppsett)
        let artikkel = """
        <!DOCTYPE html><html lang="nb"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1\(side == "plukk-uten-cover" ? "" : ",viewport-fit=cover")"><meta name="color-scheme" content="light dark">
        <style>body{font:-apple-system-body;margin:0;padding:90px 20px}#boks{border:1px solid gray;padding:20px;margin:16px 0}</style>
        <h1>Oppdiktet sak om bølger</h1><p>Dette er en liksom-artikkel som bare brukes til skjermbilder. Ingenting her er ekte.</p>
        <div id="boks"><p>Meld deg på det oppdiktede nyhetsbrevet</p><button>Meld på</button></div>
        <p>Mer oppdiktet tekst under boksen, så siden har noe å vise nederst også.</p>
        <script src="felles.js"></script><script src="moduler/plukk.js"></script></html>
        """
        let fil: String
        switch side {
        case _ where side.hasPrefix("meny"): fil = "meny/meny.html"
        case _ where side.hasPrefix("blokkert"): fil = "blokkert/blokkert.html"
        default: fil = "prove.html"; try? artikkel.write(to: mappe.appendingPathComponent(fil), atomically: true, encoding: .utf8)
        }
        var url = URLComponents(url: mappe.appendingPathComponent(fil), resolvingAgainstBaseURL: false)!
        if fil.hasPrefix("blokkert") { url.queryItems = [.init(name: "s", value: Skjermbilde.langt), .init(name: "u", value: adresse)] }
        v.loadFileURL(url.url!, allowingReadAccessTo: mappe)
        return v
    }
    func updateUIView(_ v: WKWebView, context: Context) {}
}

struct IndreRamme<Innhold: View>: UIViewControllerRepresentable {
    let innhold: Innhold
    func makeUIViewController(context: Context) -> UIViewController {
        let ytre = UIViewController()
        ytre.view.backgroundColor = .systemGray3
        let barn = UIHostingController(rootView: innhold)
        ytre.addChild(barn)
        barn.traitOverrides.horizontalSizeClass = .regular
        barn.traitOverrides.verticalSizeClass = .regular
        barn.view.frame = CGRect(x: 0, y: 0, width: 669, height: 951)
        barn.view.layer.anchorPoint = .zero
        barn.view.layer.position = .zero
        barn.view.transform = CGAffineTransform(scaleX: 0.58, y: 0.58)
        ytre.view.addSubview(barn.view)
        barn.didMove(toParent: ytre)
        return ytre
    }
    func updateUIViewController(_ v: UIViewController, context: Context) {}
}

extension View {
    @ViewBuilder func iIndreMaal(_ paa: Bool) -> some View {
        if paa { IndreRamme(innhold: self).ignoresSafeArea() } else { self }
    }
}
