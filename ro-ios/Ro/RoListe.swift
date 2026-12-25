import SwiftUI

/// Lista i fanene: vanlig liste på iPhone, gruppert skjema med brytere på Mac.
struct RoListe<Innhold: View>: View {
    @ViewBuilder var innhold: Innhold
    var body: some View {
#if os(macOS)
        Form { innhold }.formStyle(.grouped).toggleStyle(.switch).medFeilbanner()
#else
        List { innhold }.medFeilbanner()
#endif
    }
}
