import SwiftUI

/// Utboks (Tor 1.12.2026): alt som venter på å bli sendt, med status, så du alltid vet hva som er sendt.
/// Trykk eller sveip for «Send nå», «Rediger» og «Slett», som i Apple Mail og Spark.
struct OutboxView: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @Environment(\.dismiss) private var dismiss
    @State private var deleting: OutboxEntry?
    /// Planlagt e-post som skal sendes før tiden: spør først (Tor 13.12.2026, skisse gj-b11-08)
    @State private var sendingEarly: OutboxEntry?

    var body: some View {
        NavigationStack {
            List {
                ForEach(mail.outbox) { entry in
                    // Trykk på e-posten for å rette den (Tor 2.12.2026: trykk gjorde ingenting)
                    Button { if entry.delivered != true { edit(entry) } } label: { row(entry) }
                        .buttonStyle(.plain)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { deleting = entry } label: {
                                Label("Slett", systemImage: "trash")
                            }
                            if entry.delivered != true {
                                Button { edit(entry) } label: {
                                    Label("Rediger", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                        }
                        // Ikke helt sveip: et langt sveip skal ikke sende en planlagt e-post ved et uhell,
                        // og «Send nå» vises ikke på det som allerede er sendt (Tor 13.12.2026, skisse gj-b11-08)
                        .swipeActions(edge: .leading, allowsFullSwipe: false) {
                            if entry.delivered != true {
                                Button { sendNow(entry) } label: {
                                    Label("Send nå", systemImage: "paperplane")
                                }
                                .tint(Theme.accent)
                            }
                        }
                        .contextMenu {
                            if entry.delivered != true {
                                Button { sendNow(entry) } label: { Label("Send nå", systemImage: "paperplane") }
                            }
                            if entry.delivered != true {
                                Button { edit(entry) } label: { Label("Rediger", systemImage: "pencil") }
                            }
                            Button(role: .destructive) { deleting = entry } label: { Label("Slett", systemImage: "trash") }
                        }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if mail.outbox.isEmpty {
                    ContentUnavailableView("Utboksen er tom", systemImage: "tray",
                                           description: Text("Alt du har sendt, er kommet fram."))
                }
            }
            .refreshable { await mail.flushOutbox() }
            .task { await mail.syncScheduled() }
            .navigationTitle("Utboks")
            .navigationSubtitle(venter > 0 ? "\(venter) i utboksen" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Ferdig") { dismiss() }
                }
                // «Send alle nå» øverst til høyre, ved «3 i utboksen», ikke nederst der tommelen hviler.
                // Sender med en gang uten å spørre (Tor 12.12.2026, designvalg fra feiljakten)
                if venter > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { Task { await mail.flushOutbox() } } label: {
                            Label("Send alle nå", systemImage: "paperplane")
                        }
                    }
                }
            }
            .confirmationDialog("Slette e-posten?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { entry in
                Button("Slett uten å sende", role: .destructive) {
                    mail.removeFromOutbox(entry.id)
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                }
            } message: { entry in
                Text(entry.delivered == true
                     ? "E-posten er allerede sendt. Bare kopien i Sendt blir ikke lagret."
                     : "«\(entry.subject.isEmpty ? "(uten emne)" : entry.subject)» blir ikke sendt.")
            }
            // «Send nå» på en planlagt e-post spør først (Tor 13.12.2026, skisse gj-b11-08)
            .confirmationDialog(sendingEarly.map(\.sendNaaTittel) ?? "",
                                isPresented: Binding(get: { sendingEarly != nil }, set: { if !$0 { sendingEarly = nil } }),
                                titleVisibility: .visible, presenting: sendingEarly) { entry in
                if let after = entry.sendAfter {
                    Button("Send nå i stedet for \(after.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))") {
                        mail.retryOutbox(entry.id)
                    }
                }
                Button("Avbryt", role: .cancel) {}
            }
        }
    }

    /// «Send nå»: planlagte e-poster spør først, resten sendes som før
    private func sendNow(_ entry: OutboxEntry) {
        if entry.erPlanlagt {
            sendingEarly = entry
        } else {
            mail.retryOutbox(entry.id)
        }
    }

    /// Det som ikke er sendt ennå
    private var venter: Int { mail.outbox.filter { $0.delivered != true }.count }

    private func edit(_ entry: OutboxEntry) {
        dismiss()
        mail.editOutbox(entry.id)
    }

    private func row(_ entry: OutboxEntry) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(recipients(entry))
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(entry.created, format: .dateTime.hour().minute())
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(entry.subject.isEmpty ? "(uten emne)" : entry.subject)
                .font(.subheadline)
                .lineLimit(1)
            status(entry)
                .font(.footnote)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private func recipients(_ entry: OutboxEntry) -> String {
        let all = entry.recipients + entry.cc + entry.bcc
        guard let first = all.first else { return "(ingen mottaker)" }
        let name = NameBook.display(first)
        return all.count > 1 ? "\(name) +\(all.count - 1)" : name
    }

    @ViewBuilder
    private func status(_ entry: OutboxEntry) -> some View {
        if entry.delivered == true {
            Label("Sendt · kopien lagres i Sendt", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        } else if entry.scheduled == true, let after = entry.sendAfter, after > Date() {
            Label("Planlagt: \(after.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))",
                  systemImage: "calendar.badge.clock")
                .foregroundStyle(Theme.accent)
        } else if let after = entry.sendAfter, after > Date() {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let left = max(0, Int(after.timeIntervalSince(context.date).rounded(.up)))
                Label("Sendes om \(left) s (angre er mulig)", systemImage: "clock")
                    .foregroundStyle(.secondary)
            }
        } else if let error = entry.lastError {
            VStack(alignment: .leading, spacing: 6) {
                Label("Ikke sendt: \(error)", systemImage: "exclamationmark.circle.fill")
                    .foregroundStyle(.red)
                // Åpenbar feil i adressen: rett og send med ett trykk
                if let feil = AdresseSjekk.ugyldige((entry.recipients + entry.cc + entry.bcc).map(\.address)).first,
                   let riktig = AdresseSjekk.forslag(feil) {
                    Button { mail.rettAdresse(entry.id, feil: feil, riktig: riktig) } label: {
                        Label("Bruk \(riktig) og send", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else {
                    Text("Trykk for å rette den").foregroundStyle(.secondary)
                }
            }
        } else if entry.attempts == 0 {
            Label("Sender …", systemImage: "paperplane")
                .foregroundStyle(.secondary)
        } else {
            Label("Venter på nett · \(entry.attempts) forsøk", systemImage: "wifi.slash")
                .foregroundStyle(.secondary)
        }
    }
}
