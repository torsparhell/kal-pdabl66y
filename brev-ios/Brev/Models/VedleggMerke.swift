import SwiftUI

/// Vedleggsmerket i lista: binders i appens farge ved klokkeslettet, så det synes at e-posten (eller samtalen)
/// har vedlegg (Tor 29.11 og 5.12.2026: vedlegg var alt for lite synlige).
/// Delt mellom iPhone og Mac.
struct VedleggMerke: View {
    let navn: [String]

    /// Maskinlagde filnavn («9C31AD498E15B6428…-fe3f5.templateTenant») vises som et lesbart navn (Tor 16.12.2026)
    /// Innholdstypen avgjør når filendelsen er rar («.templateTenant» som egentlig er et bilde av en kvittering).
    static func lesbart(_ navn: String, type: String? = nil) -> String {
        guard navn.range(of: "[0-9A-Fa-f]{16,}", options: .regularExpression) != nil else { return navn }
        let ext = (navn as NSString).pathExtension.lowercased()
        let t = type?.lowercased() ?? ""
        if ["jpg", "jpeg", "png", "heic", "heif", "gif"].contains(ext) || t.hasPrefix("image/") { return "Bilde" }
        if ext == "pdf" || t.hasPrefix("application/pdf") { return "PDF" }
        return "Vedlegg"
    }

    /// Bare binders (Tor 22.12.2026: «Kanskje vedleggnavnet ikke trenger være synlig på forsiden»). Navnene står i e-posten
    var body: some View {
        if !navn.isEmpty {
            Image(systemName: "paperclip")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .accessibilityLabel("Vedlegg: " + navn.map { Self.lesbart($0) }.joined(separator: ", "))
                .help(navn.map { Self.lesbart($0) }.joined(separator: "\n"))
        }
    }
}
