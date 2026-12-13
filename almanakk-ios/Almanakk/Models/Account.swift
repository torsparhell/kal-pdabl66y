import Foundation
import SwiftUI

enum AccountKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case imap, gmail
    var id: String { rawValue }
}

struct Account: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    /// Navnet som står som avsender, f.eks. «Tor Sparhell»
    var displayName: String
    /// Kort navn i appen, f.eks. «Sparhell» eller «Gmail»
    var label: String
    var email: String
    var username: String
    var imapHost: String
    var imapPort: Int = 993
    var smtpHost: String
    var smtpPort: Int = 465
    var kind: AccountKind = .imap
    var colorIndex: Int = 0

    var color: Color { Theme.accountColors[colorIndex % Theme.accountColors.count] }

    /// Gmail legger sendt e-post i Sendt selv. Andre servere trenger at appen lagrer en kopi.
    var serverSavesSent: Bool { kind == .gmail }

    /// Gmail logges inn med Google (OAuth). Andre kontoer bruker passord.
    var usesGoogleLogin: Bool { kind == .gmail }

    static func blank() -> Account {
        Account(displayName: "", label: "", email: "", username: "",
                imapHost: "", smtpHost: "", colorIndex: 2)
    }
}
