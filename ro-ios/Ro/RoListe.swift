import SwiftUI

extension View {
    /// Skjemaene på detaljsidene: grupperte kort og brytere på Mac, som i fanene. iPhone er slik fra før.
    func roSkjema() -> some View {
#if os(macOS)
        formStyle(.grouped).toggleStyle(.switch)
#else
        self
#endif
    }
}

/// Lista i fanene: vanlig liste på iPhone, gruppert skjema med brytere på Mac.
struct RoListe<Innhold: View>: View {
    @ViewBuilder var innhold: Innhold
    var body: some View {
#if os(macOS)
        Form { innhold }.roSkjema().medFeilbanner()
#else
        List { innhold }.medFeilbanner()
#endif
    }
}
