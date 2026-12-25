import SwiftUI
import Felles

// FELLES KALENDER (felles/Kalender) – den opprinnelige e-posten bak en hendelse (Tor 10.12.2026, skisse B).
//
// Tor fikk en møteinnkalling videresendt fra Outlook, og hendelseskortet viste bare den grå teksten
// «-----Opprinnelig avtale-----». Han vil se e-posten: hvem den er fra, teksten og vedleggene, rett i hendelseskortet,
// og en knapp «Åpne i Brev» som åpner den samme e-posten i Brev (samme lenke som «Åpne e-posten» på endringsforslaget).
//
// E-posten finnes ved å søke i Gmail på kontoen som eier kalenderen (emnet uten «VS:», «Invitasjon:» osv.). Gratis:
// Gmail-API-et på telefonen, ingen KI. Bare hendelser som ser ut til å komme fra en e-post (videresendt avtale i
// notatet, eller en invitasjon fra en annen arrangør) slås opp, og svaret huskes mens appen er åpen.
// Almanakk trenger lesetilgang til Gmail (gmail.readonly). Mangler den, viser kortet en knapp for å gi tilgang.

/// E-posten slik den vises i hendelseskortet
struct OpprinneligEpost: Equatable, Sendable {
    var fraNavn: String
    var fraAdresse: String
    var til: String
    var dato: Date
    var emne: String
    var tekst: String
    var vedlegg: [String]
    /// Message-ID-headeren, for brev://epost?mid=…
    var messageID: String

    /// Åpner e-posten i Brev (samme lenke som endringsforslaget bruker)
    var brevLenke: URL? {
        var c = URLComponents()
        c.scheme = "brev"
        c.host = "epost"
        c.queryItems = [URLQueryItem(name: "id", value: ""), URLQueryItem(name: "mid", value: messageID)]
        return messageID.isEmpty ? nil : c.url
    }
}

@MainActor
final class OpprinneligEpostListe: ObservableObject {
    static let shared = OpprinneligEpostListe()

    enum Tilstand: Equatable {
        case henter
        case funnet(OpprinneligEpost)
        case ingen
        /// Kontoen har ikke gitt appen lov til å lese e-post ennå
        case manglerTilgang(Account)
    }

    @Published private(set) var tilstand: [String: Tilstand] = [:]

    /// Om hendelsen ser ut til å komme fra en e-post. Bare disse slås opp.
    static func kandidat(_ e: CalEvent) -> Bool {
        if notatErEpost(e.notes) { return true }
        return e.attendees.contains { $0.organizer && !$0.isSelf }
    }

    /// Notatet er en kopi av e-posten (Outlook legger den videresendte avtalen der)
    static func notatErEpost(_ notat: String?) -> Bool {
        guard let n = notat?.lowercased(), !n.isEmpty else { return false }
        let merker = ["opprinnelig avtale", "original appointment", "opprinnelig melding", "original message",
                      "videresendt melding", "forwarded message"]
        if merker.contains(where: n.contains) { return true }
        return (n.contains("fra:") || n.contains("from:")) && (n.contains("sendt:") || n.contains("sent:") || n.contains("emne:") || n.contains("subject:"))
    }

    func settTest(_ t: [String: Tilstand]) { tilstand = t }
    func hent(for e: CalEvent, calendar: CalendarStore, paNytt: Bool = false) async {
        if Skjermtest.på { return }
        guard Self.kandidat(e) else { return }
        if !paNytt, let t = tilstand[e.id] {
            switch t {
            case .henter, .funnet, .ingen: return
            case .manglerTilgang: break
            }
        }
        let kjerne = Self.kjerne(e.title)
        guard kjerne.count >= 4 else { sett(e.id, .ingen); return }

        let eier = calendar.calendar(e.calendarKey)?.accountID
        var kontoer = calendar.googleAccounts
        if let eier, let i = kontoer.firstIndex(where: { $0.id == eier }) {
            kontoer.insert(kontoer.remove(at: i), at: 0)
        }
        guard !kontoer.isEmpty else { sett(e.id, .ingen); return }

        sett(e.id, .henter)
        let avsenderINotat = Self.adresser(i: e.notes ?? "")
        var manglerTilgang: Account?
        // Kontoen som eier kalenderen først; de andre bare hvis den ikke har e-posten (høyst tre kontoer)
        for konto in kontoer.prefix(3) {
            do {
                if let funnet = try await GmailOppslag.finn(emne: kjerne, avsendere: avsenderINotat, konto: konto.id) {
                    sett(e.id, .funnet(funnet))
                    return
                }
            } catch GmailOppslag.Feil.manglerTilgang {
                if konto.id == eier || manglerTilgang == nil { manglerTilgang = konto }
            } catch {
                // Uten nett o.l.: prøv igjen neste gang kortet åpnes
                sett(e.id, nil)
                return
            }
        }
        sett(e.id, manglerTilgang.map { .manglerTilgang($0) } ?? .ingen)
    }

