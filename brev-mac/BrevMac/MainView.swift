import SwiftUI

/// Hovedvinduet: postkasser til venstre, lista i midten og e-posten til høyre (som Spark og Apple Mail)
struct MainView: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var state: MacState
    @ObservedObject private var notifications = NotificationManager.shared
    /// Utkast Claude har laget til deg – blå KI-knapp i verktøylinja (Tor 6.12.2026, som på iPhone)
    @ObservedObject private var claudeUtkast = ClaudeUtkastStore.shared
    @Environment(\.openWindow) private var openWindow
    /// Hurtigtast uten ⌘ på e-posten som er markert
    private func utfør(_ h: Hurtigtaster.Handling) {
        let valgte = state.selection.compactMap { mail.item($0) }
        let én = valgte.count == 1 ? valgte.first : nil
        switch h {
        case .nyEpost:
            openWindow(id: "compose", value: state.newCompose(.new(accountID: mail.defaultAccountID)))
        case .svar, .svarAlle, .videresend:
            guard let item = én else { return }
            Task {
                guard let m = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
                let c: ComposeContext = h == .videresend ? .forward(item, m) : .reply(item, m, all: h == .svarAlle && !item.andreMottakere.isEmpty)
                openWindow(id: "compose", value: state.newCompose(c))
            }
        case .utsett:
            state.snoozing = én
        case .arkiver, .slett, .lestUlest, .fest:
            guard !valgte.isEmpty else { return }
            // Hele samtalen – fra første e-post til den siste – som sveip og høyreklikk (Tor 7.12.2026)
            let alle = state.helSamtale(valgte, mail)
            if h == .arkiver { state.fjern(alle, som: .archive) { await mail.archive($0) }; return }
            if h == .slett { state.fjern(alle, som: .trash) { await mail.trash($0) }; return }
            // Lest/fest: samme mål for hele samtalen, som i høyreklikk-menyen
            if h == .lestUlest {
                let mål = !alle.allSatisfy(\.isSeen)
                Task { for i in alle where i.isSeen != mål { await mail.toggleSeen(i) } }
            } else {
                let mål = !alle.allSatisfy(\.isFlagged)
                Task { for i in alle where i.isFlagged != mål { await mail.toggleFlag(i) } }
            }
        }
    }

    @MainActor private static var gjenopprettet = false
    @Environment(\.openSettings) private var openSettings
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var fikenAddress = ""
    /// Klassisk (tre kolonner) eller Magasin (Tor 13.12.2026) – byttes med knappen i verktøylinja eller ⇧⌘M
    @AppStorage(BrevDesign.nokkel) private var design = BrevDesign.klassisk.rawValue

    var body: some View {
        bodyLag4
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        Group {
            bodyDel1
        }
    }

    @ViewBuilder private var bodyDel1: some View {
          if design == BrevDesign.magasin.rawValue {
        MagasinVindu()
          } else {
        NavigationSplitView(columnVisibility: $columns) {
        SidebarView()
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } content: {
        Group {
            if state.sidebar == .outbox {
                MacOutboxView()
            } else if state.sidebar == .oppfolging {
                MacOppfolgingView()
            } else {
                MessageListView()
            }
        }
            .navigationSplitViewColumnWidth(min: 300, ideal: 380, max: 560)
        } detail: {
        ReaderContainer()
        }
          }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .toolbar {
            ToolbarItem(placement: .primaryAction) { DesignBryter() }
            // Utkast fra Claude: åpner mappen «Fra Claude»; borte når det ikke er noen (Tor 6.12.2026, mappe 15.12.2026)
            if !claudeUtkast.treff.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Button { state.visFraClaude = true } label: {
                        Label(claudeUtkast.tittel, systemImage: "sparkles")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Theme.accent)
                    .help("\(claudeUtkast.tittel) – åpne «Fra Claude»")
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    openWindow(id: "compose", value: state.newCompose(.new(accountID: mail.defaultAccountID)))
                } label: {
                    Label("Ny e-post", systemImage: "square.and.pencil")
                }
                .help("Ny e-post (⌘N)")
            }
        }
        // Postkassen fra forrige gang (gk-brev-4-22): scope og mappe settes ved oppstart, uten å tømme valget
        .task {
            guard let item = state.sidebar, item != .inbox(nil) else { return }
            mail.accountFilter = item.accountFilter
            mail.scope = item.scope
            if case .folder(let folder) = item.scope { await mail.loadFolder(folder) }
            if case .egenMappe(let konto, let navn) = item.scope { await mail.loadEgenMappe(konto, navn) }
        }
        .onChange(of: state.sidebar) { _, item in
            guard let item else { return }
            state.selection = []
            mail.accountFilter = item.accountFilter
            mail.scope = item.scope
            // Forrige mappe som ennå lastes, stoppes (raske bytter hang, Tor 17.12.2026)
            state.mappeLasting?.cancel()
            if case .folder(let folder) = item.scope { state.mappeLasting = Task { await mail.loadFolder(folder) } }
            if case .egenMappe(let konto, let navn) = item.scope { state.mappeLasting = Task { await mail.loadEgenMappe(konto, navn) } }
        }
        .onChange(of: mail.reopenCompose?.id) { _, id in
            if id != nil, let ctx = mail.reopenCompose {
                openWindow(id: "compose", value: state.newCompose(ctx))
                mail.reopenCompose = nil
            }
        }
        // mailto:-lenker fra andre programmer åpner et skrivevindu, når Brev er valgt som e-postprogram på Macen
        // (Mail → Innstillinger → Generelt → Standard e-postleser). Gjennomgangen 12.12.2026.
        .onOpenURL { url in
            guard let ctx = ComposeContext.fraMailto(url, accountID: mail.defaultAccountID) else { return }
            NSApp.activate()
            openWindow(id: "compose", value: state.newCompose(ctx))
        }
        // «E-post ikke sendt – trykk for å rette»: Utboks vises (gk-brev-40)
        .onChange(of: notifications.openOutbox, initial: true) { _, åpne in
            guard åpne else { return }
            notifications.openOutbox = false
            state.sidebar = .outbox
            NSApp.activate()
        }
        .onChange(of: notifications.openItemID) { _, id in
            guard let id else { return }
            state.sidebar = .inbox(nil)
            NSApp.activate()
            let messageID = notifications.openMessageID
            notifications.openItemID = nil
            notifications.openMessageID = nil
            // Gå rett til e-posten i varselet, også når den ikke er i lista ennå (Tor 3.12 og 4.12.2026)
            Task {
                if let item = await mail.finnFraVarsel(itemID: id, messageID: messageID) {
                    state.selection = [item.id]
                }
            }
        }
        .confirmationDialog("Utsett til", isPresented: Binding(
            get: { state.snoozing != nil }, set: { if !$0 { state.snoozing = nil } }),
            titleVisibility: .visible, presenting: state.snoozing
        ) { item in
            snoozeButtons(for: item)
        }
    }

    private var bodyLag2: some View {
        bodyLag1
        // Ikke logget inn i gjørelista: spør med en gang ved oppstart, ikke gjemt i Innstillinger (Tor 2.12.2026)
        .sheet(isPresented: $state.visFraClaude) {
            NavigationStack {
                FraClaudeView { t in
                    state.visFraClaude = false
                    Task {
                        guard let message = await mail.hentForSkriving(t.item, feiltekst: "Fikk ikke hentet kladden") else { return }
                        openWindow(id: "compose", value: state.newCompose(mail.kladdKontekst(t.item, message, claudeRad: t.id, gjoremal: t.rad.gjoremal)))
                    }
                }
                .navigationTitle("Fra Claude")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Ferdig") { state.visFraClaude = false }
                    }
                }
            }
            .frame(minWidth: 460, idealWidth: 520, minHeight: 420, idealHeight: 560)
        }
        .sheet(isPresented: $state.visInnlogging) {
            MacInnloggingArk {
                state.gjoreInnlogget = GjorelisteInnlogging.innloggetSom != nil
                if state.gjoreInnlogget {
                    Task {
                        await RegelSynk.synk(settings)
                        await accounts.fillDefaultSignatures()
                        await mail.refresh()
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.gjoreInnlogget = GjorelisteInnlogging.innloggetSom != nil
            Task { await MacPush.shared.oppstart() }
            Task { await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active) }
        }
        // Våknet fra dvale: nye forbindelser og ny e-post med en gang, ikke etter to minutter (Tor 7.12.2026)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in
            Task {
                try? await Task.sleep(for: .seconds(3))   // nettet trenger et øyeblikk etter oppvåkning
                await mail.etterDvale()
                updateBadge()
            }
        }
        // Sendt eller slettet utkast fra Claude forsvinner fra knappen (sjekk hvert minutt, gratis)
        .task {
            while !Task.isCancelled {
                await claudeUtkast.oppdater(mail: mail, kontoer: accounts.active, tving: true)
                try? await Task.sleep(for: .seconds(PushAPI.aktiv ? 180 : 60))   // gk-brev-4-08
            }
        }
        .sheet(item: $state.ruleDraft) { rule in
            MacRuleEditView(rule: rule, isNew: true)
        }
        .sheet(item: $state.ruleBuilderItem) { item in
            MacRuleBuilderView(item: item)
        }
    }

    private var bodyLag3: some View {
        bodyLag2
        // «Send til Fiken» uten adresse: spør om den, lagre den og send (som på iPhone)
        .alert("Fiken-adressen", isPresented: Binding(
            get: { mail.fikenAddressPrompt != nil },
            set: { if !$0 { mail.fikenAddressPrompt = nil } })
        ) {
            TextField("navn@fiken.no", text: $fikenAddress)
            Button("Lagre og send til Fiken") {
                let item = mail.fikenAddressPrompt
                settings.fikenAddress = fikenAddress.trimmingCharacters(in: .whitespaces)
                mail.fikenAddressPrompt = nil
                if let item { Task { await mail.sendToFiken(item) } }
            }
            .disabled(!fikenAddress.contains("@"))
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Adressen i foreningens Fiken som fakturaer videresendes til. Den lagres i Innstillinger → Fiken.")
        }
        // Feilbanner øverst i stedet for popupen «Det gikk ikke» (designgjennomgang 20.12.2026)
        .brevFeilbanner(mail)
        // Nedlastinger fra e-posten og nettleseren som feilet (gk-brev-4-05, Tor 21.12.2026)
        .onReceive(NotificationCenter.default.publisher(for: .brevNedlastingFeilet)) { n in
            if let melding = n.object as? String { mail.actionError = melding }
        }
        // Alle boblene nederst i én stabel, så ingen legger seg oppå en annen:
        // «Kladd lagret · Forkast» / «Kladd forkastet · Angre» etter skrivevinduet (designgjennomgang 20.12.2026),
        // og «Angre sending» / «Arkivert · Angre», som også skal vises når Utboks eller «Venter på svar» står framme
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                AngreBoble(angre: $mail.kladdAngre)
                AngreBoble(angre: $mail.fikenAngre)
                MacUndoSendBar()
            }
        }
        .overlay {
            if accounts.accounts.isEmpty {
                ContentUnavailableView {
                    Label("Velkommen til Brev", systemImage: "envelope")
                } description: {
                    Text("Legg til e-postkontoene dine i Innstillinger (⌘,).")
                } actions: {
                    Button("Åpne innstillinger") { openSettings() }
                        .buttonStyle(.borderedProminent)
                }
                .background(.background)
            }
        }
    }

    private var bodyLag4: some View {
        bodyLag3
        .task {
            if Skjermtest.på { return }
            // Bare skrivevinduene som faktisk var åpne da Brev ble avsluttet, åpnes igjen (Tor 7.12.2026).
            // Andre lokale kladder (svar du gikk fra): med egen tekst legges de i Kladd på serveren, ellers fjernes de.
            if !Self.gjenopprettet {
                Self.gjenopprettet = true
                let åpne = MacState.taÅpneVinduer()
                var tilKladd = false
                for d in LocalDrafts.all() where d.saveToServer != true {
                    if åpne.contains(d.id.uuidString) && d.updated > Date().addingTimeInterval(-14 * 86400) {
                        openWindow(id: "compose", value: state.newCompose(d.context))
                    } else if LocalDrafts.tilKladdEllerFjern(d.id, mail: mail, send: false) {
                        tilKladd = true
                    }
                }
                if tilKladd { Task { await mail.flushOutbox() } }
            }
            await NotificationManager.shared.refreshStatus()
            // Varsler må være tillatt på Mac-en også – spør ved oppstart hvis det ikke er avgjort (Tor 8.12.2026)
            if !NotificationManager.shared.authorized,
               accounts.active.contains(where: { settings.notify(for: $0.id).enabled }) {
                await NotificationManager.shared.requestPermission()
            }
            // Ekte push fra serveren, som på iPhone (Tor 8.12.2026)
            await MacPush.shared.oppstart(tving: true)
            // Enkelttaster som i Spark: E arkiverer osv. (Innstillinger → Hurtigtaster, Tor 2.12.2026)
            Hurtigtaster.shared.start { utfør($0) }
            if !state.gjoreInnlogget && !accounts.accounts.isEmpty { state.visInnlogging = true }
            // Reglene deles med iPhone via serveren (Tor 2.12.2026)
            Task { await RegelSynk.synk(settings) }
            // Standardsignatur på kontoer som ikke har egen (som på iPhone)
            Task { await accounts.fillDefaultSignatures() }
            // Dine egne navn på adresser deles mellom iPhone og Mac (Tor 5.12.2026)
            Task { await NavnSynk.hent() }
            await refreshLoop()
        }
    }


    @ViewBuilder
    private func snoozeButtons(for item: MailItem) -> some View {
        ForEach(SnoozeOption.options()) { (option: SnoozeOption) in
            Button(option.title + " – " + option.whenText) {
                mail.snooze(item, until: option.date)
                state.selection.remove(item.id)
            }
        }
        Button("Avbryt", role: .cancel) {}
    }

    /// Mac-en står ofte på hele dagen: sjekk ny e-post hvert 30. sekund og varsle
    /// (før hvert 2. minutt – e-post kom over 3 min etter iPhone-varselet, Tor 8.12.2026)
    private func refreshLoop() async {
        await mail.refresh()
        updateBadge()
        var runde = 0
        while !Task.isCancelled {
            // Med ekte push sier serveren fra om ny e-post, så Brev trenger ikke spørre hvert 30. sekund
            // (gk-brev-4-08): hvert 2. minutt som reserve. Uten push som før.
            try? await Task.sleep(for: .seconds(PushAPI.aktiv ? 120 : 30))
            // Varslene kommer nå fra mail.refresh() (MailStore, bare Mac), så samme e-post i to kontoer
            // varsles én gang og ingen henting «spiser» varselet (Tor 8.12.2026)
            await mail.flushOutbox()
            await mail.refresh()
            updateBadge()
            // Mappene holdes ferske i bakgrunnen, så de vises med en gang fra hurtigbufferet og er oppdatert
            // når Tor trykker (Tor 21.12.2026). Én mappe hvert 30. s etter tur, aldri foran innboksen.
            runde += 1
            let mappe: SpecialFolder = [.sent, .drafts, .archive, .junk][runde % 4]
            if mail.scope != .folder(mappe) { await mail.loadFolder(mappe, stille: true) }
        }
    }

    private func updateBadge() {
        let unread = mail.unreadInbox(nil)
        NSApp.dockTile.badgeLabel = settings.badgeUnread && unread > 0 ? "\(unread)" : nil
    }
}

