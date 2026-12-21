import SwiftUI
import AppKit

// Enkelt- og dobbeltklikk uten ventetid (Tor 21.12.2026: «kjempetregt» å velge en hendelse).
// To .onTapGesture (count: 2 og count: 1) på samme visning gjør at SwiftUI venter til
// dobbeltklikk-tiden er ute (et par hundre millisekunder) før enkeltklikket registreres.
// Her registreres hvert klikk med en gang, og klikkantallet fra macOS avgjør om det er et dobbeltklikk:
// første klikk velger straks, andre klikk i et dobbeltklikk åpner (som i Apples Kalender).
extension View {
    func klikk(enkelt: @escaping () -> Void, dobbelt: @escaping () -> Void) -> some View {
        onTapGesture {
            if (NSApp.currentEvent?.clickCount ?? 1) >= 2 { dobbelt() } else { enkelt() }
        }
    }
}
