import SwiftUI

/// Viktig / haster (Tor 6.12.2026): feltene Importance, X-Priority og Priority som Outlook, Apple Mail,
/// Thunderbird og Gmail bruker. Brev viser et rødt «!» i lista og i e-posten, og kan merke egne
/// e-poster som viktige. Delt mellom iPhone og Mac.
extension MailItem {
    var erViktig: Bool {
        let felt = info.additionalFields ?? [:]
        if let v = felt["importance"]?.lowercased(), v.contains("high") { return true }
        if let v = felt["x-priority"]?.trimmingCharacters(in: .whitespaces), let tall = v.first?.wholeNumberValue,
           tall == 1 || tall == 2 { return true }
        if let v = felt["priority"]?.lowercased(), v.contains("urgent") { return true }
        if let v = felt["x-msmail-priority"]?.lowercased(), v.contains("high") { return true }
        return false
    }
}

enum Viktighet {
    /// Feltene som gjør e-posten viktig hos mottakeren, uansett e-postprogram
    static let felt: [String: String] = [
        "Importance": "High",
        "X-Priority": "1 (Highest)",
        "Priority": "urgent",
        "X-MSMail-Priority": "High",
    ]
}

/// Det røde utropstegnet (som i Mail og Outlook)
struct ViktigMerke: View {
    var body: some View {
        Image(systemName: "exclamationmark")
            .font(.caption.weight(.heavy))
            .foregroundStyle(.red)
            .accessibilityLabel("Viktig")
            .help("Avsenderen har merket e-posten som viktig")
    }
}
