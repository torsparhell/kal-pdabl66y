import SwiftUI

/// Ett svar på en møteinvitasjon som én kort linje i samtalen (Tor 16.12.2026, skissen godkjent):
/// svaret som symbol, møtet og når det er. Trykk viser hele kortet med uka, som før.
/// Brukes når samtalen bare består av møtesvar (se `MailStore.svarOppsummering`), på iPhone og Mac.
struct MoteSvarLinje: View {
    let item: MailItem
    /// Invitasjonen i e-posten, når den er hentet
    let invitasjon: Invitation?
    let onTrykk: () -> Void

    private var svar: (svar: Invitation.Response, tittel: String)? { MailStore.kalenderSvar(item.subject) }

    var body: some View {
        Button(action: onTrykk) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: Self.symbol(svar?.svar))
                    .foregroundStyle(Self.farge(svar?.svar))
                VStack(alignment: .leading, spacing: 2) {
                    Text(invitasjon?.title ?? svar?.tittel ?? item.subject)
                        .font(.body.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(invitasjon.map(Self.tid) ?? " ")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .redacted(reason: invitasjon == nil ? .placeholder : [])
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote)
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Self.ord(svar?.svar)) på \(invitasjon?.title ?? svar?.tittel ?? item.subject)")
        .accessibilityHint("Viser hele svaret")
    }

    static func symbol(_ r: Invitation.Response?) -> String {
        switch r {
        case .accepted: return "checkmark.circle.fill"
        case .declined: return "xmark.circle.fill"
        default: return "questionmark.circle.fill"
        }
    }

    /// Nei er grått, ikke rødt (rødt stresser, Tor 12.12.2026)
    static func farge(_ r: Invitation.Response?) -> Color {
        switch r {
        case .accepted: return .green
        case .declined: return .secondary
        default: return .orange
        }
    }

    static func ord(_ r: Invitation.Response?) -> String {
        switch r {
        case .accepted: return "Ja"
        case .declined: return "Nei"
        default: return "Kanskje"
        }
    }

    /// «ons. 3. feb 2027 kl. 09:00», heldagsmøter uten klokkeslett
    static func tid(_ inv: Invitation) -> String {
        (inv.allDay ? dagFormat : tidFormat).string(from: inv.start)
    }
    /// Lages én gang, ikke per rad (gk-brev-3-26)
    private static let dagFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEE d. MMM yyyy"; return f
    }()
    private static let tidFormat: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEE d. MMM yyyy 'kl.' HH:mm"; return f
    }()
}