// MARK: Sidemeny

/// Radene øverst i sidemenyen, som kan dras i den rekkefølgen Tor vil (Tor 17.12.2026)
enum SideRad: String, CaseIterable {
    case alle, festet, vip, utsatt, venter, kalender, utboks, fraClaude, kladd, sendt, arkiv, spam, papirkurv
}

struct SidebarView: View {
    @ObservedObject private var claudeUtkastListe = ClaudeUtkastStore.shared
    @ObservedObject private var oppfolgingListe = OppfolgingStore.shared
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var state: MacState
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        List(selection: $state.sidebar) {
            // Rekkefølgen kan dras om, også Sendt over Innboks (Tor 17.12.2026). Den huskes på Macen.
            Section {
                ForEach(synligeRader, id: \.self) { rad in sideRad(rad) }
                    .onMove(perform: flytt)
            }
            if !settings.filters.isEmpty {
                Section("Filtre") {
                    ForEach(settings.filters) { f in
                        row(.filter(f.id), f.name.isEmpty ? "Filter" : f.name, f.icon,
                            count: mail.tallValgt(i: .filter(f.id), bareUleste: true))
                    }
                }
            }
            Section("Kontoer") {
                ForEach(accounts.active) { acc in
                    DisclosureGroup {
                        ForEach([SpecialFolder.sent, .drafts, .archive, .junk, .trash], id: \.self) { folder in
                            row(.accountFolder(acc.id, folder), folder.title, folder.icon)
                                .dropDestination(for: String.self) { ider, _ in
                                    switch folder {
                                    case .archive: return state.slipp(ider, mail, i: acc.id, til: .arkiv)
                                    case .trash: return state.slipp(ider, mail, i: acc.id, til: .papirkurv)
                                    default: return false
                                    }
                                }
                        }
                        // Egne mapper (forslag 20.12.2026): kan åpnes, og e-post kan dras hit fra lista
                        ForEach(state.egneMapper(acc.id), id: \.self) { navn in
                            row(.egenMappe(acc.id, navn), navn.split(separator: "/").last.map(String.init) ?? navn, "folder")
                                .dropDestination(for: String.self) { ider, _ in
                                    state.slipp(ider, mail, i: acc.id, til: .mappe(navn))
                                }
                        }
                    } label: {
                        // Innboksen kan alltid åpnes; med «skjul dubletter» vises det som ikke ligger i en annen innboks
                        row(.inbox(acc.id), acc.label, "tray", count: mail.tallUlesteInnboks(acc.id), color: acc.color)
                    }
                    .task { state.hentMapper(mail, for: acc.id) }
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                // Dagens poeng, i samme system som Gjøreliste (Tor 3.12.2026)
                if state.gjoreInnlogget { MacPoengKort() }
                if !state.gjoreInnlogget {
                    MacInnloggingLinje { state.visInnlogging = true }
                }
            }
        }
        .toolbar {
            ToolbarItem {
                // Mens innboksen hentes: et lite hjul i stedet for en grå knapp, så du ser at noe skjer
                // (Tor 7.12.2026: knappen «virket ikke»). Henger en konto, gir den opp etter 45 s.
                if mail.isLoading {
                    ProgressView()
                        .controlSize(.small)
                        .help("Henter e-post")
                } else {
                    Button {
                        Task { await mail.refresh() }
                    } label: {
                        Label("Hent ny e-post", systemImage: "arrow.clockwise")
                    }
                    .help("Hent ny e-post (⇧⌘N)")
                }
            }
        }
    }

