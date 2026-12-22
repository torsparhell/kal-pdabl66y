// Skjermbilder av Brev med OPPDIKTEDE data. Ikke en del av appen. Bare på grenen skjermbilder/brev-ios.
import Felles
import SwiftMail
import SwiftUI

@main
struct SkjermbildeApp: App {
    init() { SBBrev.forbered() }
    var body: some Scene { WindowGroup { SkjermbildeRot(app: "brev", scener: SBBrev.scener) } }
}

@MainActor
enum SBBrev {
    static let konto = UUID(), konto2 = UUID()
    static var accounts: AccountStore!, settings: SettingsStore!, mail: MailStore!, calendar: CalendarStore!, tasks: TaskStore!, weather: WeatherStore!

    static func forbered() {
        URLProtocol.registerClass(SBNett.self)
        if let b = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: b) }
        accounts = AccountStore()
        for (id, navn) in [(konto, "ola"), (konto2, "lag")] {
            accounts.upsert(Account(id: id, displayName: "Ola Oppdiktet", label: navn.capitalized, email: "\(navn)@eksempel.invalid", username: navn,
                                    imapHost: "imap.eksempel.invalid", smtpHost: "smtp.eksempel.invalid"))
        }
        settings = SettingsStore(); mail = MailStore(accounts: accounts, settings: settings)
        calendar = CalendarStore(accounts: accounts, settings: settings); tasks = TaskStore(settings: settings); weather = WeatherStore(settings: settings)
        NesteGjoremalStore.shared.oppgave = GjorelisteAPI.NesteOppgave(id: "g", t: "Bestill lokale til årsmøtet", m: 2, pts: 21, modus: "viktigst", grunn: "Viktigst nå", igjen: 3)
        data()
    }

    static func data() {
        let midt = Calendar.current.startOfDay(for: Date())
        func e(_ n: UInt32, _ fra: String, _ emne: String, _ tekst: String, dag: Int, _ t: Double, sett: Bool = true, vedlegg: String? = nil, svarPå: String? = nil) -> MailItem {
            let deler = vedlegg.map { [MessagePart(sectionString: "2", contentType: "application/pdf", disposition: "attachment", filename: $0)] } ?? []
            let info = MessageInfo(sequenceNumber: SequenceNumber(n), uid: UID(n), subject: emne, from: "\"\(fra)\" <a\(n)@eksempel.invalid>", to: ["Ola Oppdiktet <ola@eksempel.invalid>"],
                                   date: midt.addingTimeInterval(Double(-dag) * 86400 + t * 3600), messageId: MessageID("<m\(n)@eksempel.invalid>"),
                                   references: svarPå.flatMap { MessageID($0) }.map { [$0] }, flags: sett ? [.seen] : [], parts: deler)
            var i = MailItem(accountID: konto, info: info)!
            i.preview = tekst
            return i
        }
        mail.items = [
            e(20, "Kari Oppdiktet", "Program for vårseminaret", "Hei! Her er utkastet til program. Si fra om du vil bytte plass på noe.", dag: 0, 0.02, sett: false, vedlegg: "Program.pdf"),
            e(19, "Eksempel Strøm og Fjernvarme Kundesenter", "Faktura for november", "Fakturaen din er klar. Forfall er om fjorten dager.", dag: 0, 0.015, sett: false, vedlegg: "Faktura 1042.pdf"),
            e(18, "Per Eksempelsen", "Sv: Nøkler til møterommet", "Fint, jeg legger dem i skranken før klokka ti.", dag: 0, 0.01, svarPå: "<m9@eksempel.invalid>"),
            e(17, "Nina Prøve", "Referat fra planmøtet med alle vedtakene og fristene vi ble enige om", "Referatet ligger i mappa. Les gjennom innen fredag, så retter jeg.", dag: 1, 20),
            e(16, "Biblioteket Eksempelvik", "Boka du venter på er klar", "Du kan hente den i skranken fram til torsdag.", dag: 1, 18.5, sett: false),
            e(15, "Jonas Fiktiv", "Bilder fra turen", "Her er de beste. Resten ligger i albumet.", dag: 1, 16, vedlegg: "Tur.jpg"),
            e(14, "Hytteutvalget", "Dugnad på hytta", "Vi trenger fire stykker til å rydde vedskjulet.", dag: 1, 12),
            e(13, "Eksempel Reiser", "Kvittering for togbilletter", "Takk for bestillingen. Billettene ligger vedlagt.", dag: 1, 9, vedlegg: "Kvittering.pdf"),
            e(9, "Per Eksempelsen", "Nøkler til møterommet", "Har du dem fortsatt?", dag: 1, 8),
            e(8, "Maja Tenkt", "Lunsj?", "Skal vi ta en matbit på onsdag?", dag: 3, 11),
            e(7, "Kommunen i Eksempelvik", "Svar på søknaden din", "Søknaden er behandlet. Se vedtaket.", dag: 3, 10, vedlegg: "Vedtak.pdf"),
        ]
        func g(_ n: Int, _ p: Int, gjort: Bool = false) -> (String, GjorelisteAPI.LinkedTask) {
            ("<m\(n)@eksempel.invalid>", GjorelisteAPI.LinkedTask(mid: nil, id: "t\(n)", t: "Oppdiktet", done: gjort, dropped: nil, d: nil, pts: p))
        }
        tasks.linked = Dictionary(uniqueKeysWithValues: [g(20, 23), g(17, 35), g(13, 12, gjort: true)])
        let ja = FikenVurdering.Svar(til_fiken: true, type: nil, sikker: true, hytte: nil, videre_til_hytte: nil, grunn: nil, forelopig: nil)
        for i in mail.items where [19, 13].contains(i.uid) { FikenVurdering.delt.svar[Fiken.key(i)] = ja }
        for i in mail.items { BodyDisk.save(melding(i), id: i.id) }
    }
    static func melding(_ i: MailItem) -> Message {
        let tekst = "Hei Ola\n\nFakturaen for november ligger vedlagt. Beløpet er 1 234 kroner, og forfall er om fjorten dager.\n\nTa kontakt hvis noe ikke stemmer.\n\nHilsen Eksempel Strøm"
        return Message(header: i.info, parts: [MessagePart(sectionString: "1", contentType: "text/plain; charset=utf-8", data: Data(tekst.utf8))]
            + i.info.parts.map { MessagePart(sectionString: "2", contentType: $0.contentType, disposition: "attachment", filename: $0.filename, size: 48_000, data: Data(repeating: 65, count: 900)) })
    }
    static func e(_ uid: UInt32) -> MailItem { mail.items.first { $0.uid == uid }! }

    static func miljø<V: View>(_ v: V, _ storrelse: DynamicTypeSize = .large) -> AnyView {
        AnyView(v.environmentObject(accounts).environmentObject(settings).environmentObject(mail).environmentObject(calendar)
            .environmentObject(tasks).environmentObject(weather).tint(Theme.accent).background(Theme.background.ignoresSafeArea())
            .fontDesign(Theme.FontStyle.spark.design).dynamicTypeSize(storrelse))
    }
    struct Leser: View {
        let item: MailItem
        @State var compose: ComposeContext?
        @State var path: [MailItem]
        init(_ i: MailItem) { item = i; _path = State(initialValue: [i]) }
        var body: some View {
            NavigationStack(path: $path) {
                Color.clear.navigationDestination(for: MailItem.self) { MessageDetailView(itemID: $0.id, start: $0, compose: $compose, path: $path) }
            }
        }
    }
    static var scener: [SBScene] {
        [
            SBScene("innboks", sider: 2, for_: { settings.fikenILista = false }) { miljø(InboxView()) },
            SBScene("innboks-fiken", sider: 1, for_: { settings.fikenILista = true }) { miljø(InboxView()) },
            SBScene("innboks-storst-tekst", sider: 1, for_: { settings.fikenILista = true }) { miljø(InboxView(), .accessibility2) },
            SBScene("faktura", sider: 1) { miljø(Leser(e(19))) },
            SBScene("faktura-sendt", sider: 1, for_: { Fiken.markSent(key: Fiken.key(e(13)), tilServer: false) }) { miljø(Leser(e(13))) },
            SBScene("faktura-storst-tekst", sider: 1) { miljø(Leser(e(19)), .accessibility2) },
            SBScene("vanlig", sider: 1) { miljø(Leser(e(20))) },
        ]
    }
}
