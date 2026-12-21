import Foundation
import SwiftUI

enum AccountKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case imap, gmail
    var id: String { rawValue }
}

/// En Google-konto i Almanakk. IMAP/SMTP-feltene fra Brev er fjernet (gjennomgang 21.12.2026: død kode);
/// lagrede kontoer med de gamle feltene leses fortsatt, siden ukjente felt hoppes over.
struct Account: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// Navnet som står som avsender, f.eks. «Tor Sparhell»
    var displayName: String
    /// Kort navn i appen, f.eks. «Sparhell» eller «Gmail»
    var label: String
    var email: String
    var kind: AccountKind = .gmail
    var colorIndex: Int = 0

    var color: Color { Theme.accountColors[colorIndex % Theme.accountColors.count] }

    /// Logges inn med Google (OAuth). Brukes av den felles kalenderkoden.
    var usesGoogleLogin: Bool { kind == .gmail }
}
