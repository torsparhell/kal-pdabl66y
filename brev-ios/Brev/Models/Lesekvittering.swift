import SwiftUI
import SwiftMail

/// Lesekvitteringer (Tor 6.12.2026), som i Outlook, Apple Mail og Thunderbird (RFC 8098).
/// Ber avsenderen om kvittering (Disposition-Notification-To), spør Brev deg først – den sendes aldri
/// av seg selv. Svaret (sendt eller ikke) merkes med $MDNSent på serveren, så du ikke blir spurt
/// igjen, heller ikke i andre e-postprogrammer. Du kan også be om kvittering når du sender selv.
/// Delt mellom iPhone og Mac.
extension MailItem {
    /// Adressen avsenderen vil ha kvitteringen til, hvis den ber om det
    var kvitteringTil: EmailAddress? {
        guard let rå = info.additionalFields?["disposition-notification-to"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rå.isEmpty else { return nil }
        let adresse: String
        if let s = rå.lastIndex(of: "<"), let e = rå.lastIndex(of: ">"), s < e {
            adresse = String(rå[rå.index(after: s)..<e])
        } else {
            adresse = rå
        }
        let ren = adresse.trimmingCharacters(in: .whitespaces)
        guard ren.contains("@"), !ren.contains(" ") else { return nil }
        return EmailAddress(name: sender?.name, address: ren)
    }

    /// Har du allerede svart på kvitteringsønsket (her eller i et annet program)?
    var kvitteringBesvart: Bool {
        let påServeren = info.flags.contains { f in
            if case .custom(let n) = f { return n.caseInsensitiveCompare("$MDNSent") == .orderedSame }
            return false
        }
        return påServeren || Lesekvittering.besvartLokalt(self)
    }
}

enum Lesekvittering {
    static let header = "Disposition-Notification-To"

    private static func nøkkel(_ item: MailItem) -> String {
        "brev.mdn." + (item.info.messageId?.description ?? item.id)
    }
    static func besvartLokalt(_ item: MailItem) -> Bool { UserDefaults.standard.bool(forKey: nøkkel(item)) }
    static func merkBesvart(_ item: MailItem) { UserDefaults.standard.set(true, forKey: nøkkel(item)) }

    /// Skal Brev spørre om kvittering for denne e-posten?
    static func skalSpørre(_ item: MailItem) -> Bool {
        guard item.kvitteringTil != nil, !item.kvitteringBesvart else { return false }
        if MailItem.egneAdresser.contains(item.senderAddress.lowercased()) { return false }
        return !Reaksjon.erReaksjon(item)
    }

    /// Kvitteringen (multipart/report, RFC 8098)
    static func lagEpost(for item: MailItem, fra avsender: EmailAddress, til mottaker: EmailAddress) -> String {
        let grense = "Brev-Kvittering-" + UUID().uuidString
        let emne = Emne.utenSpamMerke(item.info.subject ?? "").trimmingCharacters(in: .whitespaces)
        let dato = DateFormatter.localizedString(from: item.date, dateStyle: .medium, timeStyle: .short)
        let tekst = "E-posten «\(emne)» som du sendte \(dato), er åpnet av \(avsender.name ?? avsender.address).\r\n\r\n"
            + "Det betyr bare at den er vist på skjermen, ikke at den er lest eller forstått.\r\n"
        var rapport = "Reporting-UA: Brev; Brev\r\n"
        rapport += "Final-Recipient: rfc822;\(avsender.address)\r\n"
        if let mid = item.info.messageId?.description { rapport += "Original-Message-ID: \(mid)\r\n" }
        rapport += "Disposition: manual-action/MDN-sent-manually; displayed\r\n"

        var h = ""
        h += "From: \(RaaEpost.adresse(avsender))\r\n"
        h += "To: \(RaaEpost.adresse(mottaker))\r\n"
        h += "Subject: \(("Lest: " + emne).rfc2047EncodedHeader())\r\n"
        h += "Date: \(RaaEpost.dato())\r\n"
        h += "Message-ID: \(RaaEpost.nyMessageID(for: avsender))\r\n"
        if let mid = item.info.messageId?.description {
            h += "In-Reply-To: \(mid)\r\nReferences: \(mid)\r\n"
        }
        h += "Auto-Submitted: auto-replied\r\n"
        h += "MIME-Version: 1.0\r\n"
        h += "Content-Type: multipart/report; report-type=disposition-notification; boundary=\"\(grense)\"\r\n\r\n"
        h += "--\(grense)\r\nContent-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(RaaEpost.base64(tekst))\r\n"
        h += "--\(grense)\r\nContent-Type: message/disposition-notification\r\n\r\n\(rapport)\r\n"
        h += "--\(grense)--\r\n"
        return h
    }
}

/// «Kari ber om lesekvittering» – oransje rad over teksten, som signaturvarselet
struct LesekvitteringRad: View {
    let item: MailItem
    @EnvironmentObject var mail: MailStore
    @State private var ferdig: String?
    @State private var sender = false
    @State private var feil: String?
    @State private var skjult = false

    var body: some View {
        if !skjult, ferdig != nil || Lesekvittering.skalSpørre(item) {
            VStack(alignment: .leading, spacing: 8) {
                if let ferdig {
                    Label(ferdig, systemImage: "checkmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.green)
                } else {
                    Label("\(item.senderName) ber om lesekvittering", systemImage: "envelope.badge")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.orange)
                    HStack(spacing: 8) {
                        Button {
                            send()
                        } label: {
                            HStack(spacing: 4) {
                                if sender { ProgressView().controlSize(.small) }
                                Text("Send kvittering")
                            }
                            .frame(maxWidth: .infinity, minHeight: 30)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(sender)
                        Button {
                            avslå()
                        } label: {
                            Text("Ikke send").frame(maxWidth: .infinity, minHeight: 30)
                        }
                        .buttonStyle(.bordered)
                        .disabled(sender)
                    }
                    if let feil {
                        Label(feil, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
                    }
                }
            }
            .padding(10)
            .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .sensoryFeedback(.success, trigger: ferdig)
            .task(id: ferdig) {
                guard ferdig != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                withAnimation(.snappy) { skjult = true }
            }
        }
    }

    private func send() {
        sender = true
        feil = nil
        Task {
            do {
                try await mail.sendKvittering(for: item)
                withAnimation(.snappy) { ferdig = "Kvitteringen er sendt" }
            } catch {
                feil = "Ble ikke sendt: " + MailStore.describe(error)
            }
            sender = false
        }
    }

    private func avslå() {
        Lesekvittering.merkBesvart(item)
        Task { await mail.merkKvitteringBesvart(item) }
        withAnimation(.snappy) { skjult = true }
    }
}
