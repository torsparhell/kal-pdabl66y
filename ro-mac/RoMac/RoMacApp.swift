// Ro på Mac (skissen 23.12.2026): samme valg som på iPhone, med faner øverst. Skjermene, lageret og utvidelsen
// deles med iPhone-appen (ro-ios/) – endringer der bygger begge.
import AppKit
import SafariServices
import SwiftUI
import WebKit

private let utvidelseID = "no.sparhell.ro.utvidelse"

@main
struct RoMacApp: App {
    init() { Skjermbilde.klargjor() }
    var body: some Scene {
        Window("Ro", id: "ro") {
            if let side = Skjermbilde.nettside { ProveNett(side: side).frame(width: side.hasPrefix("meny") ? 320 : 560, height: 640) }
            else if Skjermbilde.navn.isEmpty { Color.clear }
            else { Hovedvindu().task { try? await Task.sleep(for: .seconds(1)); SkjermProve.tegn(etter: 3) } }
        }
            .defaultSize(width: 560, height: 640)
    }
}

struct Hovedvindu: View {
    @StateObject private var lager = Lager()
    @Environment(\.scenePhase) private var fase
    @AppStorage("fane") private var fane = "verktoy"
    @State private var slaattPaa: Bool?

    var body: some View {
        Group {
            if Skjermbilde.navn.hasPrefix("forste") {
                ForsteStartMac()
            } else {
                TabView(selection: $fane) {
                    Tab("Verktøy", systemImage: "slider.horizontal.3", value: "verktoy") { NavigationStack { VerktoySkjerm() } }
                    Tab("Fokus", systemImage: "scope", value: "fokus") { NavigationStack(path: .constant(Skjermbilde.stiFokus)) { FokusSkjerm() } }
                    Tab("Nettsteder", systemImage: "globe", value: "nettsteder") { NavigationStack(path: .constant(Skjermbilde.stiNett)) { NettstederSkjerm() } }
                }
                .padding(.top, 8)
            }
        }
        .frame(minWidth: 480, minHeight: 500)
        .overlay(alignment: .bottom) { AngreBoble().padding(.bottom, 16) }
        .environmentObject(lager)
        .task { Skjermbilde.etter(lager) }
        .onChange(of: fase) { _, ny in if ny == .active { lager.hentPaaNytt() } }
        .onOpenURL { url in if let f = url.host, ["verktoy", "fokus", "nettsteder"].contains(f) { fane = f } }
    }

    private func sjekk() {
        SFSafariExtensionManager.getStateOfSafariExtension(withIdentifier: utvidelseID) { tilstand, _ in
            let paa = tilstand?.isEnabled
            Task { @MainActor in slaattPaa = paa }
        }
    }
}

struct ForsteStartMac: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        Form {
            Section("Slå på Ro i Safari") {
                Label("Åpne Safari-innstillingene", systemImage: "1.circle.fill")
                Label("Huk av for Ro", systemImage: "2.circle.fill")
                Label("Tillat Ro på alle nettsteder", systemImage: "3.circle.fill")
            }
            Button("Åpne Safari-innstillinger") { aapneSafari() }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .formStyle(.grouped)
        .medFeilbanner()
    }

    private func aapneSafari() {
        SFSafariApplication.showPreferencesForExtension(withIdentifier: utvidelseID) { feil in
            guard let feil else { return }
            let kode = (feil as NSError).code
            Task { @MainActor in
                lager.feil = "Safari: feil \(kode)"
                lager.feilProvIgjen = { aapneSafari() }
            }
        }
    }
}

// ---- bare grenen skjermbilder-mac/ro: ekte skjermer med OPPDIKTEDE data ----
@MainActor
enum Skjermbilde {
    static let navn = UserDefaults.standard.string(forKey: "skjermbilde") ?? ""
    static let langt = "norgesstorstenettavisforoppdiktedeeksempler.no"
    static var nettside: String? { ["meny", "meny-kort", "blokkert", "webfeil", "plukk"].contains(navn) ? navn : nil }
    static var anker: UnitPoint? { nil }
    static var adresse: String { navn == "blokk-ny-feil" ? "tiktok" : "" }
    static var stiFokus: [String] {
        if navn.hasPrefix("blokk-alltid") { return [langt] }
        if navn.hasPrefix("blokk-tider") { return ["eksempelavisa.no"] }
        return []
    }
    static var stiNett: [String] { navn == "nettsted" ? [langt] : [] }
    static var utkast: Blokkering {
        var b = Blokkering(side: "")
        if navn == "blokk-ny-tider" { b.modus = "tider" }
        return b
    }
    // Nettsidene tegnes uten nøkkelring, så dataene trengs bare for appskjermene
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