    /// Kortet glir inn og ut i stedet for å poppe (gk-felles-1-18)
    private func sett(_ id: String, _ t: Tilstand?) {
        guard tilstand[id] != t else { return }
        withAnimation(.snappy) { tilstand[id] = t }
    }

    /// Glem svarene (etter at Tor har gitt tilgang)
    func nullstill() { tilstand = [:] }

    /// Emnet uten «VS:», «Invitasjon:», « (digitalt)» o.l. – det e-posten og hendelsen har felles
    nonisolated static func kjerne(_ tittel: String) -> String {
        var t = tittel.trimmingCharacters(in: .whitespaces)
        let prefiks = #"^\s*(vs|sv|fw|fwd|re|aw|wg|tr|videresend|invitasjon|oppdatert invitasjon|invitation|updated invitation|godtatt|akseptert|accepted)\s*:\s*"#
        while let r = t.range(of: prefiks, options: [.regularExpression, .caseInsensitive]) {
            t.removeSubrange(r)
        }
        if let r = t.range(of: #"\s*\(digitalt\)\s*$"#, options: [.regularExpression, .caseInsensitive]) {
            t.removeSubrange(r)
        }
        return t.replacingOccurrences(of: "\"", with: " ").trimmingCharacters(in: .whitespaces)
    }

    /// E-postadresser i en tekst (små bokstaver)
    nonisolated static func adresser(i tekst: String) -> Set<String> {
        guard let re = try? NSRegularExpression(pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#) else { return [] }
        let ns = tekst as NSString
        return Set(re.matches(in: tekst, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range).lowercased() })
    }
}

/// Søk og henting i Gmail (users.messages) med kontoens Google-innlogging
enum GmailOppslag {
    enum Feil: Error { case manglerTilgang, server }

    private static let base = "https://gmail.googleapis.com/gmail/v1/users/me/"

    static func finn(emne: String, avsendere: Set<String>, konto: UUID) async throws -> OpprinneligEpost? {
        let q = "subject:\"\(emne)\" newer_than:2y"
        guard var c = URLComponents(string: base + "messages") else { return nil }
        c.queryItems = [URLQueryItem(name: "q", value: q), URLQueryItem(name: "maxResults", value: "5")]
        guard let url = c.url else { return nil }
        let liste = try await hent(url, konto: konto)
        let ider = ((try? JSONSerialization.jsonObject(with: liste)) as? [String: Any])?["messages"] as? [[String: Any]] ?? []

        var beste: (poeng: Int, epost: OpprinneligEpost)?
        for rad in ider.prefix(3) {
            guard let id = rad["id"] as? String,
                  let u = URL(string: base + "messages/" + id + "?format=full") else { continue }
            let data = try await hent(u, konto: konto)
            guard let melding = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                  let tolket = tolk(melding) else { continue }
            let (epost, harInvitasjon) = tolket
            var poeng = 0
            if harInvitasjon { poeng += 3 }
            if avsendere.contains(epost.fraAdresse.lowercased()) { poeng += 2 }
            if OpprinneligEpostListe.kjerne(epost.emne).localizedCaseInsensitiveContains(emne) { poeng += 1 }
            // Gmail gir nyeste først: ved likt poeng vinner den nyeste
            if beste == nil || poeng > beste!.poeng { beste = (poeng, epost) }
        }
        return beste?.epost
    }

