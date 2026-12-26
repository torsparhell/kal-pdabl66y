import SwiftUI

/// Utboks på Macen (Tor 2.12.2026, som på iPhone): alt som venter på å bli sendt eller er planlagt,
/// med status. Høyreklikk for «Send nå», «Rediger» og «Slett».
struct MacOutboxView: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    /// Angreboblen etter sletting, som på iPhone (designgjennomgang 20.12.2026: ingen «Slette e-posten?»)
    @State private var angre: Angring?
    /// Planlagt e-post som skal sendes før tiden: spør først, som på iPhone (Tor 13.12.2026, skisse gj-b11-08)
    @State private var sendingEarly: OutboxEntry?

    var body: some View {
        List {
            ForEach(mail.utboksliste) { entry in
                row(entry)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) { if entry.delivered != true { mail.editOutbox(entry.id) } }
                    .contextMenu {
                        if entry.delivered != true {
                            Button { sendNow(entry) } label: { Label("Send nå", systemImage: "paperplane") }
                        }
                        if entry.delivered != true {
                            Button { mail.editOutbox(entry.id) } label: { Label("Rediger", systemImage: "pencil") }
                        }
                        Button(role: .destructive) { slett(entry) } label: { Label("Slett", systemImage: "trash") }
                    }
            }
        }
        .listStyle(.inset)
        .overlay {
            if mail.utboksliste.isEmpty {
                ContentUnavailableView("Utboksen er tom", systemImage: "tray",
                                       description: Text("Alt du har sendt, er kommet fram."))
            }
        }
        .task { await mail.syncScheduled(); await mail.syncPlanlagtAndre() }
        .navigationTitle("Utboks")
        // Som på iPhone: «3 i utboksen» ved «Send alle nå» øverst til høyre (Tor 12.12.2026)
        .navigationSubtitle(mail.utboksliste.contains(where: { $0.delivered != true })
                            ? "\(mail.utboksliste.filter { $0.delivered != true }.count) i utboksen" : "")
        .toolbar {
            if mail.utboksliste.contains(where: { $0.delivered != true }) {
                ToolbarItem {
                    Button { Task { await mail.flushOutbox() } } label: {
                        Label("Send alle nå", systemImage: "paperplane")
                    }
                    .help("Send alt som venter, nå")
                }
            }
        }
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        // «Send nå» på en planlagt e-post spør først, som på iPhone (Tor 13.12.2026, skisse gj-b11-08)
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

    /// Slett med en gang, med angreboble (designgjennomgang 20.12.2026)
    private func slett(_ entry: OutboxEntry) {
        guard let a = mail.slettFraUtboksMedAngre(entry.id) else { return }
        withAnimation { angre = a }
    }

    /// «Send nå»: planlagte e-poster spør først, resten sendes som før
    private func sendNow(_ entry: OutboxEntry) {
        if entry.erPlanlagt {
            sendingEarly = entry
        } else {
            mail.retryOutbox(entry.id)
        }
    }

    private func row(_ entry: OutboxEntry) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(recipients(entry))
                    .font(.headline)
                Spacer(minLength: 6)
                Text(entry.created, format: .dateTime.hour().minute())
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Text(entry.subject.isEmpty ? "(uten emne)" : entry.subject)
                .font(.subheadline)
            status(entry)
                .font(.callout)
            // Påminn meg hvis ingen svarer, som på iPhone (Tor 11.12.2026, skisse A)
            FolgOppLinje(entry: entry)
            // Synlige knapper på raden, ikke bare høyreklikk (gk-brev-4-14)
            HStack(spacing: 14) {
                if entry.delivered != true {
                    Button { sendNow(entry) } label: { Label("Send nå", systemImage: "paperplane") }
                    Button { mail.editOutbox(entry.id) } label: { Label("Rediger", systemImage: "pencil") }
                }
                Button(role: .destructive) { slett(entry) } label: { Label("Slett", systemImage: "trash") }
            }
            .buttonStyle(.borderless)
            .font(.callout)
            .padding(.top, 2)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .contain)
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
                    .foregroundStyle(.orange)
                HStack {
                    if let feil = AdresseSjekk.ugyldige((entry.recipients + entry.cc + entry.bcc).map(\.address)).first,
                       let riktig = AdresseSjekk.forslag(feil) {
                        Button("Bruk \(riktig) og send") { mail.rettAdresse(entry.id, feil: feil, riktig: riktig) }
                            .buttonStyle(.borderedProminent)
                    }
                    Button("Rediger") { mail.editOutbox(entry.id) }
                }
                .controlSize(.small)
            }
        } else if entry.attempts == 0 {
            Label("Sender", systemImage: "paperplane")
                .foregroundStyle(.secondary)
        } else {
            Label("Venter på nett · \(entry.attempts) forsøk", systemImage: "wifi.slash")
                .foregroundStyle(.secondary)
        }
    }
}
