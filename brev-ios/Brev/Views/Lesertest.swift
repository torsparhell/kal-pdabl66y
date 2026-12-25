#if DEBUG
import SwiftUI
import SwiftMail

/// Åpner oppdiktede e-poster i den ekte leseren, i simulatoren, så åpningen kan filmes (Tor 23.12.2026: teksten fløy rundt og
/// ble forskjellig hver gang). Startes med `-lesertest`; finnes bare i DEBUG, aldri i TestFlight. Se .github/workflows/lesertest.yml.
@MainActor
enum Lesertest {
    static let på = ProcessInfo.processInfo.arguments.contains("-lesertest")
    static let konto = UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!

    static let bilde = "data:image/svg+xml;base64," + Data("<svg xmlns='http://www.w3.org/2000/svg' width='640' height='200'><rect width='640' height='200' fill='#39c'/></svg>".utf8).base64EncodedString()
    static let lorem = "Dette er en oppdiktet e-post som bare brukes i testen. Linjene er lange nok til å brytes flere ganger på telefonen, så vi ser om teksten flytter seg. "

    /// Små skrifter med låst linjehøyde, som Apples e-poster
    static let fast = """
    <html><head><style>.w{max-width:100%}p{font-size:12px;line-height:16px;color:#333;margin:0 0 8px;font-family:Helvetica}</style></head><body>
    <table width="100%" cellpadding="0" cellspacing="0"><tr><td><h1 style="font-size:16px;text-align:center">Bekreft adressen din</h1></td></tr>
    <tr><td><p>\(lorem)\(lorem)</p><p><b>123456</b></p><p>Koden varer i tre timer.</p><p><b>Hvorfor har du fått denne?</b><br>\(lorem)</p><p>\(lorem)\(lorem)</p><p>Hilsen Testfirma</p></td></tr></table></body></html>
    """
    /// Bredt nyhetsbrev som må skaleres ned
    static let bredt = """
    <html><body bgcolor="#eeeeee"><center><table width="640" bgcolor="#ffffff"><tr><td><img src="\(bilde)" width="640" height="200"></td></tr>
    <tr><td style="padding:20px;font:16px/24px Arial"><h2>Ukens nyheter</h2>\(lorem)\(lorem)</td></tr>
    <tr><td><table width="640"><tr><td width="320" style="font:14px/20px Arial;padding:10px">\(lorem)</td><td width="320" style="font:14px/20px Arial;padding:10px">\(lorem)</td></tr></table></td></tr></table></center></body></html>
    """
    /// Outlook-svar med historikk
    static let svar = """
    <html><head><style>p.MsoNormal{margin:0;font-size:11pt;font-family:Calibri}</style></head><body><div class="WordSection1"><p class="MsoNormal">Hei,</p><p class="MsoNormal">&nbsp;</p><p class="MsoNormal">\(lorem)</p>
    <div style="border:none;border-top:solid #E1E1E1 1.0pt;padding:3.0pt 0 0 0"><p class="MsoNormal"><b>Fra:</b> Kari Test &lt;kari@example.com&gt;<br><b>Sendt:</b> mandag 21. desember 2026 13:12<br><b>Til:</b> Ola Test &lt;ola@example.com&gt;<br><b>Emne:</b> Møte</p></div><p class="MsoNormal">\(lorem)</p><p class="MsoNormal">Med vennlig hilsen</p><p class="MsoNormal">Kari Test</p></div></body></html>
    """
    static let vanlig = "<html><body><div dir=\"ltr\"><p>Hei Ola!</p><p>\(lorem)</p><p>\(lorem)\(lorem)</p><p>Hilsen Kari</p></div></body></html>"

    static func lag(_ uid: UInt32, _ emne: String, _ html: String, svarPå: MessageID? = nil) -> (MailItem, Message)? {
        let del = MessagePart(sectionString: "1", contentType: "text/html; charset=utf-8", encoding: "8bit", data: Data(html.utf8))
        let info = MessageInfo(sequenceNumber: SequenceNumber(uid), uid: SwiftMail.UID(uid), subject: emne, from: "Kari Test <kari@example.com>",
                               to: ["ola@example.com"], date: Date(timeIntervalSince1970: 1_798_000_000 + Double(uid) * 3600),
                               messageId: MessageID(localPart: "t\(uid)", domain: "example.com"), inReplyTo: svarPå,
                               references: svarPå.map { [$0] }, flags: [.seen], parts: [del])
        guard let item = MailItem(accountID: konto, info: info) else { return nil }
        return (item, Message(header: info, parts: [del]))
    }
}

struct LesertestVisning: View {
    @EnvironmentObject var mail: MailStore
    @State private var path: [MailItem] = []
    @State private var compose: ComposeContext?
    @State private var poster: [MailItem] = []
    @State private var status = ""

    var body: some View {
        NavigationStack(path: $path) {
            List(poster) { item in
                Text(item.subject).frame(minHeight: 60)
                    .onAppear { Apneklar.delt.synlig(item, fraSok: false, mail: mail) }
                    .onDisappear { Apneklar.delt.borte(item) }
            }
            .navigationTitle("Test " + status)
            .navigationDestination(for: MailItem.self) { item in
                MessageDetailView(itemID: item.id, start: item, compose: $compose, path: $path).id(item.id)
            }
        }
        .task { await kjør() }
    }

    private func kjør() async {
        let første = MessageID(localPart: "t4", domain: "example.com")
        let alle = [Lesertest.lag(1, "Fast linjehøyde", Lesertest.fast), Lesertest.lag(2, "Bredt nyhetsbrev", Lesertest.bredt),
                    Lesertest.lag(3, "Vanlig", Lesertest.vanlig), Lesertest.lag(4, "Møte om turen", Lesertest.vanlig),
                    Lesertest.lag(5, "Sv: Møte om turen", Lesertest.svar, svarPå: første)].compactMap { $0 }
        for (item, message) in alle { BodyDisk.save(message, id: item.id) }
        try? await Task.sleep(for: .seconds(1))
        mail.settTestposter(alle.map(\.0))
        poster = alle.map(\.0).filter { $0.uid != 4 }
        try? await Task.sleep(for: .seconds(6))
        // Runde 1: klargjort på forhånd. Runde 2: rett etter hverandre. Runde 3: ingenting klart (som en helt ny e-post)
        for runde in 1...3 {
            for item in poster {
                if runde == 3 { Apneklar.delt.glem() }
                print("LESERTEST \(runde) \(item.subject) klar=\(Apneklar.delt.side(item.id, fraSok: false) != nil) \(Date().timeIntervalSince1970)")
                path = [item]
                try? await Task.sleep(for: .seconds(3))
                path = []
                status = "\(runde)"
                try? await Task.sleep(for: runde == 2 ? .milliseconds(700) : .seconds(3))
            }
        }
        print("LESERTEST FERDIG")
        status = "ferdig"
    }
}
#endif