    private static func hent(_ url: URL, konto: UUID) async throws -> Data {
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        let token: String
        // Bare utløpt innlogging betyr «mangler tilgang» – uten nett sto det feilaktig «Gi tilgang til e-posten»
        do { token = try await GoogleAuth.shared.accessToken(for: konto) } catch GoogleAuthError.needsSignIn { throw Feil.manglerTilgang }
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, svar) = try await URLSession.shared.data(for: req)
        let status = (svar as? HTTPURLResponse)?.statusCode ?? 0
        if (200..<300).contains(status) { return data }
        let tekst = String(data: data, encoding: .utf8) ?? ""
        if status == 401 || (status == 403 && (tekst.contains("insufficient") || tekst.contains("SCOPE") || tekst.contains("PERMISSION_DENIED"))) {
            throw Feil.manglerTilgang
        }
        throw Feil.server
    }

    /// Gjør Gmail-svaret om til det kortet viser. `harInvitasjon`: e-posten har en kalenderinvitasjon (.ics).
    static func tolk(_ m: [String: Any]) -> (OpprinneligEpost, Bool)? {
        guard let payload = m["payload"] as? [String: Any] else { return nil }
        let headere = (payload["headers"] as? [[String: Any]] ?? []).reduce(into: [String: String]()) { d, h in
            if let n = h["name"] as? String, let v = h["value"] as? String { d[n.lowercased()] = v }
        }
        var ren: String?
        var html: String?
        var vedlegg: [String] = []
        var harInvitasjon = false

        func gå(_ del: [String: Any]) {
            let type = (del["mimeType"] as? String ?? "").lowercased()
            let filnavn = del["filename"] as? String ?? ""
            let delHeadere = (del["headers"] as? [[String: Any]] ?? []).reduce(into: [String: String]()) { d, h in
                if let n = h["name"] as? String, let v = h["value"] as? String { d[n.lowercased()] = v.lowercased() }
            }
            if type == "text/calendar" || filnavn.lowercased().hasSuffix(".ics") { harInvitasjon = true }
            if !filnavn.isEmpty {
                let innebygd = (delHeadere["content-disposition"] ?? "").hasPrefix("inline") && type.hasPrefix("image/")
                if !innebygd && !filnavn.lowercased().hasSuffix(".ics") { vedlegg.append(filnavn) }
            } else if let body = del["body"] as? [String: Any], let d = body["data"] as? String {
                if type == "text/plain", ren == nil { ren = dekod(d) }
                if type == "text/html", html == nil { html = dekod(d) }
            }
            for p in del["parts"] as? [[String: Any]] ?? [] { gå(p) }
        }
        gå(payload)

        let (navn, adresse) = avsender(headere["from"] ?? "")
        let ms = Double(m["internalDate"] as? String ?? "") ?? 0
        let tekst = rydd(ren ?? html.map(utenHTML) ?? (m["snippet"] as? String ?? ""))
        let epost = OpprinneligEpost(
            fraNavn: navn, fraAdresse: adresse,
            til: avsender(headere["to"] ?? "").navn,
            dato: ms > 0 ? Date(timeIntervalSince1970: ms / 1000) : Date(),
            emne: headere["subject"] ?? "",
            tekst: tekst,
            vedlegg: vedlegg,
            messageID: headere["message-id"] ?? "")
        return (epost, harInvitasjon)
    }

    private static func dekod(_ s: String) -> String? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let d = Data(base64Encoded: b) else { return nil }
        return String(data: d, encoding: .utf8) ?? String(data: d, encoding: .isoLatin1)
    }

    /// «Kari Larsson <kari@x.no>» → («Kari Larsson», «kari@x.no»). Uten navn: navnet før @.
    static func avsender(_ s: String) -> (navn: String, adresse: String) {
        let første = s.components(separatedBy: ",").first ?? s
        var navn = første
        var adresse = første
        if let a = første.firstIndex(of: "<"), let b = første.lastIndex(of: ">"), a < b {
            adresse = String(første[første.index(after: a)..<b])
            navn = String(første[..<a])
        }
        navn = navn.trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
        adresse = adresse.trimmingCharacters(in: .whitespaces)
        if navn.isEmpty || navn.contains("@") {
            navn = adresse.components(separatedBy: "@").first?.capitalized ?? adresse
        }
        return (navn, adresse)
    }

    private static func utenHTML(_ h: String) -> String {
        var t = h.replacingOccurrences(of: #"(?is)<(style|script)[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        t = t.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</div>|</tr>|</li>"#, with: "\n", options: .regularExpression)
        t = t.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        for (a, b) in [("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"),
                       ("&aring;", "å"), ("&Aring;", "Å"), ("&oslash;", "ø"), ("&Oslash;", "Ø"), ("&aelig;", "æ"), ("&AElig;", "Æ")] {
            t = t.replacingOccurrences(of: a, with: b)
        }
        return t
    }

    private static func rydd(_ t: String) -> String {
        var s = t.replacingOccurrences(of: "\r\n", with: "\n")
        s = s.replacingOccurrences(of: #"[ \t]+\n"#, with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\n{3,}"#, with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Visningen (iPhone og Mac)

/// E-posten i hendelseskortet: avsender, tid, teksten (trykk for å se alt), vedlegg og «Åpne i Brev».
struct OpprinneligEpostIHendelsen: View {
    let event: CalEvent
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject private var liste = OpprinneligEpostListe.shared
    @Environment(\.openURL) private var openURL
    @State private var helTekst = false
    @State private var feil: String?
    @State private var gir = false

    var body: some View {
        Group {
            switch liste.tilstand[event.id] {
            case .funnet(let e): kort(e)
            case .henter:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).tint(Theme.accent)
                    Text("Finner e-posten").font(.footnote)
                }
                .padding(.vertical, 6)
            case .manglerTilgang(let konto):
                // Hvilken konto det gjelder står over knappen, så knappeteksten får plass på én linje
                Text(konto.email)
                    .font(.footnote).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                Button {
                    gir = true
                    Task {
                        await calendar.grantAccess(konto)
                        liste.nullstill()
                        await liste.hent(for: event, calendar: calendar, paNytt: true)
                        gir = false
                    }
                } label: {
                    // KnappEtikett, ikke Label: Label i en knapp med ramme ble en høy pille uten tekst (Tor 15.12 og 18.12.2026)
                    KnappEtikett(tekst: gir ? "Venter på Google" : "Gi tilgang til e-posten",
                                 symbol: "envelope.badge.shield.half.filled", hoyde: 44, fyll: true)
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .disabled(gir)
                .padding(.top, 8)
            default:
                EmptyView()
            }
        }
        .task(id: event.id) { await liste.hent(for: event, calendar: calendar) }
    }

    private func kort(_ e: OpprinneligEpost) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(e.fraNavn).font(.subheadline.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(Self.tid(e.dato)).font(.caption).foregroundStyle(.secondary)
            }
            if !e.til.isEmpty {
                Text("til " + e.til).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if !e.tekst.isEmpty {
                #if os(macOS)
                Text(e.tekst)
                    .font(.footnote)
                    .lineLimit(helTekst ? nil : 8)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                #else
                // Trykk på teksten viser hele e-posten (og trykk igjen gjør den kort)
                Button { withAnimation(.snappy) { helTekst.toggle() } } label: {
                    Text(e.tekst)
                        .font(.footnote)
                        .lineLimit(helTekst ? nil : 8)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                #endif
                if e.tekst.count > 400 || e.tekst.filter({ $0 == "\n" }).count > 7 {
                    Button(helTekst ? "Vis mindre" : "Vis hele e-posten") { withAnimation(.snappy) { helTekst.toggle() } }
                        .font(.caption.weight(.semibold))
                        .buttonStyle(.borderless)
                }
            }
            if !e.vedlegg.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(e.vedlegg, id: \.self) { navn in
                            Button { apne(e) } label: {
                                Label(navn, systemImage: navn.lowercased().hasSuffix(".pdf") ? "doc.richtext" : "paperclip")
                                    .font(.caption)
                                    .lineLimit(1)   // kutt-ok: ruller sidelengs, så hele navnet får plass
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Åpner e-posten i Brev")
                        }
                    }
                }
            }
            Button { apne(e) } label: {
                KnappEtikett(tekst: KalenderApp.navn == "Brev" ? "Åpne e-posten" : "Åpne i Brev", symbol: "envelope.open", hoyde: 40, fyll: true)
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.borderedProminent)
            .padding(.top, 2)
            if let feil {
                Label(feil, systemImage: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.top, 8)
    }

    private func apne(_ e: OpprinneligEpost) {
        guard let url = e.brevLenke else { feil = "E-posten mangler Message-ID, så Brev kan ikke finne den."; return }
        openURL(url) { ok in if !ok { feil = "Fant ikke Brev på denne enheten." } }
    }

    private static func tid(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO")
        f.dateFormat = CalendarMath.cal.isDate(d, equalTo: Date(), toGranularity: .year) ? "d. MMM HH:mm" : "d. MMM yyyy"
        return f.string(from: d)
    }
}
