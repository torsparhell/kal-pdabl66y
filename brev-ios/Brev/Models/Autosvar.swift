import SwiftUI
import SwiftMail

/// Automatiske svar (fraværsmeldinger o.l., Tor 6.12.2026). Kjennes igjen på feltene Auto-Submitted
/// (RFC 3834), X-Autoreply/X-Autorespond, Precedence: auto_reply og Outlooks/Gmails emner.
/// Autosvar gir ikke poeng når de arkiveres, og teller ikke som svar for «Påminn meg hvis ingen svarer».
/// Delt mellom iPhone og Mac.
extension MailItem {
    var erAutosvar: Bool {
        let felt = info.additionalFields ?? [:]
        if let a = felt["auto-submitted"]?.lowercased(), a.hasPrefix("auto-replied") { return true }
        if felt["x-autoreply"] != nil || felt["x-autorespond"] != nil || felt["x-autoreply-from"] != nil { return true }
        if let p = felt["precedence"]?.lowercased(), p.contains("auto_reply") || p.contains("auto-reply") { return true }
        if let x = felt["x-auto-response-suppress"], x.isEmpty == false, Autosvar.harEmne(info.subject) { return true }
        return Autosvar.harEmne(info.subject)
    }
}

enum Autosvar {
    private static let emner = ["automatisk svar", "automatic reply", "autosvar", "auto-svar", "fraværsmelding",
                                "fravær:", "out of office", "out of the office", "abwesenheitsnotiz", "automatische antwort",
                                "autoreply", "auto-reply", "auto reply", "frånvaro", "automatiskt svar", "fravær –", "ikke på kontoret"]

    static func harEmne(_ emne: String?) -> Bool {
        let e = (emne ?? "").trimmingCharacters(in: .whitespaces).lowercased()
        return emner.contains { e.hasPrefix($0) || e.hasPrefix("re: " + $0) || e.hasPrefix("sv: " + $0) }
    }
}

/// Lite grått merke «Autosvar» i lista og i e-posten
struct AutosvarMerke: View {
    var body: some View {
        Text("Autosvar")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(Color.secondary.opacity(0.15), in: Capsule())
            .accessibilityLabel("Automatisk svar")
    }
}
