import SwiftUI
import SwiftMail

/// E-postreaksjoner (Tor 6.12.2026: «Brev må støtte reaksjoner»). Delt mellom iPhone og Mac.
///
/// Gmail sender en reaksjon som et vanlig svar (In-Reply-To = e-posten det reageres på) med en
/// egen del `text/vnd.google.email-reaction+json` ({"version":1,"emoji":"👍"}) mellom en tekst- og
/// en HTML-del, så andre e-postprogrammer viser «… reagerte med 👍». Den åpne standarden RFC 9078
/// bruker i stedet en tekstdel med `Content-Disposition: reaction`. Brev leser begge og sender
/// Gmails format (det Gmail, Apple Mail-brukere med Gmail og Outlook-mottakere viser best).
///
/// Outlook-reaksjoner går bare mellom Exchange-kontoer; til andre kommer de som en vanlig e-post.
enum Reaksjon {
    static let googleType = "text/vnd.google.email-reaction+json"
    /// Hurtigvalget, som tapback i Meldinger
    static let hurtig = ["👍", "❤️", "😂", "😮", "😢", "🙏", "🎉", "😊"]

    /// Er e-posten en reaksjon? Ser bare på strukturen serveren oppgir, så det virker i lista
    /// uten å hente innholdet.
    static func erReaksjon(_ item: MailItem) -> Bool {
        guard item.info.inReplyTo != nil else { return false }
        return item.info.parts.contains(where: erReaksjonsdel)
    }

    static func erReaksjonsdel(_ part: MessagePart) -> Bool {
        let type = part.contentType.lowercased()
        if type.hasPrefix(googleType) { return true }
        if let d = part.disposition?.lowercased(), d == "reaction" || d.hasPrefix("reaction;") {
            return type.hasPrefix("text/plain")
        }
        return false
    }

    /// Emojien i en hentet reaksjon (nil hvis den ikke er gyldig)
    static func emoji(i message: Message) -> String? {
        for part in message.parts where erReaksjonsdel(part) {
            guard let tekst = part.textContent
                    ?? part.decodedData().flatMap({ String(data: $0, encoding: .utf8) }) else { continue }
            if part.contentType.lowercased().hasPrefix(googleType) {
                if let data = tekst.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let e = json["emoji"] as? String, erEnEmoji(e) {
                    return e
                }
            } else {
                // RFC 9078: én linje med emojier skilt med mellomrom – vi viser den første
                let første = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
                    .split(whereSeparator: \.isWhitespace).first.map(String.init) ?? ""
                if erEnEmoji(første) { return første }
            }
        }
        return nil
    }

