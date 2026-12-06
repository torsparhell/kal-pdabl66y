import SwiftUI
import SwiftMail

/// Flagg i farger som synkes (Tor 6.12.2026). «Fest» i Brev er det samme som stjerne i Gmail og
/// flagg i Apple Mail og Outlook (IMAP \Flagged), og har alltid vært synket begge veier.
/// Apple Mail lagrer i tillegg fargen som tre nøkkelord ($MailFlagBit0–2) på serveren; Brev leser
/// og skriver dem på samme måte, så fargen er lik i Brev, Apple Mail og andre programmer som bruker dem.
/// Delt mellom iPhone og Mac.
enum Flaggfarge: Int, CaseIterable, Identifiable {
    case rød = 0, oransje, gul, grønn, blå, lilla, grå
    var id: Int { rawValue }

    var navn: String {
        switch self {
        case .rød: return "Rød"
        case .oransje: return "Oransje"
        case .gul: return "Gul"
        case .grønn: return "Grønn"
        case .blå: return "Blå"
        case .lilla: return "Lilla"
        case .grå: return "Grå"
        }
    }

    var farge: Color {
        switch self {
        case .rød: return .red
        case .oransje: return .orange
        case .gul: return .yellow
        case .grønn: return .green
        case .blå: return .blue
        case .lilla: return .purple
        case .grå: return .gray
        }
    }

    static let nøkkelord = ["$MailFlagBit0", "$MailFlagBit1", "$MailFlagBit2"]

    /// Fargen ut fra nøkkelordene serveren har
    static func biter(_ flags: [Flag]) -> Int {
        var b = 0
        for f in flags {
            guard case .custom(let navn) = f else { continue }
            for (i, ord) in nøkkelord.enumerated() where navn.caseInsensitiveCompare(ord) == .orderedSame { b |= 1 << i }
        }
        return b
    }
}

extension MailItem {
    /// Fargen på flagget (bare når e-posten er festet). Uten farge = rød, som i Apple Mail.
    var flaggfarge: Flaggfarge {
        Flaggfarge(rawValue: flaggBiter ?? Flaggfarge.biter(info.flags)) ?? .rød
    }

    /// Fargen merket til appens vanlige festefarge når ingen farge er valgt (rød = ingen biter)
    var harValgtFarge: Bool { (flaggBiter ?? Flaggfarge.biter(info.flags)) != 0 }
}

/// Festemerket i lista: appens festefarge, eller fargen du (eller Apple Mail) har valgt
struct FestMerke: View {
    let item: MailItem
    var body: some View {
        Image(systemName: "pin.fill")
            .font(.caption)
            .foregroundStyle(item.harValgtFarge ? item.flaggfarge.farge : Theme.flag)
            .accessibilityLabel(item.harValgtFarge ? "Festet, \(item.flaggfarge.navn.lowercased())" : "Festet")
    }
}

/// Undermeny «Farge» ved Fest/Løsne (langt trykk / høyreklikk)
struct FlaggfargeMeny: View {
    let item: MailItem
    @EnvironmentObject var mail: MailStore
    var body: some View {
        Menu {
            ForEach(Flaggfarge.allCases) { f in
                Button {
                    Task { await mail.settFlaggfarge(f, på: item) }
                } label: {
                    Label(f.navn, systemImage: item.isFlagged && item.flaggfarge == f ? "checkmark.circle.fill" : "circle.fill")
                }
                .tint(f.farge)
            }
        } label: {
            Label("Fest med farge", systemImage: "paintpalette")
        }
    }
}
