import SwiftUI
import SwiftMail

/// «Følg opp» rett på angre-boblen etter Send (Tor 15.12.2026): Brev minner deg på e-posten hvis ingen
/// har svart innen dagene du velger. Samme valg og påminnelser som linja på det sendte kortet
/// (FolgOppLinje / OppfolgingStore). Angrer du sendingen, fjernes påminnelsen med e-posten. Felles for iPhone og Mac.
struct FolgOppKnapp: View {
    let entryID: UUID
    @EnvironmentObject private var mail: MailStore
    @ObservedObject private var store = OppfolgingStore.shared

    private var entry: OutboxEntry? { mail.outbox.first { $0.id == entryID } }

    private var aktiv: Oppfolging? {
        guard let mid = entry?.messageID else { return nil }
        return store.all.first { $0.messageID == mid }
    }

    var body: some View {
        if let entry, entry.messageID != nil {
            Menu {
                ForEach(OppfolgingStore.choices(), id: \.date) { valg in
                    Button {
                        store.settPaminnelse(for: entry, due: valg.date)
                    } label: {
                        Label("Påminn meg \(valg.title.lowercased()) hvis ingen svarer", systemImage: "bell")
                    }
                }
                if let aktiv {
                    Button(role: .destructive) { store.remove(aktiv.id) } label: {
                        Label("Fjern påminnelsen", systemImage: "bell.slash")
                    }
                }
            } label: {
                Label(aktiv == nil ? "Følg opp" : "Følger opp", systemImage: aktiv == nil ? "bell" : "bell.fill")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .sensoryFeedback(.selection, trigger: aktiv?.due)
            .accessibilityHint("Velg når Brev skal minne deg på å følge opp hvis ingen svarer")
        }
    }
}
