import Foundation
import SwiftMail

/// Hjelp til e-post Brev bygger selv (reaksjoner, lesekvitteringer): adressefelt, base64 og dato,
/// slik at alt som sendes er ren ASCII. Delt mellom iPhone og Mac.
enum RaaEpost {
    static func adresse(_ a: EmailAddress) -> String {
        guard let navn = a.name?.trimmingCharacters(in: .whitespaces), !navn.isEmpty else { return "<\(a.address)>" }
        if navn.unicodeScalars.allSatisfy({ $0.isASCII }) {
            let rent = navn.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
            return "\"\(rent)\" <\(a.address)>"
        }
        return "\(navn.rfc2047EncodedHeader()) <\(a.address)>"
    }

    static func base64(_ s: String) -> String {
        Data(s.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
    }

    static func dato(_ d: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f.string(from: d)
    }

    static func nyMessageID(for avsender: EmailAddress) -> String {
        let domene = avsender.address.split(separator: "@").last.map(String.init) ?? "brev.local"
        return MessageID.generate(domain: domene).description
    }
}
