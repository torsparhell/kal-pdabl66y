#if DEBUG
import SwiftUI
import SwiftMail

/// Bare på grenen skjermbilder/brev (Tor 25.12.2026): viser appens ekte skjermer med OPPDIKTEDE data, uten innlogging og nett.
/// Startes med `-skjermbilde <navn>`; `<navn>@2` ruller én skjermhøyde ned før bildet tas.
@MainActor
enum Skjermtest {
    nonisolated static let argument: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-skjermbilde"), i + 1 < a.count else { return nil }
        return a[i + 1]
    }()
    nonisolated static var på: Bool { argument != nil }
    nonisolated static var slåttPå: Bool { på }
    nonisolated static var grunn: String { String((argument ?? "").split(separator: "@").first ?? "") }
    nonisolated static var side: Int { Int((argument ?? "").split(separator: "@").dropFirst().first ?? "1") ?? 1 }

    static let a = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!
    static let b = UUID(uuidString: "00000000-0000-0000-0000-0000000000B2")!
    static let forslag = GjorelisteAPI.Suggestion(id: UUID(), message_id: "x", forslag: .init(t: "Svar Kari om lokalet til vårmøtet", w: "Kari lurer på om vi trenger prosjektor og servering.", p: "inn", c: "E-post", d: nil), kilde: "claude")

    /// Tømmer alt fra forrige bilde før lagrene lages
    nonisolated static func rydd() {
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        for f in (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [] { try? FileManager.default.removeItem(at: f) }
    }

    // MARK: E-poster

    static let lorem = "Dette er en oppdiktet e-post som bare brukes i bildene. Linjene er lange nok til å brytes flere ganger på telefonen. "
    static let bilde = "data:image/svg+xml;base64," + Data("<svg xmlns='http://www.w3.org/2000/svg' width='640' height='200'><rect width='640' height='200' fill='#39c'/></svg>".utf8).base64EncodedString()

    static func pdf(_ navn: String, _ n: Int = 90_000) -> MessagePart {
        let type = navn.hasSuffix(".pdf") ? "application/pdf" : navn.hasSuffix(".jpg") ? "image/jpeg" : "application/octet-stream"
        return MessagePart(sectionString: "\(abs(navn.hashValue % 90) + 2)", contentType: type, disposition: "attachment", filename: navn, size: n, data: Data(repeating: 65, count: n))
    }

    @discardableResult
    static func e(_ mail: MailStore, _ n: UInt32, _ fra: String, _ emne: String, _ html: String, timer: Double, lest: Bool = true, festet: Bool = false,
                  konto: UUID = a, mappe: String = "INBOX", til: [String] = ["Ola Oppdiktet <ola@eksempel.invalid>"], kopi: [String] = [], svarPå: [UInt32] = [],
                  vedlegg: [MessagePart] = [], felt: [String: String] = [:], uten: Bool = false, tekst: Bool = false) -> MailItem {
        let hoved = tekst ? MessagePart(sectionString: "1", contentType: "text/plain; charset=utf-8", encoding: "8bit", data: Data(html.utf8))
                          : MessagePart(sectionString: "1", contentType: "text/html; charset=utf-8", encoding: "8bit", data: Data(html.utf8))
        let ref = svarPå.map { MessageID(localPart: "m\($0)", domain: "eksempel.invalid") }
        var flagg: [Flag] = []
        if lest { flagg.append(.seen) }
        if festet { flagg.append(.flagged) }
        var info = MessageInfo(sequenceNumber: SequenceNumber(n), uid: SwiftMail.UID(n), subject: emne, from: fra, to: til, cc: kopi,
                               date: Date().addingTimeInterval(-timer * 3600), messageId: MessageID(localPart: "m\(n)", domain: "eksempel.invalid"),
                               inReplyTo: ref.last, references: ref.isEmpty ? nil : ref, flags: flagg, parts: [hoved] + vedlegg)
        if !felt.isEmpty { info.additionalFields = felt }
        var i = MailItem(accountID: konto, info: info)!
        i.folder = mappe
        let ren = tekst ? html : HTMLText.plain(html)
        i.preview = String(ren.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces).prefix(160))
        if !uten { mail.bodies[i.id] = Message(header: info, parts: [hoved] + vedlegg) }
        return i
    }

    static func p(_ s: String) -> String { "<html><body><p>" + s.replacingOccurrences(of: "\n\n", with: "</p><p>") + "</p></body></html>" }

    static func ics(_ start: Date, _ metode: String = "REQUEST", gjester: Int = 9) -> MessagePart {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "UTC"); f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let folk = (1...gjester).map { "ATTENDEE;CN=Deltaker Nummer \($0);PARTSTAT=NEEDS-ACTION:mailto:d\($0)@eksempel.invalid" }.joined(separator: "\r\n")
        let t = "BEGIN:VCALENDAR\r\nVERSION:2.0\r\nMETHOD:\(metode)\r\nBEGIN:VEVENT\r\nUID:test1@eksempel.invalid\r\nDTSTART:\(f.string(from: start))\r\nDTEND:\(f.string(from: start.addingTimeInterval(5400)))\r\nSUMMARY:Planleggingsmøte for vårseminaret med alle utvalgene\r\nLOCATION:Møterom 3 i andre etasje\\, Eksempelgata 12\\, 0001 Eksempelby\r\nDESCRIPTION:Vi går gjennom program\\, budsjett og påmelding.\\nTa med egne forslag.\r\nORGANIZER;CN=Kari Eksempel:mailto:kari@eksempel.invalid\r\n\(folk)\r\nEND:VEVENT\r\nEND:VCALENDAR\r\n"
        return MessagePart(sectionString: "9", contentType: "text/calendar; method=\(metode); charset=utf-8", disposition: "attachment", filename: "invite.ics", data: Data(t.utf8))
    }

    static var iMorgen: Date { Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: Calendar.current.date(byAdding: .day, value: 4, to: Date())!)! }

    static func poster(_ m: MailStore) -> [MailItem] {
        let lang = "Kristoffer Alexander Fredriksen-Eksempelstad <kristoffer.alexander.fredriksen@et-veldig-langt-domenenavn.eksempel.invalid>"
        var l: [MailItem] = []
        l.append(e(m, 1, "Kari Eksempel <kari@eksempel.invalid>", "Program for vårseminaret", p("Hei Ola!\n\n\(lorem)\n\n\(lorem)\(lorem)\n\nHilsen Kari"), timer: 0.1, lest: false, vedlegg: [pdf("Program vårseminar.pdf")]))
        l.append(e(m, 2, "Eksempel Strøm <faktura@eksempel.invalid>", "Faktura for november", p("Fakturaen din er klar.\n\nBeløp: 1 234,56 kroner. Forfall er om fjorten dager."), timer: 0.3, lest: false, konto: b, til: ["lag@eksempel.invalid"], vedlegg: [pdf("Faktura 1042.pdf")]))
        l.append(e(m, 3, lang, "Sv: Innkalling til ekstraordinært møte i arbeidsgruppen for nye retningslinjer og høringssvar innen fristen i januar", p("Hei!\n\n" + lorem + lorem), timer: 0.6, lest: false, festet: true, konto: b, kopi: ["Per Prøve <per@eksempel.invalid>", "Nina Prøve <nina@eksempel.invalid>"], vedlegg: [pdf("Høring.pdf"), pdf("Vedlegg med et svært langt filnavn som beskriver hele innholdet i dokumentet versjon 4 endelig.pdf")], felt: ["importance": "high"]))
        l.append(e(m, 11, "Per Prøve <per@eksempel.invalid>", "Nøkler til møterommet", p("Har du dem fortsatt? Vi trenger dem på mandag."), timer: 26))
        l.append(e(m, 12, "Ola Oppdiktet <ola@eksempel.invalid>", "Sv: Nøkler til møterommet", p("Ja, jeg legger dem i skranken."), timer: 25, mappe: "Sent", til: ["Per Prøve <per@eksempel.invalid>"], svarPå: [11]))
        l.append(e(m, 13, "Per Prøve <per@eksempel.invalid>", "Sv: Nøkler til møterommet", p("Takk! Her er avtalen, og et bilde av skapet.\n\n" + lorem), timer: 1.1, svarPå: [11, 12], vedlegg: [pdf("Avtale.pdf"), pdf("Skap.jpg")]))
        l.append(e(m, 4, "Kari Eksempel <kari@eksempel.invalid>", "Invitasjon: Planleggingsmøte for vårseminaret", p("Kari inviterer deg til et møte."), timer: 1.5, lest: false, vedlegg: [ics(iMorgen)]))
        l.append(e(m, 5, "Ukens nyheter <nyheter@eksempel.invalid>", "Ti ting du kan gjøre i helgen", "<html><body bgcolor='#eeeeee'><center><table width='640' bgcolor='#ffffff'><tr><td><img src='\(bilde)' width='640' height='200'></td></tr><tr><td style='padding:20px;font:16px/24px Arial'><h2>Ukens nyheter</h2>\(lorem)\(lorem)</td></tr><tr><td><table width='640'><tr><td width='320' style='font:14px/20px Arial;padding:10px'>\(lorem)</td><td width='320' style='font:14px/20px Arial;padding:10px'>\(lorem)</td></tr></table></td></tr></table></center></body></html>", timer: 20))
        l.append(e(m, 6, "Nina Prøve <nina@eksempel.invalid>", "Møte om turen", p("Skal vi møtes tirsdag kl. 12 i kantina?\n\n" + lorem), timer: 22, vedlegg: []))
        l.append(e(m, 7, "Hytteutvalget <hytte@eksempel.invalid>", "Regning for ved til hytta", p("Regningen for ved ligger vedlagt. Den skal deles med hyttekomiteen."), timer: 27, konto: b, til: ["lag@eksempel.invalid"], vedlegg: [pdf("Ved.pdf")]))
        l.append(e(m, 8, "\"Banken post@banken.invalid\" <x1@svindel.invalid>", "Kontoen din er sperret", p("Trykk på lenka for å åpne kontoen igjen."), timer: 28, felt: ["disposition-notification-to": "x1@svindel.invalid"]))
        l.append(e(m, 9, "Fiken <ikke-svar@fiken.no>", "Mottatt EHF-faktura fra Eksempel Energi AS", p("Du har mottatt en EHF-faktura.\n\nFakturanummer 734161430818"), timer: 50, konto: b, til: ["lag@eksempel.invalid"]))
        l.append(e(m, 10, "Biblioteket <bibliotek@eksempel.invalid>", "Automatisk svar: Boka du venter på", p("Vi er tilbake mandag."), timer: 75, felt: ["auto-submitted": "auto-replied"]))
        l.append(e(m, 14, "Maja Tenkt <maja@eksempel.invalid>", "Lunsj?", "Hei\n\nSkal vi ta en matbit på onsdag?\nSe https://eksempel.invalid/meny\n\nMaja\n\nDen 20. des. skrev Ola Oppdiktet:\n> Vi må treffes snart.\n> Når passer det?", timer: 200, tekst: true))
        l.append(e(m, 15, "Kommunen <post@eksempel.invalid>", "Svar på søknaden din", p("Søknaden er behandlet."), timer: 900, uten: true))
        return l
    }

    static func fyll(_ accounts: AccountStore, _ settings: SettingsStore, _ m: MailStore, _ kal: CalendarStore, _ tasks: TaskStore) {
        for k in accounts.accounts { accounts.delete(k) }
        if grunn != "velkommen" {
            accounts.upsert(Account(id: a, displayName: "Ola Oppdiktet", label: "Privat", email: "ola@eksempel.invalid", username: "ola", imapHost: "imap.eksempel.invalid", smtpHost: "smtp.eksempel.invalid", signature: "Ola Oppdiktet\nTelefon 00 00 00 00"))
            accounts.upsert(Account(id: b, displayName: "Idrettslaget Eksempel", label: "Idrettslaget Eksempel", email: "lag@eksempel.invalid", username: "lag", imapHost: "imap.eksempel.invalid", smtpHost: "smtp.eksempel.invalid", colorIndex: 1))
        }
        settings.showWeather = false
        settings.fikenAddress = "bilag@eksempel.invalid"
        InboxView.harSpurtOmGjoreliste = grunn != "innlogging"
        let tom = grunn.hasSuffix("-tom") || grunn == "tomfeiring"
        guard !tom else {
            if grunn == "tomfeiring" { PoengStore.shared.tomFeiring = (25, 4) }
            return
        }
        let alle = poster(m)
        m.items = alle.filter { $0.folder == "INBOX" }
        for i in m.items { m.bodies[i.id].map { BodyDisk.save($0, id: i.id) } }
        func en(_ n: UInt32) -> MailItem { m.items.first { $0.uid == n }! }
        m.folderItems[.sent] = alle.filter { $0.folder == "Sent" } + [
            e(m, 60, "Ola Oppdiktet <ola@eksempel.invalid>", "Påmelding til kurs", p(lorem), timer: 30, mappe: "Sent", til: ["Kari Eksempel <kari@eksempel.invalid>", "per@eksempel.invalid", "nina@eksempel.invalid"])]
        m.folderItems[.drafts] = [e(m, 61, "Ola Oppdiktet <ola@eksempel.invalid>", "Utkast til høringssvar", p("Jeg mener at"), timer: 3, mappe: "Drafts", til: ["kari@eksempel.invalid"]),
                                  e(m, 62, "Ola Oppdiktet <ola@eksempel.invalid>", "", p(""), timer: 50, mappe: "Drafts", til: [])]
        m.folderItems[.junk] = (70...74).map { e(m, $0, "Vinner Nå <v\($0)@svindel.invalid>", "Du har vunnet en premie du må hente i dag", p("Trykk her for å hente premien."), timer: Double($0) - 60, lest: false, mappe: "Junk") }
        m.folderCache = [a: ["Arkiv", "Jobb", "Kvitteringer", "Reise/Sommer 2026", "Et langt mappenavn for alle papirene om oppussing av kjelleren"], b: ["Arkiv", "Kvitteringer", "Styret"]]
        tasks.projects = [.init(k: "inn", n: "Innboks"), .init(k: "hjem", n: "Hjemme")]
        tasks.contexts = ["PC", "E-post", "Telefon"]
        func mid(_ n: UInt32) -> String { TaskStore.messageID(en(n))! }
        let dag = TaskStore.dayString(Date().addingTimeInterval(4 * 86400))
        tasks.linked = [mid(6): .init(mid: mid(6), id: "t6", t: "Svar Nina om hvor og når vi skal møtes før turen", done: false, dropped: nil, d: dag, pts: 23, note: "Hun foreslo kantina."),
                        mid(13): .init(mid: mid(13), id: "t13", t: "Hent nøklene", done: true, dropped: nil, d: nil, pts: 12)]
        tasks.suggestions = [mid(1): .init(id: UUID(), message_id: mid(1), forslag: .init(t: "Les programmet og svar Kari innen fredag", w: "Hun trenger svar om innledere.", p: "inn", c: "E-post", d: dag), kilde: "claude")]
        PoengStore.shared.status = .init(poeng: 145, lukket: 6, inn: 3, dagsmal: 9, tom_i_dag: false, tom_rekke: 2, ny: nil)
        NesteGjoremalStore.shared.oppgave = .init(id: "g", t: "Bestill lokale til årsmøtet og spør om prosjektor", m: 5, pts: 21, modus: "start", grunn: "Kjapp start", igjen: 3)
        let ja = FikenVurdering.Svar(til_fiken: true, type: nil, sikker: true, hytte: nil, videre_til_hytte: nil, grunn: nil, forelopig: nil)
        FikenVurdering.delt.svar = [Fiken.key(en(2)): ja, Fiken.key(en(3)): .init(til_fiken: false, type: nil, sikker: true, hytte: nil, videre_til_hytte: nil, grunn: nil, forelopig: nil),
                                    Fiken.key(en(9)): .init(til_fiken: false, type: nil, sikker: true, hytte: nil, videre_til_hytte: nil, grunn: nil, forelopig: nil),
                                    Fiken.key(en(7)): .init(til_fiken: false, type: nil, sikker: true, hytte: "lillebu", videre_til_hytte: true, grunn: "Ved til hytta", forelopig: nil)]
        FikenEHF.delt.regler = [.init(leverandor: "Eksempel Energi", orgnr: nil, mottaker: "hytte@eksempel.invalid", mottaker_navn: "Hyttekomiteen", gjelder: "strøm")]
        FikenEHF.delt.hytter = [.init(hytte: "lillebu", navn: "Lillebu", mottaker: "hytte@eksempel.invalid", mottaker_navn: "Hyttekomiteen")]
        FikenEHF.delt.oppsettLastet = true
        m.suggestions = [en(6).id: EventSuggestion(title: "Møte om turen med Nina Prøve", start: iMorgen, end: iMorgen.addingTimeInterval(3600), allDay: false, location: "Kantina i Eksempelgata 12")]
        kalender(kal)
        settings.rules = regler()
        settings.filters = [SmartFilter(name: "Idrettslaget", icon: "person.2", accountID: b, conditions: []), SmartFilter(name: "Alt som handler om vårseminaret og programmet", conditions: [RuleCondition(field: .subject, value: "vårseminar")])]

        switch grunn {
        case "fullt", "utboks", "utbokslinje":
            var liste: [OutboxEntry] = []
            func ut(_ emne: String, _ til: [String], _ gjør: (inout OutboxEntry) -> Void) {
                var o = OutboxEntry(Email(sender: EmailAddress(name: "Ola", address: "ola@eksempel.invalid"), recipients: til.map { EmailAddress(address: $0) }, subject: emne, textBody: lorem), accountID: a, draft: nil)
                gjør(&o); liste.append(o)
            }
            ut("Svar på innkallingen til ekstraordinært møte i arbeidsgruppen", ["kari@eksempel.invalid", "per@eksempel.invalid"]) { $0.scheduled = true; $0.sendAfter = iMorgen }
            ut("Hei", ["kari@eksempel.invali"]) { $0.lastError = "Serveren avviste adressen kari@eksempel.invali"; $0.attempts = 2; $0.holdt = true }
            ut("Kvitteringer", ["per@eksempel.invalid"]) { $0.attempts = 3 }
            ut("Levert", ["nina@eksempel.invalid"]) { $0.delivered = true; $0.attempts = 1 }
            m.outbox = liste
            if grunn == "fullt" {
                if var k = accounts.account(b) { k.kind = .gmail; accounts.upsert(k) }
                m.accountErrors = [b: GoogleAuth.oppsett.utgattTekst]
                OppfolgingStore.shared.all = venter().filter(\.isDue)
            }
        case "venter": OppfolgingStore.shared.all = venter()
        case "feilbanner": m.actionError = "Fikk ikke arkivert e-posten: Serveren svarte ikke. Den prøves igjen når nettet er tilbake."
        case "angre": m.undoBubble = .init(text: "3 flyttet til Et langt mappenavn for alle papirene om oppussing av kjelleren", entries: [], poeng: 6)
        case "sender":
            var c = ComposeContext(accountID: a); c.to = "kari@eksempel.invalid"; c.subject = "Hei"
            settings.undoSendSeconds = 30
            m.pendingSend = .init(entryID: UUID(), context: c, deadline: Date().addingTimeInterval(28))
        case "sendt": m.scope = .folder(.sent)
        case "kladd": m.scope = .folder(.drafts)
        case "soppel": m.scope = .folder(.junk)
        case "arkiv": m.scope = .folder(.archive)
        case "utsatt": m.snoozed = [en(1).id: iMorgen, en(3).id: iMorgen.addingTimeInterval(86400 * 20)]; m.scope = .snoozed
        case "filter": m.scope = .filter(settings.filters[1].id)
        case "fraclaude", "knapper":
            let rad = { (n: UInt32, g: String) in ClaudeUtkastStore.Rad(id: UUID(), konto: "ola@eksempel.invalid", til: "kari@eksempel.invalid", emne: en(n).subject, grunn: g, laget: ISO8601DateFormatter().string(from: Date().addingTimeInterval(-7200))) }
            ClaudeUtkastStore.shared.treff = [.init(rad: rad(3, "Fristen er i januar, og du har ikke svart. Utkastet foreslår å be om en uke til."), item: en(3)), .init(rad: rad(1, "Kari venter på svar"), item: en(1))]
            if grunn == "knapper" { for t in ["Utkast en", "Utkast to"] { var c = ComposeContext(accountID: a); c.subject = t; c.to = "kari@eksempel.invalid"; c.body = "x"; m.minimize(c) } }
        case "leser-utkast":
            var c = ComposeContext.reply(en(13), m.bodies[en(13).id]!, all: false); c.body = "Takk, da er alt i orden. " + lorem; m.minimize(c)
        case "leser-svarsendt":
            var o = OutboxEntry(Email(sender: EmailAddress(name: "Ola", address: "ola@eksempel.invalid"), recipients: [EmailAddress(name: "Per Prøve", address: "per@eksempel.invalid")], subject: "Sv: Nøkler til møterommet", textBody: "Takk for hjelpen. " + lorem), accountID: a, draft: nil)
            o.headers?["In-Reply-To"] = "<m13@eksempel.invalid>"; o.headers?["References"] = "<m11@eksempel.invalid> <m12@eksempel.invalid> <m13@eksempel.invalid>"
            o.delivered = true
            m.outbox = [o]
        case "leser-feilbanner", "skriv-feilbanner": m.actionError = "Vedlegget «Program vårseminar.pdf» lot seg ikke åpne. Innholdet kom ikke med fra serveren."
        case "leser-angre": m.undoBubble = .init(text: "Arkivert", entries: [], poeng: 2)
        case "leser-sender":
            var c = ComposeContext(accountID: a); c.to = "per@eksempel.invalid"; c.subject = "Sv: Nøkler til møterommet"
            settings.undoSendSeconds = 30
            var o = OutboxEntry(Email(sender: EmailAddress(name: "Ola", address: "ola@eksempel.invalid"), recipients: [EmailAddress(name: "Per Prøve", address: "per@eksempel.invalid")], subject: c.subject, textBody: "Takk for hjelpen."), accountID: a, draft: nil)
            o.headers?["In-Reply-To"] = "<m13@eksempel.invalid>"; o.headers?["References"] = "<m13@eksempel.invalid>"; o.sendAfter = Date().addingTimeInterval(28)
            m.outbox = [o]; m.pendingSend = .init(entryID: o.id, context: c, deadline: Date().addingTimeInterval(28))
        default: break
        }
    }

    static func venter() -> [Oppfolging] {
        [.init(messageID: "<v1@eksempel.invalid>", accountID: a, subject: "Tilbud på leie av lokale til årsmøtet", to: "Kari Eksempel", toAddress: "kari@eksempel.invalid", sent: Date().addingTimeInterval(-9e5), due: Date().addingTimeInterval(-3600)),
         .init(messageID: "<v2@eksempel.invalid>", accountID: a, subject: "Spørsmål om forsikringen for idrettslaget og de frivillige på arrangementet", to: "Kristoffer Alexander Fredriksen-Eksempelstad", toAddress: "k@eksempel.invalid", due: iMorgen)]
    }

    static func regler() -> [MailRule] {
        guard grunn != "regler-ingen" else { return [] }
        var r = [MailRule(name: "Nyhetsbrev", conditions: [RuleCondition(field: .from, value: "nyheter@eksempel.invalid")], action: .archive, actions: [.archive, .markRead, .silence]),
                 MailRule(name: "", enabled: false, match: .any, conditions: [RuleCondition(field: .subject, value: "kvittering"), RuleCondition(field: .from, op: .endsWith, value: "@butikk.invalid")], action: .move, folder: "Kvitteringer", note: "Kvitteringer samles i én mappe, så de er lette å finne igjen.")]
        for (i, g) in ["Nettbutikker", "Nettbutikker", "Bank og betaling", "Reise", "Døde filtre"].enumerated() {
            var x = MailRule(name: "Butikk \(i)", conditions: [RuleCondition(value: "b\(i)@butikk.invalid")])
            x.pakke = "Gamle filtre"; x.gruppe = g; x.treff = i * 312; x.talt = Date(); x.sisteTreff = Date().addingTimeInterval(-Double(i) * 4e7); x.borSjekkes = i == 2
            r.append(x)
        }
        return r
    }

    static func kalender(_ k: CalendarStore) {
        let c1 = GCalendar(accountID: a, calendarID: "p", name: "Privat", colorHex: "#3f7fe0", writable: true, primary: true, eier: true)
        let c2 = GCalendar(accountID: a, calendarID: "l", name: "Idrettslaget Eksempel – felles kalender", colorHex: "#d2691e", writable: false, primary: false)
        k.calendars = [c1, c2]
        let cal = Calendar.current, dag = cal.startOfDay(for: Date())
        func h(_ n: Int, _ t: String, _ d: Int, _ fra: Double, _ varer: Double, _ c: GCalendar, hele: Bool = false) {
            let s = cal.date(byAdding: .day, value: d, to: dag)!.addingTimeInterval(fra * 3600)
            k.allEvents["h\(n)"] = CalEvent(id: "h\(n)", calendarKey: c.id, eventID: "h\(n)", title: t, start: s, end: s.addingTimeInterval(varer * 3600), allDay: hele, location: n == 1 ? "Eksempelgata 12, 0001 Eksempelby" : nil, notes: n == 1 ? "Ta med programmet." : nil)
        }
        h(1, "Planleggingsmøte for vårseminaret", 0, 10, 2, c1); h(2, "Trening", 0, 18, 1.5, c2); h(3, "Tur med idrettslaget", 1, 0, 72, c2, hele: true)
        h(4, "Tannlege", 4, 11.5, 1, c1); h(5, "Lunsj med Maja", 4, 13, 1, c1); h(6, "Nattevakt", 5, 22, 9, c1); h(7, "Kino", -2, 19, 2, c1)
        for i in 0..<6 { h(20 + i, "Hendelse nummer \(i + 1)", 6, 8 + Double(i), 1, i % 2 == 0 ? c1 : c2) }
        k.rebuild()
    }

    // MARK: Hvilken skjerm

    static func leser(_ m: MailStore) -> MailItem? {
        let n: [String: UInt32] = ["leser": 1, "leser-faktura": 2, "leser-lang": 3, "leser-samtale": 13, "leser-utkast": 13, "leser-svarsendt": 13, "leser-invitasjon": 4, "leser-nyhetsbrev": 5,
                                   "leser-forslag": 6, "leser-hytte": 7, "leser-falsk": 8, "leser-ehf": 9, "leser-autosvar": 10, "leser-tekst": 14, "leser-feil": 15, "leser-feilbanner": 1, "leser-angre": 1, "leser-sender": 13,
                                   "gjoremalark": 6, "gjoremalforslag": 1, "lagregel": 5, "leserkalender": 4]
        return n[grunn].flatMap { u in m.items.first { $0.uid == u } }
    }

    static func skriv(_ m: MailStore) -> ComposeContext? {
        guard grunn.hasPrefix("skriv") else { return nil }
        func en(_ n: UInt32) -> MailItem { m.items.first { $0.uid == n }! }
        if grunn == "skriv-ny" || grunn == "skriv-tid" { return .new(accountID: a) }
        if grunn == "skriv-videresend" { let i = en(3); return .forward(i, m.bodies[i.id]!) }
        var c = ComposeContext.reply(en(3), m.bodies[en(3).id]!, all: true)
        c.body = "Hei!\n\nTakk for innkallingen. Jeg har lagt ved svaret vårt." + c.body
        if grunn == "skriv-lest" || grunn == "skriv-sending" {
            c.attachments = [Attachment(filename: "Høringssvar.pdf", mimeType: "application/pdf", data: Data(repeating: 1, count: 240_000)),
                             Attachment(filename: "Vedlegg med et svært langt filnavn som beskriver hele innholdet versjon 4.docx", mimeType: "application/msword", data: Data(repeating: 1, count: 90_000))]
        }
        if grunn == "skriv-ny2" { c.richText = true }
        return c
    }
}

