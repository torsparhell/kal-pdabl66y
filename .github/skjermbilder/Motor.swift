// Skjermbilde-motoren (Tor 22.12.2026: «Bygget tegner hver skjerm med oppdiktede data … og jeg ser på bildene»).
//
// DENNE FILA ER IKKE EN DEL AV NOEN APP. Workflowen skjermbilder-ios.yml kopierer den inn i appens kildemappe på
// byggemaskinen, sammen med <app>.swift i samme mappe, og tar samtidig bort @main fra den ekte appen. Appen Tor får
// fra TestFlight inneholder derfor verken motoren eller de oppdiktede dataene, og modusen kan ikke slås på i den.
//
// Slik virker den: appen starter i simulatoren (iPhone Duo), viser én scene om gangen, tar bilde av vinduet, ruller
// lista én skjermhøyde og tar et nytt, lyst og mørkt. Alle nettkall svares lokalt (SBNett) – ingenting når Supabase.

import SwiftUI
import UIKit

/// Én skjerm som skal tegnes.
struct SBScene {
    let navn: String
    /// Hvor mange skjermhøyder som tegnes når innholdet er lengre enn skjermen
    var sider: Int = 3
    /// Før visningen lages: legg inn oppdiktede data
    var for_: (@MainActor () -> Void)? = nil
    /// Etter at visningen står: åpne et ark, skriv i et felt
    var etter: (@MainActor () async -> Void)? = nil
    let visning: @MainActor () -> AnyView

    init(_ navn: String, sider: Int = 3, for_: (@MainActor () -> Void)? = nil,
         etter: (@MainActor () async -> Void)? = nil, visning: @escaping @MainActor () -> AnyView) {
        self.navn = navn; self.sider = sider; self.for_ = for_; self.etter = etter; self.visning = visning
    }
}

/// Viser innholdet som et ark over en tom side, slik appen selv åpner det.
struct SBArk<Innhold: View>: View {
    @ViewBuilder var innhold: () -> Innhold
    @State private var vis = false
    var body: some View {
        Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            .sheet(isPresented: $vis) { innhold() }
            .onAppear { vis = true }
    }
}

/// Svarer på alle nettkall lokalt. Ingenting går ut av simulatoren.
final class SBNett: URLProtocol {
    /// (del av adressen, JSON-svaret). Første treff vinner. Uten treff: en tom liste.
    nonisolated(unsafe) static var svar: [(String, String)] = []
    /// Svar med feil 503 på alt (feil-tilstanden)
    nonisolated(unsafe) static var feil = false
    nonisolated(unsafe) static var logg: [String] = []
    private static let las = NSLock()

