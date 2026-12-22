import SwiftUI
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
                        if kortene.count > 1 {
                            SamtaleVedlegg(samtale: kortene) { del in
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
                                        prøvIgjen: {
                                            errors[mailItem.id] = nil
                                            Task { await loadMessage(mailItem) }
                                        }) {
                                toggle(mailItem)
                            }
                            .id(mailItem.id)
                            // Nytt svar rullet fram: boblen trengs ikke lenger
                            .onScrollVisibilityChange(threshold: 0.25) { synlig in
                                if synlig, nyeSvar.contains(mailItem.id) {
                                    withAnimation(.snappy) { nyeSvar.removeAll { $0 == mailItem.id } }
                                }
                                // Den eldste er sett: boblen øverst trengs ikke lenger
                                if erEldste { eldsteSynlig = synlig }
                                if synlig, erEldste, visEldre {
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
            }
            .background(Theme.readerBackground)
            .task { await load(proxy) }
            .overlay(alignment: .bottom) {
                let nye = kortene.filter { nyeSvar.contains($0.id) }
                if !nye.isEmpty {
                    NyeSvarBoble(nye: nye) {
                        withAnimation(.snappy) {
                            proxy.scrollTo(nye[0].id, anchor: .top)
                            nyeSvar = []
                        }
                    }
                }
            }
            .overlay(alignment: .top) {
                if visEldre, !eldsteSynlig, kortene.count > 1 {
                    EldreBoble(antall: kortene.count - 1) {
                        withAnimation(.snappy) {
                            proxy.scrollTo(kortene[0].id, anchor: .top)
                            visEldre = false
                        }
                    }
                }
            }
            .animation(.snappy, value: nyeSvar)
            .animation(.snappy, value: visEldre)
            // Nytt svar i samtalen: rull ned til det
            .onChange(of: mail.outbox.map(\.id)) { old, new in
                if let added = new.first(where: { !old.contains($0) }) {
                    withAnimation(.snappy) { proxy.scrollTo(added.uuidString, anchor: .bottom) }
                }
            }
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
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
            if let fresh = items.first(where: { $0.id == itemID }), fresh != item { item = fresh }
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

    /// Ruller til den nyeste etter at SwiftUI har lagt ut kortene (neste tegning)
    private func rullTilNyeste(_ proxy: ScrollViewProxy, _ id: String) async {
        try? await Task.sleep(for: .milliseconds(60))
        var uten = Transaction()
        uten.disablesAnimations = true
        withTransaction(uten) { proxy.scrollTo(id, anchor: .top) }
        // La «er den eldste synlig»-meldingen komme før boblen avgjøres
        try? await Task.sleep(for: .milliseconds(120))
    }

    private func load(_ proxy: ScrollViewProxy) async {
        guard item == nil, let current = mail.item(itemID) ?? start else { return }
        item = current
        thread = mail.thread(for: current)
        let newest = Reaksjon.utenReaksjoner(thread).last ?? current
        expanded = [newest.id, current.id]
        // Bare møtesvar: alle som korte linjer, ingen åpne kort (Tor 16.12.2026)
        let bareSvar = MailStore.svarOppsummering(Reaksjon.utenReaksjoner(thread)) != nil
        if bareSvar { expanded = [] }
        // Samtalen åpnes på den nyeste e-posten, med boblen «↑ N eldre» øverst (Tor 10.12.2026).
        // Rulles først når kortene er lagt ut – rett etter at thread er satt finnes de ikke ennå,
        // og da ble scrollTo ignorert og samtalen sto på toppen.
        if Reaksjon.utenReaksjoner(thread).count > 1, !bareSvar {
            await rullTilNyeste(proxy, newest.id)
            visEldre = !eldsteSynlig
        }
        await loadMessage(current)
        if newest.id != current.id { await loadMessage(newest) }
        // E-postene som er lastet kan ha endret høyden over den nyeste
        if Reaksjon.utenReaksjoner(thread).count > 1, visEldre { await rullTilNyeste(proxy, newest.id) }

        // Arkiverte e-poster tidligere i samtalen hentes og legges øverst, som i Spark (Tor 9.12.2026)
        await mail.hentTidligereISamtale(current)
        let medArkiv = mail.thread(for: current)
        if medArkiv.count != thread.count {
            var uten = Transaction()
            uten.disablesAnimations = true
            withTransaction(uten) { thread = medArkiv }
            // E-posten du åpnet blir stående øverst på skjermen; de eldre ligger over den
            await rullTilNyeste(proxy, newest.id)
            if Reaksjon.utenReaksjoner(medArkiv).count > 1 { visEldre = !eldsteSynlig }
        }

        // De andre e-postene i samtalen hentes også (fra telefonen hvis de er lagret), så de
        // sammenfoldede kortene kan si hva de er (Tor 2.12.2026)
        // Sammenfoldede kort leses bare fra telefonen; fra serveren hentes de først når de åpnes (yt-brev-09).
        // Unntak: kalenderdeler (invitasjon, møtesvar) og reaksjoner – de vises uten at kortet åpnes.
        let kortIder = Set(Reaksjon.utenReaksjoner(thread).map(\.id))
        for t in thread where messages[t.id] == nil {
            if expanded.contains(t.id) || !kortIder.contains(t.id) || MailStore.harKalenderdel(t) {
                await loadMessage(t)
            } else if let lagret = await mail.lagretMelding(for: t), messages[t.id] == nil {
                messages[t.id] = lagret
                mail.lagreBilderVedApning(t, lagret)
                await mail.scanIfNeeded(t, lagret)
            }
        }

        // Åpnet = sett: varslene for samtalen fjernes, også når e-posten ikke merkes lest (Tor 7.12.2026)
        NotificationManager.shared.fjernVarsler(for: thread)
        if settings.markReadOnOpen {
            for t in thread where !t.isSeen && t.folder == "INBOX" { await mail.markSeen(t) }
        }
        // Egne svar ligger i Sendt – hent den i bakgrunnen og bygg samtalen på nytt
        await mail.preloadSentIfNeeded()
        let fuller = mail.thread(for: current)
        if fuller.count != thread.count {
            withAnimation(.snappy) { thread = fuller }
            if let last = Reaksjon.utenReaksjoner(fuller).last, last.id != newest.id {
                expanded.insert(last.id)
                await loadMessage(last)
            }
        }
    }

    /// Nye e-poster i samtalen etter at den ble åpnet (push, oppdatering): legges inn nederst, åpne,
    /// varslene fjernes og de merkes lest som resten av samtalen. Svar fra andre gir boblen nederst.
    /// E-poster som forsvinner fra lista (arkivert et annet sted) blir stående til du går ut.
    private func oppdaterSamtalen() async {
        guard let item, !thread.isEmpty else { return }
        let kjente = Set(thread.map(\.id))
        let kjenteMid = Set(thread.compactMap { $0.info.messageId?.description })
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
        guard messages[target.id] == nil else { return }
        do {
            let loaded = try await mail.message(for: target)
            // HTML-en med bildene bygges utenfor hovedtråden før kortet tegnes; hjulet står til den er klar (yt-brev-08)
            await MessageCard.forvarm(target, loaded)
            messages[target.id] = loaded
            mail.lagreBilderVedApning(target, loaded)
            await mail.scanIfNeeded(target, loaded)
        } catch {
            guard !Task.isCancelled, !KalenderFeil.avbrutt(error) else { return }   // du gikk ut av e-posten: ikke en feil
            errors[target.id] = MailStore.describe(error)
        }
    }

    private func toggle(_ target: MailItem) {
        guard kortene.count > 1 else { return }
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
                    Text(isExpanded ? DateText.long.string(from: item.date) : DateText.list(item.date))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
                if isExpanded {
                    HStack(spacing: 8) {
                        Button(action: veksleDetaljer) {
                            Text(recipientsLine)
                                .font(.subheadline)
                                .foregroundStyle(Theme.accent)
                                .lineLimit(1)
                        }
                        .buttonStyle(.plain)
                        Spacer(minLength: 4)
                        // Svar synlig i kortet, ikke bare bak prikkene (Tor 8.12.2026).
                        // Samme knapp som nederst: spør om Svar eller Svar alle når flere fikk e-posten (Tor 12.12.2026)
                        ReplyButton(item: item, message: message, compose: $compose) {
                            Image(systemName: "arrowshape.turn.up.left")
                                .foregroundStyle(Theme.accent)
                                .frame(width: 44, height: 28)
                        }
                        .buttonStyle(.plain)
                        Menu {
                            Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: false) } } label: {
                                Label("Svar", systemImage: "arrowshape.turn.up.left")
                            }
                            if !item.andreMottakere.isEmpty {
                                Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .reply(item, $0, all: true) } } label: {
                                    Label("Svar alle", systemImage: "arrowshape.turn.up.left.2")
                                }
                            }
                            Button { skrivMedInnhold(item, message, mail: mail, compose: $compose) { .forward(item, $0) } } label: {
                                Label("Videresend", systemImage: "arrow.right")
                            }
                            if message != nil {
                                Section {
                                    Button { originalArk = true } label: {
                                        Label("Vis original", systemImage: "doc.plaintext")
                                    }
                                }
                            }
                        } label: {
                            Image(systemName: "ellipsis")
                                .foregroundStyle(.secondary)
                                .frame(width: 44, height: 28)
                        }
                        .accessibilityLabel("Valg for denne e-posten")
                    }
                } else {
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
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, isExpanded ? 6 : 14)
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
                if Fiken.sentDate(item) != nil || Fiken.looksLikeInvoice(item) {
                    FikenCard(item: item, files: attachments(message))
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
                             hideHistory: hideHistory && !showHistory && !visOriginal, cacheKey: item.id,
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
                             height: $webHeight)
                        .frame(height: webHeight)
                        .id(visOriginal)   // nytt nettvindu uten/med ryddeskriptene
                        .modifier(AvmeldDialog(item: item, header: message.header, lenke: $avmeldLenke))
                        .onAppear {
                            if !heightRestored, let h = HTMLHeightCache.get(item.id) { webHeight = h }
                            heightRestored = true
                        }
                    if ryddet || visOriginal { ryddetLinje }
                } else {
                    let parts = Self.splitQuote(message.textBody ?? "")
                    Text(RenTekst.lenket(hideHistory && !showHistory ? parts.main : (message.textBody ?? "")))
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
                }

                if hideHistory && !showHistory && hasHistory(message) && (invitation.map { !LeserCache.visTilhorende(item.id, message, $0) } ?? true) {
                    Button("Vis historikk") { withAnimation(.snappy) { showHistory = true } }
                        .font(.subheadline)
                        .padding(.horizontal, 14)
                }

                let files = attachments(message)
                if !files.isEmpty {
                    VStack(spacing: 8) {
                        ForEach(Array(files.enumerated()), id: \.offset) { nr, part in
                            AttachmentRow(part: part, info: vedleggSha[nr].flatMap { fakta.linje($0) }) { open(part) }
                        }
                    }
                    .padding(.horizontal, 12)
                    // Én linje under vedlegget med det som alt er lest (trinn 5): sha256 regnes én gang, utenfor hovedtråden
                    .task(id: item.id) {
                        let deler = files
                        let shaer = await Task.detached(priority: .utility) {
                            var ut: [Int: String] = [:]
                            for (nr, del) in deler.enumerated() {
                                if let d = del.decodedData(), d.count > 200 { ut[nr] = VedleggFakta.sha(d) }
                            }
                            return ut
                        }.value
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
            mail.actionError = "Vedlegget «\(part.suggestedFilename)» lot seg ikke åpne. Innholdet kom ikke med fra serveren."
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
            mail.actionError = "Vedlegget «\(navn)» lot seg ikke åpne: " + error.localizedDescription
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
/// Siste målte høyde per e-post, så kortet åpnes i full høyde neste gang (ingen «lavt kort» som vokser)
enum HTMLHeightCache {
    private static let key = "brev.html.hoyde"
    private static var memory: [String: Double] = UserDefaults.standard.dictionary(forKey: key) as? [String: Double] ?? [:]

    static func get(_ id: String) -> CGFloat? { memory[id].map { CGFloat($0) } }

    /// Lagres bare når høyden faktisk er endret – før ble hele lista skrevet til UserDefaults ved hver
    /// måling, mange ganger per e-post (feiljakt 2026-12-07-gj-b11-01)
    static func set(_ id: String, _ h: CGFloat) {
        guard memory[id] != Double(h) else { return }
        memory[id] = Double(h)
        if memory.count > 800 { memory = Dictionary(uniqueKeysWithValues: memory.suffix(600).map { ($0.key, $0.value) }) }
        UserDefaults.standard.set(memory, forKey: key)
    }
}

struct HTMLView: UIViewRepresentable {
    let html: String
    var dark: Bool = false
    var hideHistory: Bool = false
    /// E-postens id: høyden huskes til neste gang
    var cacheKey: String? = nil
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
    @Binding var height: CGFloat

    func makeCoordinator() -> Coordinator { Coordinator(self) }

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

    func makeUIView(context: Context) -> WKWebView {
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
        controller.add(WeakScriptHandler(context.coordinator), contentWorld: .defaultClient, name: "brevHoyde")
        controller.addUserScript(WKUserScript(source: Self.bildeTrykk, injectionTime: .atDocumentEnd,
                                              forMainFrameOnly: true, in: .defaultClient))
        controller.add(WeakScriptHandler(context.coordinator), contentWorld: .defaultClient, name: "brevBilde")
        config.userContentController = controller
        config.dataDetectorTypes = [.link, .phoneNumber, .address, .calendarEvent]
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 100), configuration: config)
        view.navigationDelegate = context.coordinator
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.bounces = false
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.parent = self
        let key = innholdsID.map { "\(dark)|\(hideHistory)|\($0)|\(html.utf8.count)" }
            ?? "\(dark)|\(hideHistory)|\(html.count)|\(html.hashValue)"
        guard context.coordinator.loaded != key else { return }
        context.coordinator.loaded = key
        view.loadHTMLString(wrap(), baseURL: nil)
    }

    /// Hvor mye fargene snus, så hvit havner på nøyaktig kortets grå (og bildene snus tilbake)
    private static var invertLevel: (p: Double, contrast: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        Theme.uiCard.resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).getRed(&r, green: &g, blue: &b, alpha: &a)
        let p = max(0.75, min(1, 1 - Double(r + g + b) / 3))
        return (p, 1 / (2 * p - 1))
    }

    private func wrap() -> String {
        let level = Self.invertLevel
        let p = String(format: "%.3f", level.p)
        let c = String(format: "%.3f", level.contrast)
        let quotes = hideHistory ? Historikk.skjulCSS : ""
        return """
        <!doctype html><html class="\(dark ? "brev-dark" : "")"><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: light; }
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
        </style></head><body>\(hideHistory ? Historikk.skjult(html) : html)</body></html>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: HTMLView
        var loaded: String?
        private var zoomTimer: Task<Void, Never>?

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            if message.name == "brevBilde" {
                if let src = message.body as? String { parent.onBilde?(src) }
                return
            }
            guard let number = message.body as? NSNumber, let web = message.webView else { return }
            // Ny høyde: skaler brede nyhetsbrev på nytt (bildene kan ha gjort dem bredere) og mål igjen
            zoomTimer?.cancel()
            zoomTimer = Task { @MainActor [weak self, weak web] in
                try? await Task.sleep(for: .milliseconds(60))
                guard !Task.isCancelled, let web else { return }
                web.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { result in self?.apply(result) }
            }
            _ = number
        }

        init(_ parent: HTMLView) { self.parent = parent }

        /// Etter lasting: slå av snuingen hvis e-posten selv er mørk, skaler brede nyhetsbrev ned til
        /// bredden (som Mail) og mål høyden så kortet blir akkurat høyt nok. (Kjøres i appens egen
        /// JS-verden; skript i selve e-posten er fortsatt slått av.)
        private static let script = """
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
          b.style.zoom = 1;
          var w = window.innerWidth;
          var sw = Math.max(d.scrollWidth, b.scrollWidth);
          if (sw > w + 2) { b.style.zoom = (w / sw).toFixed(4); }
          return \(Historikk.målJS);
        })();
        """

        /// iOS avslutter nettprosessen når telefonen mangler minne (gjerne mens Brev er i bakgrunnen): e-posten sto da tom
        /// til den ble åpnet på nytt (kontroll 22.12.2026). Høyst tre ganger, så en e-post som selv krasjer den ikke går i ring.
        private var omlastinger = 0
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard omlastinger < 3 else { return }
            omlastinger += 1
            webView.loadHTMLString(parent.wrap(), baseURL: nil)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.evaluateJavaScript(Self.script, in: nil, in: .defaultClient) { [weak self] result in
                self?.apply(result)
            }
            webView.evaluateJavaScript(Historikk.endretJS, in: nil, in: .defaultClient) { [weak self] result in
                if case .success(let v) = result, (v as? String) == "1" { self?.parent.onRyddet?(true) }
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


/// «Dette ser ut som en faktura · Send til Fiken» øverst i e-posten (Tor 1.12.2026)
struct FikenCard: View {
    let item: MailItem
    let files: [MessagePart]
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var settings: SettingsStore
    @State private var sending = false
    /// Svar rett i kortet, der du trykket (Tor 4.12.2026: ingen respons på «Send til Fiken»)
    @State private var feil: String?
    @State private var spørAdresse = false
    @State private var adresse = ""

    private static let time: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "nb_NO"); f.dateFormat = "d. MMM 'kl.' HH:mm"; return f
    }()

    var body: some View {
        let _ = mail.fikenSent
        VStack(alignment: .leading, spacing: 8) {
            innhold
            // «Betal i Fiken» (Tor 7.12.2026): Regnskaps føringsside i et ark, så Fikens side for utbetalingen
            if BetalIFiken.gjelder(item), Fiken.sentDate(item) != nil || !Fiken.isDismissed(item) {
                BetalIFikenRad(item: item, files: files)
            }
        }
        .task(id: item.id) { await mail.sjekkFikenSendt(item, files) }
    }

    @ViewBuilder
    private var innhold: some View {
        if let sent = Fiken.sentDate(item) {
            Label("Sendt til Fiken \(Self.time.string(from: sent))", systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.green)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .padding(.horizontal, 12)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else if !Fiken.isDismissed(item) {
            VStack(alignment: .leading, spacing: 10) {
                Label(Fiken.erKontingentfordeling(item) ? "Kontingentfordeling – bilag til kontingenten fra forbundet"
                      : Fiken.erUtgiftsdekning(item) ? "Utlegg med kvitteringer – send til Fiken"
                      : FikenLenkefaktura.gjelder(item) ? "Faktura som nettside – PDF-en hentes og sendes"
                      : "Dette ser ut som en faktura", systemImage: "doc.text")
                    .font(.subheadline.weight(.semibold))
                let names = FikenLenkefaktura.gjelder(item) ? [FikenLenkefaktura.filnavn(item) + " (hentes fra lenka i e-posten)"]
                    : files.map(\.suggestedFilename)
                if !names.isEmpty {
                    Text("Sendes: " + names.joined(separator: ", "))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Button {
                        send()
                    } label: {
                        KnappEtikett(tekst: sending ? "Sender" : "Send til Fiken", symbol: "arrow.right", hoyde: 30, fyll: true)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(.green)
                    .disabled(sending)
                    Button("Ikke faktura") { mail.dismissFiken(item) }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.capsule)
                }
                if sending {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(FikenLenkefaktura.gjelder(item) ? "Henter PDF-en fra lenka og sender" : "Henter vedleggene og sender").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let feil {
                    Label(feil, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .fikenAdresseSpørsmål(vis: $spørAdresse, adresse: $adresse) {
                settings.fikenAddress = adresse.trimmingCharacters(in: .whitespaces)
                if settings.fikenOn { send() }
            }
            .sensoryFeedback(.error, trigger: feil)
            .padding(12)
            .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.green.opacity(0.4), lineWidth: 0.5)
            }
            .sensoryFeedback(.success, trigger: Fiken.sentDate(item) != nil)
        }
    }

    /// Sender, og viser hvordan det gikk her i kortet i stedet for i innboksen bak
    private func send() {
        feil = nil
        guard settings.fikenOn else {
            adresse = settings.fikenAddress
            spørAdresse = true
            return
        }
        sending = true
        Task {
            await mail.sendToFiken(item)
            sending = false
            if Fiken.sentDate(item) == nil {
                feil = mail.actionError ?? "Fakturaen ble ikke sendt."
                mail.actionError = nil
            }
            mail.fikenAddressPrompt = nil
        }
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
        guard let hentet = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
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
                Feillogg.logg("Bildevisning", "Fikk ikke hentet bildet", detaljer: ["adresse": src])
                return nil
            }
            data = d
            if let type = (svar as? HTTPURLResponse)?.mimeType?.lowercased(), type.hasPrefix("image/") {
                let t = type.dropFirst(6)
                ext = t == "jpeg" ? "jpg" : String(t)
            } else if !url.pathExtension.isEmpty { ext = url.pathExtension }
        }
        guard let data, !data.isEmpty else { return nil }
        let fil = FileManager.default.temporaryDirectory.appendingPathComponent("Bilde-\(UUID().uuidString.prefix(8)).\(ext)")
        do { try data.write(to: fil); return fil } catch { return nil }
    }
}
