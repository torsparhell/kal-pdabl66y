import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import Combine

/// Om tastaturet er oppe (Tor 7.12.2026: med tastaturet oppe er det bare plass til Tilbake og én knapp til i søylen,
/// og da havnet Registrer under «…». «La Registrer ta plassen til de tre prikkene»).
/// Mens tastaturet er oppe skjules «Hopp over» i øktene, så Registrer/Godkjenn står synlig under Tilbake.
@MainActor
final class TastaturVakt: ObservableObject {
    static let felles = TastaturVakt()
    @Published private(set) var oppe = false
    private var lyttere: [AnyCancellable] = []

    private init() {
        #if os(iOS)
        let nc = NotificationCenter.default
        lyttere.append(nc.publisher(for: UIResponder.keyboardWillShowNotification)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.oppe = true })
        lyttere.append(nc.publisher(for: UIResponder.keyboardWillHideNotification)
            .receive(on: RunLoop.main).sink { [weak self] _ in self?.oppe = false })
        #endif
    }
}