    override class func canInit(with request: URLRequest) -> Bool {
        let s = request.url?.scheme ?? ""
        return s == "http" || s == "https" || s == "ws" || s == "wss"
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let adr = request.url?.absoluteString ?? ""
        let sti = (request.url?.path ?? "") + ((request.url?.query).map { "?" + $0.prefix(80) } ?? "")
        Self.las.lock(); Self.logg.append("\(request.httpMethod ?? "GET") \(sti)"); Self.las.unlock()
        let tekst = Self.svar.first { adr.contains($0.0) }?.1 ?? "[]"
        let kode = Self.feil ? 503 : 200
        let resp = HTTPURLResponse(url: request.url!, statusCode: kode, httpVersion: "HTTP/1.1",
                                   headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: resp, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data((Self.feil ? "{\"message\":\"oppdiktet feil\"}" : tekst).utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@MainActor
final class SBMotor: ObservableObject {
    @Published var nr = -1
    @Published var runde = 0
    @Published var mork = false
    let app: String
    let scener: [SBScene]
    private let mappe: URL
    private var notater: [String] = []

    init(app: String, scener: [SBScene]) {
        self.app = app
        self.scener = scener
        let dok = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        mappe = dok.appendingPathComponent("skjermbilder")
        try? FileManager.default.removeItem(at: mappe)
        try? FileManager.default.createDirectory(at: mappe, withIntermediateDirectories: true)
    }

    private var miljo: [String: String] { ProcessInfo.processInfo.environment }
    private var skjerm: String { miljo["SB_SKJERM"] ?? "ytre" }

    private var vinduer: [UIWindow] {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    }
    private var hovedvindu: UIWindow? { vinduer.first { $0.isKeyWindow } ?? vinduer.first }

    private func vent(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }

    func kjor() async {
        await vent(1.0)
        let bare = (miljo["SB_BARE"] ?? "").split(separator: ",").map(String.init)
        let utseender: [Bool] = (miljo["SB_UTSEENDE"] ?? "lys,mork").split(separator: ",").map { $0 == "mork" }
        if let v = hovedvindu {
            let t = v.traitCollection
            notater.append("vindu \(Int(v.bounds.width))x\(Int(v.bounds.height)) pt, skala \(v.screen.scale), "
                + "bredde \(t.horizontalSizeClass == .regular ? "regular" : "compact"), "
                + "hoyde \(t.verticalSizeClass == .regular ? "regular" : "compact"), "
                + "trygg sone \(v.safeAreaInsets), enhet \(UIDevice.current.name) \(UIDevice.current.systemVersion), skjerm=\(skjerm)")
        }
        for m in utseender {
            mork = m
            for (i, s) in scener.enumerated() {
                if !bare.isEmpty && !bare.contains(where: { s.navn.contains($0) }) { continue }
                SBNett.feil = false
                s.for_?()
                nr = i; runde += 1
                await vent(1.2)
                await s.etter?()
                await vent(1.3)
                let grunn = "\(app)-\(skjerm)-\(String(format: "%02d", i + 1))-\(s.navn)-\(m ? "mork" : "lys")"
                await ta(grunn + "-1")
                // Rull én skjermhøyde om gangen i den største rullbare flata (øverste ark først)
                var side = 1
                while side < s.sider, let flate = rulleflate() {
                    let inn = flate.adjustedContentInset
                    let maks = flate.contentSize.height + inn.bottom - flate.bounds.height
                    let steg = max(120, flate.bounds.height - inn.top - inn.bottom - 70)
                    let ny = min(flate.contentOffset.y + steg, maks)
                    if ny <= flate.contentOffset.y + 8 { break }
                    flate.setContentOffset(CGPoint(x: flate.contentOffset.x, y: ny), animated: false)
                    await vent(0.7)
                    side += 1
                    await ta(grunn + "-\(side)")
                }
                // Rydd: lukk ark og tastatur før neste scene
                hovedvindu?.endEditing(true)
                hovedvindu?.rootViewController?.dismiss(animated: false)
                nr = -1
                await vent(0.5)
            }
        }
        notater.append("nettkall (alle svart lokalt): \(SBNett.logg.count)")
        notater.append(contentsOf: Array(Set(SBNett.logg)).sorted().prefix(80))
        try? notater.joined(separator: "\n").write(to: mappe.appendingPathComponent("info.txt"), atomically: true, encoding: .utf8)
        try? "ferdig".write(to: mappe.appendingPathComponent("ferdig.txt"), atomically: true, encoding: .utf8)
    }

    /// Den største rullbare flata i det som ligger øverst (arket hvis et ark er åpent).
    private func rulleflate() -> UIScrollView? {
        guard let v = hovedvindu, var vc = v.rootViewController else { return nil }
        while let p = vc.presentedViewController, !p.isBeingDismissed { vc = p }
        var best: UIScrollView?
        func let_(_ view: UIView) {
            if let s = view as? UIScrollView, !s.isHidden, s.window != nil,
               s.contentSize.height > s.bounds.height + 40, s.bounds.width > 200, s.bounds.height > 200 {
                if best == nil || s.bounds.width * s.bounds.height > best!.bounds.width * best!.bounds.height { best = s }
            }
            view.subviews.forEach(let_)
        }
        let_(vc.view)
        return best
    }

    /// Tar bildet: appen tegner vinduet selv (<navn>.png), og ber deretter byggemaskinen om et ekte skjermbilde
    /// av simulatoren (<navn>.klar → <navn>-sim.png, med klokke og status slik telefonen viser det).
    private func ta(_ navn: String) async {
        for v in vinduer { v.overrideUserInterfaceStyle = mork ? .dark : .light }
        await vent(0.15)
        if let v = hovedvindu {
            let f = UIGraphicsImageRendererFormat(); f.scale = 2
            let bilde = UIGraphicsImageRenderer(bounds: v.bounds, format: f).image { _ in
                for w in self.vinduer where !w.isHidden && w.windowScene == v.windowScene {
                    w.drawHierarchy(in: w.frame, afterScreenUpdates: true)
                }
            }
            try? bilde.pngData()?.write(to: mappe.appendingPathComponent(navn + ".png"))
        }
        guard miljo["SB_SIM"] != "0" else { return }
        let klar = mappe.appendingPathComponent(navn + ".klar")
        try? "x".write(to: klar, atomically: true, encoding: .utf8)
        for _ in 0..<60 {
            if !FileManager.default.fileExists(atPath: klar.path) { return }
            await vent(0.1)
        }
        try? FileManager.default.removeItem(at: klar)
    }
}

/// Roten i skjermbilde-appen: viser scenen motoren står på.
struct SkjermbildeRot: View {
    @StateObject var motor: SBMotor
    init(app: String, scener: [SBScene]) { _motor = StateObject(wrappedValue: SBMotor(app: app, scener: scener)) }
    var body: some View {
        ZStack {
            if motor.nr >= 0, motor.nr < motor.scener.count {
                motor.scener[motor.nr].visning().id(motor.runde)
            } else {
                Color(uiColor: .systemBackground).ignoresSafeArea()
            }
        }
        .preferredColorScheme(motor.mork ? .dark : .light)
        .task { await motor.kjor() }
    }
}