    // MARK: Radene øverst, i Tors rekkefølge (Tor 17.12.2026)

    /// Lagret som «alle,festet,utsatt,…». Nye rader som ikke er i lista, legges til der de står som standard.
    @AppStorage("brev.mac.sidemenyRekkefolge") private var rekkefølgeTekst = ""

    private var rekkefølge: [SideRad] {
        var lagret = rekkefølgeTekst.split(separator: ",").compactMap { SideRad(rawValue: String($0)) }
        for (i, rad) in SideRad.allCases.enumerated() where !lagret.contains(rad) {
            lagret.insert(rad, at: min(i, lagret.count))
        }
        return lagret
    }

    /// Utboks og «Fra Claude» vises bare når det er noe der, som før
    private var synligeRader: [SideRad] {
        rekkefølge.filter { rad in
            switch rad {
            case .utboks: return !mail.outbox.isEmpty
            case .fraClaude: return !claudeUtkastListe.treff.isEmpty
            default: return true
            }
        }
    }

    private func flytt(_ fra: IndexSet, _ til: Int) {
        var synlige = synligeRader
        synlige.move(fromOffsets: fra, toOffset: til)
        // Skjulte rader beholder plassen sin etter raden de sto etter
        var alle = synlige
        let full = rekkefølge
        for (i, rad) in full.enumerated() where !alle.contains(rad) {
            if i > 0, let forrige = alle.firstIndex(of: full[i - 1]) { alle.insert(rad, at: forrige + 1) } else { alle.insert(rad, at: 0) }
        }
        rekkefølgeTekst = alle.map(\.rawValue).joined(separator: ",")
    }

