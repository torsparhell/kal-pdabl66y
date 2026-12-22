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
                // Aldri linjeskift i mottakeren eller datoen (Tor 23.12.2026). Er det plass, står alt på én linje. Ellers får
                // mottakeren hele bredden, og knappene står ved datoen
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) {
                        viktig
                        detaljknapp { (Text(mottakere).foregroundStyle(Theme.accent) + Text(" · " + dato).foregroundStyle(.secondary)).font(.subheadline) }
                        Spacer(minLength: 4)
                        knapper
                    }
                    toLinjer(mottakere, .subheadline)
                    toLinjer(mottakere, .footnote)   // lange adresser uten navn, som bilagsadressen til Fiken
                    toLinjer(mottakere, .caption)
                    toLinjer(kortMottaker, .subheadline)
                }
            }
        }
    }

    private var dato: String { DateText.topp(item.date) }

    @ViewBuilder private var viktig: some View {
        if item.erViktig { ViktigMerke().padding(.trailing, 6) }
    }

    /// Bare det etter «@» når adressen er lengre enn hele linja. Hele adressen står ett trykk unna
    private var kortMottaker: String {
        guard let krøll = mottakere.lastIndex(of: "@") else { return mottakere }
        return "Til: " + mottakere[mottakere.index(after: krøll)...]
    }

    private func toLinjer(_ tekst: String, _ skrift: Font) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            detaljknapp { Text(tekst).font(skrift).foregroundStyle(Theme.accent) }
                .padding(.vertical, -4)
            HStack(spacing: 0) {
                viktig
                detaljknapp { Text(dato).font(.subheadline).foregroundStyle(.secondary) }
                Spacer(minLength: 4)
                knapper
            }
        }
    }

    private func detaljknapp<T: View>(@ViewBuilder _ tekst: () -> T) -> some View {
        Button(action: visDetaljer) {
            // Bare med svært stor skrift, der ingen av de fem passer, brytes teksten – den kuttes aldri
            tekst()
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
                .frame(width: 44, height: 44)   // trykkflaten; tar 32 av høyden
                .contentShape(Rectangle())
                .padding(.vertical, -6)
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
                .frame(width: 44, height: 44)   // trykkflaten; tar 32 av høyden
                .contentShape(Rectangle())
                .padding(.vertical, -6)
        }
        .accessibilityLabel("Valg for denne e-posten")
    }
}