    static func erEnEmoji(_ s: String) -> Bool {
        guard s.count == 1, let c = s.first else { return false }
        return c.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.properties.isEmoji && $0.value > 0xFF }
    }

    /// Reaksjonene på denne e-posten blant e-postene i samtalen
    static func på(_ mål: MailItem, i samtale: [MailItem]) -> [MailItem] {
        guard let mid = mål.info.messageId?.description else { return [] }
        return samtale.filter { erReaksjon($0) && $0.info.inReplyTo?.description == mid }
    }

    /// Samtalen uten reaksjonene (de vises som merker under e-posten de hører til).
    /// Er alt reaksjoner (e-posten det ble reagert på er ikke hentet), vises de som vanlige kort.
    static func utenReaksjoner(_ samtale: [MailItem]) -> [MailItem] {
        let vanlige = samtale.filter { !erReaksjon($0) }
        return vanlige.isEmpty ? samtale : vanlige
    }

    /// Kan du reagere på e-posten? Samme grenser som Gmail: ikke e-postlister og nyhetsbrev, ikke
    /// når du bare fikk den som Bcc, og ikke når den har mer enn 20 mottakere.
    static func kanReagere(_ item: MailItem) -> Bool {
        guard item.info.messageId != nil, !erReaksjon(item) else { return false }
        let felt = item.info.additionalFields ?? [:]
        if felt["list-id"] != nil || felt["list-unsubscribe"] != nil { return false }
        if let auto = felt["auto-submitted"]?.lowercased(), auto != "no" { return false }
        let mottakere = MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)
        if mottakere.count > 20 { return false }
        let egne = MailItem.egneAdresser
        let fraMeg = egne.contains(item.senderAddress.lowercased())
        return fraMeg || mottakere.contains { egne.contains($0.address.lowercased()) }
    }

    // MARK: Sende

    /// Bygger reaksjons-e-posten (RFC 822, CRLF, bare ASCII – tekstdelene er base64).
    static func lagEpost(emoji: String, til mål: MailItem, fra avsender: EmailAddress) -> (rå: String, mottakere: [EmailAddress])? {
        guard let mid = mål.info.messageId?.description else { return nil }
        let egne = MailItem.egneAdresser
        let fraMeg = egne.contains(mål.senderAddress.lowercased())
        // Til avsenderen, kopi til de andre (som «Svar alle», slik Gmail gjør). Reagerer du på din egen
        // e-post, går den til dem du sendte den til.
        var til: [EmailAddress] = []
        var kopi: [EmailAddress] = mål.andreMottakere
        if fraMeg {
            til = MailItem.all(mål.info.toAddresses).filter { !egne.contains($0.address.lowercased()) }
            kopi = MailItem.all(mål.info.ccAddresses).filter { !egne.contains($0.address.lowercased()) }
        } else if let svar = mål.replyAddress {
            til = [svar]
            kopi.removeAll { $0.address.lowercased() == svar.address.lowercased() }
        }
        guard !til.isEmpty || !kopi.isEmpty else { return nil }

        let navn = avsender.name?.isEmpty == false ? avsender.name! : avsender.address
        let emne = mål.info.subject ?? ""
        let svarEmne = erSvar(emne) ? emne : "Re: " + emne
        let referanser = ((mål.info.references ?? []).map(\.description) + [mid]).suffix(20).joined(separator: " ")
        let domene = avsender.address.split(separator: "@").last.map(String.init) ?? "brev.local"
        let egenID = MessageID.generate(domain: domene).description
        let grense = "Brev-Reaksjon-" + UUID().uuidString

        let tekst = "\(navn) reagerte med \(emoji)\r\n"
        let json = "{\"version\":1,\"emoji\":\"\(emoji)\"}"
        let html = "<!DOCTYPE html><html><body><p style=\"font-size:32px;margin:0\">\(emoji)</p>"
            + "<p style=\"color:#666;font-family:-apple-system,Helvetica,Arial,sans-serif\">\(htmlTrygg(navn)) reagerte med \(emoji)</p></body></html>"

        var h = ""
        h += "From: \(adresse(avsender))\r\n"
        if !til.isEmpty { h += "To: \(til.map(adresse).joined(separator: ", "))\r\n" }
        if !kopi.isEmpty { h += "Cc: \(kopi.map(adresse).joined(separator: ", "))\r\n" }
        h += "Subject: \(svarEmne.rfc2047EncodedHeader())\r\n"
        h += "Date: \(datoTekst())\r\n"
        h += "Message-ID: \(egenID)\r\n"
        h += "In-Reply-To: \(mid)\r\n"
        h += "References: \(referanser)\r\n"
        h += "MIME-Version: 1.0\r\n"
        h += "Content-Type: multipart/alternative; boundary=\"\(grense)\"\r\n\r\n"
        h += "--\(grense)\r\nContent-Type: text/plain; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(base64(tekst))\r\n"
        h += "--\(grense)\r\nContent-Type: \(googleType); charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(base64(json))\r\n"
        h += "--\(grense)\r\nContent-Type: text/html; charset=UTF-8\r\nContent-Transfer-Encoding: base64\r\n\r\n\(base64(html))\r\n"
        h += "--\(grense)--\r\n"
        return (h, til + kopi)
    }

    private static func erSvar(_ emne: String) -> Bool {
        let e = emne.trimmingCharacters(in: .whitespaces).lowercased()
        return ["re:", "sv:", "svar:", "aw:"].contains { e.hasPrefix($0) }
    }

    private static func adresse(_ a: EmailAddress) -> String {
        guard let navn = a.name?.trimmingCharacters(in: .whitespaces), !navn.isEmpty else { return "<\(a.address)>" }
        let ascii = navn.unicodeScalars.allSatisfy { $0.isASCII }
        if ascii {
            let rent = navn.replacingOccurrences(of: "\\", with: "").replacingOccurrences(of: "\"", with: "")
            return "\"\(rent)\" <\(a.address)>"
        }
        return "\(navn.rfc2047EncodedHeader()) <\(a.address)>"
    }

    private static func htmlTrygg(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func base64(_ s: String) -> String {
        Data(s.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
    }

    private static func datoTekst() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return f.string(from: Date())
    }
}

