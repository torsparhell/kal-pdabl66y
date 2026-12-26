import SwiftUI
import Felles
import SwiftMail
import PhotosUI
import UniformTypeIdentifiers

struct ComposeView: View {
    @Environment(\.dynamicTypeSize) private var tekststorrelse
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var tasks: TaskStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var fase

    @State private var context: ComposeContext
    @State private var showCc = false
    /// Satt når e-posten er lagt i utboksen: Send kan ikke trykkes igjen mens vinduet lukkes (gjennomgangen 7.12.2026)
    @State private var sendt = false
    /// Kladdesynken mens du skriver (Tor 21.12.2026)
    @State private var sisteLiveKladd: Date?
    @State private var lagrerLiveKladd = false
    /// Vedlegg som lages eller hentes i bakgrunnen (skann, bilder, filer, vedleggene i det du videresender): Send venter, ellers gikk e-posten uten (kontroll 22.12.2026)
    @State private var lagerVedlegg = 0
    /// «Lagre kladd» er trykket: kladden på telefonen skal ikke slettes når vinduet lukkes
    @State private var keepLocal = false
    /// Lukket med en knapp (sendt, avbrutt, lagret, minimert). Ellers er vinduet dratt ned: da minimeres det.
    @State private var lukketMedKnapp = false
    @FocusState private var focus: Field?
    /// Teksten har fokus (UITextView, ikke FocusState)
    @State private var bodyFocused = false

    private enum Field { case to, cc, bcc, subject, body }
    @ObservedObject private var directory = ContactDirectory.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Toppen (Til/Kopi/Fra/Emne) foldes sammen når du skriver i teksten, så du ser mer tekst
    @State private var headerOpen = false
    /// Toppen er foldet sammen fordi du rullet i teksten eller trykket på emnet (også uten tastatur)
    @State private var scrolledAway = false
    @State private var pickingPhotos = false
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var pickingFiles = false
    /// «Skann dokument» og «Ta bilde» i Legg ved-menyen (Tor 12.12.2026)
    @State private var skanner = false
    @State private var tarBilde = false
    @State private var history: [(name: String, address: String)] = []
    /// Bryteren for gjøremålet er satt (ikke sett den på igjen hvis du slo den av)
    @State private var askedTask = false
    /// «Send senere» → «Velg tidspunkt …»
    @State private var pickingSendTime = false
    @State private var visSendSenere = false
    @State private var velgTidEtterpaa = false
    @State private var chosenSendTime = SendLater.defaultCustom()
    /// Advarselen om manglende vedlegg (med tidspunktet hvis det var Send senere)
    @State private var missingAttachmentFor: PendingSendChoice?
    /// «Krymp bildene?» før sending (Tor 6.12.2026)
    @State private var bildeValg: LimInnBilde.Valg?
    /// Bildene vurderes i bakgrunnen etter trykk på Send; hindrer at et nytt trykk starter det på nytt
    @State private var vurdererBilder = false
    /// Vinduet er borte (dratt ned/minimert). Bildevurderingen som pågikk, sender da ikke – ellers ble e-posten
    /// både sendt og liggende som minimert kladd (feiljakt gk-brev-27)
    @State private var borte = false
    /// Teller innlimte bilder (haptikk)
    @State private var pastedImage = 0
    /// Ugyldig mottakeradresse funnet før sending (Tor 2.12.2026)
    @State private var ugyldigAdresse: String?
    /// Kontakten du endrer navn på fra forslagene (Tor 5.12.2026)
    @State private var endrerNavn: EmailAddress?
    /// Vedlegget som vises i forhåndsvisning, og alle vedleggene det kan blas mellom (Tor 8.12.2026)
    @State private var visVedlegg: URL?
    @State private var alleVedleggURL: [URL] = []
    /// Teller trykk på vedlegg, så bare det siste åpnes når filene skrives i bakgrunnen
    @State private var vedleggÅpning = 0
    /// Vedleggslista er foldet ut (Tor 15.12.2026)
    @State private var vedleggÅpen = true
    struct PendingSendChoice: Identifiable { let id = UUID(); let date: Date? }

    init(context: ComposeContext) {
        _context = State(initialValue: context)
        _showCc = State(initialValue: !context.cc.isEmpty || !context.bcc.isEmpty)
    }

    private var account: Account? {
        context.accountID.flatMap { accounts.account($0) } ?? accounts.active.first
    }

    private var canSend: Bool {
        lagerVedlegg == 0 && !manglerOriginalen && account != nil && !Self.addresses(context.to + "," + context.cc + "," + context.bcc).isEmpty
    }

    @State private var henterOriginalen = false
    @State private var originalenFeilet = false
    /// Videresending der teksten og vedleggene ikke er hentet: kan aldri sendes (kontroll 22.12.2026, slutt-sending-8)
    private var manglerOriginalen: Bool { context.forwardSource != nil && !context.forwardAttachmentsLoaded }

    /// Henter e-posten som videresendes: teksten under hodet og vedleggene
    private func hentOriginalen(stille: Bool = false) async {
        guard let source = context.forwardSource, manglerOriginalen, !henterOriginalen else { return }
        henterOriginalen = true
        defer { henterOriginalen = false }
        let hentet = stille ? try? await mail.message(for: source)
            : await mail.hentForSkriving(source, feiltekst: "Fikk ikke hentet e-posten du videresender, så den kan ikke sendes ennå")
        guard let message = hentet, manglerOriginalen else {
            originalenFeilet = !Task.isCancelled
            return
        }
        context.forwardAttachmentsLoaded = true
        originalenFeilet = false
        if context.videresendtHTML == nil { context.settVideresendt(message) }
        // Teksten manglet også da du trykket Videresend: sett den inn under hodet
        if let gammel = context.videresendtTekst, gammel.hasSuffix("\n\n"),
           let r = context.body.range(of: gammel, options: .backwards), r.upperBound == context.body.endIndex {
            let ny = gammel + ComposeContext.bodyText(message)
            context.body.replaceSubrange(r, with: ny)
            context.videresendtTekst = ny
        }
        let files = ComposeContext.forwardAttachments(message)
        let have = Set(context.attachments.map(\.filename))
        context.attachments += files.filter { !have.contains($0.filename) }
    }

