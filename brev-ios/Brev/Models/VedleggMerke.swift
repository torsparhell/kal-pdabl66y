import SwiftUI

/// Vedleggsmerket i lista: binders og filnavn i appens farge, så det synes med en gang at
/// e-posten (eller samtalen) har vedlegg (Tor 29.11 og 5.12.2026: vedlegg var alt for lite synlige).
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

    var body: some View {
        if let første = navn.first.map { Self.lesbart($0) } {
            Label(navn.count > 1 ? "\(første)  +\(navn.count - 1)" : første, systemImage: "paperclip")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                // Aldri ellipse: langt navn brytes over flere linjer (Tor 11.12.2026)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Theme.accent.opacity(0.14), in: Capsule())
                .accessibilityLabel(navn.count == 1 ? "Vedlegg: \(første)" : "\(navn.count) vedlegg")
        }
    }
}
