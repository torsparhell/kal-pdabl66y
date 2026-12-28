import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Hva flisa viser når veggen er låst eller Besøk er på. Velges for hver flis (Tor 28.12.2026: «la meg bestemme det i settings
/// for hver enkelt flis»). Poenget er at ingen ser e-post eller penger uten at noen har ment det.
enum Låst: String, CaseIterable {
    case skjul, litt, alltid
    var navn: String {
        switch self {
        case .skjul: "Skjul innholdet"
        case .litt: "Vis litt"
        case .alltid: "Vis alltid"
        }
    }
}

extension VeggFlis {
    /// Feil eller manglende valg er standarden: e-post og penger skjules, resten vises
    var låsValg: Låst { Låst(rawValue: laast ?? "") ?? ([.brev, .sparemal, .formue, .budsjett].contains(type) ? .skjul : .alltid) }
    /// Kan ligge på oppsettet som vises nå. Penger som er skjult når veggen er låst, finnes bare på Nær.
    @MainActor var kanVises: Bool {
        (Vegg.shared.profil == "Tor" || !type.kunTor) && (!type.kunNær || låsValg != .skjul || Vegg.shared.oppsett == .nær || Naerhet.shared.nær)
    }
}

extension EnvironmentValues {
    @Entry var flisLåst = Låst.skjul
}

/// Fliser uten egen låst visning: uskarpe eller tomme til veggen åpnes. Trykk ber om fingeren. Brev og pengene tegner aldri
/// innholdet når de er låst (VeggBrevInnhold og BareNær).
struct LåstFlis: ViewModifier {
    let flis: VeggFlis
    @ObservedObject private var nærhet = Naerhet.shared

    func body(content: Content) -> some View {
        let valg = flis.låsValg
        let egen = [FlisType.brev, .sparemal, .formue, .budsjett, .smart].contains(flis.type)
        let låst = !egen && valg != .alltid && !nærhet.nær
        content
            .blur(radius: låst ? 24 : 0)
            .opacity(låst && valg == .skjul ? 0 : 1)
            .allowsHitTesting(!låst)
            .accessibilityHidden(låst)
            .overlay {
                if låst {
                    Button { nærhet.medFinger() } label: {
                        ZStack {
                            if valg == .skjul { Color(.secondarySystemGroupedBackground) } else { Color.clear }
                            Label(flis.type.navn, systemImage: "touchid").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(flis.type.navn) er skjult. Lås opp med fingeren")
                }
            }
            .clipShape(.rect(cornerRadius: flis.tall("hjorne", 0...60) ?? 28))
            .environment(\.flisLåst, valg)
    }
}

/// Når skjermen sist ble rørt, uansett hvor. Smartflisa bytter ikke mens noen holder på, og React Native får vite det.
/// Hører bare etter: trykket går videre som før.
@MainActor
final class Berøring {
    static let shared = Berøring()
    private(set) var sist = Date.distantPast
    private weak var vindu: UIWindow?

    var nylig: Bool { Date().timeIntervalSince(sist) < HjemValg.tall(.roligEtter) }

    func fest() {
        guard let v = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first, v !== vindu else { return }
        vindu = v
        v.addGestureRecognizer(Lytter())
    }

    private var nede: Date?
    private var løftet = Date.distantPast, varighet = 0.0

    /// En ekte finger er (eller var nettopp) på skjermen, så lenge. Koden over nett kan ikke late som.
    func trykket(minst: Double) -> Bool {
        if let nede, Date().timeIntervalSince(nede) >= minst { return true }
        return Date().timeIntervalSince(løftet) < 1.5 && varighet >= minst
    }
    fileprivate func løft() {
        if let nede { varighet = Date().timeIntervalSince(nede); løftet = Date() }
        nede = nil
    }

    fileprivate func rørt() {
        sist = Date()
        if nede == nil { nede = sist }
        RNBro.shared.rørt()
    }

    private final class Lytter: UIGestureRecognizer, UIGestureRecognizerDelegate {
        init() {
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false
            delaysTouchesEnded = false
            delegate = self
        }
        override func touchesBegan(_ t: Set<UITouch>, with e: UIEvent) { Berøring.shared.rørt() }
        // Blir stående som «mulig» til fingeren løftes, så den aldri tar trykket fra noe annet
        override func touchesEnded(_ t: Set<UITouch>, with e: UIEvent) { ferdig(e) }
        override func touchesCancelled(_ t: Set<UITouch>, with e: UIEvent) { ferdig(e) }
        private func ferdig(_ e: UIEvent) {
            guard !(e.allTouches ?? []).contains(where: { ![.ended, .cancelled].contains($0.phase) }) else { return }
            Berøring.shared.løft()
            state = .failed
        }
        override func canPrevent(_ g: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by g: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}