    /// Under toppen når e-posten du videresender ikke er hentet
    private var originalenLinje: some View {
        HStack(spacing: 12) {
            Label("E-posten du videresender er ikke hentet, så den kan ikke sendes ennå", systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if henterOriginalen {
                ProgressView()
            } else {
                Button { Task { await hentOriginalen() } } label: { Label("Prøv igjen", systemImage: "arrow.clockwise") }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
        }
        .padding(.horizontal, 16)
    }

    /// Noe er skrevet (utover signaturen)
    private var hasContent: Bool {
        let body = context.body.replacingOccurrences(of: context.insertedSignature ?? "", with: "")
        return !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !context.subject.isEmpty || !context.to.isEmpty
    }

    var body: some View {
        bodyKjerne
    }

    // body er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyKjerne: some View {
        NavigationStack {
            bodyDel1
        }
    }

    private var bodyDel1: some View {
        bodyDel1Lag5
    }

    // bodyDel1 er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyDel1Kjerne: some View {
        VStack(spacing: 0) {
            bodyDel1Del1
        }
        // Blir det trangt, går det som ikke får plass ned bak tastaturet – ikke opp bak tittelen (etter-brev-04)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    @ViewBuilder private var bodyDel1Del1: some View {
        // Mens du skriver i teksten foldes Til/Kopi/Fra/Emne sammen til én linje (Tor 30.11.2026)
        let collapsed = !headerOpen && (bodyFocused || scrolledAway)
        if collapsed {
            collapsedHeader
        } else {
            field("Til") {
                adressefelt($context.to, .to)
                if !showCc {
                    // Kopi og blindkopi kommer fram, og du skriver rett i Kopi (Tor 1.12.2026)
                    Button("Kopi/Bcc") {
                        showCc = true
                        Task { @MainActor in focus = .cc }
                    }
                    .font(.footnote)
                    .frame(minHeight: 30)
                }
                // Åpnet du toppen fra den sammenfoldede linja, kan du folde den sammen igjen her
                // og skrive videre (Tor 5.12.2026: kom seg ikke tilbake til teksten)
                if headerOpen {
                    Button { foldSammenOgSkriv() } label: {
                        Image(systemName: "chevron.up")
                            .font(.footnote)
                            .foregroundStyle(.tertiary)
                            .frame(width: 44, height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Skjul mottakere og emne")
                }
            }
        }
        // Feltene står alltid på samme plass i visningen. Flyttes et felt mens du skriver i det,
        // mister det fokus, tastaturet lukkes og appen kan henge seg opp (krasj 01.12.2026).
        let toHits = !collapsed && focus == .to ? suggestions(for: context.to) : []
        let ccHits = !collapsed && focus == .cc ? suggestions(for: context.cc) : []
        let bccHits = !collapsed && focus == .bcc ? suggestions(for: context.bcc) : []
        if !toHits.isEmpty {
            suggestionList(toHits) { context.to = $0 }
        } else {
            if !collapsed && showCc { ccField }
            if !ccHits.isEmpty {
                suggestionList(ccHits) { context.cc = $0 }
            } else {
            if !collapsed && showCc { bccField }
            if !bccHits.isEmpty {
                suggestionList(bccHits) { context.bcc = $0 }
            } else {
            if !collapsed {
                if accounts.active.count > 1 {
                    field("Fra") {
                        // Lav linje: bare adressen, som i Spark (Tor 1.12.2026)
                        Menu {
                            ForEach(accounts.active) { acc in
                                Button { context.accountID = acc.id } label: {
                                    if acc.id == account?.id { Label(acc.email, systemImage: "checkmark") }
                                    else { Text(acc.email) }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Text(account?.email ?? "")
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)   // brytes, aldri «…» (etter-brev-04)
                                Image(systemName: "chevron.up.chevron.down").font(.caption2)
                            }
                            .foregroundStyle(Color.secondary)
                            .frame(minHeight: 30)
                        }
                        Spacer()
                    }
                }
                // Emnet står stort, uten etikett, som i Spark (Tor 1.12.2026)
                VStack(spacing: 0) {
                    TextField("Emne", text: $context.subject, axis: .vertical)
                        .font(.title3.weight(.semibold))
                        // Uten fast høyde klemte skrivefeltet emnet sammen til en tom stripe på den ytre skjermen (etter-brev-01)
                        .lineLimit(1...3)
                        .fixedSize(horizontal: false, vertical: true)
                        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                        .focused($focus, equals: .subject)
                        .submitLabel(.next)
                        // Loddrett felt brytes, og «Neste» blir et linjeskift: det tas bort og markøren går til teksten
                        // (uten mellomrom der markøren sto, se Emne.paaEnLinje)
                        .onChange(of: context.subject) { forrige, emne in
                            guard emne.contains(where: \.isNewline) else { return }
                            context.subject = Emne.paaEnLinje(emne, forrige: forrige)
                            focus = nil; bodyFocused = true
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 14)
                    Divider().padding(.leading, 16)
                }
                if let task = context.replyItem.flatMap({ tasks.replyTask(for: $0) }) {
                    taskRow(id: task.id, tittel: task.t)
                } else if let g = context.utkastGjoremal {
                    // Utkast bestilt fra et gjøremål: samme rad (fl-brev-03)
                    taskRow(id: g.id, tittel: g.tittel)
                }
            }
            if manglerOriginalen, originalenFeilet { originalenLinje }
            if !context.attachments.isEmpty { attachmentStrip }
            paminnelseLinje
            // Svar og videresending: markøren øverst, over sitatet (Tor 1.12.2026)
            bodyEditor
            }
            }
        }
    }

    private var bodyDel1Lag1: some View {
        bodyDel1Kjerne
        .background(Theme.background)
        .task {
            // Svar på e-post med et «Svar …»-gjøremål: huk det av når svaret er sendt, på som standard
            if let item = context.replyItem, context.completeTaskID == nil, !askedTask,
               let task = tasks.replyTask(for: item), task.isReplyTask {
                context.completeTaskID = task.id
            }
            askedTask = true
            // Utenfor hovedtråden, og én gang til bare når det kom nye folk eller kontakter (yt-brev-14)
            history = await mail.peopleHistoryIBakgrunnen()
            let kontakterFør = directory.stored.count
            await directory.refresh(accounts: accounts.active)
            // Alle du har sendt e-post til (Sendt-mappen på serveren), høyst én gang i døgnet (Tor 15.12.2026)
            let hentet = await mail.hentSendtMottakere()
            if hentet || directory.stored.count != kontakterFør { history = await mail.peopleHistoryIBakgrunnen() }
        }
        // Videresend: hent e-posten hvis den ikke var lastet ennå. Send er av til den er på plass. Feiler det, står «Prøv igjen» under
        // emnet, og Brev prøver selv hvert 15. sekund – før var Send grå til vinduet ble åpnet på nytt (feiljakt 23.12.2026)
        .task {
            var forste = true
            while manglerOriginalen, !Task.isCancelled {
                await hentOriginalen(stille: !forste)
                forste = false
                if manglerOriginalen { try? await Task.sleep(for: .seconds(15)) }
            }
        }
        .navigationTitle(context.subject.isEmpty ? "Ny e-post" : context.subject)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var bodyDel1Lag2: some View {
        bodyDel1Lag1
        .toolbar {
            // Trykk på emnet øverst: åpne eller fold sammen toppen (Tor 1.12.2026)
            ToolbarItem(placement: .principal) {
                Button { toggleHeader() } label: {
                    // Aldri ellipse (Tor 21.12.2026: «Nytt…»): hele emnet på inntil to linjer, ellers et kort
                    // ord – trykk viser hele emnet i toppen
                    ViewThatFits(in: .horizontal) {
                        Text(context.subject.isEmpty ? "Ny e-post" : context.subject)
                            .lineLimit(2)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(kortTittel).fixedSize()
                        Image(systemName: "envelope")
                    }
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityHint(!headerOpen && (bodyFocused || scrolledAway) ? "Viser mottakere og emne" : "Skjuler mottakere og emne")
            }
            // Send står først, så den aldri havner i «…» når det blir trangt
            // (innkommende samtale gjorde verktøylinjen lavere og skjøv Send ut, Tor 1.12.2026)
            ToolbarItem(placement: .topBarTrailing) {
                Button { vanligSend() } label: {
                    Image(systemName: "arrow.up.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canSend)
                .accessibilityLabel("Send")
            }
            // Lukk lagrer kladden uten å spørre («Kladd lagret · Forkast» i boblen), søppelbøtta forkaster
            // («Kladd forkastet · Angre») – som på Mac (Tor 20.12.2026; før «Avbryt» med Slett/Lagre kladd)
            ToolbarItem(placement: .cancellationAction) {
                Button { lukkOgLagre() } label: { Label("Lukk", systemImage: "xmark") }
                    .accessibilityLabel("Lukk og lagre kladden")
            }
            // Med tastaturet oppe står søppelbøtta i «…» i Til-linja: søylen var så kort at
            // Lukk + Forkast skjøv Send ut i «…» (Tor 21.12.2026: «Send-knappen er borte»)
            if !tastaturOppe {
                ToolbarItem(placement: .cancellationAction) {
                    Button { forkast() } label: { Label("Forkast", systemImage: "trash") }
                        .accessibilityLabel("Forkast kladden")
                }
            }
            // Med tastaturet oppe er søylen så kort (særlig med en Live Activity) at alt havnet i «…»,
            // også Send. Da står bare Send i søylen; de andre knappene flytter ned i linja «Til: …»
            // over teksten (Tor 4.12.2026: «Send-knappen må alltid være synlig, uansett»).
            if !tastaturOppe {
                // Send senere: egen klokkeknapp rett under Send, som i Spark (Tor 2.12.2026)
                ToolbarItem(placement: .topBarTrailing) {
                    sendLaterMenu
                }
                // Ved Send-knappen: legg ved og minimer (Tor 30.11.2026)
                ToolbarItemGroup(placement: .topBarTrailing) {
                    attachButtons
                }
            }
            // Med tastaturet oppe står Minimer i «…» i Til-linja (Tor 15.12.2026). Fra 21.12.2026 bare der:
            // i søylen skjøv den Send ut når søylen var kort («Send-knappen er borte»). Send har forrang.
        }
    }

    private var bodyDel1Lag3: some View {
        bodyDel1Lag2
        .onAppear {
            mail.skriverNa = true
            if !context.accountResolved {
                // Gmail-svar kan sendes fra tor@sparhell.no («Svar og send fra» på kontoen)
                context.accountID = accounts.sendingAccount(for: context.accountID)?.id
                context.accountResolved = true
            }
            if context.insertedSignature == nil { applySignature() }
            if context.sendStraks {
                // «Send nå» fra utkast-kortet: samme Send som knappen, så angre-boblen og sjekkene er de samme
                context.sendStraks = false
                // Etter at arket er vist (designsjekken stopper asyncAfter)
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(350))
                    // Vinduet ble lukket eller dratt ned i mellomtiden: utkastet er lagt til side igjen og skal
                    // ikke sendes bak ryggen på kortet «Utkast» (fe-brev-15)
                    guard !borte else { return }
                    vanligSend()
                }
            } else if context.to.isEmpty { focus = .to } else { bodyFocused = true }
        }
        .onChange(of: context.accountID) { _, _ in applySignature() }
        // Delt til Brev mens dette utkastet står åpent: legges inn her (Tor 11.12.2026)
        .onChange(of: mail.delTilUtkast?.id, initial: true) { _, id in
            guard id != nil, let delt = mail.delTilUtkast else { return }
            mail.delTilUtkast = nil
            context.attachments += delt.filer
            // Også når utkastet har bilder i teksten: BodyTextView setter teksten inn foran bildene (Tor 12.12.2026)
            let tekst = delt.tekst.replacingOccurrences(of: "\u{FFFC}", with: "")
            if !tekst.isEmpty { context.body = tekst + "\n\n" + context.body }
            pastedImage += 1
        }
        // Trykker du i teksten mens toppen er åpen, foldes den sammen igjen (Tor 5.12.2026)
        .onChange(of: bodyFocused) { _, new in
            if new && headerOpen {
                withAnimation(reduceMotion ? nil : .snappy) { headerOpen = false }
            }
        }
        .onChange(of: focus) { _, new in
            if new != nil { headerOpen = false; bodyFocused = false }
            if new != nil && new != .body { scrolledAway = false }   // du skriver i Til/Kopi/Emne
        }
        .animation(reduceMotion ? nil : .snappy, value: !headerOpen && (bodyFocused || scrolledAway))
        .photosPicker(isPresented: $pickingPhotos, selection: $photoItems, maxSelectionCount: 10, matching: .images)
        .onChange(of: photoItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await addPhotos(items) }
        }
        .fileImporter(isPresented: $pickingFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { addFiles(urls) }
        }
        // Apples dokumentskanner og kamera, over hele skjermen som i Mail (Tor 12.12.2026)
        .fullScreenCover(isPresented: $skanner) {
            DokumentSkanner { sider in
                skanner = false
                addScan(sider)
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(isPresented: $tarBilde) {
            KameraBilde { bilde in
                tarBilde = false
                if let bilde { addCameraPhoto(bilde) }
            }
            .ignoresSafeArea()
        }
        // Lagrer kladden på telefonen 1,5 sekunder etter at du sluttet å skrive
        .task(id: "\(context.to)|\(context.cc)|\(context.bcc)|\(context.subject)|\(context.body)|\(context.attachments.count)|\(context.accountID?.uuidString ?? "")") {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled, hasContent else { return }
            // I bakgrunnen, så store vedlegg ikke får skrivevinduet til å hakke (gj-b07-07)
            LocalDrafts.lagreIBakgrunnen(context) { ok in
                if !ok { mail.meldFeil("Kladden ble ikke lagret på telefonen. Er lagringsplassen full?") }
            }
        }
        // Kladden synkes til serveren mens du skriver, så Mac-en ser den med en gang (Tor 21.12.2026: «Kladd på
        // iPhone og Macos må synkes UMIDDELBART»): første gang så snart teksten har noe, så ca. 3 s etter at du
        // slutter å taste, og minst hvert 30. s mens du skriver uten pause. Store vedlegg (over 5 MB) venter
        // til kladden lagres for godt.
        .task(id: "live|\(context.to)|\(context.cc)|\(context.bcc)|\(context.subject)|\(context.body)|\(context.attachments.count)|\(context.accountID?.uuidString ?? "")") {
            await synkKladdLive()
        }
        .onAppear { borte = false }
        // Appbytte rett etter siste tastetrykk: kladden skrives med en gang, ikke først om 1,5 s. iOS kan fryse appen før
        // ventetiden er ute og senere rydde den bort – da manglet de siste ordene (kontroll 26.12.2026, tekst-2).
        // BrevApp venter på skrivingen når appen går i bakgrunnen (LocalDrafts.ventTilSkrevet).
        .onChange(of: fase) { _, ny in
            if ny != .active, hasContent, !sendt, !borte, !lukketMedKnapp { LocalDrafts.lagreIBakgrunnen(context) }
        }
    }

    /// Se `.task(id: "live|…")` over
    private func synkKladdLive() async {
        guard hasContent, !sendt, let account else { return }
        let vedStart = context.liveInnhold
        // Åpnet fra Kladd og ikke endret ennå: kladden på serveren røres ikke bare av å bli åpnet (fe-brev-03)
        if context.liveSignatur == nil, context.serverDraft != nil {
            context.liveSignatur = vedStart
            if context.apnetInnhold == nil { context.apnetInnhold = context.heltInnhold }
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
        guard !lagrerLiveKladd, !sendt, !borte, context.liveInnhold != context.liveSignatur else { return }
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
        if context.liveInnhold != innhold, !borte, !sendt { Task { await synkKladdLive() } }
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

    private var bodyDel1Lag4: some View {
        bodyDel1Lag3
        .onDisappear {
            mail.skriverNa = false
            borte = true
            mail.glemProv(eier: context.id)
            // Dratt ned fra toppen: minimeres, som med Minimer-knappen (Tor 4.12.2026)
            if !lukketMedKnapp && hasContent {
                // Åpnet fra Kladd eller «Fra Claude» og ikke endret: det ligger der fra før, ingen ny knapp (Tor 22.12.2026)
                if !LagtTilSide.trengerKnapp(context) {
                    LocalDrafts.remove(context.draftKey)
                    return
                }
                // Kontrollsummen av vedleggene og skrivingen går utenfor hovedtråden (yt-brev-10)
                LocalDrafts.lagreIBakgrunnen(context, minimert: true)
                mail.minimize(context)
                return
            }
            // Sendt, slettet eller lukket: kladden på telefonen trengs ikke lenger
            if !keepLocal { LocalDrafts.remove(context.draftKey) }
        }
        // Feilbanner øverst i stedet for popupen «Feil i adressen» (designgjennomgang 20.12.2026)
        .overlay(alignment: .top) {
            if let feil = ugyldigAdresse {
                let riktig = AdresseSjekk.forslag(feil)
                Feilbanner(tjeneste: "Adressesjekk", kode: "ADRESSE",
                           melding: AdresseSjekk.forklaring(feil) + " E-posten er ikke sendt.",
                           knapp: riktig.map { "Bruk \($0)" } ?? "Rett adressen",
                           handling: {
                               if let riktig { rettAdresse(feil, til: riktig) } else { focus = .to }
                               withAnimation { ugyldigAdresse = nil }
                           },
                           lukk: { withAnimation { ugyldigAdresse = nil } })
            }
        }
        .animation(.easeOut(duration: 0.25), value: ugyldigAdresse)
        .sensoryFeedback(.success, trigger: pastedImage)
        .confirmationDialog("Bildestørrelse", isPresented: Binding(get: { bildeValg != nil },
                                                                   set: { if !$0 { bildeValg = nil } }),
                            titleVisibility: .hidden, presenting: bildeValg) { valg in
            Button("Krymp bildene og \(valg.tid == nil ? "send" : "planlegg") (\(LimInnBilde.Valg.mb(valg.ny)))") {
                send(at: valg.tid, checked: true, vedlegg: valg.krympet)
            }
            Button("\(valg.tid == nil ? "Send" : "Planlegg") i full størrelse (\(LimInnBilde.Valg.mb(valg.original)))") {
                send(at: valg.tid, checked: true, vedlegg: context.alleVedlegg)
            }
            Button("Avbryt", role: .cancel) {}
        }
        .confirmationDialog("Ingen vedlegg", isPresented: Binding(get: { missingAttachmentFor != nil },
                                                                     set: { if !$0 { missingAttachmentFor = nil } }),
                            titleVisibility: .visible, presenting: missingAttachmentFor) { choice in
            Button("Legg ved bilder") { pickingPhotos = true }
            Button("Legg ved filer") { pickingFiles = true }
            if KameraVedlegg.kanSkanne { Button("Skann dokument") { skanner = true } }
            if KameraVedlegg.kanTaBilde { Button("Ta bilde") { tarBilde = true } }
            Button(choice.date == nil ? "Send uten vedlegg" : "Planlegg uten vedlegg") { send(at: choice.date, checked: true) }
            Button("Avbryt", role: .cancel) {}
        } message: { _ in
            Text("Du skriver at noe er vedlagt, men e-posten har ingen vedlegg.")
        }
        // Arket «Sending» henger på skjermen, ikke på klokkeknappen: linja med valgt påminnelse åpner det også
        .sheet(isPresented: $visSendSenere, onDismiss: {
            if velgTidEtterpaa { velgTidEtterpaa = false; pickingSendTime = true }
        }) { sendSenereArk }
    }

    private var bodyDel1Lag5: some View {
        bodyDel1Lag4
        .sheet(isPresented: $pickingSendTime) {
            NavigationStack {
                Form {
                    DatePicker("Send", selection: $chosenSendTime, in: Date().addingTimeInterval(60)...,
                               displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.graphical)
                }
                .navigationTitle("Send senere")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { pickingSendTime = false } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Planlegg") {
                            pickingSendTime = false
                            vanligSend(at: chosenSendTime)
                        }
                    }
                }
            }
            .presentationDetents([.large])
        }
        // Endre navn fra forslagene (Tor 5.12.2026). Her, ikke på lista, for lista forsvinner når feltet mister fokus.
        .sheet(item: $endrerNavn) { a in
            EndreNavnArk(adresse: a.address, navnNå: a.name)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        // Mens bildene vurderes etter Send, kan vinduet ikke dras ned (gk-brev-27)
        .interactiveDismissDisabled(vurdererBilder)
    }



    private var ccField: some View {
        field("Kopi") { adressefelt($context.cc, .cc) }
    }

    /// Adressene som bobler; trykk i linja setter markøren bakerst (Tor 4.12.2026)
    private func adressefelt(_ tekst: Binding<String>, _ felt: Field) -> some View {
        MottakerFelt(tekst: tekst, aktiv: focus == felt, fokuser: { focus = felt }, flyttTil: flyttMål(fra: felt)) { utkast in
            TextField("", text: utkast)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($focus, equals: felt)
                .submitLabel(.next)
                .onSubmit {
                    tekst.wrappedValue = MottakerFelt<EmptyView>.normalisert(tekst.wrappedValue, ferdigstill: true)
                    focus = felt
                }
                // Tab på tastatur gjør adressen til en boble som Retur (Tor 16.12.2026)
                .onKeyPress(.tab) { MottakerFelt<EmptyView>.tabLagerBoble(tekst) ? .handled : .ignored }
        }
    }

    /// De andre adressefeltene en boble kan flyttes til; Kopi og Bcc vises hvis de var skjult (Tor 15.12.2026)
    private func flyttMål(fra felt: Field) -> [MottakerMål] {
        let alle: [(Field, String, Binding<String>)] = [(.to, "Til", $context.to), (.cc, "Kopi", $context.cc), (.bcc, "Bcc", $context.bcc)]
        return alle.filter { $0.0 != felt }.map { mål, navn, b in
            MottakerMål(navn: navn) { bit in
                b.wrappedValue = MottakerFelt<EmptyView>.leggTil(bit, i: b.wrappedValue)
                if mål != .to { showCc = true }
            }
        }
    }

    private var bccField: some View {
        field("Bcc") { adressefelt($context.bcc, .bcc) }
    }

    /// Emnet øverst: åpne toppen, eller fold den sammen og skriv videre i teksten
    private func toggleHeader() {
        withAnimation(reduceMotion ? nil : .snappy) {
            if !headerOpen && (bodyFocused || scrolledAway) {
                aapneToppen()
            } else {
                headerOpen = false
                scrolledAway = true
                if focus != nil || bodyFocused { focus = nil; bodyFocused = true }
            }
        }
    }

    /// Viser hele toppen. Tastaturet legges ned, ellers fikk teksten ingen plass igjen og du kom
    /// deg ikke tilbake til den (Tor 5.12.2026). Trykk i teksten eller på ⌃ folder sammen igjen.
    private func aapneToppen() {
        scrolledAway = true
        headerOpen = true
        if bodyFocused { bodyFocused = false }
    }

    /// Folder sammen toppen og setter markøren tilbake i teksten
    private func foldSammenOgSkriv() {
        withAnimation(reduceMotion ? nil : .snappy) {
            headerOpen = false
            scrolledAway = true
            focus = nil
            bodyFocused = true
        }
    }

    /// Lukk: kladden lagres uten å spørre, og boblen i innboksen sier «Kladd lagret» med «Forkast» (Tor 20.12.2026)
    private func lukkOgLagre() {
        if hasContent, let account, let email = buildEmail(account) {
            keepLocal = true
            mail.kladdLukket(context, email: email, accountID: account.id) { [mail] k in mail.reopenCompose = k }
        } else if hasContent {
            // Ingen aktiv konto (alle pauset): kladden blir liggende på telefonen i stedet for å slettes (gk-brev-2-20)
            keepLocal = true
            LocalDrafts.save(LocalDraft(context))
        }
        lukk()
    }

    /// Søppelbøtta: «Kladd forkastet · Angre» i innboksen; Angre åpner skrivevinduet igjen
    private func forkast() {
        let kopi = context
        let harNoe = hasContent || kopi.serverDraft != nil
        lukk()
        if harNoe { mail.kladdForkastet(kopi) { [mail] k in mail.reopenCompose = k } }
    }

    /// Lukker vinduet med en knapp (ikke dratt ned)
    private func lukk() {
        lukketMedKnapp = true
        dismiss()
    }

    /// Legger utkastet til side (vises som knapp i søylen) så du kan lese andre e-poster
    private func minimize() {
        LocalDrafts.lagreIBakgrunnen(context, minimert: true)   // utenfor hovedtråden (yt-brev-10)
        keepLocal = true
        mail.minimize(context)
        lukk()
    }

    /// Én linje i stedet for Til/Kopi/Fra/Emne mens du skriver; trykk for å se alt igjen
    private var collapsedHeader: some View {
        HStack(spacing: 0) {
            collapsedHeaderButton
            // Tastaturet oppe: knappene som ellers står i søylen, står her (Tor 4.12.2026)
            if tastaturOppe {
                Menu {
                    leggVedValg
                } label: {
                    Image(systemName: "paperclip").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Legg ved")
                sendLaterMenu
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
                Menu {
                    Button {
                        context.richText.toggle()
                        if !context.richText { context.richHTML = nil }
                    } label: {
                        Label(context.richText ? "Ren tekst" : "Formatering",
                              systemImage: context.richText ? "textformat.alt" : "textformat")
                    }
                    Button { minimize() } label: {
                        Label("Minimer", systemImage: "arrow.down.right.and.arrow.up.left")
                    }
                    Button(role: .destructive) { forkast() } label: {
                        Label("Forkast kladden", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").frame(width: 44, height: 44)
                }
                .accessibilityLabel("Flere valg")
                .padding(.trailing, 8)
            }
        }
    }

    /// Tastaturet er oppe (teksten eller et av feltene har fokus)
    private var tastaturOppe: Bool { bodyFocused || focus != nil }

    private var collapsedHeaderButton: some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { aapneToppen() }
        } label: {
            HStack(spacing: 6) {
                // Aldri ellipse (Tor 21.12.2026: «leder@oslo.lokmann.…»): hele adressen, ellers navnet foran @
                let første = Self.addresses(context.to).first
                ViewThatFits(in: .horizontal) {
                    Text(første.map { "Til: \($0)" } ?? "Til: –").fixedSize()
                    Text(første.map { "Til: \(Self.kortAdresse($0))" } ?? "Til: –").fixedSize()
                    if let navn = mottakerNavn(første) {
                        Text("Til: \(navn)").fixedSize()
                        Text("Til: \(Self.fornavn(navn))").fixedSize()
                    }
                    Text("Til").fixedSize()
                }
                .foregroundStyle(.secondary)
                let everyone = Self.addresses(context.to + "," + context.cc + "," + context.bcc).count
                if everyone > 1 {
                    Text("+\(everyone - 1)").foregroundStyle(.secondary)
                }
                if !context.attachments.isEmpty {
                    Label("\(context.attachments.count)", systemImage: "paperclip")
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.footnote).foregroundStyle(.tertiary)
            }
            .font(.subheadline)
            .padding(.leading, 16)
            .padding(.trailing, tastaturOppe ? 4 : 16)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            // Så mottakeren får plass ved siden av «+2» med største skrift (25.12.2026)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Vis mottakere og emne")
    }

    /// «Nordmann, Kari» og «Kari Nordmann» → «Kari»
    private static func fornavn(_ navn: String) -> String {
        let del = navn.split(separator: ",").count == 2 ? navn.split(separator: ",")[1] : navn[...]
        return del.split(separator: " ").first.map(String.init) ?? navn
    }

    /// Navnet Brev kjenner for adressen, ellers navnet i e-posten det svares på; nil når det bare er adressen
    private func mottakerNavn(_ adresse: String?) -> String? {
        guard let adresse else { return nil }
        let ren = adresse.split(separator: "<").last.map(String.init)?
            .trimmingCharacters(in: CharacterSet(charactersIn: "> ")) ?? adresse
        let navn = NameBook.display(EmailAddress(name: context.navn[ren.lowercased()], address: ren))
        return navn.contains("@") || navn.isEmpty || navn == ren ? nil : navn
    }

    // MARK: Vedlegg

    /// Vedleggene: én linje som foldes ut til en liste (Tor 15.12.2026, skisse A – sidelengs rulling var klønete)
    private var attachmentStrip: some View {
        // Mens du skriver og toppen er foldet sammen, viser linja «Til: … 📎 N» vedleggene – da tar
        // vedleggslinja ingen plass, så teksten får mer rom (Tor 16.12.2026). Den kommer tilbake når
        // du åpner toppen, legger ned tastaturet eller legger ved noe nytt.
        let skjult = bodyFocused && !headerOpen && !vedleggÅpen
        return VStack(spacing: 0) {
            if !skjult {
                VedleggListe(vedlegg: $context.attachments, åpen: $vedleggÅpen, vis: { apneVedlegg($0) },
                             førFjern: { visVedlegg = nil })
            }
        }
            // Lista foldes sammen når du begynner å skrive, og åpnes når noe nytt legges ved
            .onChange(of: bodyFocused) { _, skriver in
                if skriver, vedleggÅpen { withAnimation(reduceMotion ? nil : .snappy) { vedleggÅpen = false } }
            }
            // Også når du skriver videre etter at noe ble lagt ved midt i skrivingen (Tor 16.12.2026)
            .onChange(of: context.body) { _, _ in
                if bodyFocused, vedleggÅpen { withAnimation(reduceMotion ? nil : .snappy) { vedleggÅpen = false } }
            }
            .onChange(of: context.attachments.count) { før, nå in
                if nå > før { vedleggÅpen = true }
            }
            .vedleggsvisning($visVedlegg, alle: alleVedleggURL)
    }

    /// Skriver vedleggene til midlertidige filer (utenfor hovedtråden, gk-brev-32) og åpner det valgte i
    /// forhåndsvisningen med de andre ved siden av.
    private func apneVedlegg(_ index: Int) {
        guard context.attachments.indices.contains(index) else { return }
        let rot = FileManager.default.temporaryDirectory.appendingPathComponent("brev-skriv-vedlegg", isDirectory: true)
        let filer = context.attachments
        vedleggÅpning += 1
        let denne = vedleggÅpning
        Task {
            let (urler, valgt) = await VedleggRad.skrivTilDisk(filer, rot: rot, valgt: index)
            // Trykket du på et annet vedlegg i mellomtiden, er det det som vises
            guard denne == vedleggÅpning, let valgt else { return }
            // Tastaturet ned, så det ikke ligger over forhåndsvisningen
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            alleVedleggURL = urler
            visVedlegg = valgt
        }
    }

    private func addPhotos(_ items: [PhotosPickerItem]) async {
        lagerVedlegg += 1
        defer { lagerVedlegg -= 1 }
        var feilet: [PhotosPickerItem] = []
        for item in items {
            guard let data = try? await item.loadTransferable(type: Data.self) else { feilet.append(item); continue }
            let type = item.supportedContentTypes.first ?? .jpeg
            let ext = type.preferredFilenameExtension ?? "jpg"
            let name = "Bilde \(context.attachments.count + 1).\(ext)"
            context.attachments.append(Attachment(filename: name, mimeType: type.preferredMIMEType ?? "image/jpeg", data: data))
        }
        // Et bilde som ikke lot seg lese (f.eks. iCloud-bilde uten nett) ble før bare borte uten melding
        if !feilet.isEmpty {
            mail.meldFeil("Fikk ikke lagt ved \(feilet.count) av \(items.count) bilder.", eier: context.id) { await addPhotos(feilet) }
        }
        photoItems = []
    }

    /// Skannet dokument: alle sidene som ÉN PDF, med navn etter innholdet og datoen
    /// PDF-en lages utenfor hovedtråden, som filer og bilder fra Bilder: før sto skrivevinduet stille uten hjul
    /// etter «Lagre» i skanneren, lenger jo flere sider (yt-brev-13)
    private func addScan(_ sider: [UIImage]) {
        guard !sider.isEmpty else { return }
        lagerVedlegg += 1
        Task {
            defer { lagerVedlegg -= 1 }
            let data = await Task.detached(priority: .userInitiated) { KameraVedlegg.pdf(av: sider) }.value
            guard let data else { return }
            // Navnet velges nå, så det ikke kolliderer med noe som ble lagt ved i mellomtiden
            let navn = KameraVedlegg.skannNavn(opptatt: context.attachments.map(\.filename))
            context.attachments.append(Attachment(filename: navn, mimeType: "application/pdf", data: data))
            pastedImage += 1
        }
    }

    /// Bilde tatt med kameraet: vedlegg som bilder fra «Bilder» (bildestørrelsen velges ved Send, som for dem)
    private func addCameraPhoto(_ bilde: UIImage) {
        // Bildet i full kamerastørrelse kodes utenfor hovedtråden (yt-brev-13)
        lagerVedlegg += 1
        Task {
            defer { lagerVedlegg -= 1 }
            let data = await Task.detached(priority: .userInitiated) { bilde.jpegData(compressionQuality: 0.9) }.value
            guard let data else { return }
            let name = "Bilde \(context.attachments.count + 1).jpg"
            context.attachments.append(Attachment(filename: name, mimeType: "image/jpeg", data: data))
            pastedImage += 1
        }
    }

    /// Et kopiert bilde er limt inn i teksten (Tor 6.12.2026): bilder krever formatert e-post, som i Mail
    private func pasteImages() {
        context.richText = true
        pastedImage += 1
    }

    /// Filene leses utenfor hovedtråden, så skrivevinduet ikke fryser på store filer eller filer
    /// som først må lastes ned fra iCloud Drive (feiljakt b09-04)
    private func addFiles(_ urls: [URL]) {
        lagerVedlegg += 1
        Task {
            defer { lagerVedlegg -= 1 }
            let nye: [Attachment] = await Task.detached(priority: .userInitiated) {
                var filer: [Attachment] = []
                for url in urls {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    guard let data = try? Data(contentsOf: url) else { continue }
                    let type = UTType(filenameExtension: url.pathExtension)
                    filer.append(Attachment(filename: url.lastPathComponent,
                                            mimeType: type?.preferredMIMEType ?? "application/octet-stream",
                                            data: data))
                }
                return filer
            }.value
            context.attachments.append(contentsOf: nye)
            // En fil som ikke lot seg lese ble før bare borte uten melding
            if nye.count < urls.count {
                let lagtVed = Set(nye.map(\.filename))
                let igjen = urls.filter { !lagtVed.contains($0.lastPathComponent) }
                mail.meldFeil("Fikk ikke lagt ved \(urls.count - nye.count) av \(urls.count) filer.", eier: context.id) { addFiles(igjen) }
            }
        }
    }

    /// Setter inn (eller bytter) signaturen over sitatet
    private func applySignature() {
        let text = account?.signature?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let block = text.isEmpty ? "" : "\n\n-- \n" + text
        if let old = context.insertedSignature, !old.isEmpty, let range = context.body.range(of: old) {
            context.body.replaceSubrange(range, with: block)
        } else if context.insertedSignature == nil {
            context.body = block + context.body
        } else if context.insertedSignature == "", context.draft == nil {
            context.body = block + context.body
        }
        context.insertedSignature = block
    }

    private func field<Content: View>(_ label: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) {
            // Lave linjer med litt mindre skrift, som i Spark (Tor 1.12.2026)
            HStack(spacing: 8) {
                Text(label + ":").foregroundStyle(.secondary).fixedSize().frame(minWidth: 44, alignment: .leading)
                content()
            }
            .font(.subheadline)
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)   // som den sammenfoldede linja (etter-brev-04)
            .padding(.horizontal, 16)
            .padding(.vertical, 7)
            Divider().padding(.leading, 16)
        }
    }

    /// vedlegg: krympede bilder når du valgte det ved sending, ellers vedleggene som de er
    private func buildEmail(_ account: Account, vedlegg: [Attachment]? = nil) -> Email? {
        // Bildene i en videresendt e-post (logo, banner) følger med originalens HTML (Tor 7.12.2026)
        let filer = (vedlegg ?? context.alleVedlegg) + context.videresendVedlegg
        var email = Email(
            sender: EmailAddress(name: account.displayName.isEmpty ? nil : account.displayName,
                                 address: account.email),
            recipients: Self.addresses(context.to).map { EmailAddress(address: $0) },
            ccRecipients: Self.addresses(context.cc).map { EmailAddress(address: $0) },
            bccRecipients: Self.addresses(context.bcc).map { EmailAddress(address: $0) },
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

    /// Lukker vinduet med en gang; e-posten sendes etter angre-tiden (Innstillinger → Angre sending)
    /// «Huk av gjøremålet når du sender» (Tor 1.12.2026)
    private func taskRow(id: String, tittel: String) -> some View {
        Toggle(isOn: Binding(get: { context.completeTaskID == id },
                             set: { context.completeTaskID = $0 ? id : nil })) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Huk av gjøremålet når du sender")
                    .font(.subheadline.weight(.semibold))
                Text(tittel)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .tint(.green)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color(.secondarySystemBackground).opacity(0.6))
    }

    /// Vanlig Send (ikke «Send og arkiver»): et «arkiver»-valg fra et forsøk som stoppet (manglende vedlegg,
    /// ugyldig adresse, bildevalg) skal ikke henge igjen og arkivere samtalen uten at du ba om det (gj-b09-02)
    private func vanligSend(at date: Date? = nil) {
        context.archiveAfterSend = false
        send(at: date)
    }

    /// Sender (eller planlegger). Står det «vedlagt» i teksten uten vedlegg, spør Brev først (Tor 1.12.2026).
    private func send(at date: Date? = nil, checked: Bool = false, vedlegg: [Attachment]? = nil) {
        if !checked, context.alleVedlegg.isEmpty,
           AttachmentHint.mentions(subject: context.subject, body: context.body, signature: context.insertedSignature) {
            missingAttachmentFor = .init(date: date)
            return
        }
        // Sjekk adressene før e-posten går i utboksen, så den ikke blir liggende uten at du vet hvorfor
        // Navn uten @ (skrevet uten å velge et forslag) ble før kastet stille, og personen fikk aldri e-posten
        let utenAdresse = [context.to, context.cc, context.bcc].flatMap {
            $0.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }).map { $0.trimmingCharacters(in: .whitespaces) }
        }.filter { !$0.isEmpty && !$0.contains("@") }
        if let feil = (AdresseSjekk.ugyldige(Self.addresses(context.to + "," + context.cc + "," + context.bcc)) + utenAdresse).first {
            ugyldigAdresse = feil
            Feillogg.logg("adresse", AdresseSjekk.forklaring(feil), detaljer: ["tjeneste": "Adressesjekk", "kode": "ADRESSE"])
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            return
        }
        // Bilder: spør om de skal krympes eller sendes i originalstørrelse (Tor 6.12.2026)
        // Selve krympingen skjer utenfor hovedtråden, så Send ikke henger med store bilder (feiljakt 6.12.2026)
        if vedlegg == nil, LimInnBilde.harBilder(context.alleVedlegg) {
            guard !vurdererBilder else { return }
            vurdererBilder = true
            let alle = context.alleVedlegg
            Task {
                let valg = await LimInnBilde.valgIBakgrunnen(alle, tid: date)
                vurdererBilder = false
                guard !borte else { return }   // lukket underveis: kladden er tatt vare på, ingenting sendes
                if let valg { bildeValg = valg } else { send(at: date, checked: true, vedlegg: alle) }
            }
            return
        }
        guard !sendt, let account, let email = buildEmail(account, vedlegg: vedlegg) else { return }
        sendt = true
        mail.queueSend(email, from: account.id, context: context, at: date)
        if date != nil { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        lukk()
    }

    private func rettAdresse(_ feil: String, til riktig: String) {
        context.to = context.to.replacingOccurrences(of: feil, with: riktig)
        context.cc = context.cc.replacingOccurrences(of: feil, with: riktig)
        context.bcc = context.bcc.replacingOccurrences(of: feil, with: riktig)
    }

    // MARK: Adresseforslag (som Spark)

    /// Skjuler bare adresser som alt står i feltet du skriver i. Står adressen i et annet felt, foreslås den
    /// likevel og flyttes hit når du velger den, som i Mail (Tor 15.12.2026: kontrollkomiteen sto i Kopi
    /// og ble aldri foreslått i Til).
    private func suggestions(for text: String) -> [ContactDirectory.Contact] {
        let already = Set(Self.addresses(text).map { $0.lowercased() })
        return directory.suggestions(for: text, history: history, exclude: already)
    }

    /// Adressen du valgte, tas bort fra de andre feltene (den flyttes, ikke kopieres)
    private func taBortFraAndreFelt(_ adresse: String) {
        if focus != .to { context.to = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.to) }
        if focus != .cc { context.cc = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.cc) }
        if focus != .bcc { context.bcc = MottakerFelt<EmptyView>.utenAdresse(adresse, fra: context.bcc) }
    }

    private func suggestionList(_ list: [ContactDirectory.Contact], apply: @escaping (String) -> Void) -> some View {
        List(list, id: \.address) { contact in
            HStack(spacing: 4) {
            Button {
                let current = focus == .cc ? context.cc : focus == .bcc ? context.bcc : context.to
                apply(ContactDirectory.complete(current, with: contact))
                taBortFraAndreFelt(contact.address)
            } label: {
                HStack(spacing: 12) {
                    Avatar(name: contact.name.isEmpty ? contact.address : contact.name, key: contact.address, size: 34)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(contact.name.isEmpty ? contact.address : contact.name)
                            .font(.body.weight(.semibold))
                        if !contact.name.isEmpty {
                            Text(contact.address).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Synlig vei til «Endre navn» (Tor 5.12.2026): ⓘ til høyre, som i Apples apper
            Button { endreNavn(contact) } label: {
                Image(systemName: "info.circle")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Endre navn på \(contact.name.isEmpty ? contact.address : contact.name)")
            }
            // Endre navn og velg hvor det synkes (Tor 5.12.2026): ⓘ, langt trykk eller sveip
            .contextMenu {
                Button { endreNavn(contact) } label: { Label("Endre navn", systemImage: "pencil") }
                Button { Utklipp.kopier(contact.address) } label: { Label("Kopier adressen", systemImage: "doc.on.doc") }
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button { endreNavn(contact) } label: { Label("Endre navn", systemImage: "pencil") }
                    .tint(Theme.accent)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func endreNavn(_ contact: ContactDirectory.Contact) {
        endrerNavn = EmailAddress(name: contact.name.isEmpty ? nil : contact.name, address: contact.address)
    }

    private var bodyEditor: some View {
        VStack(spacing: 0) {
        BodyTextView(text: $context.body, isFocused: $bodyFocused,
                     cursorAtStart: context.draft == nil && !context.body.isEmpty,
                     onBacktab: { bodyFocused = false; focus = .subject },
                     onUserScroll: {
                         // Ruller du i teksten, foldes toppen sammen igjen
                         let open = headerOpen || !(bodyFocused || scrolledAway)
                         if open {
                             withAnimation(reduceMotion ? nil : .snappy) {
                                 headerOpen = false
                                 scrolledAway = true
                             }
                         }
                     },
                     rich: context.richText,
                     onRichHTML: { context.richHTML = $0 },
                     onPasteImages: { pasteImages() },
                     onPasteFiles: { filer in
                         context.attachments.append(contentsOf: filer)
                         pastedImage += 1
                     },
                     onInlineImages: { context.innlimteBilder = $0 },
                     startBilder: context.innlimteBilder)
            .padding(.horizontal, 4)
            // Sitatet med grønn strek under teksten, ikke «>»-linjer (Tor 2.12.2026)
            // Med de største skriftene tok sitatet all plass over tastaturet: borte mens du skriver
            if let hode = context.sitatHode, let sitat = context.sitat,
               !(tekststorrelse.isAccessibilitySize && bodyFocused) {
                Divider()
                SitatBlokk(hode: hode, tekst: sitat, linjer: 1) {
                    context.sitatHode = nil; context.sitat = nil; context.sitatHTML = nil
                }
            }
        }
    }

    // Utskilt fra body, så kompilatoren klarer typesjekken (2.12.2026)
    // Ark i stedet for meny (Tor 4.12.2026): menyen ble klemt mellom toppen og tastaturet og viste bare én linje
    private var sendLaterMenu: some View {
        Button { visSendSenere = true } label: {
            Label("Sending", systemImage: context.followUp != nil ? "bell.badge" : "clock")
        }
        .disabled(!canSend)
        .overlay(alignment: .topTrailing) {
            if context.viktig { ViktigMerke().offset(x: -6, y: 4).allowsHitTesting(false) }
        }
    }

    /// Valgt påminnelse som tekst i skrivevinduet, så du ser den før du sender (Tor 12.12.2026). Trykk åpner arket.
    @ViewBuilder
    private var paminnelseLinje: some View {
        if let dato = context.followUp {
            Button { visSendSenere = true } label: {
                Label("Påminner \(dato.formatted(.dateTime.weekday(.abbreviated).day().month(.defaultDigits))) hvis ingen svarer",
                      systemImage: "bell.fill")
                    .font(.subheadline)
                    .foregroundStyle(Theme.accent)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Endre eller fjern påminnelsen")
        }
    }

    /// Arket «Sending» (Tor 12.12.2026): påminnelsen øverst, så viktig og lesekvittering, så sendetidene.
    /// Før het det «Send senere», og påminnelsen sto under fem sendetider der Tor aldri så den.
    private var sendSenereArk: some View {
        NavigationStack {
            List {
                Section {
                    Toggle(isOn: Binding(
                        get: { context.followUp != nil },
                        set: { context.followUp = $0 ? OppfolgingStore.choices()[1].date : nil })) {
                        Label("Påminn meg hvis ingen svarer", systemImage: "bell")
                    }
                    if context.followUp != nil {
                        Picker("Når", selection: Binding<Int>(
                            get: { OppfolgingStore.choices().firstIndex { Self.sameDay(context.followUp, $0.date) } ?? -1 },
                            set: { i in
                                let valg = OppfolgingStore.choices()
                                if valg.indices.contains(i) { context.followUp = valg[i].date }
                            })) {
                            ForEach(Array(OppfolgingStore.choices().enumerated()), id: \.offset) { i, valg in
                                Text(valg.title).tag(i)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    // Viktig: rødt «!» hos mottakeren (Tor 6.12.2026). Velges før du sender.
                    Toggle(isOn: $context.viktig) {
                        Label("Merk som viktig", systemImage: "exclamationmark")
                    }
                    Toggle(isOn: $context.lesekvittering) {
                        Label("Be om lesekvittering", systemImage: "envelope.badge")
                    }
                }
                Section("Send senere") {
                    ForEach(SendLater.choices(), id: \.date) { choice in
                        Button {
                            visSendSenere = false
                            vanligSend(at: choice.date)
                        } label: {
                            Label(choice.title, systemImage: choice.icon)
                        }
                    }
                    Button {
                        velgTidEtterpaa = true   // datovelgeren åpnes når arket er helt lukket (gk-brev-2-11)
                        visSendSenere = false
                    } label: {
                        Label("Velg tidspunkt", systemImage: "calendar.badge.clock")
                    }
                }
                if context.replyItem != nil {
                    Section {
                        Button {
                            visSendSenere = false
                            context.archiveAfterSend = true
                            send()
                        } label: { Label("Send og arkiver", systemImage: "archivebox") }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Sending")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { visSendSenere = false } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.selection, trigger: context.followUp)
    }

    /// Radene i Legg ved-menyen, like i søylen og i linja over tastaturet. Skann og Ta bilde vises bare når kameraet finnes.
    @ViewBuilder
    private var leggVedValg: some View {
        Button { pickingPhotos = true } label: { Label("Bilder", systemImage: "photo.on.rectangle") }
        Button { pickingFiles = true } label: { Label("Filer", systemImage: "folder") }
        if KameraVedlegg.kanSkanne {
            Button { skanner = true } label: { Label("Skann dokument", systemImage: "doc.viewfinder") }
        }
        if KameraVedlegg.kanTaBilde {
            Button { tarBilde = true } label: { Label("Ta bilde", systemImage: "camera") }
        }
    }

    @ViewBuilder
    private var attachButtons: some View {
        Menu {
            leggVedValg
        } label: {
            Label("Legg ved", systemImage: "paperclip")
        }
        // Formatering (fet, kursiv …) – av som standard, ren tekst (Tor 2.12.2026)
        Button {
            context.richText.toggle()
            if !context.richText { context.richHTML = nil; context.innlimteBilder = [] }
        } label: {
            Label(context.richText ? "Ren tekst" : "Formatering",
                  systemImage: context.richText ? "textformat.alt" : "textformat")
        }
        .accessibilityHint(context.richText ? "Slår av formatering" : "Fet, kursiv og understreket")
        Button { minimize() } label: {
            Label("Minimer", systemImage: "arrow.down.right.and.arrow.up.left")
        }
    }

    static func sameDay(_ a: Date?, _ b: Date) -> Bool {
        guard let a else { return false }
        return Calendar.current.isDate(a, inSameDayAs: b)
    }

    /// «leder@oslo.lokmann.no» → «leder», «Ola Nordmann <ola@x.no>» → «Ola Nordmann»
    static func kortAdresse(_ adresse: String) -> String {
        if let lt = adresse.firstIndex(of: "<") {
            let navn = adresse[..<lt].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\""))
            if !navn.isEmpty { return navn }
        }
        let ren = adresse.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
        return ren.split(separator: "@").first.map(String.init) ?? ren
    }

    /// Kort tittel når emnet ikke får plass
    private var kortTittel: String {
        if context.replyItem != nil { return "Svar" }
        if context.forwardSource != nil { return "Videresend" }
        return "E-post"
    }

    static func addresses(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " || $0 == "\n" })
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) }
            .filter { $0.contains("@") }
    }
}
