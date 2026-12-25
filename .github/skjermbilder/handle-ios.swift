// Skjermbilder av Handle med OPPDIKTEDE data (Tor 22.12.2026). Se Motor.swift i samme mappe.
// Fila er ikke en del av appen: workflowen skjermbilder-ios.yml kopierer den inn på byggemaskinen.

import Felles
import SwiftUI

@main
struct SkjermbildeApp: App {
    init() { SBHandle.forbered() }
    var body: some Scene {
        WindowGroup { SkjermbildeRot(app: "handle", scener: SBHandle.scener) }
    }
}

@MainActor
enum SBHandle {
    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        SBHandleData.skriv()
        HandleOppsett.tilgang = { nil }
        HandleOppsett.loggUt = {}
    }
    static func ark<V: View>(@ViewBuilder _ innhold: @escaping () -> V) -> AnyView { AnyView(SBArk { innhold() }) }

    static var scener: [SBScene] {
        [
            SBScene("liste", sider: 3) { AnyView(NavigationStack { HandleListeView() }) },
            SBScene("ny-vare", sider: 1) { ark { HandleNyVare() } },
            SBScene("handlet", sider: 2) { ark { HandleHandletView() } },
            SBScene("innstillinger", sider: 2) { ark { HandleInnstillinger() } },
            SBScene("logg-inn", sider: 1) { AnyView(HandleInnlogging()) },
            SBScene("liste-tom", sider: 1, for_: { HandleLager.felles.tomAlt() }) { AnyView(NavigationStack { HandleListeView() }) },
        ]
    }
}