    static func etter(_ lager: Lager) {
        if navn == "angre" { lager.endre("\(langt) er fjernet") { $0.blokkert.removeAll { $0.side == langt } } }
        if navn == "feil" { lager.feil = "Nøkkelringen: lagring feilet (-34018)" }
    }
}

struct ProveNett: NSViewRepresentable {
    let side: String
    final class Vakt: NSObject, WKNavigationDelegate {
        var meny = false
        func webView(_ v: WKWebView, didFinish n: WKNavigation!) {
            NSApp.windows.forEach { $0.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                v.takeSnapshot(with: nil) { bilde, _ in
                    let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
                    if let t = bilde?.tiffRepresentation, let r = NSBitmapImageRep(data: t) {
                        try? r.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: ut + "-0.png"))
                    }
                    exit(0)
                }
            }
        }
    }
    func makeCoordinator() -> Vakt { Vakt() }
    func makeNSView(context: Context) -> WKWebView {
        let fm = FileManager.default
        let mappe = fm.temporaryDirectory.appendingPathComponent("web-\(side)")
        try? fm.removeItem(at: mappe)
        let kilde = ProcessInfo.processInfo.environment["SKJERM_UTV"] ?? "ro-ios/Utvidelse"
        try? fm.copyItem(at: URL(fileURLWithPath: kilde), to: mappe)
        let navn = side == "meny-kort" ? "eksempelavisa.no" : Skjermbilde.langt
        let adresse = "https://\(navn)/sak"
        let stubb = """
        window.browser={runtime:{sendMessage:async()=>({ok:true}),getURL:x=>x,onMessage:{addListener:f=>{window._plukk=f}}},
        storage:{local:{get:async()=>({ro:{blokkert:[{side:'\(navn)',modus:'tider',dager:[1,2,4,6,7],fra:480,til:960,pusterom:true}],sider:{}}}),set:async()=>{},remove:async()=>{}},onChanged:{addListener(){}}},
        tabs:{query:async()=>[{id:1,url:'\(adresse)'}],sendMessage:async()=>{},reload(){},create(){}}};
        """
        let etter = side == "plukk" ? "setTimeout(()=>_plukk({ro:'plukk'}),500)"
            : side == "webfeil" ? "RO.feilbanner('Ro','ikke lagret (prøve)',()=>{})" : ""
        let oppsett = WKWebViewConfiguration()
        oppsett.userContentController.addUserScript(WKUserScript(source: stubb, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        oppsett.userContentController.addUserScript(WKUserScript(source: etter, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        let v = WKWebView(frame: NSRect(x: 0, y: 0, width: side.hasPrefix("meny") ? 320 : 560, height: 640), configuration: oppsett)
        v.navigationDelegate = context.coordinator
        let artikkel = "<!DOCTYPE html><html lang=\"nb\"><meta charset=\"utf-8\"><meta name=\"color-scheme\" content=\"light dark\"><style>body{font:-apple-system-body;padding:90px 20px}</style><h1>Oppdiktet sak</h1><p>Liksom-tekst til skjermbilder.</p><script src=\"felles.js\"></script><script src=\"moduler/plukk.js\"></script></html>"
        let fil = side.hasPrefix("meny") ? "meny/meny.html" : side == "blokkert" ? "blokkert/blokkert.html" : "prove.html"
        if fil == "prove.html" { try? artikkel.write(to: mappe.appendingPathComponent(fil), atomically: true, encoding: .utf8) }
        var url = URLComponents(url: mappe.appendingPathComponent(fil), resolvingAgainstBaseURL: false)!
        if side == "blokkert" { url.queryItems = [.init(name: "s", value: navn), .init(name: "u", value: adresse)] }
        v.loadFileURL(url.url!, allowingReadAccessTo: mappe)
        return v
    }
    func updateNSView(_ v: WKWebView, context: Context) {}
}


@MainActor
enum SkjermProve {
    static func tegn(etter sekunder: Double = 3) {
        NSApp.setActivationPolicy(.accessory)
        for v in NSApp.windows { v.setFrameOrigin(NSPoint(x: -20000, y: -20000)) }
        DispatchQueue.main.asyncAfter(deadline: .now() + sekunder) {
            let ut = ProcessInfo.processInfo.environment["SKJERM_UT"] ?? NSTemporaryDirectory() + "skjerm"
            var nr = 0
            for v in NSApp.windows where v.isVisible {
                guard let flate = v.contentView?.superview ?? v.contentView,
                      let bilde = flate.bitmapImageRepForCachingDisplay(in: flate.bounds) else { continue }
                flate.cacheDisplay(in: flate.bounds, to: bilde)
                try? bilde.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: "\(ut)-\(nr).png"))
                nr += 1
            }
            exit(0)
        }
    }
}
