// Skjermbilder av Hjemme med OPPDIKTEDE data (se Motor.swift i samme mappe). Fila er ikke en del av appen.
// Viser at React Native-skjermen kommer i gang: klokka tegnes av React Native (Tor 28.12.2026).

import SwiftUI

@main
struct SkjermbildeApp: App {
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "hjem", scener: SBHjem.scener) } }
}

@MainActor
enum SBHjem {
    static var scener: [SBScene] {
        [
            SBScene("react-native", sider: 1, etter: {
                try? await Task.sleep(for: .seconds(4))
                print("RN kom i gang: \(UserDefaults.standard.object(forKey: "hjem.rn.prover") == nil)")
                func tekster(_ v: UIView) -> [String] {
                    (String(describing: type(of: v)).hasPrefix("RCT") ? [v.accessibilityLabel].compactMap { $0 } : []) + v.subviews.flatMap(tekster)
                }
                let vinduer = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                print("RN viser: \(vinduer.flatMap(tekster))")
                fflush(stdout)
            }) { AnyView(ReactVegg(innstillinger: {}).environmentObject(Store.shared)) },
        ]
    }
}
