import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Hva som er skjult når veggen er låst (Tor 28.12.2026). Poenget er at ingen skal se e-posten eller pengene uten at noen
/// har ment det, ikke å stenge noen ute. Er Besøk på, er e-post og penger skjult uansett hva som er valgt.
@MainActor
enum VeggLaas {
    static let skjulNøkkel = "laas.skjul", visningNøkkel = "laas.visning"
    static let standard: [FlisType] = [.brev, .sparemal, .formue, .budsjett]
    static var valgt: [String] { UserDefaults.standard.stringArray(forKey: skjulNøkkel) ?? standard.map(\.rawValue) }

    static func skjuler(_ t: FlisType) -> Bool { valgt.contains(t.rawValue) || (Naerhet.shared.besøk && standard.contains(t)) }
    /// Flisa viser innholdet sitt nå
    static func åpen(_ t: FlisType) -> Bool { Naerhet.shared.nær || !skjuler(t) }
}

/// Andre fliser enn e-post og penger, når de er valgt som skjult: uskarpe eller tomme til veggen åpnes. Trykk ber om fingeren.
struct LåstFlis: ViewModifier {
    let type: FlisType
    @ObservedObject private var nærhet = Naerhet.shared
    @AppStorage(VeggLaas.visningNøkkel) private var visning = "uskarp"

    func body(content: Content) -> some View {
        // E-post og penger tegner aldri innholdet når de er låst (VeggBrevInnhold og BareNær)
        let låst = !VeggLaas.standard.contains(type) && VeggLaas.skjuler(type) && !nærhet.nær
        content
            .blur(radius: låst ? 24 : 0)
            .opacity(låst && visning == "tom" ? 0 : 1)
            .allowsHitTesting(!låst)
            .accessibilityHidden(låst)
            .overlay {
                if låst {
                    Button { nærhet.medFinger() } label: {
                        ZStack {
                            if visning == "tom" { Color(.secondarySystemGroupedBackground) } else { Color.clear }
                            Label(type.navn, systemImage: "touchid").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(type.navn) er skjult. Lås opp med fingeren")
                }
            }
            .clipShape(.rect(cornerRadius: 28))
    }
}

/// Når skjermen sist ble rørt, uansett hvor. Smartflisa bytter ikke mens noen holder på, og React Native får vite det.
/// Hører bare etter: trykket går videre som før.
@MainActor
final class Berøring {
    static let shared = Berøring()
    private(set) var sist = Date.distantPast
    private weak var vindu: UIWindow?

    var nylig: Bool { Date().timeIntervalSince(sist) < 20 }

    func fest() {
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, v !== vindu else { return }
        vindu = v
        v.addGestureRecognizer(Lytter())
    }

    fileprivate func rørt() {
        sist = Date()
        RNBro.shared.rørt()
    }

    private final class Lytter: UIGestureRecognizer, UIGestureRecognizerDelegate {
        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
            delegate = self
        }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { Berøring.shared.rørt(); state = .failed }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
