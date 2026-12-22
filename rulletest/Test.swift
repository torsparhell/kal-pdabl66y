
import SwiftUI
import UIKit

@MainActor final class Prove: ObservableObject {
    @Published var vis: AnyView? = nil
    var logg: [String] = []
    var bilde = 0; var navn = ""
    var takt: CADisplayLink?
    let mappe = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    func skriv(_ s: String) { logg.append(s); print(s); try? logg.joined(separator: "\n").write(to: mappe.appendingPathComponent("logg.txt"), atomically: true, encoding: .utf8) }
    var vindu: UIWindow? { UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).first }
    func alle() -> [UIScrollView] { var r: [UIScrollView] = []; func g(_ v: UIView) { if let s = v as? UIScrollView, s.bounds.height > 200 { r.append(s) }; v.subviews.forEach(g) }; if let v = vindu { g(v) }; return r }
    func liste() -> UIScrollView? { alle().max { $0.contentSize.height < $1.contentSize.height } }
    func stat() -> String { guard let l = liste() else { return "ingen liste" }
        var t = ""; if let c = l as? UICollectionView { let y = l.contentOffset.y + l.adjustedContentInset.top
            if let x = c.indexPathsForVisibleItems.compactMap({ i in c.layoutAttributesForItem(at: i).map { (i, $0.frame) } }).filter({ $0.1.maxY > y + 1 }).min(by: { $0.1.minY < $1.1.minY }) { t = " overst=\(x.0.section).\(x.0.item) inn=\(Int(y - x.1.minY))" } }
        return "y=\(Int(l.contentOffset.y)) topp=\(Int(l.adjustedContentInset.top)) hoyde=\(Int(l.contentSize.height))" + t }
    @objc func tikk() { bilde += 1; if bilde <= 40 { skriv("  \(navn) bilde \(bilde): \(stat())") } }
    func start(_ n: String, _ v: AnyView) async { navn = n; bilde = 0; skriv("== \(n)")
        takt = CADisplayLink(target: self, selector: #selector(tikk)); takt?.add(to: .main, forMode: .common)
        vis = v; await vent(2); takt?.invalidate(); skriv("  \(n) til slutt: \(stat())"); foto(n) }
    func slutt() async { vis = nil; await vent(0.7) }
    func vent(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
    func foto(_ n: String) { guard let v = vindu else { return }
        try? UIGraphicsImageRenderer(bounds: v.bounds).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: false) }.pngData()?.write(to: mappe.appendingPathComponent(n + ".png")) }
    func rull(_ y: Double) async { liste()?.setContentOffset(CGPoint(x: 0, y: y), animated: false); await vent(1.2); skriv("  rullet: \(stat()) lagret=\(lagret())"); foto(navn + "-rullet") }
    func lagret() -> String { UserDefaults.standard.data(forKey: "moteRulletTil").flatMap { String(data: $0, encoding: .utf8) } ?? "ingen" }

    func kjor() async {
        await vent(1); await SBMote.last(); skriv("vindu \(vindu?.bounds.size ?? .zero)")
        let enkel = { SBMote.side { MoteView(moteId: "m1") } }
        for y in [420.0, 1100, 5000] {
            Rullested.lagre(nil); Rullested.hentet = false
            await start("for-\(Int(y))", enkel()); await rull(y); await slutt()
            Rullested.hentet = false
            await start("etter-\(Int(y))", enkel()); await slutt()
        }
        // hele appen, møtet er valgt fra før (som SceneStorage gir)
        Rullested.lagre(nil); Rullested.hentet = false
        await start("app-for", SBMote.hoved()); await rull(900); await slutt()
        Rullested.hentet = false
        await start("app-etter", SBMote.hoved())
        await start2(); await slutt()
        // bare én gang: åpnes på toppen
        await start("andre-gang", SBMote.hoved()); await slutt()
        // sakene kommer senere
        let s = SBMote.store.saker["m1"]; SBMote.store.saker["m1"] = nil
        Rullested.lagre(Rullested(mote: "m1", seksjon: 2, rad: 3, y: 10)); Rullested.hentet = false
        Task { await vent(0.6); if SBMote.store.saker["m1"] == nil { SBMote.store.saker["m1"] = s } ; skriv("  (sakene kom)") }
        await start("sent", enkel()); await slutt()
        // systemets egen ScrollPosition
        await start("B-list", AnyView(BList())); await slutt()
        await start("B-scroll", AnyView(BScroll())); await slutt()
        skriv("FERDIG")
    }
    func start2() async { await SBMote.store.oppfriskAlt(); await vent(1); skriv("  etter ny henting: \(stat())") }
}
struct Rader: View { var body: some View { ForEach(0..<60) { i in Text(String(repeating: "Rad \(i) med tekst ", count: 1 + (i * 7) % 11)).frame(maxWidth: .infinity, alignment: .leading) } } }
struct BList: View { @State var p = ScrollPosition(y: 1500); var body: some View { NavigationStack { List { Rader() }.scrollPosition($p).navigationTitle("B") } } }
struct BScroll: View { @State var p = ScrollPosition(y: 1500); var body: some View { NavigationStack { ScrollView { VStack { Rader() } }.scrollPosition($p).navigationTitle("B") } } }

@main struct ProveApp: App {
    @StateObject var p = Prove()
    init() { SBMote.forbered() }
    var body: some Scene { WindowGroup { ZStack { if let v = p.vis { v } else { Color.white } }.task { await p.kjor() } } }
}
