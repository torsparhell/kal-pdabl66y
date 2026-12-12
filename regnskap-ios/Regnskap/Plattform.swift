import SwiftUI

// Broer mellom iPhone og Mac for skjermene i Regnskap (12.12.2026, da Mac-utgaven kom).
// Skjermene er de samme i begge utgavene. Det som bare finnes på iPhone (søylen, fanelinja) går gjennom disse,
// så det ikke trengs #if rundt om i skjermene. Føringssidens broer ligger i felles/Regnskap/RegnskapPlattform.swift.

extension ToolbarItemPlacement {
    /// iPhone: øverst i søylen. Mac: verktøylinja i vinduet.
    static var soyleTopp: ToolbarItemPlacement {
        #if os(iOS)
        return .topBarTrailing
        #else
        return .automatic
        #endif
    }

    /// iPhone: nederst i søylen (lag-ny og Start). Mac: hovedhandlingen i verktøylinja.
    static var soyleBunn: ToolbarItemPlacement {
        #if os(iOS)
        return .bottomBar
        #else
        return .primaryAction
        #endif
    }
}

extension View {
    /// Stor tittel på iPhone (Mac har bare én slags)
    @ViewBuilder func tittelStor() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    /// Grupperte lister med kort på iPhone. Mac bruker systemets vanlige innfelte liste.
    @ViewBuilder func listeGruppert() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// Fanelinja ut av søylen mens en økt pågår. Mac har sidemeny, så der gjør den ingenting.
    @ViewBuilder func skjulFaner() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .tabBar)
        #else
        self
        #endif
    }
}

extension Image {
    /// Et bilde fra UIKit (iPhone) eller AppKit (Mac)
    init(plattform bilde: PlattformBilde) {
        #if os(iOS)
        self.init(uiImage: bilde)
        #else
        self.init(nsImage: bilde)
        #endif
    }
}

/// Tittel på siden bare når den er oppgitt (bilaget i ruta ved siden av føringen på Mac skal ikke ta over tittelen)
struct TittelHvis: ViewModifier {
    let tittel: String?
    func body(content: Content) -> some View {
        if let tittel {
            content.navigationTitle(tittel).tittelInline()
        } else {
            content
        }
    }
}
