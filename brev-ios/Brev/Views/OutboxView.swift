import SwiftUI
import Felles

/// Utboks (Tor 1.12.2026): alt som venter på å bli sendt, med status, så du alltid vet hva som er sendt.
/// Trykk eller sveip for «Send nå», «Rediger» og «Slett», som i Apple Mail og Spark.
struct OutboxView: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @Environment(\.dismiss) private var dismiss
    /// Angreboblen etter sletting (designgjennomgang 20.12.2026: ingen «Slette e-posten?»)
    @State private var angre: Angring?
    /// Planlagt e-post som skal sendes før tiden: spør først (Tor 13.12.2026, skisse gj-b11-08)
    @State private var sendingEarly: OutboxEntry?

    var body: some View {
        NavigationStack {
            List {
                ForEach(mail.utboksliste) { entry in
                    // Trykk på e-posten for å rette den (Tor 2.12.2026: trykk gjorde ingenting)
                    HStack(spacing: 4) {
                        Button { if entry.delivered != true { edit(entry) } } label: { row(entry) }
                            .buttonStyle(.plain)
                        // Synlig vei til valgene, ikke bare sveip (Tor 11.12.2026; unntaket gjelder bare e-postlista)
                        Menu { valg(entry) } label: {
                            Image(systemName: "ellipsis").foregroundStyle(.secondary)
                                .frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Flere valg")
                    }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { slett(entry) } label: {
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
                        .contextMenu { valg(entry) }
                }
            }
            .listStyle(.insetGrouped)
            .overlay {
                if mail.utboksliste.isEmpty {
                    ContentUnavailableView("Utboksen er tom", systemImage: "tray",
                                           description: Text("Alt du har sendt, er kommet fram."))
                }
            }
            .refreshable { await mail.flushOutbox() }
            .task { await mail.syncScheduled(); await mail.syncPlanlagtAndre() }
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
            .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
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

    @ViewBuilder private func valg(_ entry: OutboxEntry) -> some View {
        if entry.delivered != true {
            Button { sendNow(entry) } label: { Label("Send nå", systemImage: "paperplane") }
            Button { edit(entry) } label: { Label("Rediger", systemImage: "pencil") }
        }
        Button(role: .destructive) { slett(entry) } label: { Label("Slett", systemImage: "trash") }
    }

    /// Slett med en gang, med angreboble (designgjennomgang 20.12.2026)
    private func slett(_ entry: OutboxEntry) {
        guard let a = mail.slettFraUtboksMedAngre(entry.id) else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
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

    /// Det som ikke er sendt ennå
    private var venter: Int { mail.utboksliste.filter { $0.delivered != true }.count }

    private func edit(_ entry: OutboxEntry) {
        dismiss()
        mail.editOutbox(entry.id)
    }

    private func row(_ entry: OutboxEntry) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(recipients(entry))
                    .font(.headline)
                Spacer(minLength: 6)
                Text(entry.created, format: .dateTime.hour().minute())
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text(entry.subject.isEmpty ? "(uten emne)" : entry.subject)
                .font(.subheadline)
            status(entry)
                .font(.footnote)
        }
        .padding(.vertical, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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
                    .foregroundStyle(.orange)
                // Åpenbar feil i adressen: rett og send med ett trykk
                if let feil = AdresseSjekk.ugyldige((entry.recipients + entry.cc + entry.bcc).map(\.address)).first,
                   let riktig = AdresseSjekk.forslag(feil) {
                    Button { mail.rettAdresse(entry.id, feil: feil, riktig: riktig) } label: {
                        // KnappEtikett, ikke Label: en knapp med ramme og Label ble en høy, tom pille
                        KnappEtikett(tekst: "Bruk \(riktig) og send", symbol: "paperplane.fill", hoyde: 22)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                } else {
                    Text("Trykk for å rette den").foregroundStyle(.secondary)
                }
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
