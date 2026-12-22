import SwiftUI
import SwiftMail

/// Toppen av en åpen e-post (Tor 22.12.2026, tegnet skisse): navnet har hele bredden, og «Til» og datoen står under,
/// med Svar og prikkene til høyre. Kontoprikken sitter på avataren og tar ikke egen plass.
struct EpostTopp: View {
    let item: MailItem
    let message: Message?
    /// Kontoen e-posten ligger i, når det er flere enn én
    let konto: Account?
    let mottakere: String
    @Binding var compose: ComposeContext?
    let visDetaljer: () -> Void
    let visOriginal: () -> Void
    @EnvironmentObject var mail: MailStore

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: item.senderName, key: item.senderAddress, size: 38)
                .overlay(alignment: .bottomTrailing) {
                    if let konto {
                        Circle().fill(konto.color).frame(width: 10, height: 10)
                            .overlay(Circle().stroke(Theme.card, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                            .accessibilityLabel(konto.label)
                    }
                }
            VStack(alignment: .leading, spacing: 0) {
                Text(item.senderName)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 0) {
                    if item.erViktig { ViktigMerke().padding(.trailing, 6) }
                    linje
                    Spacer(minLength: 4)
                    knapper
                }
            }
        }
    }

    private var linje: some View {
        Button(action: visDetaljer) {
            // Én sammensatt tekst: blir det trangt, brytes den over to linjer i stedet for å kuttes
            (Text(mottakere).foregroundStyle(Theme.accent)
                + Text(" · " + DateText.topp(item.date)).foregroundStyle(.secondary))
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mottakere), \(DateText.long.string(from: item.date))")
        .accessibilityHint("Viser mottakerne og hele datoen")
    }

    @ViewBuilder private var knapper: some View {
        // Svar synlig i kortet, ikke bare bak prikkene (Tor 8.12.2026).
        // Samme knapp som nederst: spør om Svar eller Svar alle når flere fikk e-posten (Tor 12.12.2026)
        ReplyButton(item: item, message: message, compose: $compose) {
            Image(systemName: "arrowshape.turn.up.left")
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        Menu {
            Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: false) } } label: {
                Label("Svar", systemImage: "arrowshape.turn.up.left")
            }
            if !item.andreMottakere.isEmpty {
                Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: true) } } label: {
                    Label("Svar alle", systemImage: "arrowshape.turn.up.left.2")
                }
            }
            Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .forward(item, $0) } } label: {
                Label("Videresend", systemImage: "arrow.right")
            }
            if message != nil {
                Section {
                    Button(action: visOriginal) { Label("Vis original", systemImage: "doc.plaintext") }
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.secondary)
                .frame(width: 44, height: 32)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Valg for denne e-posten")
    }
}