/// Reaksjoner du har sendt, så de vises med en gang (før kopien kommer i Sendt).
/// Lagret per Message-ID; ryddes når samme reaksjon fra deg finnes i samtalen.
enum ReaksjonLokal {
    private static let nøkkel = "brev.reaksjoner.sendt"

    static func egne(for mid: String) -> [String] {
        (UserDefaults.standard.dictionary(forKey: nøkkel) as? [String: [String]])?[mid] ?? []
    }

    static func legg(_ emoji: String, for mid: String) {
        var alle = UserDefaults.standard.dictionary(forKey: nøkkel) as? [String: [String]] ?? [:]
        var liste = alle[mid] ?? []
        if !liste.contains(emoji) { liste.append(emoji) }
        alle[mid] = liste
        if alle.count > 300 { alle = Dictionary(uniqueKeysWithValues: alle.suffix(200).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(alle, forKey: nøkkel)
    }

    static func fjern(_ emoji: String, for mid: String) {
        var alle = UserDefaults.standard.dictionary(forKey: nøkkel) as? [String: [String]] ?? [:]
        alle[mid]?.removeAll { $0 == emoji }
        if alle[mid]?.isEmpty == true { alle[mid] = nil }
        UserDefaults.standard.set(alle, forKey: nøkkel)
    }
}

/// Reaksjonene under en e-post (😊 Stine Høivik, 👍 2) og knappen for å reagere selv.
/// Plassert nederst til venstre i kortet, med Svar/Videresend til høyre (iPhone), og over
/// svarknappene på Mac.
struct ReaksjonsRad: View {
    let item: MailItem
    /// Reaksjons-e-postene som svarer på denne e-posten
    let reaksjoner: [MailItem]

    @EnvironmentObject var mail: MailStore
    @State private var emojier: [String: String] = [:]
    @State private var visVelger = false
    @State private var sender: String?
    @State private var feil: String?
    @State private var lokale: [String] = []
    @State private var sendt = 0

    private struct Gruppe: Identifiable {
        let emoji: String
        var navn: [String]
        var minEgen: Bool
        var id: String { emoji }
    }

    private var grupper: [Gruppe] {
        var rekkefølge: [String] = []
        var map: [String: Gruppe] = [:]
        func legg(_ e: String, _ navn: String, egen: Bool) {
            if map[e] == nil { rekkefølge.append(e); map[e] = Gruppe(emoji: e, navn: [], minEgen: false) }
            if !map[e]!.navn.contains(navn) { map[e]!.navn.append(navn) }
            if egen { map[e]!.minEgen = true }
        }
        let egne = MailItem.egneAdresser
        for r in reaksjoner.sorted(by: { $0.date < $1.date }) {
            guard let e = emojier[r.id] else { continue }
            let egen = egne.contains(r.senderAddress.lowercased())
            legg(e, egen ? "Du" : r.senderName, egen: egen)
        }
        for e in lokale where !(map[e]?.minEgen ?? false) { legg(e, "Du", egen: true) }
        if let sender, !(map[sender]?.minEgen ?? false) { legg(sender, "Du", egen: true) }
        return rekkefølge.compactMap { map[$0] }
    }

    var body: some View {
        let g = grupper
        let kan = Reaksjon.kanReagere(item)
        if !g.isEmpty || kan || feil != nil {
            HStack(spacing: 6) {
                ForEach(g) { gruppe in
                    merke(gruppe)
                }
                if kan {
                    Button { visVelger = true } label: {
                        Image(systemName: "face.smiling")
                            .overlay(alignment: .topTrailing) {
                                Image(systemName: "plus").font(.system(size: 8, weight: .bold)).offset(x: 4, y: -3)
                            }
                            .frame(width: 44, height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Reager")
                    .help("Reager med en emoji")
                    .popover(isPresented: $visVelger) {
                        velger.presentationCompactAdaptation(.popover)
                    }
                }
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }
            .sensoryFeedback(.success, trigger: sendt)
            .task(id: reaksjoner.map(\.id).joined()) { await hentEmojier() }
            .onAppear { oppdaterLokale() }
        }
    }

    private func merke(_ gruppe: Gruppe) -> some View {
        let tekst = gruppe.navn.count == 1 ? gruppe.navn[0] : "\(gruppe.navn.count)"
        return HStack(spacing: 4) {
            Text(gruppe.emoji)
            Text(tekst).font(.caption.weight(.semibold)).lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .foregroundStyle(gruppe.minEgen ? Theme.accent : Color.secondary)
        .background((gruppe.minEgen ? Theme.accent.opacity(0.16) : Color.secondary.opacity(0.14)), in: Capsule())
        .overlay(Capsule().strokeBorder(gruppe.minEgen ? Theme.accent.opacity(0.5) : .clear, lineWidth: 1))
        .opacity(sender == gruppe.emoji ? 0.5 : 1)
        .help(gruppe.navn.joined(separator: ", "))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(gruppe.emoji) fra \(gruppe.navn.joined(separator: ", "))")
    }

    private var velger: some View {
        HStack(spacing: 2) {
            ForEach(Reaksjon.hurtig, id: \.self) { e in
                Button { send(e) } label: {
                    Text(e).font(.system(size: 28)).frame(width: 40, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Reager med \(e)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func oppdaterLokale() {
        guard let mid = item.info.messageId?.description else { return }
        // Står reaksjonen din nå i samtalen (kopien fra Sendt), trengs ikke den lokale lenger
        let egne = MailItem.egneAdresser
        let iSamtalen = Set(reaksjoner.filter { egne.contains($0.senderAddress.lowercased()) }.compactMap { emojier[$0.id] })
        for e in ReaksjonLokal.egne(for: mid) where iSamtalen.contains(e) { ReaksjonLokal.fjern(e, for: mid) }
        lokale = ReaksjonLokal.egne(for: mid)
    }

    private func hentEmojier() async {
        for r in reaksjoner where emojier[r.id] == nil {
            if let m = try? await mail.message(for: r), let e = Reaksjon.emoji(i: m) { emojier[r.id] = e }
        }
        oppdaterLokale()
    }

    private func send(_ emoji: String) {
        visVelger = false
        feil = nil
        guard let mid = item.info.messageId?.description else { return }
        sender = emoji
        Task {
            do {
                try await mail.reager(emoji, på: item)
                ReaksjonLokal.legg(emoji, for: mid)
                lokale = ReaksjonLokal.egne(for: mid)
                sendt += 1
            } catch {
                feil = "Reaksjonen ble ikke sendt: " + MailStore.describe(error)
            }
            sender = nil
        }
    }
}
