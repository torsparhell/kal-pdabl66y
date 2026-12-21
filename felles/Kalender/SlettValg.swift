// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Valgboksen for Slett (designgjennomgang 20.12.2026), samlet ett sted 22.12.2026: hendelseskortet og langt trykk-menyen
// på iPhone og Almanakk på Mac bruker NØYAKTIG de samme valgene og tekstene (Tor: aldri samme funksjon to ganger med
// ulikt design). Før hadde langt trykk-menyen den gamle boksen med tittel, sendte avlysning uten at knappen sa det,
// og manglet «Skjul bare i min kalender».
import SwiftUI

enum SlettValg {
    static func harAndre(_ e: CalEvent) -> Bool { e.attendees.contains { !$0.isSelf } }

    /// Serie eller møte med andre: da må Tor velge. Ellers slettes det med en gang, med angre-boble.
    static func trengerValg(_ e: CalEvent) -> Bool { e.recurring || harAndre(e) }

    /// Deltakerne får avlysning bare når Tor er arrangør (som gjest skal det ikke gå e-post til de andre,
    /// gjennomgang 12.12.2026) – og knappen sier det alltid.
    static func senderAvlysning(_ e: CalEvent) -> Bool { e.megSomGjest == nil && harAndre(e) }
}

private struct SlettValgBoks: ViewModifier {
    let event: CalEvent?
    @Binding var vises: Bool
    let slett: (CalEvent, EditScope) -> Void
    let skjul: (CalEvent, Bool) -> Void

    func body(content: Content) -> some View {
        // Ingen tittel: knappene sier hele handlingen
        content.confirmationDialog("Slett", isPresented: $vises, titleVisibility: .hidden) {
            if let e = event {
                let avlys = SlettValg.senderAvlysning(e) ? " og send avlysning" : ""
                if e.recurring {
                    Button("Slett bare denne" + avlys, role: .destructive) { slett(e, .this) }
                    Button("Slett denne og alle senere" + avlys, role: .destructive) { slett(e, .following) }
                    Button("Slett hele serien" + avlys, role: .destructive) { slett(e, .all) }
                } else {
                    Button(avlys.isEmpty ? "Slett fra kalenderen" : "Slett og send avlysning", role: .destructive) { slett(e, .this) }
                }
                // «Skjul» (Tor 3.12.2026): fjerner møtet bare fra din kalender – ingen avlysning til deltakerne
                if SlettValg.harAndre(e) {
                    if e.recurring {
                        Button("Skjul bare denne i min kalender") { skjul(e, false) }
                        Button("Skjul hele serien i min kalender") { skjul(e, true) }
                    } else {
                        Button("Skjul bare i min kalender") { skjul(e, false) }
                    }
                }
            }
            Button("Avbryt", role: .cancel) {}
        }
    }
}

extension View {
    /// Valgboksen for Slett. Vis den bare når `SlettValg.trengerValg` – ellers slettes det direkte.
    /// `slett` får hvor mye av serien som skal bort; `skjul` får `true` for hele serien.
    func slettValg(_ event: CalEvent?, vises: Binding<Bool>,
                   slett: @escaping (CalEvent, EditScope) -> Void,
                   skjul: @escaping (CalEvent, Bool) -> Void) -> some View {
        modifier(SlettValgBoks(event: event, vises: vises, slett: slett, skjul: skjul))
    }
}
