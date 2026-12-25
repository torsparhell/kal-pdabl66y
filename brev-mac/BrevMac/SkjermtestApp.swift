import SwiftUI
import AppKit
import SwiftMail
import Felles

/// Bare på grenen skjermbilder-mac/brev: erstatter BrevMacApp. Ingen nett, nøkkelring, varsler eller synk.
@main
struct SkjermtestMacApp: App {
    @NSApplicationDelegateAdaptor(SkjermDelegat.self) private var delegat
    var body: some Scene { Settings { EmptyView() } }
}

/// Holder vinduet utenfor skjermen (macOS flytter ellers vinduer med tittel inn igjen)
final class SkjermVindu: NSWindow {
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

@MainActor
final class SkjermDelegat: NSObject, NSApplicationDelegate {
    private var behold: [Any] = []

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        // Uten sandkasse kunne testen rørt den ekte appens filer: da gjøres ingenting
        guard Skjermtest.på, NSHomeDirectory().contains("Containers/no.sparhell.brev.skjermprove") else {
            print("IKKE SANDKASSE \(Skjermtest.på)"); fflush(stdout); exit(1)
        }
        if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
        NSApp.appearance = NSAppearance(named: ProcessInfo.processInfo.arguments.contains("Dark") ? .darkAqua : .aqua)
        BrevFelles.start()
        let accounts = AccountStore(), settings = SettingsStore()
        let mail = MailStore(accounts: accounts, settings: settings)
        let kalender = CalendarStore(accounts: accounts, settings: settings)
        let gjoremal = TaskStore(settings: settings)
        PoengStore.shared.tasks = gjoremal
        NesteGjoremalStore.shared.tasks = gjoremal
        Skjermtest.fyll(accounts, settings, mail, kalender, gjoremal)
        let state = MacState()
        behold = [accounts, settings, mail, kalender, gjoremal, state]
        let navn = Skjermtest.grunn
        UserDefaults.standard.set(navn == "magasin" ? BrevDesign.magasin.rawValue : BrevDesign.klassisk.rawValue, forKey: BrevDesign.nokkel)
        func post(_ n: UInt32) -> MailItem { mail.items.first { $0.uid == n }! }
        func velg(_ n: UInt32) { state.sidebar = .inbox(nil); state.selection = [post(n).id] }
        func vis(_ v: some View, _ b: CGFloat, _ h: CGFloat) {
            let rot = v.environmentObject(accounts).environmentObject(settings).environmentObject(mail)
                .environmentObject(state).environmentObject(kalender).environmentObject(gjoremal)
                .environment(\.controlActiveState, .key)
                .tint(Theme.accent)
            let c = NSHostingController(rootView: rot)
            c.sceneBridgingOptions = [.toolbars, .title]
            let w = SkjermVindu(contentRect: NSRect(x: -20000, y: -20000, width: b, height: h), styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            w.title = "Brev"
            w.contentViewController = c
            w.setContentSize(NSSize(width: b, height: h))
            w.setFrameOrigin(NSPoint(x: -20000, y: -20000))
            w.orderFrontRegardless()
            behold.append(w)
        }
        func hoved() { vis(MainView(), 1280, 800) }
        let bobleKladd = Angring(tekst: "Kladd lagret", fjernet: [], tilbake: {}, knapp: "Forkast")
        switch navn {
        case "hoved", "magasin": velg(4); hoved()
        case "leser-lang": velg(3); hoved()
        case "bobler", "bobler-sending":
            velg(1)
            mail.kladdAngre = bobleKladd
            if navn == "bobler" { mail.undoBubble = .init(text: "Arkivert", entries: [], poeng: 2) } else {
                var c = ComposeContext(accountID: Skjermtest.a); c.to = "kari@eksempel.invalid"; c.subject = "Hei"
                mail.pendingSend = .init(entryID: UUID(), context: c, deadline: Date().addingTimeInterval(28))
            }
            hoved()
        case "venter":
            OppfolgingStore.shared.all = Skjermtest.venter()
            state.sidebar = .oppfolging
            var c = ComposeContext(accountID: Skjermtest.a); c.to = "kari@eksempel.invalid"; c.subject = "Hei"
            mail.pendingSend = .init(entryID: UUID(), context: c, deadline: Date().addingTimeInterval(28))
            hoved()
        case "utboks": state.sidebar = .outbox; mail.undoBubble = .init(text: "Arkivert", entries: [], poeng: 2); hoved()
        case "fullt": state.sidebar = .inbox(nil); hoved()
        case "feilbanner": velg(1); mail.actionError = "Fikk ikke arkivert e-posten: Serveren svarte ikke. Den prøves igjen når nettet er tilbake."; hoved()
        case "leservindu-feil":
            mail.actionError = "Vedlegget «Program vårseminar.pdf» lot seg ikke åpne. Innholdet kom ikke med fra serveren."
            vis(ReaderView(item: post(1), iEgetVindu: true).brevFeilbanner(mail, kunNårAktivt: true), 820, 760)
        case "invitasjon": vis(ReaderView(item: post(4), iEgetVindu: true), 820, 760)
        case "skriv-feil":
            let i = post(3)
            let id = state.newCompose(.reply(i, mail.bodies[i.id]!, all: true))
            mail.actionError = "Fikk ikke lagt ved «Bilder»: Brev får ikke lese mappen."
            vis(MacComposeView(windowID: id, initial: state.composeContexts[id]!).brevFeilbanner(mail, kunNårAktivt: true), 680, 560)
        case "gjoremal": vis(MacTaskSheet(item: post(6), message: mail.bodies[post(6).id], suggestion: Skjermtest.forslag), 500, 600)
        case "generelt": vis(GeneralPane().formStyle(.grouped), 720, 900)
        case "konto": vis(MacAccountEditor(account: accounts.accounts[0], isNew: false) {}.formStyle(.grouped), 480, 700)
        case "innlogging": vis(MacInnloggingArk {}, 500, 440)
        default: print("ukjent \(navn)"); exit(1)
        }
        SkjermProve.tegn()
    }
}
