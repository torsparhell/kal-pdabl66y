import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

// Små broer mellom iPhone og Mac, så føringssiden kan brukes i Brev Mac også (felles/Regnskap, 7.12.2026).

#if os(iOS)
typealias PlattformBilde = UIImage
extension UIImage {
    var cgBilde: CGImage? { cgImage }
}
#else
typealias PlattformBilde = NSImage
extension NSImage {
    var cgBilde: CGImage? { cgImage(forProposedRect: nil, context: nil, hints: nil) }
}
#endif

// Søylen (flyttet hit fra regnskap-ios/Regnskap/Plattform.swift 13.12.2026, så bilagsvisningen virker i Brev også)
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

/// Tastaturet for et tekstfelt (bare iPhone har ulike tastaturer)
enum Tastatur { case tall, desimal, epost }

extension View {
    /// Liten tittel i navigasjonslinja på iPhone (Mac har bare én slags)
    @ViewBuilder func tittelInline() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder func tastatur(_ t: Tastatur) -> some View {
        #if os(iOS)
        switch t {
        case .tall: keyboardType(.numberPad)
        case .desimal: keyboardType(.decimalPad)
        case .epost: keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
        #else
        if t == .epost { autocorrectionDisabled() } else { self }
        #endif
    }

    /// Søkefeltet alltid synlig i lister (iPhone: under tittelen).
    /// `aktiv`: settes til true for å velge feltet så tastaturet kommer opp med en gang.
    @ViewBuilder func sokAlltid(_ tekst: Binding<String>, prompt: String? = nil, aktiv: Binding<Bool>? = nil) -> some View {
        #if os(iOS)
        if let aktiv {
            searchable(text: tekst, isPresented: aktiv, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt ?? "Søk")
        } else if let prompt {
            searchable(text: tekst, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        } else {
            searchable(text: tekst, placement: .navigationBarDrawer(displayMode: .always))
        }
        #else
        if let aktiv { searchable(text: tekst, isPresented: aktiv, prompt: prompt ?? "Søk") }
        else if let prompt { searchable(text: tekst, prompt: prompt) } else { searchable(text: tekst) }
        #endif
    }
}
