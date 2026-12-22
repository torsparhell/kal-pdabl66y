import SwiftUI
import UIKit

@main
struct SkjermbildeApp: App {
    init() { URLProtocol.registerClass(SBNett.self); SBSpill.forbered() }
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "spill", scener: SBSpill.scener) } }
}

/// Den indre skjermen (669 x 951 pt, bred), skalert ned så den får plass i vinduet
struct SBIndre<V: View>: UIViewControllerRepresentable {
    let innhold: V
    final class Boks: UIViewController {
        var barn: UIViewController!
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            let s = min(view.bounds.width / 669, view.bounds.height / 951)
            barn.view.transform = .identity
            barn.view.bounds = CGRect(x: 0, y: 0, width: 669, height: 951)
            barn.view.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
            barn.view.transform = CGAffineTransform(scaleX: s, y: s)
        }
    }
    func makeUIViewController(context: Context) -> Boks {
        let b = Boks(); b.barn = UIHostingController(rootView: innhold)
        b.addChild(b.barn)
        b.barn.traitOverrides.horizontalSizeClass = .regular
        b.barn.traitOverrides.verticalSizeClass = .regular
        b.view.addSubview(b.barn.view); b.barn.didMove(toParent: b)
        return b
    }
    func updateUIViewController(_ v: Boks, context: Context) {}
}

@MainActor
enum SBSpill {
    static func forbered() {
        let u = UserDefaults.standard
        u.set(try! JSONEncoder().encode(OrdetTilstand(ord: "stein", gjetninger: ["krone", "stort"], dag: PausespillDag.iso, dagens: true, vunnetPaRad: 7, utkast: "ste")), forKey: "pausespill.ordet")
        var b = BrikkeRegler.nytt(beste: 210); b.poeng = 64; b.runde = 4; b.lagdeOrd = ["sol", "is"]
        u.set(try! JSONEncoder().encode(b), forKey: "pausespill.brikker")
        PausespillLager.start()
    }
    static func velg(_ s: PausespillType?) { UserDefaults.standard.set(s?.rawValue, forKey: SpillForside.valgtNokkel) }
    static func scene(_ navn: String, _ s: PausespillType?) -> SBScene {
        SBScene(navn, sider: 1, for_: { velg(s) }) { AnyView(SpillForside()) }
    }
    static var scener: [SBScene] {
        [scene("forside", nil), scene("ordet", .ordet), scene("sudoku", .sudoku), scene("brikker", .brikker), scene("2048", .tall2048), scene("miner", .miner),
         SBScene("ordet-gjoreliste-ark", sider: 1) { AnyView(SBArk { PausespillView() }) },
         SBScene("trykk-og-tilbake", sider: 1, for_: { velg(nil) }, etter: { velg(.ordet); try? await Task.sleep(for: .seconds(1.5)); velg(nil) }) { AnyView(SpillForside()) },
         SBScene("indre-tom", sider: 1, for_: { velg(nil) }) { AnyView(SBIndre(innhold: SpillForside())) },
         SBScene("indre-ordet", sider: 1, for_: { velg(.ordet) }) { AnyView(SBIndre(innhold: SpillForside())) },
         SBScene("indre-brikker", sider: 1, for_: { velg(.brikker) }) { AnyView(SBIndre(innhold: SpillForside())) }]
    }
}