/// Skjermene som ikke åpnes fra innboksen, vises direkte; resten er den ekte innboksen
struct SkjermtestRot: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var calendar: CalendarStore

    private func post(_ n: UInt32) -> MailItem { mail.items.first { $0.uid == n }! }

    var body: some View {
        innhold
            .task {
                guard Skjermtest.side > 1 else { return }
                try? await Task.sleep(for: .milliseconds(2300))
                for _ in 1..<Skjermtest.side { Self.rull(); try? await Task.sleep(for: .milliseconds(400)) }
            }
    }

    @ViewBuilder private var innhold: some View {
        switch Skjermtest.grunn {
        case "velkommen": WelcomeView()
        case "kontony": NavigationStack { AccountEditView(account: .blank(), isNew: true) }
        case "konto": NavigationStack { AccountEditView(account: accounts.accounts[0], isNew: false) }
        case "signatur": NavigationStack { SignaturesView() }
        case "varsler": NavigationStack { NotificationSettingsView() }
        case "vaer": NavigationStack { WeatherSettingsView() }
        case "regler", "regler-tom", "regler-ingen": NavigationStack { RulesListView() }
        case "regel": NavigationStack { RuleEditView(rule: settings.rules[1], isNew: false) }
        case "regelny": NavigationStack { RuleEditView(rule: MailRule(), isNew: true) }
        case "pakke": NavigationStack { RegelPakkeVisning(pakke: "Gamle filtre") }
        case "gruppe": NavigationStack { RegelGruppeVisning(tittel: "Nettbutikker", ids: Set(settings.rules.filter { $0.gruppe == "Nettbutikker" }.map(\.id))) }
        case "filtre", "filtre-tom": NavigationStack { FiltersListView() }
        case "filteret": NavigationStack { FilterEditView(filter: settings.filters[1], isNew: false) }
        case "gjoreliste": NavigationStack { GjorelisteInnloggingView() }
        case "endrenavn": EndreNavnArk(adresse: "kristoffer.alexander.fredriksen@et-veldig-langt-domenenavn.eksempel.invalid", navnNå: "Kristoffer", signaturNavn: "Kristoffer A. Fredriksen-Eksempelstad")
        case "original":
            if let m = mail.bodies[post(5).id] { OriginalArk(item: post(5), message: m) { OriginalHTML(html: m.htmlBody ?? "", dark: false) } }
        case "hendelse": EventDetailView(eventID: "h1")
        case "nyhendelse": EventEditorView(draft: EventDraft.at(Skjermtest.iMorgen))
        case "kalenderinnst": NavigationStack { CalendarSettingsView() }
        default: InboxView()
        }
    }

    /// Ruller den største rulleflaten på toppen én skjermhøyde
    static func rull() {
        guard let vindu = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow) else { return }
        var topp = vindu.rootViewController
        while let p = topp?.presentedViewController { topp = p }
        var funnet: [UIScrollView] = []
        func gå(_ v: UIView) { if let s = v as? UIScrollView, s.contentSize.height > s.bounds.height + 20, s.bounds.height > 200, s.window != nil { funnet.append(s) }; v.subviews.forEach(gå) }
        topp?.view.map(gå)
        guard let s = funnet.max(by: { $0.bounds.height * $0.bounds.width < $1.bounds.height * $1.bounds.width }) else { return }
        let maks = s.contentSize.height + s.adjustedContentInset.bottom - s.bounds.height
        s.setContentOffset(CGPoint(x: 0, y: min(maks, s.contentOffset.y + (s.bounds.height - s.adjustedContentInset.top - s.adjustedContentInset.bottom) * 0.9)), animated: false)
    }
}
#else
enum Skjermtest { static let slåttPå = false }
#endif
