import SwiftUI
import SwiftMail

/// «Påminn meg hvis ingen svarer» rett på e-posten du nettopp sendte (Tor 11.12.2026, skisse A).
/// Valget fantes bare under Send senere i skrivevinduet, og der så Tor det aldri. Linja ligger under
/// teksten på det sendte kortet i samtalen (iPhone) og på raden i Utboks (Mac), og blir stående etter «Sendt».
/// Samme påminnelser som før (OppfolgingStore) – den forsvinner av seg selv når noen svarer.
struct FolgOppLinje: View {
    let entry: OutboxEntry
    @ObservedObject private var store = OppfolgingStore.shared

    private var aktiv: Oppfolging? {
        guard let mid = entry.messageID else { return nil }
        return store.all.first { $0.messageID == mid }
    }

    var body: some View {
        if entry.messageID != nil, entry.lastError == nil {
            Menu {
                ForEach(OppfolgingStore.choices(), id: \.date) { valg in
                    Button {
                        store.settPaminnelse(for: entry, due: valg.date)
                    } label: {
                        Label("Påminn meg \(valg.title.lowercased())", systemImage: "bell")
                    }
                }
                if let aktiv {
                    Button(role: .destructive) { store.remove(aktiv.id) } label: {
                        Label("Fjern påminnelsen", systemImage: "bell.slash")
                    }
                }
            } label: {
                Group {
                    if let aktiv {
                        Label("Påminner \(aktiv.due.formatted(.dateTime.weekday(.abbreviated).day().month(.defaultDigits))) hvis ingen svarer",
                              systemImage: "bell.fill")
                    } else {
                        Label("Påminn meg hvis ingen svarer", systemImage: "bell")
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Theme.accent)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .sensoryFeedback(.selection, trigger: aktiv?.due)
            .accessibilityHint("Velg når Brev skal minne deg på å følge opp")
        }
    }
}

extension OppfolgingStore {
    /// Ny eller flyttet påminnelse for en sendt e-post
    func settPaminnelse(for entry: OutboxEntry, due: Date) {
        guard let mid = entry.messageID else { return }
        if let eksisterende = all.first(where: { $0.messageID == mid }) {
            snooze(eksisterende.id, until: due)
            return
        }
        let first = entry.recipients.first ?? entry.cc.first
        add(Oppfolging(messageID: mid, accountID: entry.accountID, subject: entry.subject,
                       to: first.map { NameBook.display($0) } ?? "mottakeren",
                       toAddress: first?.address ?? "", due: due))
    }
}