    @ViewBuilder private func sideRad(_ rad: SideRad) -> some View {
        switch rad {
        // Tallene er husket til neste endring – sidemenyen tegnes ved hver endring i MailStore (yt-brev-23)
        case .alle: row(.inbox(nil), "Alle innbokser", "tray.2", count: mail.tallUlesteInnboks(nil))
        case .festet: row(.pinned, "Festet", "pin")
        case .vip: row(.vip, "VIP", "star", count: mail.tallValgt(i: .vip, bareUleste: true))
        // Utsatt viser alltid antallet, også 0 (Tor 17.12.2026)
        case .utsatt: row(.snoozed, "Utsatt", "clock", count: mail.tallValgt(i: .snoozed, bareUleste: false), visNull: true)
        case .venter: row(.oppfolging, "Venter på svar", "bell", count: oppfolgingListe.all.count, visNull: true)
        case .kalender:
            Button { openWindow(id: "kalender") } label: {
                Label { Text("Kalender") } icon: { Image(systemName: "calendar").foregroundStyle(Theme.accent) }
            }
            .buttonStyle(.plain)
            .help("Åpne månedskalenderen (⌥⌘K)")
        case .utboks:
            row(.outbox, "Utboks", "tray.and.arrow.up", count: mail.outbox.filter { $0.delivered != true }.count)
        case .fraClaude:
            Button { state.visFraClaude = true } label: {
                Label { Text("Fra Claude (\(claudeUtkastListe.treff.count))") } icon: {
                    Image(systemName: "sparkles").foregroundStyle(Theme.accent)
                }
            }
            .buttonStyle(.plain)
            .help("Utkast Claude har laget til deg")
        case .kladd: row(.folder(.drafts), SpecialFolder.drafts.title, SpecialFolder.drafts.icon)
        case .sendt: row(.folder(.sent), SpecialFolder.sent.title, SpecialFolder.sent.icon)
        case .arkiv: row(.folder(.archive), SpecialFolder.archive.title, SpecialFolder.archive.icon)
        case .spam: row(.folder(.junk), SpecialFolder.junk.title, SpecialFolder.junk.icon)
        case .papirkurv: row(.folder(.trash), SpecialFolder.trash.title, SpecialFolder.trash.icon)
        }
    }

    private func row(_ item: SidebarItem, _ title: String, _ icon: String, count: Int = 0, color: Color? = nil,
                     visNull: Bool = false) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: icon).foregroundStyle(color ?? Theme.accent)
        }
        .badge(visNull ? Text("\(count)") : (count > 0 ? Text("\(count)") : nil))
        .tag(item)
        // Klikk i sidemenyen avslutter søket og går dit, også når mappen alt er valgt (Tor 2.12.2026)
        .simultaneousGesture(TapGesture().onEnded { state.avsluttSøk += 1 })
    }
}
