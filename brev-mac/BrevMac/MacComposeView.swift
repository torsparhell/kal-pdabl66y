import SwiftUI
import Felles
import AppKit
import SwiftMail
import UniformTypeIdentifiers
import QuickLook

/// Skrivevindu (eget vindu per e-post, som i Apple Mail)
struct MacComposeView: View {
    let windowID: UUID
    /// Svaret står under e-posten i hovedvinduet, ikke i eget vindu (Tor 3.12.2026)
    var inline = false
    @Environment(\.openWindow) private var openWindow
    /// Sendt, lukket eller flyttet til eget vindu
    @State private var ferdig = false
    /// Kladdesynken mens du skriver (Tor 21.12.2026)
    @State private var sisteLiveKladd: Date?
    @State private var lagrerLiveKladd = false
    /// Satt når e-posten er lagt i utboksen, så Send ikke kan trykkes to ganger (gjennomgangen 7.12.2026)
    @State private var sendt = false
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var state: MacState
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.dismissWindow) private var dismissWindow
    @State private var context: ComposeContext
    @State private var showCc: Bool
    /// «Lagre kladd» er trykket: kladden på Macen skal ikke slettes når vinduet lukkes
    @State private var keepLocal = false
    @FocusState private var focus: Field?
    /// Adresseforslag mens du skriver, som på iPhone (Tor 2.12.2026)
    @ObservedObject private var directory = ContactDirectory.shared
    @State private var history: [(name: String, address: String)] = []
    @State private var velgerFiler = false
    /// Filer som leses i bakgrunnen: Send venter, ellers gikk e-posten uten dem
    @State private var lagerVedlegg = 0
    @State private var showBcc: Bool
    @State private var velgTidspunkt = false
    @State private var egetTidspunkt = SendLater.defaultCustom()
    /// Sending som venter på svar om manglende vedlegg (nil = send nå)
    @State private var mangler: (Bool, Date?)?
    /// «Krymp bildene?» før sending (Tor 6.12.2026)
    @State private var bildeValg: LimInnBilde.Valg?
    /// Bildene vurderes i bakgrunnen etter Send; hindrer at et nytt trykk starter det på nytt
    @State private var vurdererBilder = false
    /// Vinduet er lukket. Bildevurderingen som pågikk, sender da ikke – ellers ble e-posten både sendt og
    /// liggende som kladd (feiljakt gk-brev-27)
    @State private var borte = false
    /// Ugyldig mottakeradresse funnet før sending (Tor 2.12.2026)
    @State private var ugyldigAdresse: String?
    @State private var slipperFil = false
    /// Kontakten du endrer navn på fra forslagene (Tor 5.12.2026)
    @State private var endrerNavn: EmailAddress?
    /// Hurtigvisning av vedlegg i skrivevinduet, med piler/sveip mellom dem (Tor 8.12.2026)
    @State private var visVedlegg: URL?
    @State private var alleVedleggURL: [URL] = []
    /// Teller klikk på vedlegg, så bare det siste åpnes når filene skrives i bakgrunnen
    @State private var vedleggÅpning = 0
    /// Vedleggslista er foldet ut (Tor 15.12.2026)
    @State private var vedleggÅpen = true

    private enum Field { case to, cc, bcc, subject, body }

    init(windowID: UUID, initial: ComposeContext, inline: Bool = false) {
        self.windowID = windowID
        self.inline = inline
        _context = State(initialValue: initial)
        _showCc = State(initialValue: !initial.cc.isEmpty || !initial.bcc.isEmpty)
        _showBcc = State(initialValue: !initial.bcc.isEmpty)
    }

    private var account: Account? {
        context.accountID.flatMap { accounts.account($0) } ?? accounts.active.first
    }

    /// Som på iPhone: også når bare Kopi eller Blindkopi er fylt ut, og ikke mens filer lastes inn (kontroll 22.12.2026)
    private var canSend: Bool {
        lagerVedlegg == 0 && account != nil && !ComposeView.addresses(context.to + "," + context.cc + "," + context.bcc).isEmpty
    }

    private var hasContent: Bool {
        let body = context.body.replacingOccurrences(of: context.insertedSignature ?? "", with: "")
        return !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !context.subject.isEmpty || !context.to.isEmpty
    }

    var body: some View {
        bodyLag3
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        VStack(spacing: 0) {
            bodyDel1
        }
    }

    @ViewBuilder private var bodyDel1: some View {
        if inline {
            inlineLinje
            Divider()
        }
        field("Til:") {
            adressefelt($context.to, .to)
            if !showCc || !showBcc {
                Button(showCc ? "Bcc" : "Kopi/Bcc") {
                    if showCc { showBcc = true; focus = .bcc } else { showCc = true; focus = .cc }
                }
                .buttonStyle(.link)
            }
        }
        forslagsliste(for: .to, tekst: $context.to)
        if showCc {
            field("Kopi:") { adressefelt($context.cc, .cc) }
            forslagsliste(for: .cc, tekst: $context.cc)
        }
        if showBcc {
            field("Bcc:") { adressefelt($context.bcc, .bcc) }
            forslagsliste(for: .bcc, tekst: $context.bcc)
        }
        field("Emne:") { TextField("", text: $context.subject).focused($focus, equals: .subject) }
        if accounts.active.count > 1 {
            field("Fra:") {
                Picker("", selection: Binding(
                    get: { account?.id ?? UUID() },
                    set: { context.accountID = $0; applySignature() })
                ) {
                    ForEach(accounts.active) { acc in
                        Text("\(acc.displayName) <\(acc.email)>").tag(acc.id)
                    }
                }
                .labelsHidden()
                .fixedSize()
                Spacer()
            }
        }
        // «Huk av gjøremålet når du sender», som på iPhone (fl-brev-04): svar på e-post med gjøremål,
        // og utkast bestilt fra et gjøremål (fl-brev-03)
        if let task = context.replyItem.flatMap({ tasks.replyTask(for: $0) }) {
            gjoremalRad(id: task.id, tittel: task.t)
        } else if let g = context.utkastGjoremal {
            gjoremalRad(id: g.id, tittel: g.tittel)
        }
        if !context.attachments.isEmpty { vedleggsliste }
        if context.richText { MacFormatBar() }
        MacBodyEditor(text: $context.body, rich: context.richText, startFokus: !context.to.isEmpty,
                      onRichHTML: { context.richHTML = $0 },
                      onPasteFiles: { context.attachments += $0 },
                      onDropFiles: { leggVed($0) },
                      onBacktab: { focus = .subject },
                      onPasteImages: { context.richText = true },
                      onInlineImages: { context.innlimteBilder = $0 },
                      startBilder: context.innlimteBilder)
            .focused($focus, equals: .body)
            .frame(minHeight: inline ? 220 : nil)
        if let hode = context.sitatHode, let sitat = context.sitat {
            Divider()
            SitatBlokk(hode: hode, tekst: sitat) {
                context.sitatHode = nil; context.sitat = nil; context.sitatHTML = nil
            }
        }
    }

    private var bodyLag1: some View {
        bodyKjerne
        .background(.background)
        // Byttes e-posten mens du skriver, tas svaret vare på og står der når du kommer tilbake
        .onAppear { borte = false }
        .onDisappear {
            borte = true
            // Det siste du skrev skal med før kladden legges i Kladd eller Brev avsluttes (autolagringen venter 1,5 s
            // og avbrytes når vinduet lukkes; gjennomgang 12.12.2026)
            // Utenfor hovedtråden (kontrollsum av vedlegg, hele kladdfila skrives – yt-brev-26). Når Brev avsluttes,
            // skrives den med en gang som før. Lukket vindu: «til Kladd» kjøres i svaret, altså etter at kladden er skrevet.
            let tilKladd = !inline && !MacState.avslutter && !ferdig
            var tilKladdTatt = false
            if !ferdig && hasContent {
                if MacState.avslutter {
                    LocalDrafts.save(LocalDraft(context))
                } else if tilKladd {
                    tilKladdTatt = true
                    let nøkkel = context.draftKey
                    LocalDrafts.lagreIBakgrunnen(context) { [mail] _ in
                        _ = LocalDrafts.tilKladdEllerFjern(nøkkel, mail: mail)
                    }
                } else {
                    LocalDrafts.lagreIBakgrunnen(context)
                }
            }
            if inline && !ferdig { state.composeContexts[windowID] = context }
            if inline {
                state.synligeInline.remove(windowID)
                // Byttet ut med et nytt svar (Svar/⌘R en gang til): har du skrevet noe, flyttes det til eget vindu
                // med teksten slik den er nå, ellers fjernes det (gk-brevmac-06, 13.12.2026)
                if state.byttetUtInline.remove(windowID) != nil, !ferdig {
                    let tekst = context.body.replacingOccurrences(of: context.insertedSignature ?? "", with: "")
                    if !tekst.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !context.attachments.isEmpty {
                        openWindow(id: "compose", value: windowID)
                    } else {
                        state.composeContexts[windowID] = nil
                    }
                }
            }
            // Eget vindu lukket med den røde knappen (ikke Send/Lagre/Slett): det du har skrevet legges i Kladd
            // på serveren, så det ikke går tapt – og vinduet åpnes ikke igjen neste gang (Tor 7.12.2026)
            if !inline && !MacState.avslutter {
                MacState.merkÅpent(context.draftKey, false)
                if !ferdig && !tilKladdTatt { LocalDrafts.tilKladdEllerFjern(context.draftKey, mail: mail) }
            }
        }
        // Dra filer inn i vinduet for å legge dem ved (Tor 2.12.2026)
        .onDrop(of: [.fileURL], isTargeted: $slipperFil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in leggVed([url]) }
                }
            }
            return true
        }
        .overlay {
            if slipperFil {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.accent, style: StrokeStyle(lineWidth: 3, dash: [8]))
                    .overlay(Label("Slipp for å legge ved", systemImage: "paperclip").font(.title3).foregroundStyle(Theme.accent))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .fileImporter(isPresented: $velgerFiler, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { leggVed(urls) }
        }
        .navigationTitle(context.subject.isEmpty ? "Ny e-post" : context.subject)
        .modifier(BetingetVerktøylinje(vis: !inline) { verktøy })
    }

    private var bodyLag2: some View {
        bodyLag1
        .sheet(isPresented: $velgTidspunkt) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Send senere").font(.headline)
                DatePicker("Tidspunkt", selection: $egetTidspunkt, in: Date()...)
                    .datePickerStyle(.graphical)
                HStack {
                    Spacer()
                    Button("Avbryt", role: .cancel) { velgTidspunkt = false }.keyboardShortcut(.cancelAction)
                    Button("Send da") {
                        velgTidspunkt = false
                        vanligSend(at: egetTidspunkt)
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .padding(20)
            .frame(width: 360)
        }
        // Feilbanner øverst i stedet for popupen «Feil i adressen», som på iPhone (designgjennomgang 20.12.2026)
        .overlay(alignment: .top) {
            if let feil = ugyldigAdresse {
                let riktig = AdresseSjekk.forslag(feil)
                Feilbanner(tjeneste: "Adressesjekk", kode: "ADRESSE",
                           melding: AdresseSjekk.forklaring(feil) + " E-posten er ikke sendt.",
                           knapp: riktig.map { "Bruk \($0)" } ?? "Rett adressen",
                           handling: {
                               if let riktig {
                                   context.to = context.to.replacingOccurrences(of: feil, with: riktig)
                                   context.cc = context.cc.replacingOccurrences(of: feil, with: riktig)
                                   context.bcc = context.bcc.replacingOccurrences(of: feil, with: riktig)
                               } else { focus = .to }
                               withAnimation { ugyldigAdresse = nil }
                           },
                           lukk: { withAnimation { ugyldigAdresse = nil } })
            }
        }
        .animation(.easeOut(duration: 0.25), value: ugyldigAdresse)
        .confirmationDialog("Du skriver om et vedlegg, men ingenting er lagt ved.",
                            isPresented: Binding(get: { mangler != nil }, set: { if !$0 { mangler = nil } }),
                            titleVisibility: .visible) {
            Button("Legg ved fil") { mangler = nil; velgerFiler = true }
            Button(mangler?.1 == nil ? "Send uten vedlegg" : "Planlegg uten vedlegg") {
                let tid = mangler?.1
                mangler = nil
                send(at: tid, sjekket: true)
            }
            Button("Avbryt", role: .cancel) { mangler = nil }
        }
        .confirmationDialog("Bildestørrelse", isPresented: Binding(get: { bildeValg != nil },
                                                                   set: { if !$0 { bildeValg = nil } }),
                            titleVisibility: .hidden, presenting: bildeValg) { valg in
            Button("Krymp bildene og \(valg.tid == nil ? "send" : "planlegg") (\(LimInnBilde.Valg.mb(valg.ny)))") {
                send(at: valg.tid, sjekket: true, vedlegg: valg.krympet)
            }
            Button("\(valg.tid == nil ? "Send" : "Planlegg") i full størrelse (\(LimInnBilde.Valg.mb(valg.original)))") {
                send(at: valg.tid, sjekket: true, vedlegg: context.alleVedlegg)
            }
            Button("Avbryt", role: .cancel) {}
        }
    }

    /// Se `.task(id: "live|…")` i bodyLag3
    private func synkKladdLive() async {
        guard hasContent, !ferdig, let account else { return }
        let vedStart = context.liveInnhold
        // Åpnet fra Kladd og ikke endret ennå: kladden på serveren røres ikke bare av å bli åpnet (fe-brev-03)
        if context.liveSignatur == nil, context.serverDraft != nil {
            context.liveSignatur = vedStart
            return
        }
        // Likt det som alt er synket, eller Lav datamodus: ingenting lastes opp (fe-brev-07). Kladden ligger
        // uansett på enheten og lagres i Kladd når vinduet lukkes.
        guard vedStart != context.liveSignatur, !mail.lavDatamodus else { return }
        let vekt = context.alleVedlegg.reduce(0) { $0 + $1.data.count }
        let stor = vekt > 5_000_000
        // Hver synk laster opp hele e-posten med vedleggene. Med vedlegg skjer det derfor høyst hvert 2. minutt,
        // ikke ved hver skrivepause – et svar med en PDF på 4 MB ga fort 100–200 MB mobildata (fe-brev-07)
        if vekt > 200_000, !stor, let sist = sisteLiveKladd {
            let igjen = 120 - Date().timeIntervalSince(sist)
            if igjen > 0 {
                try? await Task.sleep(for: .seconds(igjen))
                if Task.isCancelled { return }
            }
        }
        let førsteGang = sisteLiveKladd == nil
        let lengeSiden = sisteLiveKladd.map { Date().timeIntervalSince($0) > 30 } ?? true
        if !(førsteGang || lengeSiden) {
            try? await Task.sleep(for: .seconds(3))
            if Task.isCancelled { return }
        }
        guard !lagrerLiveKladd, !ferdig, !borte, context.liveInnhold != context.liveSignatur else { return }
        let innhold = context.liveInnhold   // slik det er nå, etter ventingen
        guard let email = buildEmail(account, vedlegg: stor ? [] : nil) else { return }
        lagrerLiveKladd = true
        sisteLiveKladd = Date()
        // Går ikke vedleggene med i live-kopien (over 5 MB), blir kladden du åpnet stående til denne lagres for
        // godt – før ble den slettet, og vedleggene fantes bare i dette vinduet (fe-brev-03)
        let gammel = stor ? nil : context.serverDraft
        let svar = await mail.kladdLive(email, accountID: account.id, nøkkel: context.draftKey, erstatter: gammel)
        lagrerLiveKladd = false
        // Skrevet videre mens opplastingen gikk (tregt nett): det siste synkes også. Før ble det hoppet over til neste
        // tastetrykk, og den andre enheten viste en gammel kladd (kontroll 22.12.2026)
        if context.liveInnhold != innhold, !borte, !ferdig { Task { await synkKladdLive() } }
        guard svar.ok else { return }
        context.liveSignatur = innhold
        context.liveRev = svar.rev
        // Kladden fra Kladd er erstattet av den nye: skrivevinduet skal ikke slette den igjen senere.
        // Kom den fra Claude, følger raden med videre (fe-brev-05).
        if let gammel {
            context.claudeRad = context.claudeRad
                ?? ClaudeUtkastStore.shared.rad(konto: gammel.accountID, uid: gammel.uid, mappe: gammel.folder)
            context.draftRef = nil
            context.draft = nil
        }
    }

    private var bodyLag3: some View {
        bodyLag2
        // Kladden lagres på Macen 1,5 sekunder etter at du sluttet å skrive (som på iPhone, fra 0.7).
        // Lukkes Brev eller krasjer Macen, åpnes skrivevinduet igjen neste gang.
        .task(id: "\(context.to)|\(context.cc)|\(context.bcc)|\(context.subject)|\(context.body)|\(context.attachments.count)|\(context.accountID?.uuidString ?? "")") {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, hasContent else { return }
            // I bakgrunnen, så store vedlegg ikke får skrivevinduet til å hakke (gj-b07-07)
            LocalDrafts.lagreIBakgrunnen(context)
        }
        // Kladden synkes til serveren mens du skriver, så iPhone ser den med en gang (Tor 21.12.2026, som på iPhone):
        // første gang så snart det er noe å lagre, så ca. 3 s etter at du slutter å taste, minst hvert 30. s
        .task(id: "live|\(context.to)|\(context.cc)|\(context.bcc)|\(context.subject)|\(context.body)|\(context.attachments.count)|\(context.accountID?.uuidString ?? "")") {
            await synkKladdLive()
        }
        // ⌘Q innen 1,5 s etter siste tastetrykk: kladden skrives her og nå. Lagringen i .onDisappear kjøres ikke alltid
        // når appen avsluttes, og da manglet de siste ordene neste gang (kontroll 26.12.2026, tekst-3)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            if !ferdig, !borte, hasContent { LocalDrafts.save(LocalDraft(context)) }
        }
        .onAppear {
            if !context.accountResolved {
                context.accountID = accounts.sendingAccount(for: context.accountID)?.id
                context.accountResolved = true
            }
            if context.insertedSignature == nil { applySignature() }
            focus = context.to.isEmpty ? .to : .body
            if !inline { MacState.merkÅpent(context.draftKey, true) }
            if inline { state.synligeInline.insert(windowID) }
        }
        .task {
            // Svar på e-post med et «Svar …»-gjøremål: huk det av når svaret er sendt, på som standard (fl-brev-04)
            if !context.gjoremalSpurt {
                context.gjoremalSpurt = true
                if let item = context.replyItem, context.completeTaskID == nil,
                   let task = tasks.replyTask(for: item), task.isReplyTask {
                    context.completeTaskID = task.id
                }
            }
            // Utenfor hovedtråden, og én gang til bare når det kom nye folk eller kontakter (yt-brev-14)
            history = await mail.peopleHistoryIBakgrunnen()
            let kontakterFør = directory.stored.count
            await directory.refresh(accounts: accounts.active)
            // Alle du har sendt e-post til (Sendt-mappen på serveren), høyst én gang i døgnet (Tor 15.12.2026)
            let hentet = await mail.hentSendtMottakere()
            if hentet || directory.stored.count != kontakterFør { history = await mail.peopleHistoryIBakgrunnen() }
        }
        .sheet(item: $endrerNavn) { a in
            EndreNavnArk(adresse: a.address, navnNå: a.name)
        }
    }


    @ViewBuilder
    private func forslagsliste(for felt: Field, tekst: Binding<String>) -> some View {
        let treff = focus == felt ? forslag(for: tekst.wrappedValue) : []
        if !treff.isEmpty {
            VStack(spacing: 0) {
                // Det øverste forslaget er markert i blått med «Tab»-merke – det er det Tab og Retur velger (Tor 16.12.2026)
                ForEach(Array(treff.prefix(6).enumerated()), id: \.element.address) { indeks, kontakt in
                    let først = indeks == 0
                    Button {
                        tekst.wrappedValue = ContactDirectory.complete(tekst.wrappedValue, with: kontakt)
                        taBortFraAndreFelt(kontakt.address, felt: felt)
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(name: kontakt.name.isEmpty ? kontakt.address : kontakt.name, key: kontakt.address, size: 26)
                            Text(kontakt.name.isEmpty ? kontakt.address : kontakt.name).fontWeight(.medium)
                                .foregroundStyle(først ? Color.white : Color.primary)
                            if !kontakt.name.isEmpty {
                                Text(kontakt.address).foregroundStyle(først ? Color.white.opacity(0.85) : Color.secondary)
                            }
                            Spacer()
                            if først {
                                Text("Tab ⇥")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.white.opacity(0.22), in: Capsule())
                                    .padding(.trailing, 28)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 5)
                        .background(først ? Theme.accent : Color.clear, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .trailing) {
                        // Synlig vei til «Endre navn», som på iPhone (Tor 5.12.2026)
                        Button {
                            endrerNavn = EmailAddress(name: kontakt.name.isEmpty ? nil : kontakt.name, address: kontakt.address)
                        } label: {
                            Image(systemName: "info.circle").foregroundStyle(først ? Color.white : Theme.accent)
                        }
                        .buttonStyle(.borderless)
                        .help("Endre navn")
                        .padding(.trailing, 16)
                    }
                    .contextMenu {
                        Button("Endre navn") {
                            endrerNavn = EmailAddress(name: kontakt.name.isEmpty ? nil : kontakt.name, address: kontakt.address)
                        }
                        Button("Kopier adressen") { Utklipp.kopier(kontakt.address) }
                    }
                }
            }
            .padding(.vertical, 4)
            .padding(.leading, 62)
            .padding(.trailing, 8)
            .background(.background.secondary)
            Divider()
        }
    }

    /// Adressene som bobler, som på iPhone (Tor 4.12.2026). Retur og Tab velger det første forslaget.
    private func adressefelt(_ tekst: Binding<String>, _ felt: Field) -> some View {
        MottakerFelt(tekst: tekst, aktiv: focus == felt, fokuser: { focus = felt }, flyttTil: flyttMål(fra: felt)) { utkast in
            TextField("", text: utkast)
                .focused($focus, equals: felt)
                .onSubmit {
                    if let første = forslag(for: tekst.wrappedValue).first {
                        tekst.wrappedValue = ContactDirectory.complete(tekst.wrappedValue, with: første)
                        taBortFraAndreFelt(første.address, felt: felt)
                    } else {
                        tekst.wrappedValue = MottakerFelt<EmptyView>.normalisert(tekst.wrappedValue, ferdigstill: true)
                    }
                    focus = felt
                }
                .tabVelgerForslag(tekst, forslag: { forslag(for: $0) }, valgt: { taBortFraAndreFelt($0.address, felt: felt) })
        }
    }

    /// De andre adressefeltene en boble kan flyttes til (dra-og-slipp eller menyen på boblen, Tor 15.12.2026)
    private func flyttMål(fra felt: Field) -> [MottakerMål] {
        let alle: [(Field, String, Binding<String>)] = [(.to, "Til", $context.to), (.cc, "Kopi", $context.cc), (.bcc, "Bcc", $context.bcc)]
        return alle.filter { $0.0 != felt }.map { mål, navn, b in
            MottakerMål(navn: navn) { bit in
                b.wrappedValue = MottakerFelt<EmptyView>.leggTil(bit, i: b.wrappedValue)
                if mål == .cc { showCc = true }
                if mål == .bcc { showBcc = true }
            }
        }
    }

    /// Adressen du valgte, tas bort fra de andre feltene (den flyttes, ikke kopieres)
    private func taBortFraAndreFelt(_ adresse: String, felt: Field) {
        if felt != .to { context.to = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.to) }
        if felt != .cc { context.cc = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.cc) }
        if felt != .bcc { context.bcc = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.bcc) }
    }

    private func forslag(for text: String) -> [ContactDirectory.Contact] {
        // Bare adresser som alt står i feltet du skriver i; står den i et annet felt, flyttes den hit når du
        // velger den, som på iPhone og i Mail (Tor 15.12.2026)
        let already = Set(text.split(whereSeparator: { ",; \n".contains($0) })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")).lowercased() }
            .filter { $0.contains("@") })
        return directory.suggestions(for: text, history: history, exclude: already)
    }

    /// Samme valg som raden i skrivevinduet på iPhone: på som standard for «Svar …»-gjøremål
    private func gjoremalRad(id: String, tittel: String) -> some View {
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { context.completeTaskID == id },
                                 set: { context.completeTaskID = $0 ? id : nil })) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("Huk av gjøremålet når du sender")
                    Text(tittel)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .toggleStyle(.checkbox)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()
        }
    }

    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(label).foregroundStyle(.secondary).frame(width: 46, alignment: .trailing)
                content().textFieldStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            Divider()
        }
    }

    private func applySignature() {
        let text = account?.signature?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let block = text.isEmpty ? "" : "\n\n-- \n" + text
        if let old = context.insertedSignature, !old.isEmpty, let range = context.body.range(of: old) {
            context.body.replaceSubrange(range, with: block)
        } else if context.insertedSignature == nil || (context.insertedSignature == "" && context.draft == nil) {
            context.body = block + context.body
        }
        context.insertedSignature = block
    }

    /// vedlegg: krympede bilder når du valgte det ved sending, ellers vedleggene som de er
    private func buildEmail(_ account: Account, vedlegg: [Attachment]? = nil) -> Email? {
        // Bildene i en videresendt e-post (logo, banner) følger med originalens HTML (Tor 7.12.2026)
        let filer = (vedlegg ?? context.alleVedlegg) + context.videresendVedlegg
        var email = Email(
            sender: EmailAddress(name: account.displayName.isEmpty ? nil : account.displayName, address: account.email),
            recipients: ComposeView.addresses(context.to).map { EmailAddress(address: $0) },
            ccRecipients: ComposeView.addresses(context.cc).map { EmailAddress(address: $0) },
            bccRecipients: ComposeView.addresses(context.bcc).map { EmailAddress(address: $0) },
            subject: context.subject,
            textBody: context.fulltekst,
            htmlBody: context.epostHTML,
            attachments: filer.isEmpty ? nil : filer
        )
        var headers: [String: String] = [:]
        if let reply = context.inReplyTo { headers["In-Reply-To"] = reply.description }
        if !context.references.isEmpty {
            headers["References"] = context.references.map(\.description).joined(separator: " ")
        }
        if context.viktig { headers.merge(Viktighet.felt) { a, _ in a } }
        if context.lesekvittering { headers[Lesekvittering.header] = "<\(account.email)>" }
        if !headers.isEmpty { email.additionalHeaders = headers }
        return email
    }

    /// Vanlig Send (ikke «Send og arkiver»): et «arkiver»-valg fra et forsøk som stoppet (manglende vedlegg,
    /// ugyldig adresse, bildevalg) skal ikke henge igjen og arkivere samtalen uten at du ba om det (gj-b12-03)
    private func vanligSend(at tid: Date? = nil) {
        context.archiveAfterSend = false
        send(at: tid)
    }

    private func send(at tid: Date? = nil, sjekket: Bool = false, vedlegg: [Attachment]? = nil) {
        // Sjekk adressene før e-posten går i utboksen (Tor 2.12.2026)
        // Navn uten @ stoppes med beskjed, som på iPhone – ellers ble de kastet stille (feiljakt 13.12.2026)
        let utenAdresse = [context.to, context.cc, context.bcc].flatMap {
            $0.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }
        }.filter { !$0.isEmpty && !$0.contains("@") }
        if let feil = (AdresseSjekk.ugyldige(ComposeView.addresses(context.to + "," + context.cc + "," + context.bcc)) + utenAdresse).first {
            ugyldigAdresse = feil
            Feillogg.logg("adresse", AdresseSjekk.forklaring(feil), detaljer: ["tjeneste": "Adressesjekk", "kode": "ADRESSE"])
            return
        }
        guard let account, let email = buildEmail(account) else { return }
        // Står det «vedlagt» uten vedlegg? Spør først (som på iPhone)
        if !sjekket, context.alleVedlegg.isEmpty,
           AttachmentHint.mentions(subject: context.subject, body: context.body, signature: context.insertedSignature) {
            mangler = (true, tid)
            return
        }
        // Bilder: spør om de skal krympes eller sendes i originalstørrelse (Tor 6.12.2026)
        // Selve krympingen skjer utenfor hovedtråden, så Send ikke henger med store bilder (feiljakt 6.12.2026)
        if vedlegg == nil, LimInnBilde.harBilder(context.alleVedlegg) {
            guard !vurdererBilder else { return }
            vurdererBilder = true
            let alle = context.alleVedlegg
            Task {
                let valg = await LimInnBilde.valgIBakgrunnen(alle, tid: tid)
                vurdererBilder = false
                guard !borte else { return }   // lukket underveis: kladden er tatt vare på, ingenting sendes
                if let valg { bildeValg = valg } else { send(at: tid, sjekket: true, vedlegg: alle) }
            }
            return
        }
        let valgt: Email? = vedlegg == nil ? email : buildEmail(account, vedlegg: vedlegg)
        guard !sendt, let ferdig = valgt else { return }
        sendt = true
        mail.queueSend(ferdig, from: account.id, context: context, at: tid)
        finish()
    }

    @ToolbarContentBuilder
    private var verktøy: some ToolbarContent {
        ToolbarItem(placement: .navigation) {
            Button { close() } label: { Label("Lukk", systemImage: "xmark") }
                .keyboardShortcut("w")
                .help("Lukk og lagre kladden (⌘W)")
        }
        ToolbarItem(placement: .navigation) { forkastKnapp }
        // Send senere: serveren sender til valgt tid, også når Macen er av (som på iPhone)
        ToolbarItem(placement: .primaryAction) { sendSenereMeny }
        ToolbarItem(placement: .primaryAction) { formatValg }
        ToolbarItem(placement: .primaryAction) { emojiKnapp }
        ToolbarItem(placement: .primaryAction) { vedleggKnapp }
        ToolbarSpacer(.fixed)
        if context.replyItem != nil {
            ToolbarItem(placement: .primaryAction) { sendOgArkiverKnapp }
        }
        ToolbarItem(placement: .primaryAction) { sendKnapp }
    }

    /// Svar inne i e-posten, under samtalen, som i Gmail (Tor 3.12.2026): knappene står i en linje øverst i svaret
    private var inlineLinje: some View {
        HStack(spacing: 10) {
            Button { close() } label: { Label("Lukk", systemImage: "xmark") }
                .labelStyle(.iconOnly)
                .help("Lukk svaret og lagre kladden")
            forkastKnapp.labelStyle(.iconOnly)
            Text(context.subject.isEmpty ? "Svar" : context.subject)
                .font(.headline)
            Spacer()
            Button { popUt() } label: { Label("Åpne i eget vindu", systemImage: "arrow.up.forward.square") }
                .labelStyle(.iconOnly)
                .help("Åpne svaret i eget vindu")
            sendSenereMeny.labelStyle(.iconOnly).fixedSize()
            formatValg.labelStyle(.iconOnly)
            emojiKnapp.labelStyle(.iconOnly)
            vedleggKnapp.labelStyle(.iconOnly)
            if context.replyItem != nil { sendOgArkiverKnapp }
            sendKnapp
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    /// Menyen «Sending» (Tor 12.12.2026, som arket på iPhone): påminnelsen øverst, så viktig og lesekvittering, så sendetidene
    private var sendSenereMeny: some View {
        Menu {
            // Påminn meg hvis ingen svarer (Tor 2.12.2026). Velges før du sender.
            Section("Påminn meg hvis ingen svarer") {
                ForEach(OppfolgingStore.choices(), id: \.date) { valg in
                    Toggle(valg.title, isOn: Binding(
                        get: { context.followUp.map { Calendar.current.isDate($0, inSameDayAs: valg.date) } ?? false },
                        set: { context.followUp = $0 ? valg.date : nil }))
                }
            }
            // Viktig: rødt «!» hos mottakeren (Tor 6.12.2026)
            Section {
                Toggle("Merk som viktig (!)", isOn: $context.viktig)
                Toggle("Be om lesekvittering", isOn: $context.lesekvittering)
            }
            Section("Send senere") {
                ForEach(SendLater.choices(), id: \.date) { valg in
                    Button { vanligSend(at: valg.date) } label: { Label(valg.title, systemImage: valg.icon) }
                }
                Button("Velg tidspunkt") { velgTidspunkt = true }
            }
            if context.replyItem != nil {
                Section {
                    Button("Send og arkiver") {
                        context.archiveAfterSend = true
                        send()
                    }
                }
            }
        } label: {
            Label("Sending", systemImage: context.viktig ? "exclamationmark.circle" : (context.followUp != nil ? "bell.badge" : "clock"))
        }
        .disabled(!canSend)
        .help(sendingHjelp)
    }

    /// Hjelpeteksten på «Sending»-knappen: sier hva som er valgt, så påminnelsen synes uten å åpne menyen
    private var sendingHjelp: String {
        var deler = ["Påminn meg hvis ingen svarer, merk som viktig og send senere"]
        if let dato = context.followUp {
            deler.append("Påminner \(dato.formatted(.dateTime.weekday(.abbreviated).day().month(.defaultDigits))) hvis ingen svarer")
        }
        if context.viktig { deler.append("Merket som viktig") }
        return deler.joined(separator: " – ")
    }

    private var formatValg: some View {
        Toggle(isOn: Binding(get: { context.richText }, set: {
            context.richText = $0
            if !$0 { context.richHTML = nil; context.innlimteBilder = [] }
        })) {
            Label("Formatering", systemImage: "textformat")
        }
        .toggleStyle(.button)
        .help("Formatering: fet, kursiv og understreket (⌘B, ⌘I, ⌘U). Av = ren tekst.")
    }

    /// Emoji-knapp (Tor 16.12.2026): åpner Apples egen emoji-velger der markøren står, som Rediger › Emoji og symboler (⌃⌘Mellomrom)
    private var emojiKnapp: some View {
        Button { NSApp.orderFrontCharacterPalette(nil) } label: { Label("Emoji", systemImage: "face.smiling") }
            .help("Emoji (⌃⌘Mellomrom)")
    }

    private var vedleggKnapp: some View {
        Button { velgerFiler = true } label: { Label("Legg ved", systemImage: "paperclip") }
            .keyboardShortcut("a", modifiers: [.command, .shift])
            .help("Legg ved filer (⇧⌘A) – eller dra dem inn i vinduet")
    }

    /// Send og arkiver som egen, stor knapp ved siden av Send når du svarer (Tor 3.12.2026)
    private var sendOgArkiverKnapp: some View {
        Button {
            context.archiveAfterSend = true
            send()
        } label: {
            Label("Send og arkiver", systemImage: "archivebox.fill")   // sjekk-ok: Mac-verktøylinja, alltid tittel og symbol
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.archive)
        .keyboardShortcut(.return, modifiers: [.command, .option])
        .disabled(!canSend)
        .help("Send og arkiver e-posten du svarer på (⌥⌘↩)")
    }

    private var sendKnapp: some View {
        // Send helt til høyre, tydelig og i appens farge (Tor 2.12.2026)
        Button { vanligSend() } label: {
            Label("Send", systemImage: "paperplane.fill")   // sjekk-ok: Mac-verktøylinja, alltid tittel og symbol
                .labelStyle(.titleAndIcon)
                .padding(.horizontal, 6)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.accent)
        .keyboardShortcut(.return, modifiers: [.command, .shift])
        .disabled(!canSend)
        .help("Send (⇧⌘↩)")
    }

    /// Lukk lagrer kladden uten å spørre «Vil du lagre kladden?»; boblen i hovedvinduet sier «Kladd lagret»
    /// med «Forkast» (designgjennomgang og Tor 20.12.2026, som på iPhone).
    private func close() {
        if hasContent, let account, let email = buildEmail(account) {
            keepLocal = true
            mail.kladdLukket(context, email: email, accountID: account.id, gjenapne: gjenapne())
        } else if hasContent {
            // Ingen konto kan brukes (pauset eller fjernet): kladden blir liggende på Macen i stedet for å slettes,
            // som på iPhone (gk-brev-2-20, fe-brev-13)
            keepLocal = true
            LocalDrafts.save(LocalDraft(context))
        }
        finish()
    }

    /// Søppelbøtta: vinduet lukkes, og hovedvinduet viser «Kladd forkastet · Angre».
    private func forkast() {
        let kopi = context
        let harNoe = hasContent || kopi.serverDraft != nil
        finish()
        if harNoe { mail.kladdForkastet(kopi, gjenapne: gjenapne()) }
    }

    /// Angre åpner kladden igjen i et eget skrivevindu
    private func gjenapne() -> @MainActor (ComposeContext) -> Void {
        let state = state, openWindow = openWindow
        return { kopi in
            let id = UUID()
            state.composeContexts[id] = kopi
            openWindow(id: "compose", value: id)
        }
    }

    private var forkastKnapp: some View {
        Button { forkast() } label: { Label("Forkast", systemImage: "trash") }
            .help("Forkast kladden (kan angres)")
    }

    /// Flytter svaret fra hovedvinduet til eget skrivevindu, med det du har skrevet
    private func popUt() {
        ferdig = true
        state.composeContexts[windowID] = context
        if state.inlineSvar?.id == windowID { state.inlineSvar = nil }
        openWindow(id: "compose", value: windowID)
    }

    private func finish() {
        ferdig = true
        // Sendt, slettet eller lagret: kladden på Macen trengs ikke lenger (lagret kladd ligger i køen til den er på serveren)
        if !keepLocal { LocalDrafts.remove(context.draftKey) }
        // Lukk vinduet først. Før ble innholdet fjernet først, og da sto et tomt vindu igjen (Tor 2.12.2026).
        if inline {
            if state.inlineSvar?.id == windowID {
                withAnimation(.snappy) { state.inlineSvar = nil }
            }
        } else {
            dismissWindow(id: "compose", value: windowID)
        }
        let id = windowID
        let state = state
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            state.composeContexts[id] = nil
        }
    }

    /// Vedleggene: én linje som foldes ut til en liste, som på iPhone (Tor 15.12.2026, skisse A)
    private var vedleggsliste: some View {
        VedleggListe(vedlegg: $context.attachments, åpen: $vedleggÅpen, vis: { apneVedlegg($0) },
                     førFjern: { visVedlegg = nil })
            .onChange(of: context.attachments.count) { før, nå in
                if nå > før { vedleggÅpen = true }
            }
            .quickLookPreview($visVedlegg, in: alleVedleggURL)
    }

    /// Skriver vedleggene til midlertidige filer (utenfor hovedtråden, gk-brev-32) og åpner det valgte i
    /// Hurtigvisning, der piltastene og pilene blar videre.
    private func apneVedlegg(_ index: Int) {
        guard context.attachments.indices.contains(index) else { return }
        let rot = FileManager.default.temporaryDirectory
            .appendingPathComponent("brev-skriv-vedlegg-\(windowID)", isDirectory: true)
        let filer = context.attachments
        vedleggÅpning += 1
        let denne = vedleggÅpning
        Task {
            let (urler, valgt) = await VedleggRad.skrivTilDisk(filer, rot: rot, valgt: index)
            guard denne == vedleggÅpning, let valgt else { return }
            alleVedleggURL = urler
            visVedlegg = valgt
        }
    }

    /// Filene leses utenfor hovedtråden, som på iPhone (feiljakt b09-04)
    private func leggVed(_ urls: [URL]) {
        lagerVedlegg += 1
        Task {
            defer { lagerVedlegg -= 1 }
            let (nye, feilet): ([Attachment], [String]) = await Task.detached(priority: .userInitiated) {
                var filer: [Attachment] = []
                var feil: [String] = []
                for url in urls {
                    let tilgang = url.startAccessingSecurityScopedResource()
                    defer { if tilgang { url.stopAccessingSecurityScopedResource() } }
                    guard let data = try? Data(contentsOf: url) else { feil.append(url.lastPathComponent); continue }
                    let type = UTType(filenameExtension: url.pathExtension)
                    filer.append(Attachment(filename: url.lastPathComponent,
                                            mimeType: type?.preferredMIMEType ?? "application/octet-stream",
                                            data: data))
                }
                return (filer, feil)
            }.value
            context.attachments.append(contentsOf: nye)
            // En fil som ikke kunne leses (mappe, ingen tilgang): beskjed i banneret, ikke stille (gk-brev-4-01)
            if !feilet.isEmpty {
                mail.meldFeil((feilet.count == 1 ? "Fikk ikke lagt ved \(feilet[0])" : "Fikk ikke lagt ved \(feilet.joined(separator: ", "))")
                    + ". Er det en mappe, eller mangler Brev tilgang til den?")
            }
        }
    }
}

/// Adresser skrevet med komma, semikolon eller mellomrom
enum ComposeView {
    static func addresses(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " || $0 == "\n" })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) }
            .filter { $0.contains("@") }
    }
}


private extension View {
    /// Tab velger det øverste forslaget fra kontaktene, som i Mail (Tor 3.12.2026).
    /// Uten forslag gjør Tab det du har skrevet til en blå boble, akkurat som Retur (Tor 16.12.2026).
    /// I tomt felt går Tab videre til neste felt som vanlig.
    func tabVelgerForslag(_ tekst: Binding<String>, forslag: @escaping (String) -> [ContactDirectory.Contact],
                          valgt: @escaping (ContactDirectory.Contact) -> Void = { _ in }) -> some View {
        onKeyPress(.tab) {
            if let første = forslag(tekst.wrappedValue).first {
                tekst.wrappedValue = ContactDirectory.complete(tekst.wrappedValue, with: første)
                valgt(første)
                return .handled
            }
            return MottakerFelt<EmptyView>.tabLagerBoble(tekst) ? .handled : .ignored
        }
    }
}
