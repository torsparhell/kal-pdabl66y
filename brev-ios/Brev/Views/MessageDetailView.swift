import SwiftUI
import UniformTypeIdentifiers
import ImageIO
import Felles
import WebKit
import QuickLook
import SwiftMail

/// Lesevisningen, som i Spark: emnet øverst og hver e-post i samtalen som et kort.
/// Eldre e-poster er foldet sammen (avsender, dato og to linjer), den nyeste er åpen.
struct MessageDetailView: View {
    let itemID: String
    /// E-posten slik den var da den ble åpnet: brukes hvis den er ute av lista et øyeblikk
    /// (f.eks. mens innboksen oppdateres etter et varsel), så skjermen aldri står tom
    var start: MailItem? = nil
    /// Åpnet fra et søketreff: samtalen åpnes på treffet
    var fraSok = false
    @Binding var compose: ComposeContext?
    @Binding var path: [MailItem]
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var kalenderen: CalendarStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.dismiss) private var dismiss

    @State private var item: MailItem?
    @State private var thread: [MailItem] = []
    @State private var messages: [String: Message] = [:]
    @State private var errors: [String: String] = [:]
    @State private var expanded: Set<String> = []
    @State private var moving: MailItem?
    /// Ytre skjerm (smal): Slett flyttes inn i «…» så søylen ikke får «…» inni «…» (Tor 21.12.2026)
    @Environment(\.horizontalSizeClass) private var bredde
    @State private var addingEvent: EventDraft?
    @State private var previewURL: URL?
    @State private var composingTask: TaskComposeRequest?
    @State private var makingRule: MailItem?
    @State private var showingCalendar = false
    /// Gjøremål-arket fra knappen i søylen (Tor 3.12.2026)
    @State private var visGjoremal = false
    /// Svar som kom mens samtalen sto åpen og ikke er sett ennå (boblen nederst, Tor 8.12.2026)
    @State private var nyeSvar: [String] = []
    /// «↑ N eldre i samtalen» øverst: vises når samtalen åpnes på den nyeste, til den eldste er sett (Tor 10.12.2026)
    @State private var visEldre = false
    @State private var eldsteSynlig = false
    /// E-posten samtalen åpnes på. Den holdes øverst mens kortene, bildene og eldre e-poster over den får sin høyde, til Tor
    /// selv ruller eller trykker. Før ble det rullt på faste tidspunkter, og det som kom etterpå, skjøv feil e-post inn
    /// (Tor 23.12.2026)
    @State private var mål: String?
    @State private var holderMål = false
    @State private var hold = Samtalehold()

    // Hele siden vises i ett (Tor 23.12.2026, se Apneklar)
    /// Alt er på plass, og siden vises
    @State private var klar = false
    @State private var lastet = false
    /// Samtalen og innholdet er hentet; da mangler bare at nettvisningene er tegnet
    @State private var forberedt = false
    @State private var nettKlare: Set<String> = []
    @State private var visHjul = false
    /// Vedleggskortet øverst: bestemt når siden vises, så det ikke dukker opp og skyver på teksten. nil = etter samtalen
    @State private var visSamlet: Bool?
    /// Eldre e-poster som ble funnet etter at siden ble vist
    @State private var eldreVenter: [MailItem] = []
    @State private var etterGjort: Set<String> = []

    init(itemID: String, start: MailItem? = nil, fraSok: Bool = false, compose: Binding<ComposeContext?>, path: Binding<[MailItem]>) {
        self.itemID = itemID
        self.start = start
        self.fraSok = fraSok
        _compose = compose
        _path = path
        // Gjort klar mens raden sto i lista: alt er med i første bilde
        guard let start, let side = Apneklar.delt.side(itemID, fraSok: fraSok) else { return }
        _item = State(initialValue: start)
        _thread = State(initialValue: side.thread)
        _messages = State(initialValue: side.messages)
        _expanded = State(initialValue: side.expanded)
        _mål = State(initialValue: side.mål)
        _holderMål = State(initialValue: !side.bareSvar)
        _visEldre = State(initialValue: !side.bareSvar)
        _visSamlet = State(initialValue: Reaksjon.utenReaksjoner(side.thread).count > 1)
        _forberedt = State(initialValue: true)
        // Åpnes samtalen på et kort lenger ned, vises siden først når den er rullet dit (noen hundredeler), så den ikke hopper
        _klar = State(initialValue: side.bareSvar || Reaksjon.utenReaksjoner(side.thread).first?.id == side.mål)
    }

    /// Samtalen uten reaksjonene – de vises som merker under e-posten de hører til (Tor 6.12.2026)
    private var kortene: [MailItem] { Reaksjon.utenReaksjoner(thread) }
    /// Signaturen samtalen sist ble regnet ut for (leses ikke i body, så den tegner ikke noe på nytt)
    @State private var samtaleSignatur: Int?

    /// Den nyeste e-posten i samtalen (svar går til den)
    private var latest: MailItem? { kortene.last ?? item }
    private var message: Message? { latest.flatMap { messages[$0.id] } }

    /// Minimerte utkast som svarer på en e-post i denne samtalen
    private var utkastISamtalen: [ComposeContext] {
        let ids = Set(thread.map(\.id))
        let mids = Set(thread.compactMap { $0.info.messageId?.description })
        return mail.minimizedDrafts.filter { d in
            if let r = d.replyItem, ids.contains(r.id) { return true }
            if let r = d.inReplyTo { return mids.contains(r.description) }
            return false
        }
    }

    var body: some View {
        bodyLag1
            // «Ikke faktura · Angre» etter × i Fiken-seksjonen
            .overlay(alignment: .bottom) { AngreBoble(angre: $mail.fikenAngre) }
            .onDisappear { mail.fikenAngre = nil }
    }

    /// Kalenderforslaget under emnet, eller «Ser etter møter» mens Claude leser (skilt ut av bodyKjerne 21.12.2026)
    @ViewBuilder private func kalenderforslag(_ item: MailItem) -> some View {
        if !thread.contains(where: { del in messages[del.id].map { m in LeserCache.invitasjon(del.id, m) != nil } ?? false }),
           let suggestion = mail.suggestion(for: item.id) {
            // Ikke når e-posten har en invitasjon – den har sitt eget kort (Tor 4.12.2026)
            if let par = kalenderen.endringsforslag(suggestion, item: item, tekst: tekstFor(item)) {
                // Står alt i kalenderen, men e-posten har nye detaljer: foreslå å oppdatere (skisse A, Tor 7.12.2026)
                EndringsforslagKort(forslag: par.forslag, hendelse: par.hendelse) {
                    mail.dismissSuggestion(item.id)
                }
                .id(par.forslag.visningsID)
                .padding(.horizontal)
                .padding(.bottom, 10)
                .task(id: par.forslag.nokkel) {
                    if await Endringsforslag.sjekkOgLagre(par.forslag) { mail.dismissSuggestion(item.id) }
                }
            } else {
            // Én boble: forslaget, «Samme dag: …», og uka bak «Vis uka» (Tor 3.12.2026)
            SuggestionBanner(suggestion: suggestion,
                             altIKalenderen: suggestion.iKalenderen ?? kalenderen.samme(som: suggestion)?.title,
                             sammeDag: sammeDag(suggestion),
                             uke: AnyView(InvitationWeek(event: ProposedEvent(title: suggestion.title, start: suggestion.start,
                                                                            end: suggestion.end, allDay: suggestion.allDay)) {
                                 addingEvent = suggestion.draft(from: item.id, subject: item.subject, sender: item.senderName)
                                 return nil
                             }),
                             onVelgDag: { mail.velgDag(item.id, $0) }) {
                addingEvent = suggestion.draft(from: item.id, subject: item.subject, sender: item.senderName)
            } onDismiss: {
                mail.dismissSuggestion(item.id)
            }
            }
        } else if mail.leserForMote.contains(item.id) {
            // Claude leser e-posten for møter – forslaget kommer her om noen sekunder (Tor 21.12.2026)
            MoteLeserLinje()
                .padding(.horizontal)
                .padding(.bottom, 6)
        }
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if let item {
                        // Bare møtesvar: «Kanskje på 8 møter» som overskrift, som raden i lista (Tor 16.12.2026)
                        Text(MailStore.svarOppsummering(kortene)?.tittel ?? item.subject)
                            .font(.title2.weight(.bold))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                            .padding(.bottom, 4)

                        // Alle vedleggene i samtalen på ett sted, og om de ligger i møtet (Tor 9.12.2026)
                        if visSamlet ?? (kortene.count > 1) {
                            SamtaleVedlegg(samtale: kortene) { del in
                                holderMål = false
                                withAnimation(.snappy) {
                                    expanded.insert(del.id)
                                    proxy.scrollTo(del.id, anchor: .top)
                                }
                                Task { await loadMessage(del) }
                            }
                            .padding(.bottom, 2)
                        }

                        kalenderforslag(item)
                        // Gjøremålet ligger bak knappen i søylen (Tor 3.12.2026)

                        let bareSvar = MailStore.svarOppsummering(kortene) != nil
                        ForEach(kortene) { mailItem in
                            let erEldste = mailItem.id == kortene.first?.id
                            if bareSvar && !expanded.contains(mailItem.id) {
                                // Møtesvar som korte linjer; trykk viser hele kortet med uka (Tor 16.12.2026)
                                MoteSvarLinje(item: mailItem,
                                              invitasjon: messages[mailItem.id].flatMap { LeserCache.invitasjon(mailItem.id, $0) }) {
                                    toggle(mailItem)
                                }
                                .padding(.horizontal, 14)
                                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .id(mailItem.id)
                                .task { await loadMessage(mailItem) }
                            } else {
                            MessageCard(item: mailItem,
                                        message: messages[mailItem.id],
                                        error: errors[mailItem.id],
                                        isExpanded: expanded.contains(mailItem.id),
                                        hideHistory: kortene.count > 1,
                                        alene: kortene.count <= 1,
                                        reaksjoner: Reaksjon.på(mailItem, i: thread),
                                        compose: $compose,
                                        addingEvent: $addingEvent,
                                        previewURL: $previewURL,
                                        nettKlar: {
                                            nettKlare.insert(mailItem.id)
                                            sjekkKlar()
                                        },
                                        prøvIgjen: {
                                            errors[mailItem.id] = nil
                                            Task { await loadMessage(mailItem) }
                                        }) {
                                toggle(mailItem)
                            }
                            .id(mailItem.id)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("samtale")).minY } action: { _ in
                                if mailItem.id == mål { holdMål(proxy) }
                            }
                            // Nytt svar rullet fram: boblen trengs ikke lenger
                            .onScrollVisibilityChange(threshold: 0.25) { synlig in
                                if synlig, nyeSvar.contains(mailItem.id) {
                                    withAnimation(.snappy) { nyeSvar.removeAll { $0 == mailItem.id } }
                                }
                                // Den eldste er sett: boblen øverst trengs ikke lenger
                                if erEldste { eldsteSynlig = synlig }
                                if synlig, erEldste, visEldre, !holderMål {
                                    withAnimation(.snappy) { visEldre = false }
                                }
                            }
                            }
                        }
                        // Svaret ditt nederst med en gang, mens det sendes og etterpå (som Spark, Tor 2.12.2026)
                        let ids = Set(thread.compactMap { $0.info.messageId?.description })
                        ForEach(mail.outgoing(inThreadWith: ids, except: ids)) { entry in
                            OutgoingCard(entry: entry)
                                .id(entry.id.uuidString)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                        // Minimert svar i samtalen: nederst som et utkast med «Fortsett» (Tor 4.12.2026)
                        ForEach(utkastISamtalen) { utkast in
                            UtkastKort(utkast: utkast) {
                                // Et trykk til før kortet er borte ga nil her og lukket skrivevinduet som nettopp åpnet
                                guard let c = mail.restoreMinimized(utkast.id) else { return }
                                compose = c
                            } sendNa: {
                                // Dobbelttrykk: bare det første trykket finner utkastet, så det sendes én gang
                                guard var c = mail.restoreMinimized(utkast.id) else { return }
                                c.sendStraks = true
                                compose = c
                            }
                                .id(utkast.id.uuidString)
                                .transition(.move(edge: .bottom).combined(with: .opacity))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .coordinateSpace(.named("samtale"))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in holdMål(proxy) }
            }
            .opacity(klar ? 1 : 0)
            .background(Theme.readerBackground)
            .onScrollPhaseChange { _, fase in if hold.torRuller(fase) { holderMål = false } }
            .overlay { if !klar && visHjul { ProgressView() } }
            .task { await load() }
            #if DEBUG
            .task {
                guard Skjermtest.på else { return }
                try? await Task.sleep(for: .milliseconds(1200))
                switch Skjermtest.grunn {
                case "gjoremalark", "gjoremalforslag": visGjoremal = true
                case "lagregel": makingRule = item
                case "leserkalender": showingCalendar = true
                default: break
                }
            }
            #endif
            // Må teksten hentes fra serveren, vises et hjul midt på siden. Aldri tom side i mer enn åtte sekunder
            .task { await ventPåKlar() }
            .overlay(alignment: .bottom) {
                let nye = kortene.filter { nyeSvar.contains($0.id) }
                if !nye.isEmpty {
                    NyeSvarBoble(nye: nye) {
                        holderMål = false
                        withAnimation(.snappy) {
                            proxy.scrollTo(nye[0].id, anchor: .top)
                            nyeSvar = []
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                if visEldreBoble {
                    EldreBoble(antall: antallEldre + eldreVenter.count) {
                        holderMål = false
                        visEldreSomVenter()
                        withAnimation(.snappy) {
                            proxy.scrollTo(kortene[0].id, anchor: .top)
                            visEldre = false
                        }
                    }
                }
            }
            .animation(.snappy, value: nyeSvar)
            .animation(klar ? .snappy : nil, value: visEldre)
            // Nytt svar i samtalen: rull ned til det
            .onChange(of: mail.outbox.map(\.id)) { old, new in
                if let added = new.first(where: { !old.contains($0) }) {
                    holderMål = false
                    withAnimation(.snappy) { proxy.scrollTo(added.uuidString, anchor: .bottom) }
                }
            }
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .onDisappear { Apneklar.delt.kjør() }   // tilbake i lista: siden gjøres klar igjen
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .vedleggsvisning($previewURL)   // bilder kan sveipes ned for å lukkes (Tor 6.12.2026)
        .sheet(isPresented: $visGjoremal) {
            if let item {
                GjoremalArk(item: item, composing: $composingTask) { behold in
                    visGjoremal = false
                    // Hele samtalen arkiveres, som med Arkiver-knappen; gjøremålet blir gjort –
                    // med «Arkiver, behold gjøremålet» står det igjen i Gjøreliste (ønskeliste 18.12.2026)
                    let inInbox = thread.filter { $0.folder == "INBOX" }
                    let targets = inInbox.isEmpty ? [item] : inInbox
                    if behold { PoengStore.shared.behold(targets) { [mail] melding in mail.actionError = melding } }
                    act(on: item, leaving: .archive, items: targets) {
                        for t in targets { await mail.archive(t) }
                    }
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(item: $composingTask) { request in
            TaskComposerView(item: request.item, suggestion: request.suggestion)
        }
        .sheet(item: $makingRule) { target in
            RuleBuilderView(item: target) { leaves in
                // Regelen tar denne e-posten: rett tilbake til innboksen
                if leaves {
                    if !path.isEmpty { path = [] } else { dismiss() }
                }
            }
        }
        .sheet(isPresented: $showingCalendar) {
            // Med invitasjon: måneden med møtet, og forslaget i tydelig farge (Tor 1.12.2026)
            let invitation = threadInvitation
            CalendarSheet(focus: invitation?.start,
                          proposal: invitation.flatMap { $0.isCancelled ? nil : $0.proposal })
        }
        .sheet(item: $addingEvent) { draft in
            EventEditorView(draft: draft)
        }
        .sheet(item: $moving) { target in
            FolderPicker(accountID: target.accountID, fraMappe: target.folder) { folder in
                act(on: target, leaving: .move) { await mail.move(target, to: folder) }
            }
        }
        .onReceive(mail.$items) { items in
            // Bare når e-posten faktisk er endret, ellers tegnes hele samtalen på nytt for ingenting
            // Aldri før load() har lagt inn e-posten, og aldri en annen e-post enn den siden viser: da ville emnet
            // og samtalen vært fra hver sin e-post (Tor 23.12.2026)
            if let nå = item, nå.id == itemID, let fresh = items.first(where: { $0.id == itemID }), fresh != nå { item = fresh }
            // Svar som kommer mens samtalen er åpen, dukker opp nederst med en gang (Tor 8.12.2026).
            // Her i stedet for onChange(of: mail.items.map(\.id)), som laget en liste av alle id-ene
            // i innboksen hver gang leseren ble tegnet. Task: $items sender før lista er byttet ut.
            // Bare når det faktisk er kommet til eller forsvunnet e-poster – ikke for hver «lest», hvert flagg
            // og hver forhåndsvisning som lastes (yt-brev-09)
            Task {
                guard !thread.isEmpty else { return }
                let signatur = mail.samtaleSignatur()
                guard signatur != samtaleSignatur else { return }
                samtaleSignatur = signatur
                await oppdaterSamtalen()
            }
        }
    }


    // MARK: Lasting

    /// Kalles hver gang noe i samtalen har fått ny høyde. Er e-posten den øverste, står samtalen på toppen med emnet
    private func holdMål(_ proxy: ScrollViewProxy) {
        guard holderMål, let mål, kortene.first?.id != mål else { return }
        var uten = Transaction()
        uten.disablesAnimations = true
        hold.holdt()
        withTransaction(uten) { proxy.scrollTo(mål, anchor: .top) }
    }

    /// E-postene over den samtalen ble åpnet på
    private var antallEldre: Int { kortene.firstIndex { $0.id == mål } ?? max(0, kortene.count - 1) }

    /// Siden vises først når alt i den er på plass, og ingenting flytter seg etterpå (Tor 23.12.2026, se Apneklar).
    /// Var den gjort klar i lista, er `klar` sann fra første bilde.
    private func load() async {
        guard !lastet, let current = mail.item(itemID) ?? start else { return }
        lastet = true
        samtaleSignatur = mail.samtaleSignatur()
        let varm = forberedt
        item = current
        if varm {
            // Noe nytt i samtalen siden siden ble gjort klar?
            flettInn(mail.thread(for: current))
            sjekkKlar()
        } else {
            await mail.eldreFraIndeksen(current)
            let hele = mail.thread(for: current)
            thread = hele
            let (åpne, nyeste, bareSvar) = Apneklar.åpning(current, hele, fraSok: fraSok)
            expanded = åpne
            // Samtalen åpnes på den, med boblen «↑ N eldre» øverst (Tor 10.12.2026). holdMål ruller når kortene er lagt ut
            mål = nyeste
            holderMål = !bareSvar
            visEldre = !bareSvar
            // De sammenfoldede kortene leses bare fra telefonen, så de kan si hva de er (Tor 2.12.2026)
            var lagrede: [String: Message] = [:]
            for t in hele where !åpne.contains(t.id) { if let m = await mail.lagretMelding(for: t) { lagrede[t.id] = m } }
            messages.merge(lagrede) { gammel, _ in gammel }
            visSamlet = kortene.count > 1
            for t in hele where åpne.contains(t.id) { await hentInnhold(t) }
            forberedt = true
            sjekkKlar()
        }

        // Åpnet = sett: varslene for samtalen fjernes, også når e-posten ikke merkes lest (Tor 7.12.2026)
        NotificationManager.shared.fjernVarsler(for: thread)
        // Bildene lagres og hendelser letes fram for det som alt sto på telefonen
        for t in thread { if let m = messages[t.id] { await etterÅpning(t, m) } }

        // Arkiverte e-poster tidligere i samtalen som ikke fantes på telefonen, hentes fra serveren (Tor 9.12.2026)
        await mail.hentTidligereISamtale(current)
        flettInn(mail.thread(for: current))

        // Sammenfoldede kort leses bare fra telefonen; fra serveren hentes de først når de åpnes (yt-brev-09).
        // Unntak: kalenderdeler (invitasjon, møtesvar) og reaksjoner – de vises uten at kortet åpnes.
        await hentResten()
        if settings.markReadOnOpen {
            for t in thread where !t.isSeen && t.folder == "INBOX" { await mail.markSeen(t) }
        }
        // Egne svar ligger i Sendt – hent den i bakgrunnen
        await mail.preloadSentIfNeeded()
        flettInn(mail.thread(for: current))
        await hentResten()
    }

    private func hentResten() async {
        let kortIder = Set(kortene.map(\.id))
        for t in thread where messages[t.id] == nil {
            if expanded.contains(t.id) || !kortIder.contains(t.id) || MailStore.harKalenderdel(t) {
                await loadMessage(t)
            } else if let lagret = await mail.lagretMelding(for: t), messages[t.id] == nil {
                messages[t.id] = lagret
                await etterÅpning(t, lagret)
            }
        }
    }

    /// E-poster som ble funnet etter at siden ble vist. Nyere legges nederst. Eldre ville skjøvet på det Tor leser: de
    /// venter bak boblen «↑ N eldre» øverst til han trykker på den (Tor 23.12.2026)
    private func flettInn(_ fersk: [MailItem]) {
        let kjente = Set((thread + eldreVenter).map(\.id))
        let kjenteMid = Set((thread + eldreVenter).compactMap { $0.info.messageId?.description })
        let nye = fersk.filter { t in
            !kjente.contains(t.id) && !(t.info.messageId.map { kjenteMid.contains($0.description) } ?? false)
        }
        guard !nye.isEmpty else { return }
        let nyesteViste = kortene.last?.date ?? .distantPast
        let eldre = Set(Reaksjon.utenReaksjoner(nye).filter { $0.date <= nyesteViste }.map(\.id))
        let senere = nye.filter { !eldre.contains($0.id) }
        var uten = Transaction()
        uten.disablesAnimations = true
        withTransaction(uten) {
            if !senere.isEmpty { thread = (thread + senere).sorted { $0.date < $1.date } }
            // Den nyeste står åpen, også når den ble funnet etterpå (svaret ditt fra Sendt)
            if !fraSok, !expanded.isEmpty, let siste = Reaksjon.utenReaksjoner(senere).last { expanded.insert(siste.id) }
            if !eldre.isEmpty { eldreVenter += nye.filter { eldre.contains($0.id) } }
        }
    }

    /// Trykk på «↑ N eldre»: de som ventet legges inn, og vedleggene deres vises øverst
    private func visEldreSomVenter() {
        guard !eldreVenter.isEmpty else { return }
        var uten = Transaction()
        uten.disablesAnimations = true
        withTransaction(uten) {
            thread = (thread + eldreVenter).sorted { $0.date < $1.date }
            eldreVenter = []
            visSamlet = nil
        }
        Task { await hentResten() }
    }

    private func ventPåKlar() async {
        guard !klar else { return }
        try? await Task.sleep(for: .milliseconds(500))
        visHjul = true
        for _ in 0..<75 {
            if klar || Task.isCancelled { return }
            try? await Task.sleep(for: .milliseconds(100))
            sjekkKlar()
        }
        if !Task.isCancelled { vis() }
    }

    private var visEldreBoble: Bool {
        guard klar else { return false }
        if !eldreVenter.isEmpty { return true }
        return visEldre && !eldsteSynlig && antallEldre > 0
    }

    /// Alt i de åpne kortene er klart: siden vises i ett
    private func sjekkKlar() {
        guard !klar, forberedt else { return }
        for t in kortene where expanded.contains(t.id) {
            if errors[t.id] != nil { continue }
            guard let m = messages[t.id] else { return }
            if HTMLView.html(t, m) != nil, !nettKlare.contains(t.id) { return }
        }
        guard holderMål, kortene.first?.id != mål else { return vis() }
        // holdMål har nettopp rullet til kortet: la det tegnes først
        Task {
            try? await Task.sleep(for: .milliseconds(40))
            vis()
        }
    }

    private func vis() {
        guard !klar else { return }
        var uten = Transaction()
        uten.disablesAnimations = true
        withTransaction(uten) { klar = true }
    }

    /// Henter teksten i en e-post uten å starte noe mer
    private func hentInnhold(_ target: MailItem) async {
        guard messages[target.id] == nil else { return }
        do {
            let loaded = try await mail.message(for: target)
            // HTML-en med bildene bygges utenfor hovedtråden før kortet tegnes (yt-brev-08)
            await MessageCard.forvarm(target, loaded)
            messages[target.id] = loaded
        } catch {
            guard !Task.isCancelled, !KalenderFeil.avbrutt(error) else { return }   // du gikk ut av e-posten: ikke en feil
            errors[target.id] = MailStore.describe(error)
        }
    }

    private func etterÅpning(_ target: MailItem, _ message: Message) async {
        guard etterGjort.insert(target.id).inserted else { return }
        mail.lagreBilderVedApning(target, message)
        await mail.scanIfNeeded(target, message)
    }

    /// Nye e-poster i samtalen etter at den ble åpnet (push, oppdatering): legges inn nederst, åpne,
    /// varslene fjernes og de merkes lest som resten av samtalen. Svar fra andre gir boblen nederst.
    /// E-poster som forsvinner fra lista (arkivert et annet sted) blir stående til du går ut.
    private func oppdaterSamtalen() async {
        guard let item, !thread.isEmpty else { return }
        // Eldre e-poster skyver ikke på det Tor leser: de venter bak boblen øverst
        let nyest = kortene.last?.date ?? .distantPast
        flettInn(mail.thread(for: item).filter { $0.date <= nyest })
        let kjente = Set((thread + eldreVenter).map(\.id))
        let kjenteMid = Set((thread + eldreVenter).compactMap { $0.info.messageId?.description })
        let tilkomne = mail.thread(for: item).filter { t in
            !kjente.contains(t.id) && !(t.info.messageId.map { kjenteMid.contains($0.description) } ?? false)
        }
        guard !tilkomne.isEmpty else { return }
        withAnimation(.snappy) { thread = (thread + tilkomne).sorted { $0.date < $1.date } }
        // Eldre e-poster (hentet fra arkivet) er ikke nye svar: de åpnes ikke og gir ingen boble
        let nyesteKjente = thread.filter { kjente.contains($0.id) }.map(\.date).max() ?? .distantPast
        let kort = Reaksjon.utenReaksjoner(tilkomne).filter { $0.date > nyesteKjente }
        for k in kort { expanded.insert(k.id) }
        nyeSvar += kort.filter(NyeSvarBoble.erNyttSvar).map(\.id)
        NotificationManager.shared.fjernVarsler(for: tilkomne)
        if settings.markReadOnOpen {
            for t in tilkomne where !t.isSeen && t.folder == "INBOX" { await mail.markSeen(t) }
        }
        for t in tilkomne { await loadMessage(t) }
    }

    private func loadMessage(_ target: MailItem) async {
        await hentInnhold(target)
        if let m = messages[target.id] { await etterÅpning(target, m) }
    }

    private func toggle(_ target: MailItem) {
        guard kortene.count > 1 else { return }
        holderMål = false
        withAnimation(.snappy) {
            if expanded.contains(target.id) { expanded.remove(target.id) } else { expanded.insert(target.id) }
        }
        Task { await loadMessage(target) }
    }

    /// Arkiver/slett/flytt, og gå så til neste e-post eller tilbake til lista (som valgt i innstillingene)
    /// Går tilbake (eller til neste) med en gang, og gjør jobben mot serveren etterpå (Tor 30.11.2026).
    /// E-posten forsvinner fra lista med en gang; uten nett legges handlingen i køen.
    private func act(on item: MailItem, leaving kind: SwipeAction? = nil, items: [MailItem]? = nil,
                     _ action: @escaping () async -> Void) {
        let next = settings.afterAction == .next ? mail.neighbor(after: item) : nil
        if let next {
            path = [next]
            Task { await action() }
            return
        } else if !path.isEmpty {
            // Tom sti = tilbake til lista (og tom høyreside i delt visning)
            path = []
        } else {
            dismiss()
        }
        guard let kind else {
            Task { await action() }
            return
        }
        // Raden glir ut i lista (som et sveip) før den forsvinner, så du ser hvor e-posten ble av
        let ids = (items ?? [item]).map(\.id)
        for id in ids { mail.leaving[id] = kind }
        Task {
            try? await Task.sleep(for: .seconds(MailStore.leaveDelay + MailStore.leaveDuration))
            await action()
            for id in ids { mail.leaving[id] = nil }
        }
    }

    /// Invitasjonen i samtalen som er åpen (til kalenderknappen)
    private var threadInvitation: Invitation? {
        guard let shown = mail.shownInvitation,
              shown.itemID == item?.id || thread.contains(where: { $0.id == shown.itemID }) else { return nil }
        return shown.invitation
    }


    /// Arkiver (eller «Til innboks» for arkivert e-post) – øverst i søylen, rett under tilbake-pila (Tor 1.12.2026)
    @ViewBuilder
    private func archiveButton(_ item: MailItem) -> some View {
        if MailStore.erSpam(item) {
            // Åpnet fra Søppelpost: «Ikke spam» i stedet for Arkiver (Tor 21.12.2026: «Brev mangler knapp for
            // Ikke Spam»). Samme handling som den grønne knappen på raden – hele samtalen til innboksen,
            // avsenderen huskes, angre i boblen nederst.
            Button {
                let spam = thread.filter { MailStore.erSpam($0) }
                mail.ikkeSpam(item, samtale: spam.isEmpty ? [item] : spam)
                if !path.isEmpty { path.removeLast() }
            } label: {
                Label("Ikke spam", systemImage: "tray.and.arrow.down")
            }
            .tint(.green)
        } else if MailStore.isArchived(item) {
            // Arkivert: ta den ut av arkivet og tilbake til innboksen (Tor 30.11.2026)
            Button {
                act(on: item) { await mail.moveToInbox(item) }
            } label: {
                Label("Til innboks", systemImage: "tray.and.arrow.up")
            }
        } else {
            Button {
                // Hele samtalen arkiveres (som Spark), ikke bare e-posten du åpnet
                let inInbox = thread.filter { $0.folder == "INBOX" }
                let targets = inInbox.isEmpty ? [item] : inInbox
                act(on: item, leaving: .archive, items: targets) {
                    for t in targets { await mail.archive(t) }
                }
            } label: { Label("Arkiver", systemImage: "archivebox") }
        }
    }

    // MARK: Verktøylinje

    /// E-posten som ren tekst (programmet til forslaget om å oppdatere hendelsen hentes herfra)
    private func tekstFor(_ item: MailItem) -> String {
        guard let m = messages[item.id] else { return "" }
        return m.textBody ?? m.htmlBody.map(HTMLText.plain) ?? ""
    }

    /// Det som ellers står i kalenderen den dagen, på én linje
    private func sammeDag(_ s: EventSuggestion) -> String? {
        let andre = kalenderen.events(on: s.start).filter { kalenderen.isOwn($0.calendarKey) && $0.title != s.title }
        guard !andre.isEmpty else { return nil }
        return andre.prefix(3).map(\.title).joined(separator: " · ")
    }

    /// Merket på ✦-knappen: 1 når Claude har et forslag som ikke er lagt i Gjøreliste
    private var gjoremalForslagMerke: Int {
        guard let item, tasks.task(for: item) == nil, tasks.suggestion(for: item) != nil else { return 0 }
        return 1
    }

    /// Fest og lest i leseren. E-post utenfor innboksen (arkiv, mapper, søk) fikk ikke den nye verdien tilbake, så knappen sto
    /// fortsatt som «Fest», og neste trykk festet den en gang til i stedet for å løsne den (kontroll 22.12.2026)
    private func bytt(_ felt: WritableKeyPath<MailItem, Bool>, på gammel: MailItem, _ gjør: @escaping (MailItem) async -> Void) {
        var ny = gammel
        ny[keyPath: felt].toggle()
        item = ny
        Task {
            await gjør(gammel)
            if let fersk = mail.item(gammel.id), item?.id == fersk.id { item = fersk }
        }
    }

    /// Valgene bak «…» i leseren: Fest, farge, lest, utsett, gjøremål, skriv ut, flytt
    @ViewBuilder
    private func flereValg(_ item: MailItem, iMeny: Bool = true) -> some View {
                    ValgGruppe(seksjon: iMeny) {
                        Button {
                            bytt(\.isFlagged, på: item) { await mail.toggleFlag($0) }
                        } label: {
                            Label(item.isFlagged ? "Løsne" : "Fest", systemImage: item.isFlagged ? "pin.slash" : "pin")
                        }
                        FlaggfargeMeny(item: item)
                        Button {
                            bytt(\.isSeen, på: item) { await mail.toggleSeen($0) }
                        } label: {
                            Label(item.isSeen ? "Merk som ulest" : "Merk som lest",
                                  systemImage: item.isSeen ? "envelope.badge" : "envelope.open")
                        }
                        Menu {
                            SnoozeMenuItems(item: item) { if !path.isEmpty { path.removeLast() } }
                        } label: {
                            Label("Utsett", systemImage: "clock")
                        }
                        Button { composingTask = TaskComposeRequest(item: item, suggestion: tasks.suggestion(for: item)) } label: {
                            Label("Lag gjøremål", systemImage: "checklist")
                        }
                    }
                    ValgGruppe(seksjon: iMeny) {
                        // Skriv ut, eller lagre som PDF fra utskriftsvinduet (Del → Arkiver i Filer) (Tor 2.12.2026)
                        Button {
                            let c = UIPrintInteractionController.shared
                            let info = UIPrintInfo.printInfo()
                            info.jobName = item.subject
                            info.outputType = .general
                            c.printInfo = info
                            c.printFormatter = UIMarkupTextPrintFormatter(markupText: Utskrift.html(item, message))
                            c.present(animated: true)
                        } label: { Label("Skriv ut / lagre som PDF", systemImage: "printer") }
                    }
                    ValgGruppe(seksjon: iMeny) {
                        Button { moving = item } label: { Label("Flytt til mappe", systemImage: "folder") }
                    }
    }

    /// Tilbake øverst (gir systemet) med Arkiver rett under; svar, videresend og «…» nederst, der tommelen er.
    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarTrailing) {
            if let item { archiveButton(item) }
        }
        // Minimerte utkast vises ikke her: leser du en annen e-post, trenger du ikke knappen (Tor 16.12.2026).
        // De står i søylen i innboksen, og utkast i denne samtalen står nederst i samtalen (UtkastKort).
        // ✦ Gjøremål står alltid i søylen når en e-post er åpen (ønskeliste 18.12.2026, skisse A):
        // grå = lag gjøremål, blå med merke = Claude har et forslag, grønn = ligger i Gjøreliste
        ToolbarItem(placement: .topBarTrailing) {
            if let item {
                let t = tasks.task(for: item)
                let forslag = t == nil && tasks.suggestion(for: item) != nil
                Button {
                    if t != nil || forslag { visGjoremal = true }
                    else { composingTask = TaskComposeRequest(item: item, suggestion: nil) }
                } label: {
                    Label(t != nil ? "Gjøremål" : (forslag ? "Forslag fra Claude" : "Lag gjøremål"),
                          systemImage: "sparkles")
                }
                .buttonStyle(.borderedProminent)
                .tint(t != nil ? Color.green : (forslag ? Theme.accent : Color.gray))
                // Merket «1» når Claude har et forslag (badge på knappen, iOS 26 viser det i verktøylinja)
                .badge(gjoremalForslagMerke)
                .accessibilityLabel(t.map { $0.isOpen ? "Gjøremål i Gjøreliste: \($0.t)" : "Gjøremålet er gjort" }
                                    ?? (forslag ? "Claude har forslag til gjøremål" : "Lag gjøremål av e-posten"))
            }
        }
        // Lag regel fra denne e-posten (som «Filtrer meldinger som dette» i Gmail), Claude foreslår mønster
        ToolbarItem(placement: .topBarTrailing) {
            if let item {
                Button { makingRule = item } label: {
                    Label("Lag regel", systemImage: "line.3.horizontal.decrease.circle.fill")
                }
            }
        }
        // Åpne kalenderen herfra (Tor 1.12.2026)
        ToolbarItem(placement: .topBarTrailing) {
            Button { showingCalendar = true } label: {
                Label("Kalender", systemImage: "calendar")
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            if let item, let target = latest {
                ReplyButton(item: target, message: message, compose: $compose) {
                    Image(systemName: "arrowshape.turn.up.left")
                }

                // Videresend som egen knapp ved siden av Svar (Tor 30.11.2026)
                Button { skrivMedInnhold(target, message, mail: mail, compose: $compose) { .forward(target, $0) } } label: {
                    Label("Videresend", systemImage: "arrow.right")
                }

                // Slett synlig i linja, ikke bare bak «…» (Tor 12.12.2026). Angres i boblen nederst, som før.
                // Hele samtalen, som Arkiver, sveip og Mac (Tor 22.12.2026) – bare det som ligger i samme mappe som e-posten
                // du åpnet, så egne svar i Sendt blir liggende
                Button(role: .destructive) {
                    let targets = MailStore.slettesSammen(item, thread)
                    act(on: item, leaving: .trash, items: targets) {
                        for t in targets { await mail.trash(t) }
                    }
                } label: {
                    Label("Slett", systemImage: "trash")
                }

                // Ytre skjerm (smal): søylen rommer ikke alle knappene, og vår egen «…» havnet da inni systemets
                // «…» – «…» inni «…» (Tor 21.12.2026). Der legges valgene rett i verktøylinja, så systemet samler
                // det som ikke får plass i ÉN flat «…». På den indre skjermen er det plass: vår «…» som før.
                if bredde == .compact {
                    flereValg(item, iMeny: false)
                } else {
                    // «Svar alle» ligger i Svar-knappen (meny når flere fikk e-posten), ikke her også
                    Menu {
                        flereValg(item)
                    } label: {
                        Label("Flere valg", systemImage: "ellipsis")
                    }
                    .accessibilityLabel("Flere valg")
                }
            }
        }
    }
}

// MARK: - Ett kort i samtalen

private struct MessageCard: View {
    let item: MailItem
    let message: Message?
    let error: String?
    let isExpanded: Bool
    /// I en samtale skjules sitert tekst fra tidligere e-poster («Vis historikk»), som i Spark
    let hideHistory: Bool
    /// Eneste e-post i visningen: trykk hvor som helst i toppen viser Fra/Til/Kopi (Tor 11.12.2026)
    var alene: Bool = false
    /// Reaksjoner på denne e-posten (vises nederst i kortet, Tor 6.12.2026)
    var reaksjoner: [MailItem] = []
    @Binding var compose: ComposeContext?
    @Binding var addingEvent: EventDraft?
    @Binding var previewURL: URL?
    /// Teksten er ferdig lastet, målt og synlig
    var nettKlar: (() -> Void)? = nil
    /// «Prøv igjen» når e-posten ikke lot seg hente (gk-brev-2-07)
    var prøvIgjen: (() -> Void)? = nil
    let onToggle: () -> Void

    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.colorScheme) private var scheme
    @State private var showDetails = false
    @State private var showHistory = false
    /// sha256 per vedlegg (nr i lista) – til linja «hva som er lest og hvor langt det har kommet» (Tor 18.12.2026)
    @State private var vedleggSha: [Int: String] = [:]
    @ObservedObject private var fakta = VedleggFakta.delt
    /// «Vis original» (Tor 7.12.2026): e-posten uten Brevs rydding, på stedet (A) eller i eget ark (B)
    @State private var visOriginal = false
    @State private var ryddet = false
    @State private var originalArk = false
    /// Avmeldingslenke trykket i e-posten: spør først og vis hvordan det gikk (Tor 3.12.2026)
    @State private var avmeldLenke: URL?
    /// Google-dokument trykket i e-posten: vises som PDF i Brev (Tor 7.12.2026)
    @State private var googleDok: GoogleDokument.Foresporsel?
    @State private var webHeight: CGFloat = 120
    @State private var heightRestored = false
    /// Om historikken skjules, bestemmes når teksten vises første gang. Kommer det flere e-poster i samtalen etterpå,
    /// blir teksten stående som den er – før ble den bygget om mens Tor leste (Tor 23.12.2026)
    @State private var låstSkjul: Bool?
    private var skjulHist: Bool { låstSkjul ?? hideHistory }
    @State private var editingName: EmailAddress?
    /// Navneboblen som er utvidet (adressen), bare én om gangen
    @State private var utvidetBoble: String?
    @State private var namesVersion = 0

    /// Google-dokumenter vises som PDF i Brev; andre lenker åpnes i nettleseren, Google-lenker som
    /// kontoen e-posten kom til (Tor 7.12.2026)
    private func apneLenke(_ url: URL) {
        if let c = ComposeContext.fraMailto(url, accountID: item.accountID) { compose = c; return }
        // Bare nettsider, e-post og telefon: en lenke i en e-post skal ikke kunne starte andre apper
        // (regnskap://, shortcuts://, sms: …), som på Mac
        guard ["http", "https", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") else { return }
        let konto = accounts.account(item.accountID)
        if Nettleser.iBrev, GoogleDokument.erDokument(url),
           let k = GoogleDokument.konto(for: konto, blant: accounts.accounts) {
            googleDok = GoogleDokument.Foresporsel(url: url, konto: k)
        } else {
            NettleserIOS.apne(Nettleser.forKonto(url, konto: konto))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .contentShape(Rectangle())
                // overskriften har egne knapper inni, så den kan ikke være én Button.
                // Én e-post alene: hele toppen viser/skjuler Fra/Til/Kopi (Tor 11.12.2026)
                .onTapGesture { if alene && isExpanded { veksleDetaljer() } else { onToggle() } }
                .accessibilityAddTraits(.isButton)
                // Google-dokumenter fra lenker i e-posten (både HTML og ren tekst) vises her
                .sheet(item: $googleDok) { f in
                    GoogleDokumentVisning(foresporsel: f) { NettleserIOS.apne($0) }
                }
                .sheet(isPresented: $originalArk) {
                    if let message {
                        OriginalArk(item: item, message: message) {
                            OriginalHTML(html: ferdigHTML(message, html: message.htmlBody ?? "", original: true),
                                         dark: scheme == .dark)
                        }
                    }
                }
                .accessibilityAction(named: alene ? (showDetails ? "Skjul mottakere" : "Vis mottakere") : (isExpanded ? "Lukk" : "Åpne")) {
                    if alene && isExpanded { veksleDetaljer() } else { onToggle() }
                }
            if isExpanded {
                if showDetails { details }
                expandedBody
            }
        }
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .id(namesVersion)   // tegnes på nytt når du gir en adresse nytt navn
        .onReceive(NotificationCenter.default.publisher(for: .brevNavnEndret)) { _ in namesVersion += 1 }
    }

    // MARK: Topp: avsender, dato, «Til:» i blått (som Spark)

    private var header: some View {
        Group {
            if isExpanded {
                EpostTopp(item: item, message: message,
                          konto: accounts.accounts.count > 1 ? accounts.account(item.accountID) : nil,
                          mottakere: recipientsLine, compose: $compose,
                          visDetaljer: veksleDetaljer, visOriginal: { originalArk = true })
            } else {
                sammenfoldetTopp
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, isExpanded ? 6 : 14)
    }

    private var sammenfoldetTopp: some View {
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: item.senderName, key: item.senderAddress, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(item.senderName)
                        .font(.headline)
                    Spacer(minLength: 4)
                    if item.erViktig { ViktigMerke() }
                    if let acc = accounts.account(item.accountID), accounts.accounts.count > 1 {
                        Circle().fill(acc.color).frame(width: 7, height: 7)
                            .accessibilityLabel(acc.label)
                    }
                    Text(DateText.list(item.date))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                HStack(alignment: .top, spacing: 4) {
                    // Sammenfoldet: si rett ut hva e-posten er – ditt svar på invitasjonen, en videresending,
                    // eller begynnelsen av teksten (Tor 2.12.2026)
                    collapsedSummary
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                    if !item.vedleggNavn.isEmpty {
                        // Tydelig, ikke en liten grå binders (Tor 5.12.2026)
                        Label("\(item.vedleggNavn.count)", systemImage: "paperclip")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                            .accessibilityLabel("\(item.vedleggNavn.count) vedlegg")
                    }
                }
            }
        }
    }

    /// Viser/skjuler Fra/Til/Kopi. Avsenderens boble er utvidet med adressen med en gang (Tor 11.12.2026)
    private func veksleDetaljer() {
        withAnimation(.snappy) {
            showDetails.toggle()
            if showDetails, !item.senderAddress.isEmpty { utvidetBoble = item.senderAddress.lowercased() }
        }
    }

    private var isFromMe: Bool {
        let mine = Set(accounts.accounts.map { $0.email.lowercased() })
        return mine.contains(item.senderAddress.lowercased())
    }

    private var firstRecipient: String {
        guard let first = (MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)).first else { return "" }
        return NameBook.display(first, dato: item.date)
    }

    @ViewBuilder
    private var collapsedSummary: some View {
        let subject = item.subject.trimmingCharacters(in: .whitespaces)
        let lower = subject.lowercased()
        let rsvp: (String, String, Color)? = {
            if ["godtatt:", "accepted:", "akseptert:"].contains(where: lower.hasPrefix) { return ("Svar på invitasjonen: Ja", "checkmark.circle.fill", .green) }
            if ["avslått:", "declined:", "avslo:"].contains(where: lower.hasPrefix) { return ("Svar på invitasjonen: Nei", "xmark.circle.fill", .red) }
            if ["kanskje:", "tentative:", "foreløpig godtatt:", "tentatively accepted:"].contains(where: lower.hasPrefix) {
                return ("Svar på invitasjonen: Kanskje", "questionmark.circle.fill", .orange)
            }
            if ["oppdatert invitasjon", "updated invitation"].contains(where: lower.hasPrefix) { return ("Invitasjonen er endret", "calendar.badge.exclamationmark", .orange) }
            if ["invitasjon:", "invitation:"].contains(where: lower.hasPrefix) { return ("Invitasjon", "calendar", Theme.accent) }
            return nil
        }()
        let who = isFromMe ? "Du" : item.senderName
        let text = message.map(MailStore.preview(of:)) ?? item.preview ?? ""
        if let rsvp {
            Label {
                Text(isFromMe ? "Ditt " + rsvp.0.prefix(1).lowercased() + rsvp.0.dropFirst() : "\(who): " + rsvp.0.lowercased())
            } icon: {
                Image(systemName: rsvp.1).foregroundStyle(rsvp.2)
            }
        } else if MailStore.isForward(subject) {
            Label(isFromMe ? "Du videresendte til \(firstRecipient)" : "Videresendt", systemImage: "arrow.right")
        } else if isFromMe, !firstRecipient.isEmpty {
            Text("Du til \(firstRecipient): ").fontWeight(.medium) + Text(text)
        } else {
            Text(text.isEmpty ? " " : text)
        }
    }

    private var recipientsLine: String {
        let to = MailItem.all(item.info.toAddresses) + MailItem.all(item.info.ccAddresses)
        guard let first = to.first else { return "Til: (ingen)" }
        let name = NameBook.display(first, dato: item.date)
        return to.count > 1 ? "Til: \(name) +\(to.count - 1)" : "Til: \(name)"
    }

    /// Hver person er en boble: trykk viser adressen, blyanten endrer navnet (Tor 7.12.2026)
    private var details: some View {
        VStack(alignment: .leading, spacing: 2) {
            // Navnene som bobler – trykk utvider boblen med adressen, langt trykk gir menyen (Tor 7.12.2026)
            if let from = item.sender { personRow("Fra", [from]) }
            let til = MailItem.all(item.info.toAddresses)
            if !til.isEmpty { personRow("Til", til) }
            let kopi = MailItem.all(item.info.ccAddresses)
            if !kopi.isEmpty { personRow("Kopi", kopi) }
            Text("Dato: \(DateText.long.string(from: item.date))").frame(minHeight: 28)
            if let acc = accounts.account(item.accountID) {
                Text("Konto: \(acc.label)").frame(minHeight: 28)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .sheet(item: $editingName) { a in
            // Endre navn og velg hvor det synkes (Tor 5.12.2026)
            EndreNavnArk(adresse: a.address, navnNå: NameBook.headerName(a))
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func personRow(_ label: String, _ adresser: [EmailAddress]) -> some View {
        PersonRad(etikett: label, adresser: adresser, utvidet: $utvidetBoble,
                  endreNavn: { editingName = $0 },
                  nyEpost: { adresse in
                      var c = ComposeContext.new(accountID: item.accountID)
                      c.to = adresse
                      compose = c
                  },
                  dato: item.date)
    }

    /// «Ryddet av Brev · Vis original» nederst i kortet når Brev har endret noe (Tor 7.12.2026)
    private var ryddetLinje: some View {
        HStack {
            Label(visOriginal ? "Original, uendret" : "Ryddet av Brev",
                  systemImage: visOriginal ? "doc.plaintext" : "wand.and.stars")
                .foregroundStyle(.secondary)
            Spacer()
            Button(visOriginal ? "Vis ryddet" : "Vis original") {
                withAnimation(.snappy) { visOriginal.toggle() }
            }
            .frame(minHeight: 44)
        }
        .font(.footnote)
        .padding(.horizontal, 14)
    }

    // MARK: Innhold

    @ViewBuilder
    private var expandedBody: some View {
        if let message {
            VStack(alignment: .leading, spacing: 10) {
                UnsubscribeStatusRow(item: item)
                // Navnet stemmer ikke med signaturen (Tor 5.12.2026)
                SignaturVarsel(item: item) { message.textBody ?? message.htmlBody.map { HTMLText.plain(Historikk.uten($0)) } ?? "" }
                    .padding(.horizontal, 14)
                // Avsenderen kan være falsk (Tor 6.12.2026)
                FalskAvsenderRad(item: item)
                    .padding(.horizontal, 14)
                // Avsenderen ber om lesekvittering: spør, send aldri av seg selv (Tor 6.12.2026)
                LesekvitteringRad(item: item)
                    .padding(.horizontal, 14)
                // Vises også før Fiken-adressen er lagt inn; «Send til Fiken» spør da om den (Tor 2.12.2026)
                if FikenSeksjon.vises(item) {
                    FikenSeksjon(item: item, files: attachments(message), apne: { open($0) })
                        .padding(.horizontal, 14)
                }
                // EHF-varsel fra Fiken som skal videre som PDF (Tor 5.12.2026)
                if FikenEHF.leverandor(i: item) != nil {
                    // «Gå til EHF-oversikten» øverst i stedet for nederst i e-posten (Tor 11.12.2026)
                    EHFOversiktKnapp { NettleserIOS.apne($0) }
                        .padding(.horizontal, 14)
                    EHFKort(item: item) { message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? "" }
                        .padding(.horizontal, 14)
                }
                // Regning for en av hyttene: foreslå å sende den videre til hyttekomiteen (Tor 21.12.2026)
                if let hytte = Fiken.hytte(item) {
                    HytteKort(item: item, hytte: hytte, filer: message.attachments) {
                        message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? ""
                    }
                        .padding(.horizontal, 14)
                }
                if let invitation {
                    // Teksten fra møtet står i e-posten under kortet når e-posten vises (Tor 16.12.2026)
                    invitasjonsDel(invitation, visNotater: !LeserCache.visTilhorende(item.id, message, invitation))
                }

                // Hele e-posten står under kortet med en gang – knappen «Åpne tilhørende melding» er borte (Tor 16.12.2026).
                // Står teksten i e-posten allerede i invitasjonskortet, vises den bare der (Tor 2.12.2026)
                if let invitation, !LeserCache.visTilhorende(item.id, message, invitation) {
                    EmptyView()
                } else if let html = message.htmlBody ?? SitatTekst.html(id: item.id, message.textBody ?? "") {
                    // Ren tekst med sitert historikk vises ryddet som HTML; «Vis original» gir teksten som den kom (Tor 9.12.2026)
                    // Lagret versjon med bildene inni brukes når den finnes (ser riktig ut uten dekning)
                    HTMLView(html: ferdigHTML(message, html: html, original: visOriginal),
                             dark: scheme == .dark,
                             hideHistory: skjulHist && !showHistory && !visOriginal,
                             cacheKey: visOriginal ? nil : høydeNøkkel, ferdigID: item.id,
                             innholdsID: item.id + (visOriginal ? "|o" : "|v"),
                             onLink: { url in
                                 // Avmeldingslenker gjøres i bakgrunnen i stedet for i Safari (Tor 1.12.2026)
                                 guard Unsubscriber.isUnsubscribe(url, info: message.header) else {
                                     apneLenke(url)
                                     return true
                                 }
                                 // Spør først og vis hvordan det gikk, ellers skjer det usynlig (Tor 3.12.2026)
                                 avmeldLenke = url
                                 return true
                             },
                             rydd: !visOriginal, onRyddet: { if $0 { ryddet = true } },
                             onBilde: { src in Task { if let fil = await BildeFil.lagre(src) { previewURL = fil } } },
                             onKlar: nettKlar, height: $webHeight)
                        .frame(height: heightRestored ? webHeight : (HTMLHeightCache.start(item.id, skjul: skjulHist && !showHistory) ?? webHeight))
                        .id(visOriginal)   // nytt nettvindu uten/med ryddeskriptene
                        .modifier(AvmeldDialog(item: item, header: message.header, lenke: $avmeldLenke))
                        .onAppear {
                            if !heightRestored, let h = HTMLHeightCache.start(item.id, skjul: skjulHist && !showHistory) { webHeight = h }
                            heightRestored = true
                            if låstSkjul == nil { låstSkjul = hideHistory }
                        }
                    if ryddet || visOriginal || HTMLView.Coordinator.ryddede.contains(item.id) { ryddetLinje }
                } else {
                    let parts = Self.splitQuote(message.textBody ?? "")
                    Text(RenTekst.lenket(skjulHist && !showHistory ? parts.main : (message.textBody ?? "")))
                        .environment(\.openURL, OpenURLAction { url in
                            guard Nettleser.skalApnesIBrev(url) || url.scheme?.lowercased() == "mailto" else { return .systemAction }
                            apneLenke(url)
                            return .handled
                        })
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 14)
                        .padding(.top, 4)
                        .onAppear { if låstSkjul == nil { låstSkjul = hideHistory } }
                }

                if skjulHist && !showHistory && hasHistory(message) && (invitation.map { !LeserCache.visTilhorende(item.id, message, $0) } ?? true) {
                    Button("Vis historikk") { withAnimation(.snappy) { showHistory = true } }
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                }

                // Står filene alt i Fiken-seksjonen øverst, vises de ikke én gang til her (Tor 22.12.2026)
                let files = attachments(message)
                if !files.isEmpty, !FikenSeksjon.vises(item) {
                    VStack(spacing: 8) {
                        ForEach(Array(files.enumerated()), id: \.offset) { nr, part in
                            AttachmentRow(part: part, info: vedleggSha[nr].flatMap { fakta.linje($0) }) { open(part) }
                        }
                    }
                    .padding(.horizontal, 12)
                    // Én linje under vedlegget med det som alt er lest (trinn 5): sha256 regnes én gang, utenfor hovedtråden
                    .task(id: item.id) {
                        let shaer = await VedleggFakta.shaer(files)
                        vedleggSha = shaer
                        await VedleggFakta.delt.hent(Array(shaer.values))
                    }
                }

                HStack(spacing: 4) {
                    // Reaksjonene og «reager»-knappen til venstre, svar og videresend til høyre (Tor 6.12.2026)
                    ReaksjonsRad(item: item, reaksjoner: reaksjoner)
                        .padding(.leading, 6)
                    Spacer()
                    ReplyButton(item: item, message: message, compose: $compose) {
                        Image(systemName: "arrowshape.turn.up.left").frame(width: 44, height: 44)
                    }
                    Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .forward(item, $0) } } label: {
                        Image(systemName: "arrow.right").frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Videresend")
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
            }
            .padding(.bottom, 6)
        } else if let error {
            VStack(alignment: .leading, spacing: 8) {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let prøvIgjen {
                    Button("Prøv igjen", action: prøvIgjen)
                        .font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }
            .padding(14)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(24)
        }
    }

    /// Invitasjonskortet og uka møtet er i (delt ut av expandedBody 15.12.2026)
    @ViewBuilder private func invitasjonsDel(_ invitation: Invitation, visNotater: Bool) -> some View {
        InvitationCard(invitation: invitation, visNotater: visNotater, onRespond: { response in
            try await InvitationReply.send(invitation, response: response, item: item, accounts: accounts)
            // Ja/Kanskje legger møtet i kalenderen med en gang, Nei tar det bort igjen
            do {
                switch try await calendar.applyInvitation(invitation, response: response, sourceItemID: item.id,
                                                      accountID: item.accountID,
                                                      attendee: InvitationReply.attendee(for: invitation, item: item, accounts: accounts)) {
                case .added(let name): return "Lagt i kalenderen «\(name)»."
                case .alreadyThere(let name): return "Står allerede i kalenderen «\(name)»."
                case .removed(let name): return "Tatt ut av kalenderen «\(name)»."
                case .nothing: return nil
                }
            } catch {
                return "Svaret er sendt, men møtet kom ikke i kalenderen: " + MailStore.describe(error)
            }
        })
        .padding(.horizontal, 14)
        .onAppear { mail.shownInvitation = (item.id, invitation) }

        // Uka møtet er i, fra kalenderen din, så du ser om du er ledig (Tor 1.12.2026)
        if !invitation.isCancelled {
            InvitationWeek(invitation: invitation) {
                // Liten «Legg til» ved uka: legger møtet rett inn, uten skjema (Tor 2.12.2026)
                do {
                    switch try await calendar.applyInvitation(invitation, response: .accepted, sourceItemID: item.id,
                                                          accountID: item.accountID,
                                                          attendee: InvitationReply.attendee(for: invitation, item: item, accounts: accounts)) {
                    case .added(let name): return "Lagt i «\(name)»"
                    case .alreadyThere(let name): return "Står alt i «\(name)»"
                    default: return nil
                    }
                } catch {
                    return "Kom ikke i kalenderen: " + MailStore.describe(error)
                }
            }
                .padding(.horizontal, 14)
        }
    }

    /// Har meldingen tekst (ikke bare tomme linjer, som mange Outlook-invitasjoner)?
    /// E-posten sier ikke mer enn beskrivelsen som alt vises i invitasjonskortet
    static func textIsInInvitation(_ message: Message, _ invitation: Invitation) -> Bool {
        func norm(_ s: String) -> String {
            s.lowercased().components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
        }
        let notes = norm(invitation.notes ?? "")
        guard notes.count >= 3 else { return false }
        let body = norm(message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? "")
        return body.contains(notes)
    }

    static func hasText(_ message: Message) -> Bool {
        if let text = message.textBody, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        guard let html = message.htmlBody else { return false }
        let stripped = html
            .replacingOccurrences(of: "<style[^>]*>[\\s\\S]*?</style>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
        return !stripped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var invitation: Invitation? {
        guard let message else { return nil }
        return LeserCache.invitasjon(item.id, message)
    }

    /// Bygger HTML-en kortet viser (lagret utgave med bilder lest fra disk, cid-bilder lagt inn, emnet til
    /// ryddeskriptet) og sjekken for sitert historikk utenfor hovedtråden, og legger dem i LeserCache. Kalles når
    /// e-posten er hentet, før kortet får den – da finner `ferdigHTML` og `hasHistory` svaret ferdig (yt-brev-08).
    @MainActor static func forvarm(_ item: MailItem, _ message: Message) async {
        guard let html = message.htmlBody, !LeserCache.harHTML(item.id, "v") else { return }
        let inv = LeserCache.invitasjon(item.id, message)
        let id = item.id, emne = item.subject, erInvitasjon = inv != nil, notater = inv?.notes
        let (ferdig, historikk) = await Task.detached(priority: .userInitiated) { () -> (String, Bool) in
            let medBilder = MessageCard.inlineImages(BodyDisk.inlinedHTML(id) ?? html, message)
            return (Historikk.medEmne(medBilder, emne, erInvitasjon: erInvitasjon, notater: notater),
                    Historikk.finnes(i: html))
        }.value
        _ = LeserCache.html(id, "v") { ferdig }
        _ = LeserCache.harHistorikk(id) { historikk }
    }

    /// Samme HTML som kortet får, men uten å legge den i LeserCache (der er det bare plass til de siste): til
    /// Ferdigstiller, som setter opp e-postene før de åpnes (Tor 23.12.2026). Må gi nøyaktig det `ferdigHTML` gir.
    @MainActor static func htmlTilLeseren(_ item: MailItem, _ message: Message) async -> String? {
        let id = item.id, emne = item.subject
        return await Task.detached(priority: .utility) { () -> String? in
            let inv = Invitation.første(i: message)
            guard let html = message.htmlBody else {
                return SitatTekst.html(message.textBody ?? "")
                    .map { Historikk.medEmne($0, emne, erInvitasjon: inv != nil, notater: inv?.notes) }
            }
            let medBilder = MessageCard.inlineImages(BodyDisk.inlinedHTML(id) ?? html, message)
            return Historikk.medEmne(medBilder, emne, erInvitasjon: inv != nil, notater: inv?.notes)
        }.value
    }

    /// HTML-en slik kortet viser den, regnet ut én gang per e-post (se LeserCache)
    private func ferdigHTML(_ message: Message, html: String, original: Bool) -> String {
        LeserCache.html(item.id, original ? "o" : "v") {
            if message.htmlBody == nil {
                return original ? SitatTekst.original(message.textBody ?? "") : Historikk.medEmne(html, item.subject, erInvitasjon: invitation != nil, notater: invitation?.notes)
            }
            let medBilder = Self.inlineImages(BodyDisk.inlinedHTML(item.id) ?? html, message)
            return original ? medBilder : Historikk.medEmne(medBilder, item.subject, erInvitasjon: invitation != nil, notater: invitation?.notes)
        }
    }

    /// Kalenderfiler vises som invitasjonskortet, ikke som vedlegg
    private func attachments(_ message: Message) -> [MessagePart] {
        message.attachments.filter { !Self.isCalendar($0) || invitation == nil }
    }

    static func isCalendar(_ part: MessagePart) -> Bool {
        part.contentType.lowercased().hasPrefix("text/calendar") || part.suggestedFilename.lowercased().hasSuffix(".ics")
    }

    private var høydeNøkkel: String { HTMLHeightCache.nøkkel(item.id, skjul: skjulHist && !showHistory) }

    private func hasHistory(_ message: Message) -> Bool {
        LeserCache.harHistorikk(item.id) {
            if let html = message.htmlBody { return Historikk.finnes(i: html) }
            return Self.splitQuote(message.textBody ?? "").hasQuote
        }
    }

    /// Lagrer vedlegget midlertidig og åpner det i forhåndsvisning (der det også kan deles/lagres).
    private func open(_ part: MessagePart) {
        // Trykket skal alltid gi svar (gjennomgangen 12.12.2026): før skjedde ingenting når vedlegget ikke lot seg lese
        guard let data = part.decodedData() else {
            mail.meldFeil("Vedlegget «\(part.suggestedFilename)» lot seg ikke åpne. Innholdet kom ikke med fra serveren.")
            return
        }
        BodyDisk.keep(item.id)   // åpnet vedlegg: behold e-posten med vedlegg på telefonen i ett år
        // Bare selve filnavnet, så et navn med «/» eller «..» ikke skriver utenfor tmp (feiljakt 7.12.2026)
        var navn = (part.suggestedFilename as NSString).lastPathComponent
        if navn.isEmpty || navn == ".." || navn == "." { navn = "Vedlegg" }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(navn)
        do {
            try data.write(to: url, options: .atomic)
            previewURL = url
        } catch {
            mail.meldFeil("Vedlegget «\(navn)» lot seg ikke åpne: " + error.localizedDescription) { open(part) }
        }
    }

    /// Bilder som ligger i selve e-posten (cid:) gjøres om til data-adresser så de vises
    nonisolated static func inlineImages(_ html: String, _ message: Message) -> String {
        guard html.contains("cid:") else { return html }
        var out = html
        for part in message.cids {
            guard let rawID = part.contentId, let data = part.decodedData() else { continue }
            let id = rawID.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
            let type = part.contentType.split(separator: ";").first.map(String.init) ?? "image/png"
            out = out.replacingOccurrences(of: "cid:" + id, with: "data:\(type);base64," + data.base64EncodedString())
        }
        return out
    }

    /// Deler ren tekst i det nye og den siterte historikken («> …», «Den … skrev:», «On … wrote:»)
    static func splitQuote(_ text: String) -> (main: String, hasQuote: Bool) {
        let lines = text.components(separatedBy: .newlines)
        let markers = ["-----original message-----", "-----opprinnelig melding-----", "________________________________"]
        for (i, line) in lines.enumerated() {
            let t = line.trimmingCharacters(in: .whitespaces)
            let lower = t.lowercased()
            let wrote = (lower.hasPrefix("on ") && lower.hasSuffix("wrote:"))
                || (lower.hasPrefix("den ") && lower.hasSuffix("skrev:"))
                || (lower.hasSuffix(" skrev:") && t.count < 200)
            if wrote || t.hasPrefix(">") || markers.contains(lower) || (lower.hasPrefix("fra:") && i > 0 && lines[i - 1].trimmingCharacters(in: .whitespaces).isEmpty) {
                let main = lines[..<i].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return main.isEmpty ? (text, false) : (main, true)
            }
        }
        return (text, false)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Det tunge i leseren regnes ut én gang per e-post, ikke hver gang kortet tegnes: å lese hele e-posten
/// med bilder fra disk, base64-kode bildene, tolke .ics-filen og lete etter historikk. Kortet tegnes på
/// nytt hver gang noe i MailStore endres (oppdatering, forhåndsvisninger), og da hakket rullingen i alle
/// e-poster (Tor 9.12.2026, feiljakt 2026-12-07-gj-b11-01). Innholdet i en e-post endres ikke, så id holder.
enum LeserCache {
    private final class Post {
        var html: [String: String] = [:]
        var invitasjon: Invitation??
        var historikk: Bool?
        var tilhorende: Bool?
    }
    private static var poster: [String: Post] = [:]
    private static var rekkefolge: [String] = []

    private static func post(_ id: String) -> Post {
        if let p = poster[id] { return p }
        let p = Post()
        poster[id] = p
        rekkefolge.append(id)
        // Bare de siste e-postene: HTML med bilder kan være stor
        if rekkefolge.count > 30 { poster[rekkefolge.removeFirst()] = nil }
        return p
    }

    /// Tak på størrelsen, ikke bare antallet: 30 e-poster med mange bilder kunne bli hundrevis av MB (yt-brev-08).
    /// De eldste går ut først; e-posten som nettopp ble lagt inn, beholdes alltid.
    private static let takByte = 40_000_000
    private static func holdUnderTaket(behold id: String) {
        func størrelse(_ p: Post?) -> Int {
            var n = 0
            for tekst in (p?.html ?? [:]).values { n += tekst.utf8.count }
            return n
        }
        var sum = 0
        for p in poster.values { sum += størrelse(p) }
        while sum > takByte, let eldst = rekkefolge.first(where: { $0 != id }) {
            sum -= størrelse(poster[eldst])
            poster[eldst] = nil
            rekkefolge.removeAll { $0 == eldst }
        }
    }

    static func harHTML(_ id: String, _ variant: String) -> Bool { poster[id]?.html[variant] != nil }

    static func html(_ id: String, _ variant: String, lag: () -> String) -> String {
        let p = post(id)
        if let ferdig = p.html[variant] { return ferdig }
        let ut = lag()
        p.html[variant] = ut
        if ut.utf8.count > 200_000 { holdUnderTaket(behold: id) }
        return ut
    }

    /// Den første kalenderfilen i e-posten som lar seg tolke
    static func invitasjon(_ id: String, _ message: Message) -> Invitation? {
        let p = post(id)
        if let ferdig = p.invitasjon { return ferdig }
        var funnet: Invitation?
        for part in message.attachments where MessageCard.isCalendar(part) {
            if let data = part.decodedData(), let text = String(data: data, encoding: .utf8),
               let inv = Invitation.parse(text) { funnet = inv; break }
        }
        p.invitasjon = .some(funnet)
        return funnet
    }

    static func harHistorikk(_ id: String, _ sjekk: () -> Bool) -> Bool {
        let p = post(id)
        if let ferdig = p.historikk { return ferdig }
        let svar = sjekk()
        p.historikk = svar
        return svar
    }

    /// «Åpne tilhørende melding»: bare når e-posten har tekst som ikke alt står i invitasjonskortet
    static func visTilhorende(_ id: String, _ message: Message, _ invitation: Invitation) -> Bool {
        let p = post(id)
        if let ferdig = p.tilhorende { return ferdig }
        let svar = MessageCard.hasText(message) && !MessageCard.textIsInInvitation(message, invitation)
        p.tilhorende = svar
        return svar
    }
}

// MARK: - Møteinvitasjon

private struct InvitationCard: View {
    let invitation: Invitation
    /// Teksten fra møtet i kortet – bare når e-posten under ikke vises (Tor 16.12.2026)
    var visNotater = true
    /// Sender svaret og legger møtet i kalenderen; gir tilbake en melding om hva som skjedde med kalenderen
    let onRespond: (Invitation.Response) async throws -> String?
    @State private var calendarNote: String?
    @State private var showAllGuests = false
    @EnvironmentObject var calendar: CalendarStore
    @State private var showAllNotes = false

    @State private var response: Invitation.Response?
    @State private var sending: Invitation.Response?
    @State private var error: String?

    private static let day: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "EEEE d. MMMM"; return f
    }()
    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "HH:mm"; return f
    }()

    /// Dag (og år hvis det ikke er i år) og klokkeslett. Året manglet før, så et møte neste år så ut som i år.
    private var pastText: String {
        let days = CalendarMath.cal.dateComponents([.day], from: CalendarMath.cal.startOfDay(for: invitation.end),
                                                   to: CalendarMath.cal.startOfDay(for: Date())).day ?? 0
        switch days {
        case ..<1: return "Møtet har vært (i dag)"
        case 1: return "Møtet var i går"
        default: return "Møtet var for \(days) dager siden"
        }
    }

    private var when: String {
        // Året står alltid med, så du ser om møtet er i år, i fjor eller neste år (Tor 2.12.2026)
        let day = Self.day.string(from: invitation.start).capitalizedFirst
            + " \(CalendarMath.cal.component(.year, from: invitation.start))"
        if invitation.allDay {
            let last = max(invitation.start, invitation.end.addingTimeInterval(-1))
            if CalendarMath.cal.isDate(last, inSameDayAs: invitation.start) { return day + " · hele dagen" }
            return day + " – " + Self.day.string(from: last) + " · hele dagen"
        }
        // Over flere dager: sluttdagen må stå, ellers så «28. desember 18:00 – 3. januar 12:00» ut som samme dag (kontroll 22.12.2026)
        if !CalendarMath.cal.isDate(invitation.end, inSameDayAs: invitation.start),
           invitation.end.timeIntervalSince(invitation.start) >= 24 * 3600 {
            return "\(day) · \(Self.time.string(from: invitation.start)) – \(Self.day.string(from: invitation.end)) \(Self.time.string(from: invitation.end))"
        }
        return "\(day) · \(Self.time.string(from: invitation.start))–\(Self.time.string(from: invitation.end))"
    }

    private func color(_ choice: Invitation.Response) -> Color {
        switch choice {
        case .accepted: return .green
        case .tentative: return .orange
        case .declined: return .secondary
        }
    }

    private func respond(_ choice: Invitation.Response) {
        guard choice != response else { return }
        sending = choice
        error = nil
        Task {
            do {
                let note = try await onRespond(choice)
                withAnimation(.snappy) {
                    calendarNote = note
                    response = choice
                }
            } catch {
                self.error = "Svaret ble ikke sendt: " + MailStore.describe(error)
            }
            sending = nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Som Spark: datoflis, tid, sted, arrangør og deltakere (Tor 1.12.2026)
            HStack(alignment: .top, spacing: 14) {
                InvitationDateTile(date: invitation.start, cancelled: invitation.isCancelled)
                VStack(alignment: .leading, spacing: 4) {
                    Text(invitation.isCancelled ? "Avlyst: \(invitation.title)" : invitation.title)
                        .font(.headline)
                        .strikethrough(invitation.isCancelled)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(when).font(.subheadline.weight(.medium))
                    if invitation.end < Date() && !invitation.isCancelled {
                        // Møtet har vært: si det tydelig
                        Label(pastText, systemImage: "clock.arrow.circlepath")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    if let location = invitation.location {
                        Label(location, systemImage: "mappin.and.ellipse")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    if let organizer = invitation.organizer {
                        // Arrangør og deltakere på én linje, trykk for navnene (Tor 16.12.2026)
                        let names = invitation.attendeeNames
                        if names.isEmpty {
                            Label("Fra \(organizer)", systemImage: "person")
                                .font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Button {
                                withAnimation(.snappy) { showAllGuests.toggle() }
                            } label: {
                                Label {
                                    Text("Fra \(organizer) · \(names.count == 1 ? "1 deltaker" : "\(names.count) deltakere") \(Image(systemName: showAllGuests ? "chevron.up" : "chevron.down"))")
                                } icon: { Image(systemName: "person") }
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(showAllGuests ? "Skjul deltakerne" : "Fra \(organizer), vis \(names.count) deltakere")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if !invitation.attendeeNames.isEmpty, invitation.organizer != nil {
                if showAllGuests {
                    Text(invitation.attendeeNames.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 30)
                }
            } else if !invitation.attendeeNames.isEmpty {
                // Deltakerne er skjult bak én linje til du trykker (Tor 2.12.2026)
                let names = invitation.attendeeNames
                Button {
                    withAnimation(.snappy) { showAllGuests.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Label(names.count == 1 ? "1 deltaker" : "\(names.count) deltakere", systemImage: "person.2")
                        Image(systemName: showAllGuests ? "chevron.up" : "chevron.down").font(.caption)
                        Spacer(minLength: 0)
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(showAllGuests ? "Skjul deltakerne" : "Vis \(names.count) deltakere")
                if showAllGuests {
                    Text(names.joined(separator: ", "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, 30)
                }
            }
            if visNotater, let notes = invitation.notes?.trimmingCharacters(in: .whitespacesAndNewlines), !notes.isEmpty {
                Text(notes)
                    .font(.subheadline)
                    .lineLimit(showAllNotes ? nil : 4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if notes.count > 180 {
                    Button(showAllNotes ? "Vis mindre" : "Vis mer") {
                        withAnimation(.snappy) { showAllNotes.toggle() }
                    }
                    .font(.subheadline)
                }
            }
            // Svar på din invitasjon, avlyst møte og endret møte (Tor 6.12.2026)
            InvitasjonsTillegg(invitation: invitation)
            // Står møtet alt i kalenderen, sier kortet det – ikke bare uka under (Tor 7.12.2026)
            if response == nil, let iKal = invitation.iKalenderen(calendar) {
                let svar = invitation.kalenderSvar(calendar)
                Label(svar.map { "Står i kalenderen · du har svart \($0.title.lowercased())" }
                          ?? (invitation.canReply ? "Står i kalenderen · du har ikke svart arrangøren" : "Står i kalenderen"),
                      systemImage: "checkmark.circle.fill")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(svar.map(color) ?? .green)
                    .accessibilityLabel("Står i kalenderen som «\(iKal.title)»" + (svar.map { ", du har svart \($0.title.lowercased())" } ?? ""))
            }
            if invitation.canReply {
                // Svaret ditt fra Google Kalender markeres hvis du ikke har svart i Brev (Tor 7.12.2026)
                let markert = response ?? invitation.kalenderSvar(calendar)
                // Svar arrangøren (som Mail/Spark): Ja / Kanskje / Nei – samme knapper som i kalenderen (felles/Kalender/Svar.swift)
                SvarKnapper(markert: markert.flatMap { MoteSvar(rawValue: $0.rawValue.lowercased()) },
                            sender: sending.flatMap { MoteSvar(rawValue: $0.rawValue.lowercased()) }) { valg in
                    if let r = Invitation.Response(rawValue: valg.rawValue.uppercased()) { respond(r) }
                }
                // Knappene brytes ikke: med de største skriftene ble kortet bredere enn skjermen
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                if let response {
                    // Én liten linje i stedet for den store fargede boksen (Tor 16.12.2026)
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Svart \(response.title.lowercased()) · arrangøren har fått beskjed",
                              systemImage: "checkmark.circle.fill")
                        if let calendarNote {
                            Label(calendarNote, systemImage: response == .declined ? "calendar.badge.minus" : "calendar.badge.checkmark")
                        }
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(color(response))
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
        }
        .onAppear { response = invitation.savedResponse }
        .sensoryFeedback(.success, trigger: response)
        .padding(12)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Vedlegg

private struct AttachmentRow: View {
    let part: MessagePart
    /// Det som alt er lest i fila og hvor langt den har kommet, f.eks. «Faktura LO Media · 18 818,75 kr · Ført i Fiken»
    var info: String? = nil
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 44, height: 44)
                    .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(part.suggestedFilename)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                    if let size = part.size, size > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: Int64(Double(size) * (part.encoding?.lowercased() == "base64" ? 0.75 : 1)),
                                                       countStyle: .file))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let info {
                        Text(info)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(10)
            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vedlegg: \(part.suggestedFilename)" + (info.map { ". \($0)" } ?? ""))
    }

    private var ext: String { (part.suggestedFilename as NSString).pathExtension.lowercased() }

    private var symbol: String {
        switch ext {
        case "pdf": return "doc.richtext.fill"
        case "doc", "docx", "odt", "rtf", "pages": return "doc.text.fill"
        case "xls", "xlsx", "csv", "numbers", "ods": return "tablecells.fill"
        case "ppt", "pptx", "key": return "rectangle.on.rectangle.angled.fill"
        case "jpg", "jpeg", "png", "gif", "heic", "webp": return "photo.fill"
        case "zip", "rar", "7z": return "doc.zipper"
        case "ics": return "calendar"
        case "mp3", "m4a", "wav": return "waveform"
        case "mp4", "mov": return "film.fill"
        default: return "doc.fill"
        }
    }

    private var color: Color {
        switch ext {
        case "pdf": return .red
        case "doc", "docx", "odt", "rtf", "pages": return .blue
        case "xls", "xlsx", "csv", "numbers", "ods": return .green
        case "ppt", "pptx", "key": return .orange
        case "jpg", "jpeg", "png", "gif", "heic", "webp": return .purple
        default: return .gray
        }
    }
}

// MARK: - HTML

/// Viser HTML-e-post i full høyde inne i kortet. Lenker åpnes i Safari.
/// I mørk modus snus fargene (som Spark): hvit bakgrunn blir kortets grå og svart tekst blir lys,
/// mens bilder snus tilbake så de ser normale ut. E-poster som allerede er mørke, vises som de er.
struct HTMLView: UIViewRepresentable {
    /// Holder nettvisningen. Rammen får bredde og høyde midt i animasjonen når siden glir inn; settes den rett på
    /// nettvisningen, animerer iOS teksten fra gammel til ny plass. Her følger teksten med uten animasjon (Tor 23.12.2026)
    final class WebRamme: UIView {
        let web: WKWebView
        init(_ web: WKWebView) {
            self.web = web
            super.init(frame: web.bounds)
            UIView.performWithoutAnimation { addSubview(web) }
            clipsToBounds = true
        }
        required init?(coder: NSCoder) { nil }
        override func layoutSubviews() {
            super.layoutSubviews()
            guard bounds.width > 1, web.frame != bounds else { return }
            UIView.performWithoutAnimation {
                web.frame = bounds
                web.layoutIfNeeded()
            }
        }
    }

    let html: String
    var dark: Bool = false
    var hideHistory: Bool = false
    /// E-postens id: høyden huskes til neste gang
    var cacheKey: String? = nil
    /// E-postens id når den kan være satt opp på forhånd (Ferdigstiller, Tor 23.12.2026)
    var ferdigID: String? = nil
    /// Fast id for innholdet: da slipper updateUIView å regne hash av hele e-posten (med bilder) hver gang
    var innholdsID: String? = nil
    /// Lenker du trykker på; svarer true når appen tar seg av lenken selv (avmelding)
    var onLink: ((URL) -> Bool)? = nil
    /// Rydd historikken (Historikk.ryddJS); av for «Vis original»
    var rydd: Bool = true
    /// Svarer true når ryddingen endret noe synlig
    var onRyddet: ((Bool) -> Void)? = nil
    /// Trykk på et bilde i e-posten (ikke bilder i lenker): adressen (data:, cid-erstattet eller http) – åpnes i
    /// bildevisningen med zoom og lagring (Tor 21.12.2026)
    var onBilde: ((String) -> Void)? = nil
    /// E-posten er ferdig satt opp og synlig
    var onKlar: (() -> Void)? = nil
    @Binding var height: CGFloat

    /// Er e-posten lastet på forhånd (Nettbasseng), overtas den nettvisningen
    func makeCoordinator() -> Coordinator {
        guard rydd, let (view, c) = Nettbasseng.delt.ta(nøkkel) else { return Coordinator(self) }
        c.parent = self
        c.iBasseng = nil
        c.overtatt = view
        return c
    }

    /// HTML-en leseren viser for e-posten, eller nil når den vises uten nettvisning (ren tekst, bare invitasjonskort).
    /// Samme valg som i MessageCard.expandedBody.
    static func html(_ item: MailItem, _ message: Message) -> String? {
        let inv = LeserCache.invitasjon(item.id, message)
        if let inv, !LeserCache.visTilhorende(item.id, message, inv) { return nil }
        guard let html = message.htmlBody ?? SitatTekst.html(id: item.id, message.textBody ?? "") else { return nil }
        return LeserCache.html(item.id, "v") {
            let medBilder = message.htmlBody == nil ? html : MessageCard.inlineImages(BodyDisk.inlinedHTML(item.id) ?? html, message)
            return Historikk.medEmne(medBilder, item.subject, erInvitasjon: inv != nil, notater: inv?.notes)
        }
    }

    static func forvarm(_ item: MailItem, _ message: Message) async { await MessageCard.forvarm(item, message) }

    /// Henter e-posten noe fra nettet når den vises?
    // balanse-ok: «url\\(» i det regulære uttrykket under
    nonisolated static func harNettbilder(_ html: String) -> Bool {
        html.range(of: #"(src|background|srcset)\s*=\s*["']?\s*(https?:)?//|url\(\s*["']?\s*(https?:)?//|<link[^>]+href"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }

    var nøkkel: String {
        innholdsID.map { "\(dark)|\(hideHistory)|\($0)|\(html.utf8.count)" }
            ?? "\(dark)|\(hideHistory)|\(html.count)|\(html.hashValue)"
    }

    /// Appens egen JS-verden: trykk på et bilde (ikke i en lenke, ikke små ikoner/sporingspiksler) sendes til appen
    private static let bildeTrykk = """
    (function () {
      document.addEventListener('click', function (e) {
        var t = e.target;
        if (!t || t.tagName !== 'IMG' || t.closest('a')) return;
        var r = t.getBoundingClientRect();
        if (r.width < 60 || r.height < 60) return;
        var src = t.currentSrc || t.src; if (!src) return;
        e.preventDefault();
        window.webkit.messageHandlers.brevBilde.postMessage(src);
      }, true);
    })();
    """

    /// Kjøres i appens egen JS-verden (skript i selve e-posten er fortsatt av): sender ny høyde hver gang
    /// e-posten endrer størrelse, også når bilder lastes sent på dårlig dekning (Tor 1.12.2026).
    private static let observer = """
    (function () {
      var last = 0, queued = false;
      function send() {
        queued = false;
        var b = document.body; if (!b) return;
        var h = Math.ceil(b.getBoundingClientRect().bottom);
        if (Math.abs(h - last) > 1) { last = h; window.webkit.messageHandlers.brevHoyde.postMessage(h); }
      }
      function soon() { if (!queued) { queued = true; requestAnimationFrame(send); } }
      if (window.ResizeObserver) {
        var ro = new ResizeObserver(soon);
        ro.observe(document.documentElement);
        if (document.body) ro.observe(document.body);
      }
      document.addEventListener('load', soon, true);
      window.addEventListener('load', soon);
      soon();
    })();
    """

    func makeUIView(context: Context) -> WebRamme {
        if let ferdig = context.coordinator.overtatt {
            context.coordinator.overtatt = nil
            let onKlar = onKlar
            Task { @MainActor [weak ferdig] in
                onKlar?()
                // Er bredden en annen enn på forhånd (skjermen er brettet ut), brukes den fra nå av
                try? await Task.sleep(for: .milliseconds(300))
                if let ferdig, ferdig.window != nil { Ferdigstiller.bredde = ferdig.bounds.width }
            }
            return WebRamme(ferdig)
        }
        return WebRamme(bygg(context.coordinator))
    }

    func bygg(_ coordinator: Coordinator) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: Self.observer, injectionTime: .atDocumentEnd,
                                              forMainFrameOnly: true, in: .defaultClient))
        // Historikken ryddes og lange mottakerlister foldes (Tor 7.12.2026) – ikke i «Vis original»
        if rydd {
            controller.addUserScript(WKUserScript(source: Historikk.ryddJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
            controller.addUserScript(WKUserScript(source: Historikk.mottakereJS, injectionTime: .atDocumentEnd,
                                                  forMainFrameOnly: true, in: .defaultClient))
        }
        controller.add(WeakScriptHandler(coordinator), contentWorld: .defaultClient, name: "brevHoyde")
        controller.addUserScript(WKUserScript(source: Self.bildeTrykk, injectionTime: .atDocumentEnd,
                                              forMainFrameOnly: true, in: .defaultClient))
        controller.add(WeakScriptHandler(coordinator), contentWorld: .defaultClient, name: "brevBilde")
        config.userContentController = controller
        config.dataDetectorTypes = [.link, .phoneNumber, .address, .calendarEvent]
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: Ferdigstiller.bredde, height: max(100, height)), configuration: config)
        view.alpha = 0   // vises når teksten er ferdig satt opp (Coordinator.visNårKlar)
        view.navigationDelegate = coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        return view
    }

    func updateUIView(_ ramme: WebRamme, context: Context) {
        let view = ramme.web
        context.coordinator.parent = self
        let key = nøkkel
        guard context.coordinator.loaded != key else { return }
        context.coordinator.loaded = key
        last(view)
        context.coordinator.startVakt(view)
    }

    /// Den ferdige siden når den finnes, ellers e-posten som ryddes før den vises
    func last(_ view: WKWebView) {
        if rydd, let id = ferdigID,
           let ferdig = BodyDisk.lesFerdig(id, skjul: hideHistory, versjon: Ferdigstiller.versjon, bytes: html.utf8.count,
                                           slutt: Self.slutt.utf8.count, mørk: dark) {
            view.load(ferdig, mimeType: "text/html", characterEncodingName: "utf-8", baseURL: URL(string: "about:blank")!)
        } else {
            view.loadHTMLString(wrap(), baseURL: nil)
        }
    }

    /// Leseren slik Ferdigstiller trenger den: samme HTML, stil og skript som her
    static var tilFerdigstiller: Ferdigstiller.Leser {
        .init(html: { await MessageCard.htmlTilLeseren($0, $1) },
              ramme: { _, skjul, _ in .init(start: start(dark: false, skjul: skjul), slutt: slutt) },
              skript: [Historikk.ryddJS, Historikk.mottakereJS], mål: Coordinator.script,
              stil: start(dark: false, skjul: true))
    }

    /// Hvor mye fargene snus, så hvit havner på nøyaktig kortets grå (og bildene snus tilbake)
    private static var invertLevel: (p: Double, contrast: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        Theme.uiCard.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        let p = max(0.75, min(1, 1 - Double(r + g + b) / 3))
        return (p, 1 / (2 * p - 1))
    }

    private func wrap() -> String {
        Self.start(dark: dark, skjul: hideHistory) + (hideHistory ? Historikk.skjult(html) : html) + Self.slutt
    }

    static let slutt = "</body></html>"

    private static func start(dark: Bool, skjul: Bool) -> String {
        let level = Self.invertLevel
        let p = String(format: "%.3f", level.p)
        let c = String(format: "%.3f", level.contrast)
        let quotes = skjul ? Historikk.skjulCSS : ""
        return """
        <!doctype html><html class="\(dark ? "brev-dark" : "")"><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: light; }
          /* iOS blåser ellers opp skriften i brede avsnitt, men ikke linjehøyden: linjene lå oppå hverandre, og hvor mye
             avhang av når siden ble lagt ut, så samme e-post ble forskjellig hver gang (Tor 23.12.2026 kl. 15:21) */
          html, body { -webkit-text-size-adjust: 100% !important; text-size-adjust: 100% !important; }
          html { background: #fff; }
          body { font: -apple-system-body; margin: 6px 14px 10px; word-wrap: break-word; background: transparent; }
          img { max-width: 100% !important; height: auto !important; }
          blockquote { border-left: 3px solid #ccd; margin-left: 0; padding-left: 10px; color: #556; }
          html.brev-dark { filter: invert(\(p)) hue-rotate(180deg); }
          html.brev-dark img:not([style*="background-image"] img), html.brev-dark video, html.brev-dark picture img,
          html.brev-dark [style*="background-image"], html.brev-dark [background] {
            filter: invert(1) contrast(\(c)) hue-rotate(180deg);
          }
          \(quotes)
        </style></head><body>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: HTMLView
        var loaded: String?
        /// Settes mens nettvisningen ligger klar i Nettbasseng: rammen følger høyden, så hele e-posten er tegnet
        weak var iBasseng: WKWebView?
        /// Nettvisningen leseren skal overta
        var overtatt: WKWebView?
        /// E-poster Brev har ryddet noe i: linja «Ryddet av Brev» er da med fra første bilde
        static var ryddede: Set<String> = []
        private var zoomTimer: Task<Void, Never>?

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "brevBilde" {
                if let src = message.body as? String { parent.onBilde?(src) }
                return
            }
            guard let number = message.body as? NSNumber, let web = message.webView else { return }
            // Ny høyde: skaler brede nyhetsbrev på nytt (bildene kan ha gjort dem bredere) og mål igjen
            if !vist { visNårKlar(web); return }
            zoomTimer?.cancel()
            zoomTimer = Task { @MainActor [weak self, weak web] in
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled, let web else { return }
                web.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { result in self?.apply(result) }
            }
            _ = number
        }

        init(_ parent: HTMLView) { self.parent = parent }

        // MARK: Vises først når den er ferdig (Tor 23.12.2026: «alt det bare ligge klart»)
        // Teksten er ryddet, skalert og målt i riktig bredde før den synes. Alt etterpå er bare bilder som kommer sent.
        private(set) var vist = false
        private var vaktStartet = false
        private var sjekker = false

        /// Sikkerhetsnett: vises uansett etter ett sekund, så en treg e-post aldri blir stående tom
        func startVakt(_ web: WKWebView) {
            guard !vaktStartet else { return }
            vaktStartet = true
            Task { @MainActor [weak self, weak web] in
                try? await Task.sleep(for: .seconds(1))
                if let web { self?.vis(web) }
            }
        }

        private func vis(_ web: WKWebView) {
            guard !vist else { return }
            vist = true
            web.alpha = 1
            if web.window != nil, iBasseng == nil { Ferdigstiller.bredde = web.bounds.width }
            parent.onKlar?()
        }

        /// Ferdig når nettvisningen har tegnet siste oppsett: et lite bilde med `afterScreenUpdates` venter på nettopp det
        private static func tegnet(_ web: WKWebView) async {
            guard web.window != nil, web.bounds.width > 1 else { return }
            let oppsett = WKSnapshotConfiguration()
            oppsett.afterScreenUpdates = true
            oppsett.rect = CGRect(x: 0, y: 0, width: 8, height: 8)
            await withCheckedContinuation { (k: CheckedContinuation<Void, Never>) in
                web.takeSnapshot(with: oppsett) { _, _ in k.resume() }
            }
        }

        fileprivate func visNårKlar(_ web: WKWebView) {
            guard !vist, !sjekker else { return }
            sjekker = true
            let bredde = web.bounds.width
            web.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { [weak self, weak web] result in
                self?.apply(result)
                Task { @MainActor [weak self, weak web] in
                    // Målingen er ferdig før iOS har tegnet den: vent til det nye oppsettet faktisk er på plass. Ellers
                    // blinket e-posten i feil størrelse først (sett i Lesertest 23.12.2026)
                    if let web { await Self.tegnet(web) }
                    guard let self, let web else { return }
                    self.sjekker = false
                    if web.window != nil, web.bounds.width == bredde {
                        self.vis(web)
                    } else {
                        try? await Task.sleep(for: .milliseconds(20))
                        self.visNårKlar(web)
                    }
                }
            }
        }

        /// Etter lasting: slå av snuingen hvis e-posten selv er mørk, skaler brede nyhetsbrev ned til
        /// bredden (som Mail) og mål høyden så kortet blir akkurat høyt nok. (Kjøres i appens egen
        /// JS-verden; skript i selve e-posten er fortsatt slått av.)
        fileprivate static let script = """
        (function () {
          var d = document.documentElement, b = document.body; if (!b) return 0;
          function lum(c) {
            var m = (c || '').match(/[\\d.]+/g); if (!m || m.length < 3) return -1;
            if (m.length > 3 && +m[3] < 0.5) return -1;
            return (0.299 * m[0] + 0.587 * m[1] + 0.114 * m[2]) / 255;
          }
          if (d.classList.contains('brev-dark')) {
            var els = [b].concat(Array.prototype.slice.call(b.querySelectorAll('table,div,center')).slice(0, 8));
            for (var i = 0; i < els.length; i++) {
              var l = lum(getComputedStyle(els[i]).backgroundColor);
              if (l >= 0) { if (l < 0.35) d.classList.remove('brev-dark'); break; }
            }
          }
          // Skaleres én gang per bredde. Før ble den nullstilt og regnet ut på nytt ved hver måling, også mens teksten
          // sto på skjermen (Tor 23.12.2026: «tekst raser og fyker»)
          var w = window.innerWidth;
          var sw = Math.max(d.scrollWidth, b.scrollWidth);
          if (window.__brevBredde !== w || sw > w + 2) {
            window.__brevBredde = w;
            b.style.zoom = 1;
            sw = Math.max(d.scrollWidth, b.scrollWidth);
            if (sw > w + 2) { b.style.zoom = (w / sw).toFixed(4); }
          }
          return \(Historikk.målJS);
        })();
        """

        /// iOS avslutter nettprosessen når telefonen mangler minne (gjerne mens Brev er i bakgrunnen): e-posten sto da tom
        /// til den ble åpnet på nytt (kontroll 22.12.2026). Høyst tre ganger, så en e-post som selv krasjer den ikke går i ring.
        private var omlastinger = 0
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard omlastinger < 3 else { return }
            omlastinger += 1
            parent.last(webView)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            visNårKlar(webView)
            webView.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { [weak self] result in
                self?.apply(result)
            }
            webView.evaluateJavaScript(Historikk.endretJS, in: nil, in: .defaultClient) { [weak self] result in
                if case .success(let v) = result, (v as? String) == "1" {
                    if let id = self?.parent.ferdigID { Self.ryddede.insert(id) }
                    self?.parent.onRyddet?(true)
                }
            }
            // Bilder som lastes sent kan gjøre e-posten høyere
            Task { @MainActor [weak self, weak webView] in
                for delay in [0.4, 0.8, 1.8] {
                    try? await Task.sleep(for: .seconds(delay))
                    webView?.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { result in
                        self?.apply(result)
                    }
                }
            }
        }

        private func apply(_ result: Result<Any, Error>) {
            guard case .success(let value) = result, let number = value as? NSNumber else { return }
            let h = max(40, CGFloat(truncating: number))
            iBasseng?.frame.size.height = h
            if abs(h - parent.height) > 1 { parent.height = h }
            if let key = parent.cacheKey { HTMLHeightCache.set(key, h) }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.navigationType == .linkActivated, let url = action.request.url {
                // Bare vanlige lenker åpnes utenfor Brev, som på Mac (gjennomgang 12.12.2026)
                if parent.onLink?(url) != true, ["http", "https", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                    NettleserIOS.apne(url)
                }
                decisionHandler(.cancel)
            } else if action.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)   // innhold i rammer inne i e-posten
            } else if action.navigationType == .formSubmitted
                        || !["about", "data"].contains(action.request.url?.scheme?.lowercased() ?? "about") {
                // Skjema, meta refresh og omdirigering skal ikke kunne sende e-postvisningen til en nettside (som på Mac)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)   // selve e-posten (lastet med loadHTMLString)
            }
        }
    }
}


/// «Slik den kom» i «Vis original»: e-posten uten rydding og uten skjult historikk (Tor 7.12.2026)
struct OriginalHTML: View {
    let html: String
    let dark: Bool
    @State private var hoyde: CGFloat = 200

    var body: some View {
        HTMLView(html: html, dark: dark, rydd: false, height: $hoyde)
            .frame(height: hoyde)
    }
}

/// Datoflis som i Spark og Apples Kalender: ukedag i farget topp, måned og stort dagstall, året under når det ikke er i år
struct InvitationDateTile: View {
    let date: Date
    var cancelled = false

    private static func format(_ f: String) -> DateFormatter {
        let d = DateFormatter(); d.locale = Locale(identifier: "nb_NO"); d.dateFormat = f; return d
    }
    private static let weekday = format("EEE")
    private static let month = format("MMMM")

    var body: some View {
        let color = cancelled ? Color.orange : Theme.accent
        let otherYear = !CalendarMath.cal.isDate(date, equalTo: Date(), toGranularity: .year)
        let showYear = true   // året står alltid (Tor 2.12.2026); rødt når det ikke er i år
        VStack(spacing: 0) {
            Text(Self.weekday.string(from: date).replacingOccurrences(of: ".", with: "").uppercased())
                .font(.caption2.weight(.bold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 3)
                .background(color)
            Text(Self.month.string(from: date))
                .font(.caption.weight(.semibold))
                .padding(.top, 3)
            Text("\(CalendarMath.day(date))")
                .font(.title.weight(.bold))
                .monospacedDigit()
            if showYear {
                Text(String(CalendarMath.cal.component(.year, from: date)))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(otherYear ? Color.orange : Color.secondary)
                    .padding(.bottom, 3)
            }
        }
        // Flisa har fast bredde: større skrift delte månedsnavnet i tre linjer
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .frame(width: 72)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color(.separator).opacity(0.6), lineWidth: 0.5)
        }
        .accessibilityElement(children: .combine)
    }
}


/// WKUserContentController holder på håndtereren; denne hindrer at web-visningen aldri frigjøres
final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?
    init(_ target: WKScriptMessageHandler) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// Svar/Videresend fra åpen e-post før teksten er hentet: hent den først, så sitatet, teksten og vedleggene
/// blir med (feiljakt gk-brev-30, 13.12.2026). Er den hentet, åpnes skrivevinduet med en gang som før.
@MainActor
func skrivMedInnhold(_ item: MailItem, _ message: Message?, mail: MailStore, compose: Binding<ComposeContext?>,
                     _ lag: @escaping (Message) -> ComposeContext) {
    if let message {
        compose.wrappedValue = lag(message)
        return
    }
    Task { @MainActor in
        guard let hentet = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten", provIgjen: {
            skrivMedInnhold(item, nil, mail: mail, compose: compose, lag)
        }) else { return }
        compose.wrappedValue = lag(hentet)
    }
}

/// Svar-knappen: er e-posten sendt til flere, spør den om Svar eller Svar alle (Tor 1.12.2026)
struct ReplyButton<Label: View>: View {
    let item: MailItem
    let message: Message?
    @Binding var compose: ComposeContext?
    @ViewBuilder let label: () -> Label
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore

    /// Andre mottakere enn dem «Svar» går til og deg selv (din egen e-post: Svar går til mottakerne)
    private var others: [EmailAddress] { item.andreMottakere }

    var body: some View {
        if others.isEmpty {
            Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: false) } } label: { label() }
                .accessibilityLabel("Svar")
        } else {
            Menu {
                Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: true) } } label: {
                    SwiftUI.Label("Svar alle (\(others.count + item.svarTil.count))", systemImage: "arrowshape.turn.up.left.2")
                }
                Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: false) } } label: {
                    SwiftUI.Label("Svar \(item.svarNavn)", systemImage: "arrowshape.turn.up.left")
                }
            } label: { label() }
            .accessibilityLabel("Svar eller svar alle")
        }
    }
}


/// Svaret du nettopp skrev, nederst i samtalen: «Sender …» / «Sendes om 4 s» / «Sendt»
struct OutgoingCard: View {
    let entry: OutboxEntry
    @EnvironmentObject var mail: MailStore
    /// Trykk på «Til:» viser mottakerne som bobler, som i de andre e-postene (Tor 7.12.2026)
    @State private var visMottakere = false
    @State private var utvidetBoble: String?
    @State private var endrerNavn: EmailAddress?

    /// Det du skrev selv (uten sitatet under)
    private var ownText: String {
        var text = entry.textBody
        for marker in ["\n> ", "---------- Videresendt e-post ----------"] {
            if let r = text.range(of: marker) { text = String(text[..<r.lowerBound]) }
        }
        if let r = text.range(of: #"\n[^\n]* skrev [^\n]*:\n"#, options: .regularExpression) {
            text = String(text[..<r.lowerBound])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Du").font(.headline)
                Spacer(minLength: 4)
                status.font(.footnote)
            }
            let alle = entry.recipients + entry.cc
            if let første = alle.first {
                Button {
                    withAnimation(.snappy) { visMottakere.toggle() }
                } label: {
                    Text(alle.count > 1 ? "Til: \(NameBook.display(første)) +\(alle.count - 1)" : "Til: \(NameBook.display(første))")
                        .font(.subheadline)
                        .foregroundStyle(Theme.accent)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(visMottakere ? "Skjul mottakerne" : "Vis mottakerne")
                if visMottakere {
                    VStack(alignment: .leading, spacing: 2) {
                        if !entry.recipients.isEmpty { mottakerRad("Til", entry.recipients) }
                        if !entry.cc.isEmpty { mottakerRad("Kopi", entry.cc) }
                        if !entry.bcc.isEmpty { mottakerRad("Blindkopi", entry.bcc) }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
                }
            }
            Text(ownText)
                .font(.body)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
            // Påminn meg hvis ingen svarer, rett på det sendte kortet (Tor 11.12.2026, skisse A)
            Divider()
            FolgOppLinje(entry: entry)
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .sheet(item: $endrerNavn) { a in
            EndreNavnArk(adresse: a.address, navnNå: NameBook.headerName(a))
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    private func mottakerRad(_ etikett: String, _ adresser: [EmailAddress]) -> some View {
        PersonRad(etikett: etikett, adresser: adresser, utvidet: $utvidetBoble,
                  endreNavn: { endrerNavn = $0 },
                  nyEpost: { adresse in
                      var c = ComposeContext.new(accountID: entry.accountID)
                      c.to = adresse
                      mail.reopenCompose = c
                  })
    }

    @ViewBuilder
    private var status: some View {
        if entry.delivered == true {
            Label("Sendt", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else if let error = entry.lastError {
            Label("Ikke sendt: \(error)", systemImage: "exclamationmark.circle.fill").foregroundStyle(.orange)
        } else if entry.scheduled == true, let at = entry.sendAfter {
            Label(at.formatted(.dateTime.weekday().hour().minute()), systemImage: "clock").foregroundStyle(Theme.accent)
        } else if let after = entry.sendAfter, after > Date() {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Label("Sendes om \(max(0, Int(after.timeIntervalSince(context.date).rounded(.up)))) s", systemImage: "clock")
                    .foregroundStyle(.secondary)
            }
        } else {
            Label("Sender", systemImage: "paperplane").foregroundStyle(.secondary)
        }
    }
}


/// Minimert svar nederst i samtalen (Tor 4.12.2026): ser ut som de andre e-postene, merket «Utkast»,
/// med det du har skrevet og «Fortsett». Trykk hvor som helst på kortet for å skrive videre.
struct UtkastKort: View {
    let utkast: ComposeContext
    var fortsett: () -> Void
    /// «Send nå» når utkastet alt er bra (Tor 21.12.2026). Liten, nøytral og til venstre – unna tommelen og den
    /// store «Fortsett å skrive» – så den ikke trykkes ved et uhell. Angre sending-boblen kommer etterpå.
    var sendNa: () -> Void

    private var tekst: String {
        let egen = utkast.body.replacingOccurrences(of: utkast.insertedSignature ?? "", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return egen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: fortsett) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Du").font(.headline)
                        Spacer(minLength: 4)
                        Label("Utkast", systemImage: "pencil").font(.footnote.weight(.semibold)).foregroundStyle(.orange)
                    }
                    let til = ComposeView.addresses(utkast.to + "," + utkast.cc).map { ContactDirectory.shared.navn(for: $0) ?? $0 }
                    if !til.isEmpty {
                        // Hele mottakerlista, brytes heller enn å kuttes (aldri ellipser)
                        Text("Til: " + til.joined(separator: ", "))
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(tekst.isEmpty ? "Ingen tekst ennå" : tekst)
                        .font(.body)
                        .foregroundStyle(tekst.isEmpty ? .secondary : .primary)
                        .lineLimit(4) // kutt-ok: forhåndsvisning av teksten, hele står i skrivevinduet
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Utkast til svar: \(tekst)")
            .accessibilityHint("Fortsett å skrive")
            HStack {
                if !tekst.isEmpty && !utkast.to.trimmingCharacters(in: .whitespaces).isEmpty {
                    Button(action: sendNa) {
                        // KnappEtikett, ikke Label: en knapp med ramme og Label ble en høy, tom pille
                        KnappEtikett(tekst: "Send nå", symbol: "paperplane", hoyde: 22)
                            .font(.subheadline)
                    }
                    .buttonStyle(.bordered)
                    .tint(.secondary)
                    .controlSize(.small)
                    .accessibilityHint("Sender utkastet med en gang, med Angre sending etterpå")
                }
                Spacer()
                Button(action: fortsett) {
                    Text("Fortsett å skrive")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 36)
                        .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.orange.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])))
    }
}

/// «Meld deg av …?» når du trykker på en avmeldingslenke i e-posten, og hvordan det gikk etterpå (Tor 3.12.2026)
private struct AvmeldDialog: ViewModifier {
    let item: MailItem
    let header: MessageInfo
    @Binding var lenke: URL?
    @ObservedObject private var avmelder = Unsubscriber.shared

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Meld av",
                                isPresented: Binding(get: { lenke != nil }, set: { if !$0 { lenke = nil } }),
                                titleVisibility: .hidden) {
                Button("Meld meg av e-poster fra \(item.senderName)", role: .destructive) {
                    let url = lenke
                    lenke = nil
                    // Resultatet står i linja øverst i e-posten (UnsubscribeStatusRow) – ingen boks som må trykkes
                    // bort etterpå (gk-brev-2-03). Feil logges også i app_feil.
                    Task {
                        await avmelder.unsubscribe(item, info: header, clicked: url)
                        if case .failed(let t) = avmelder.status[item.id] {
                            Feillogg.logg("avmelding", t, detaljer: ["avsender": item.senderAddress])
                        }
                    }
                }
                Button("Åpne avmeldingssiden") {
                    if let url = lenke { NettleserIOS.apne(url) }
                    lenke = nil
                }
                Button("Avbryt", role: .cancel) { lenke = nil }
            } message: {
                Text("Brev melder deg av i bakgrunnen, uten å åpne nettsiden.")
            }
    }

}


/// Spørsmålet om Fiken-adressen – ett sted, brukt både i innboksen og i e-posten (gk-brev-2-13: var laget to ganger)
extension View {
    func fikenAdresseSpørsmål(vis: Binding<Bool>, adresse: Binding<String>, lagreOgSend: @escaping () -> Void) -> some View {
        alert("Fiken-adressen", isPresented: vis) {
            TextField("navn@fiken.no", text: adresse)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Lagre og send til Fiken", action: lagreOgSend)
            Button("Avbryt", role: .cancel) {}
        } message: {
            Text("Adressen i foreningens Fiken som fakturaer videresendes til. Den lagres i Innstillinger → Fiken.")
        }
    }
}

/// Seksjon i «…»-menyen, men bare en gruppe når valgene ligger rett i verktøylinja (ytre skjerm, Tor 21.12.2026)
private struct ValgGruppe<Innhold: View>: View {
    let seksjon: Bool
    @ViewBuilder let innhold: () -> Innhold

    var body: some View {
        if seksjon { Section { innhold() } } else { innhold() }
    }
}

/// Bilde fra e-posten til en midlertidig fil, så det kan vises i bildevisningen (zoom, del, «Arkiver bilde»)
/// (Tor 21.12.2026: «trykke på bildet for å åpne det i bildevisningsmodus hvor jeg zoome osv og knapp for å lagre»)
enum BildeFil {
    static func lagre(_ src: String) async -> URL? {
        var data: Data?
        var ext = "jpg"
        if src.hasPrefix("data:") {
            // data:image/png;base64,....
            guard let komma = src.firstIndex(of: ",") else { return nil }
            let hode = src[..<komma].lowercased()
            if let skr = hode.range(of: "image/") {
                let type = hode[skr.upperBound...].prefix { $0 != ";" }
                if !type.isEmpty { ext = type == "jpeg" ? "jpg" : (type == "svg+xml" ? "svg" : String(type)) }
            }
            let innhold = String(src[src.index(after: komma)...])
            data = hode.contains(";base64") ? Data(base64Encoded: innhold, options: .ignoreUnknownCharacters)
                                            : innhold.removingPercentEncoding?.data(using: .utf8)
        } else if let url = URL(string: src), ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
            guard let (d, svar) = try? await URLSession.shared.data(from: url) else {
                Feillogg.logg("Bildevisning", "Fikk ikke hentet bildet", detaljer: ["vert": url.host ?? "?"])   // bare verten: hele adressen kan bære mottakerens e-post (feiljakt 23.12.2026)
                return nil
            }
            data = d
            if let type = (svar as? HTTPURLResponse)?.mimeType?.lowercased(), type.hasPrefix("image/") {
                let t = type.dropFirst(6)
                ext = t == "jpeg" ? "jpg" : String(t)
            } else if !url.pathExtension.isEmpty { ext = url.pathExtension }
        }
        guard let data, !data.isEmpty else { return nil }
        // E-posten sier ofte feil eller ingen type («application/octet-stream», «image/x-png»). Da ble bildet ikke regnet
        // som et bilde og kunne ikke sveipes ned (Tor 23.12.2026): typen leses av selve bildet
        if let kilde = CGImageSourceCreateWithData(data as CFData, nil), let type = CGImageSourceGetType(kilde),
           let ekte = UTType(type as String)?.preferredFilenameExtension {
            ext = ekte == "jpeg" ? "jpg" : ekte
        }
        let fil = FileManager.default.temporaryDirectory.appendingPathComponent("Bilde-\(UUID().uuidString.prefix(8)).\(ext)")
        do { try data.write(to: fil); return fil } catch { return nil }
    }
}
