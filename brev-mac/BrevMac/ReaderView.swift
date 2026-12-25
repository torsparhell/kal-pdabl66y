import SwiftUI
import Felles
import SwiftMail
import WebKit

/// Høyre kolonne: viser valgt e-post, eller hvor mange som er valgt
struct ReaderContainer: View {
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var state: MacState

    var body: some View {
        let selected = state.selection.compactMap { mail.item($0) }
        if selected.count == 1, let item = selected.first {
            MacSamtaleView(item: item)
                .id(item.id)
                .overlay(alignment: .bottomLeading) { LenkeStatusVisning() }
        } else if selected.count > 1 {
            ContentUnavailableView("\(selected.count) e-poster valgt", systemImage: "tray.full",
                                   description: Text("Bruk menyen E-post eller høyreklikk for å arkivere, slette eller feste alle."))
        } else {
            ContentUnavailableView("Ingen e-post valgt", systemImage: "envelope")
        }
    }
}

/// Lenken musa er over. Eget lite objekt, så bare statuslinja tegnes på nytt når musa flytter seg over lenker.
/// Før lå den i MacState, og da ble hele e-postvisningen (og hele samtalen regnet ut) på nytt for hver lenke
/// → hakking i lange samtaler (gjennomgangen 7.12.2026).
@MainActor
final class LenkeSvev: ObservableObject {
    static let delt = LenkeSvev()
    @Published var lenke: String?
}

struct LenkeStatusVisning: View {
    @ObservedObject private var svev = LenkeSvev.delt
    var body: some View {
        LenkeStatus(lenke: svev.lenke)
            .animation(.easeOut(duration: 0.12), value: svev.lenke)
    }
}

/// Hvor lenken du holder musa over går, nederst til venstre som i Safari (Tor 3.12.2026)
struct LenkeStatus: View {
    let lenke: String?
    var body: some View {
        if let lenke {
            Text(lenke)
                .font(.callout)
                .lineLimit(1) // kutt-ok: lenkeadressen ved musepekeren, som i Safari
                .truncationMode(.middle) // kutt-ok: lenkeadressen ved musepekeren, som i Safari
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.separator))
                .padding(10)
                .frame(maxWidth: 700, alignment: .leading)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }
}

struct ReaderView: View {
    let item: MailItem
    /// Åpnet i eget vindu (dobbeltklikk): arkiver/slett lukker vinduet
    var iEgetVindu = false
    /// Del av samtalevisningen (Tor 3.12.2026): ingen egen rulling, emne eller verktøylinje,
    /// HTML-en får full høyde og ruller med resten av samtalen
    var iSamtale = false
    /// I samtalen: verktøylinja hører til den valgte e-posten
    var verktøylinje = true
    /// I samtalen: lukket kort (avsender, dato og første linje); klikk åpner
    var åpen = true
    /// I en samtale med bare møtesvar: lukket = én kort linje (MoteSvarLinje), Tor 16.12.2026
    var moteSvar = false
    var onVeksle: (() -> Void)? = nil
    /// I en samtale med flere e-poster: den siterte historikken skjules, som på iPhone (Tor 4.12.2026)
    var skjulHistorikk = false
    /// Samtalen regnet ut én gang av samtalevisningen (nyeste først), så hver del ikke går gjennom
    /// all e-post på nytt ved hver tegning (hakking i lange samtaler, gj-b14-02)
    var samtaleListe: [MailItem]? = nil
    /// Innholdet er ferdig og synlig: samtalen kan vises i ett (Tor 23.12.2026)
    var onKlar: (() -> Void)? = nil
    /// Samtalen mellomlagret når ReaderView står alene (eget vindu): regnes ut når e-postene endres
    @State private var samtaleLagret: [MailItem]?
    /// Signaturen samtalen sist ble regnet ut for (yt-brev-09)
    @State private var samtaleSignatur: Int?
    @State private var visHistorikk = false
    /// Bestemmes når teksten vises første gang, som på iPhone: kommer det flere e-poster i samtalen etterpå, bygges
    /// ikke teksten om mens Tor leser (Tor 23.12.2026)
    @State private var låstSkjul: Bool?
    private var skjulHist: Bool { (låstSkjul ?? skjulHistorikk) && !visHistorikk }
    /// «Vis original» (Tor 7.12.2026): e-posten uten Brevs rydding, på stedet eller i eget ark
    @State private var visOriginal = false
    @State private var originalArk = false
    @Environment(\.dismiss) private var lukkVindu
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var state: MacState
    @Environment(\.openWindow) private var openWindow
    /// «Send til Fiken» holder på
    @State private var senderFiken = false
    @State private var message: Message?
    @State private var loadError: String?
    /// Øker ved «Prøv igjen», så e-posten hentes på nytt
    @State private var hentForsøk = 0
    /// Alle mottakerne vist (standard: samlet til én linje)
    @State private var visMottakere = false
    @State private var lagerGjøremål = false
    /// Avmeldingslenke trykket i e-posten: spør først, og vis hvordan det gikk (Tor 3.12.2026)
    @State private var avmeldLenke: URL?
    /// Google-dokument trykket i e-posten: vises som PDF i Brev (Tor 7.12.2026)
    @State private var googleDok: GoogleDokument.Foresporsel?
    @State private var visAvmeldResultat = false
    @ObservedObject private var avmelder = Unsubscriber.shared
    /// Gjøremålet til e-posten, fra knappen i verktøylinja (Tor 3.12.2026)
    @State private var visGjoremal = false
    /// Claudes forslag som «Legg til i Gjøreliste» fyller skjemaet med (ønskeliste 18.12.2026)
    @State private var lagerGjøremålForslag: GjorelisteAPI.Suggestion?
    @EnvironmentObject var tasks: TaskStore
    /// Raden i samtalen musa står over (viser Svar/Videresend for den e-posten)
    @State private var svevendeDel: MailItem.ID?
    @EnvironmentObject var settings: SettingsStore

    /// Alle e-postene i samtalen denne e-posten hører til (bare denne hvis den står alene)
    /// Med e-poster fra Sendt, så svarene dine (også fra Spark eller Gmail) står i samtalen (Tor 2.12.2026).
    /// Nyeste først.
    private var samtale: [MailItem] {
        samtaleListe ?? samtaleLagret ?? Array(mail.samtale(for: item).reversed())
    }

    private static func erMin(_ i: MailItem) -> Bool {
        MailItem.egneAdresser.contains(i.senderAddress.lowercased())
    }

    /// Det nyeste i samtalen, når det er nyere enn e-posten du ser på (f.eks. svaret ditt)
    private var nyereISamtalen: MailItem? {
        guard let nyeste = Reaksjon.utenReaksjoner(samtale).first, nyeste.id != item.id, nyeste.date > item.date else { return nil }
        return nyeste
    }

    /// Google-dokumenter vises som PDF i Brev; andre lenker åpnes i nettleservinduet, Google-lenker som
    /// kontoen e-posten kom til (Tor 7.12.2026)
    private func apneLenke(_ url: URL) {
        // E-postadresser åpnes som ny e-post i Brev, ikke i Apples Mail (Tor 7.12.2026)
        if let c = ComposeContext.fraMailto(url, accountID: item.accountID) { compose { _ in c }; return }
        let konto = accounts.account(item.accountID)
        if GoogleDokument.erDokument(url), let k = GoogleDokument.konto(for: konto, blant: accounts.accounts) {
            googleDok = GoogleDokument.Foresporsel(url: url, konto: k)
        } else {
            openWindow(id: "nettleser", value: Nettleser.forKonto(url, konto: konto))
        }
    }

    var body: some View {
        Group {
            if iSamtale && !åpen && moteSvar {
                MoteSvarLinje(item: item, invitasjon: invitation) { onVeksle?() }
                    .padding(.horizontal, 20)
            } else if iSamtale && !åpen {
                lukketKort
            } else {
                VStack(spacing: 0) {
                    header
                        // Høyreklikk: se e-posten slik den kom, uten Brevs rydding (Tor 7.12.2026)
                        .contextMenu { if message != nil { Button("Vis original") { originalArk = true } } }
                    if !iSamtale { Divider() }
                    content
                }
            }
        }
        .background(iSamtale ? AnyShapeStyle(Color.clear) : AnyShapeStyle(BackgroundStyle()))
        .modifier(BetingetVerktøylinje(vis: verktøylinje) { verktøy })
        .sheet(isPresented: $lagerGjøremål) { MacTaskSheet(item: item, message: message, suggestion: lagerGjøremålForslag) }
        .sheet(isPresented: $originalArk) {
            if let message {
                OriginalArk(item: item, message: message) {
                    MacHTMLView(html: Self.originalVisning(item.id, message), rydd: false) { _ in false }
                        .frame(minHeight: 520)
                }
            }
        }
        .sheet(item: $googleDok) { f in
            GoogleDokumentVisning(foresporsel: f) { openWindow(id: "nettleser", value: $0) }
        }
        .overlay(alignment: .bottomLeading) { if iEgetVindu { LenkeStatusVisning() } }
        .confirmationDialog("Meld av",
                            isPresented: Binding(get: { avmeldLenke != nil }, set: { if !$0 { avmeldLenke = nil } }),
                            titleVisibility: .hidden) {
            Button("Meld meg av e-poster fra \(item.senderName)") {
                let url = avmeldLenke
                avmeldLenke = nil
                Task {
                    // Resultatet står i statuslinja i e-posten – ingen boks som må trykkes bort (gk-brev-4-03)
                    await avmelder.unsubscribe(item, info: item.info, clicked: url)
                }
            }
            Button("Åpne avmeldingssiden") {
                if let url = avmeldLenke { openWindow(id: "nettleser", value: url) }
                avmeldLenke = nil
            }
            Button("Avbryt", role: .cancel) { avmeldLenke = nil }
        } message: {
            Text("Brev melder deg av i bakgrunnen, uten å åpne nettsiden.")
        }
        .task(id: hentForsøk &* 2 &+ (åpen ? 1 : 0)) {
            loadError = nil
            // Mappene til «Flytt» i verktøylinja (hentes én gang per konto)
            state.hentMapper(mail, for: item.accountID)
            // Sendt hentes (på nytt hvis gammel), så svarene dine står i samtalen
            if !iSamtale || verktøylinje { Task { await mail.preloadSentIfNeeded() } }
            // Alt hentet (kortet ble bare åpnet eller lukket): ikke hent på nytt
            guard message == nil else { return }
            // Sammenfoldet kort i en samtale: leses bare fra Macen; fra serveren først når det åpnes.
            // Kalenderdeler (invitasjon, møtesvar) hentes som før (yt-brev-09)
            if iSamtale, !åpen, !verktøylinje, !MailStore.harKalenderdel(item) {
                if let lagret = await mail.lagretMelding(for: item), message == nil {
                    message = lagret
                    mail.lagreBilderVedApning(item, lagret)
                    await mail.scanIfNeeded(item, lagret)
                }
                return
            }
            do {
                let loaded = try await mail.message(for: item)
                await Self.forvarmVisning(item.id, loaded)
                message = loaded
                if Self.visning(item.id, loaded) == nil { onKlar?() }   // ingen nettvisning å vente på
                mail.lagreBilderVedApning(item, loaded)
                await mail.scanIfNeeded(item, loaded)
            } catch {
                // Kortet ble lukket eller åpnet mens det ble hentet: den nye oppgaven tar over, ikke vis feil
                guard !Task.isCancelled, !KalenderFeil.avbrutt(error) else { return }
                loadError = MailStore.describe(error)
                onKlar?()
            }
        }
        // Står den alene (eget vindu): samtalen regnes ut når e-postene endres, ikke ved hver tegning
        .onAppear { if samtaleListe == nil, samtaleLagret == nil { samtaleLagret = Array(mail.samtale(for: item).reversed()) } }
        .task(id: samtaleListe == nil ? mail.endringer : -1) {
            guard samtaleListe == nil else { return }
            // Litt etter siste endring (en ny endring avbryter ventingen)
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            // Samme e-poster som sist: bare lest/flagg/forhåndsvisning friskes opp, samtalen regnes ikke ut på nytt (yt-brev-09)
            let signatur = mail.samtaleSignatur()
            let ny: [MailItem]
            if signatur == samtaleSignatur, let lagret = samtaleLagret {
                ny = mail.ferske(lagret)
            } else {
                ny = Array(mail.samtale(for: item).reversed())
                samtaleSignatur = signatur
            }
            if ny != samtaleLagret { samtaleLagret = ny }
        }
    }

    /// Lukket e-post i samtalen: avsender, dato og første linje, som i Spark og på iPhone
    private var lukketKort: some View {
        Button { onVeksle?() } label: {
            HStack(alignment: .top, spacing: 10) {
                Avatar(name: item.senderName, key: item.senderAddress.isEmpty ? item.senderName : item.senderAddress, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(Self.erMin(item) ? "Du" : item.senderName)
                            .fontWeight(item.isSeen ? .medium : .bold)
                        if Self.erMin(item) {
                            Image(systemName: "paperplane.fill").font(.caption).foregroundStyle(.green)
                        }
                        Spacer()
                        Text(DateText.list(item.date)).font(.callout).foregroundStyle(.secondary)
                    }
                    Text(item.preview ?? "").font(.callout).foregroundStyle(.secondary).lineLimit(1) // kutt-ok: forhåndsvisning av e-posten i samtalen, som i Mail
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Vis e-posten")
    }

    @ToolbarContentBuilder
    private var verktøy: some ToolbarContent {
            ToolbarItemGroup {
                Button { skriv { .reply(item, $0, all: false) } } label: {
                    Label("Svar", systemImage: "arrowshape.turn.up.left")
                }
                .help("Svar (⌘R)")
                Button { skriv { .reply(item, $0, all: true) } } label: {
                    Label("Svar alle", systemImage: "arrowshape.turn.up.left.2")
                }
                .help(item.andreMottakere.isEmpty ? "Bare du fikk denne e-posten" : "Svar alle (⇧⌘R)")
                .disabled(item.andreMottakere.isEmpty)
                Button { skriv { .forward(item, $0) } } label: {
                    Label("Videresend", systemImage: "arrowshape.turn.up.right")
                }
                .help("Videresend (⇧⌘F)")
            }
            ToolbarSpacer(.fixed)
            ToolbarItemGroup {
                if Fiken.looksLikeInvoice(item) {
                    // Viser at den sender, og at den er sendt (Tor 4.12.2026: ingen respons på knappen)
                    Button {
                        senderFiken = true
                        Task { await mail.sendToFiken(item); senderFiken = false }
                    } label: {
                        let _ = mail.fikenSent
                        Label(senderFiken ? "Sender til Fiken" : Fiken.sentDate(item) == nil ? "Send til Fiken" : "Sendt til Fiken",
                              systemImage: senderFiken ? "hourglass" : Fiken.sentDate(item) == nil ? "doc.text.magnifyingglass" : "checkmark.circle")
                    }
                    .disabled(senderFiken || Fiken.sentDate(item) != nil)   // alt i Fiken: sender ikke en gang til (fl-brev-01)
                    .help(senderFiken ? "Henter vedleggene og sender" : Fiken.sentDate(item) != nil ? "Fakturaen ligger alt i Fiken" : "Send fakturaen til Fiken")
                }
                if MailStore.isArchived(item) {
                    // Arkivert e-post: «Til innboks» i stedet for «Arkiver», som på iPhone (skisse 2, Tor 12.12.2026)
                    Button {
                        flytt { await mail.moveToInbox($0) }
                    } label: {
                        Label("Til innboks", systemImage: "tray.and.arrow.up")
                    }
                    .help("Flytt tilbake til innboksen")
                } else {
                    Button {
                        // Bare det som ligger i innboksen – aldri egne svar i Sendt, kladder eller eldre e-post fra Arkiv
                        // (som på iPhone; gjennomgang 12.12.2026)
                        let iInnboks = samtale.filter { $0.folder == "INBOX" }
                        let mål = iInnboks.isEmpty ? [item] : iInnboks
                        remove(mål, som: .archive) { await mail.archive($0) }
                    } label: {
                        Label("Arkiver", systemImage: "archivebox")
                    }
                    .help("Arkiver (⌃⌘A)")
                }
                Button {
                    // Bare e-postene i samme mappe som den du ser på
                    let mål = MailStore.slettesSammen(item, samtale)
                    remove(mål, som: .trash) { await mail.trash($0) }
                } label: {
                    Label("Slett", systemImage: "trash")
                }
                .help("Slett (⌘⌫)")
                Button { Task { await mail.toggleFlag(item) } } label: {
                    Label(item.isFlagged ? "Løsne" : "Fest", systemImage: item.isFlagged ? "pin.slash" : "pin")
                }
                .help(item.isFlagged ? "Løsne" : "Fest")
                Menu {
                    Button("Skriv ut") { Task { await MacUtskrift.skrivUt(item, message) } }
                        .keyboardShortcut("p")
                    Button("Lagre som PDF") { Task { await MacUtskrift.lagrePDF(item, message) } }
                } label: {
                    Label("Skriv ut", systemImage: "printer")
                }
                .help("Skriv ut eller lagre som PDF (⌘P)")
                Button { state.ruleBuilderItem = item } label: {
                    Label("Lag regel", systemImage: "wand.and.stars")
                }
                .help("Lag en regel for e-poster som denne – Claude foreslår mønsteret")
                // ✦ Gjøremål står alltid i verktøylinja (ønskeliste 18.12.2026, skisse A, som på iPhone):
                // grå = lag gjøremål, blå = Claude har et forslag, grønn = ligger i Gjøreliste
                if let t = tasks.task(for: item) {
                    Button { visGjoremal = true } label: {
                        Label(t.isOpen ? "Gjøremål +\(t.pts ?? 10)" : "Gjøremål (gjort)", systemImage: "sparkles")
                            .labelStyle(.titleAndIcon)
                    }
                    .tint(.green)
                    .buttonStyle(.borderedProminent)
                    .help(t.t)
                    .popover(isPresented: $visGjoremal, arrowEdge: .bottom) {
                        MacGjoremalPopover(task: t, kanArkivere: t.isOpen && t.gjentar != true && item.folder == "INBOX") { behold in
                            visGjoremal = false
                            let mål = samtale.filter { $0.folder == "INBOX" }.isEmpty ? [item] : samtale.filter { $0.folder == "INBOX" }
                            if behold { PoengStore.shared.behold(mål) { [mail] melding in mail.actionError = melding } }
                            state.fjern(mål) { await mail.archive($0) }
                        }
                    }
                } else if let forslag = tasks.suggestion(for: item) {
                    Button { visGjoremal = true } label: {
                        Label("Forslag fra Claude", systemImage: "sparkles").labelStyle(.titleAndIcon)
                    }
                    .tint(Theme.accent)
                    .buttonStyle(.borderedProminent)
                    .help("Claude har et forslag til gjøremål: \(forslag.forslag.t ?? item.subject)")
                    .popover(isPresented: $visGjoremal, arrowEdge: .bottom) {
                        MacGjoremalForslagPopover(item: item, forslag: forslag) {
                            visGjoremal = false
                            lagerGjøremålForslag = forslag
                            lagerGjøremål = true
                        }
                    }
                } else {
                    Button { lagerGjøremålForslag = nil; lagerGjøremål = true } label: {
                        Label("Gjøremål", systemImage: "sparkles").labelStyle(.titleAndIcon)
                    }
                    .tint(.gray)
                    .buttonStyle(.borderedProminent)
                    .help("Lag et gjøremål i gjørelista fra denne e-posten")
                }
                // «Ikke spam» i leseren når e-posten ligger i Søppelpost (Tor 21.12.2026, som på iPhone)
                if MailStore.erSpam(item) {
                    Button { mail.ikkeSpam(item, samtale: [item]) } label: {
                        Label("Ikke spam", systemImage: "tray.and.arrow.down").labelStyle(.titleAndIcon)
                    }
                    .tint(.green)
                    .buttonStyle(.borderedProminent)
                    .help("Ikke spam – flytter e-posten til innboksen, og e-post fra avsenderen havner der i framtiden")
                }
                Menu {
                    if mail.snoozeDate(for: item) != nil {
                        Button("Avbryt utsettelse") { mail.unsnooze(item) }
                    } else {
                        ForEach(SnoozeOption.options()) { option in
                            Button("\(option.title) (\(option.whenText))") {
                                mail.snooze(item, until: option.date)
                                state.selection = []
                            }
                        }
                    }
                } label: {
                    Label("Utsett", systemImage: "clock")
                }
                .help("Utsett")
                // Flytt til mappe: samme mappeliste som høyreklikkmenyen i lista (skisse 2, Tor 12.12.2026)
                Menu {
                    MacFlyttValg(mapper: state.mapper[item.accountID], unntatt: item.folder) { mappe in
                        flytt { await mail.move($0, to: mappe) }
                    }
                } label: {
                    Label("Flytt", systemImage: "folder")
                }
                .help("Flytt til mappe")
            }
        }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !iSamtale {
                Text(item.subject)
                    .font(.title2.weight(.semibold))
                    .textSelection(.enabled)
            }
            // Øverst og godt synlig: har du (eller noen andre) svart etter denne? (Tor 2.12.2026)
            // I samtalevisningen står svarene under hverandre, så der trengs den ikke.
            if !iSamtale, let nyere = nyereISamtalen {
                Button { state.selection = [nyere.id] } label: {
                    HStack(spacing: 10) {
                        Image(systemName: Self.erMin(nyere) ? "arrowshape.turn.up.left.circle.fill" : "envelope.badge.fill")
                            .font(.title2)
                            .foregroundStyle(Self.erMin(nyere) ? Color.green : Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Self.erMin(nyere) ? "Du svarte \(DateText.list(nyere.date))" : "Nyere svar fra \(nyere.senderName) \(DateText.list(nyere.date))")
                                .font(.callout.weight(.semibold))
                            Text(nyere.preview ?? nyere.subject).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer()
                        Text("Vis").font(.callout.weight(.medium)).foregroundStyle(Theme.accent)
                    }
                    .padding(10)
                    .background((Self.erMin(nyere) ? Color.green : Theme.accent).opacity(0.12),
                                in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            HStack(alignment: .top, spacing: 10) {
                Avatar(name: item.senderName, key: item.senderAddress.isEmpty ? item.senderName : item.senderAddress, size: 38)
                    .onTapGesture { onVeksle?() }
                VStack(alignment: .leading, spacing: 2) {
                    // Navnet deler ikke linje med datoen (Tor 22.12.2026)
                    HStack {
                        MacSenderName(item: item)
                        Text(item.senderAddress).foregroundStyle(.secondary)
                    }
                    .textSelection(.enabled)
                    .contextMenu { if let fra = item.sender { PersonMeny(adresse: fra, nyEpost: nyEpost) } }
                    // Mottakerne er samlet til én linje som standard, som i Mail; klikk for å se alle (Tor 3.12.2026).
                    // Hvert navn kan da klikkes: kopier adressen, ny e-post, legg til i Kontakter.
                    let til = MailItem.all(item.info.toAddresses)
                    let kopi = MailItem.all(item.info.ccAddresses)
                    if visMottakere {
                        if !til.isEmpty { MacMottakerLinje(etikett: "Til", adresser: til, nyEpost: nyEpost, dato: item.date) }
                        if !kopi.isEmpty { MacMottakerLinje(etikett: "Kopi", adresser: kopi, nyEpost: nyEpost, dato: item.date) }
                        Button("Skjul mottakere") { withAnimation(.snappy) { visMottakere = false } }
                            .buttonStyle(.link).font(.callout)
                    } else if !til.isEmpty || !kopi.isEmpty {
                        Button { withAnimation(.snappy) { visMottakere = true } } label: {
                            HStack(spacing: 4) {
                                Text(mottakerSammendrag(til + kopi))
                                    .foregroundStyle(item.andreMottakere.isEmpty ? Color.secondary : Theme.accent)
                                    .fontWeight(item.andreMottakere.isEmpty ? .regular : .medium)
                                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .font(.callout)
                        .help("Vis alle mottakerne")
                    }
                    HStack(spacing: 6) {
                        if item.erViktig { ViktigMerke() }
                        Text(visMottakere ? DateText.long.string(from: item.date) : DateText.topp(item.date))
                            .foregroundStyle(.secondary)
                            .help(DateText.long.string(from: item.date))
                            .accessibilityLabel(DateText.long.string(from: item.date))
                        if let acc = accounts.account(item.accountID), accounts.active.count > 1 {
                            Label(acc.label, systemImage: "circle.fill")
                                .font(.caption)
                                .foregroundStyle(acc.color)
                        }
                    }
                    .font(.callout)
                }
                Spacer(minLength: 0)
            }
            MacUnsubscribeRow(item: item)
            // Navnet stemmer ikke med signaturen (Tor 5.12.2026)
            if let message {
                SignaturVarsel(item: item) { message.textBody ?? message.htmlBody.map { HTMLText.plain(Historikk.uten($0)) } ?? "" }
                // Avsenderen kan være falsk (Tor 6.12.2026)
                FalskAvsenderRad(item: item)
                // Avsenderen ber om lesekvittering: spør, send aldri av seg selv (Tor 6.12.2026)
                LesekvitteringRad(item: item)
                // EHF-varsel fra Fiken som skal videre som PDF (Tor 5.12.2026)
                if FikenEHF.leverandor(i: item) != nil {
                    // «Gå til EHF-oversikten» øverst i stedet for nederst i e-posten (Tor 11.12.2026)
                    EHFOversiktKnapp { openWindow(id: "nettleser", value: $0) }
                    EHFKort(item: item) { message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? "" }
                }
                // Regning for en av hyttene: foreslå å sende den videre til hyttekomiteen (Tor 21.12.2026)
                if let hytte = Fiken.hytte(item) {
                    HytteKort(item: item, hytte: hytte, filer: message.attachments) {
                        message.textBody ?? message.htmlBody.map(HTMLText.plain) ?? ""
                    }
                }
                // Samme flate seksjon som på iPhone (Tor 22.12.2026). Filene står i vedleggsraden i vinduet, så de gjentas ikke her
                if FikenSeksjon.vises(item) {
                    FikenSeksjon(item: item, files: message.attachments)
                        .frame(maxWidth: 640, alignment: .leading)
                }
            }
            if let invitation {
                MacInvitationCard(item: item, invitation: invitation)
            } else if let suggestion = mail.suggestion(for: item.id) {
                if let par = calendar.endringsforslag(suggestion, item: item, tekst: message.map {
                    $0.textBody ?? $0.htmlBody.map(HTMLText.plain) ?? ""
                } ?? "") {
                    // Står alt i kalenderen, men e-posten har nye detaljer: foreslå å oppdatere (skisse A, Tor 7.12.2026)
                    EndringsforslagKort(forslag: par.forslag, hendelse: par.hendelse) {
                        mail.dismissSuggestion(item.id)
                    }
                    .id(par.forslag.visningsID)
                    .frame(maxWidth: 640, alignment: .leading)
                    .task(id: par.forslag.nokkel) {
                        if await Endringsforslag.sjekkOgLagre(par.forslag) { mail.dismissSuggestion(item.id) }
                    }
                } else {
                    MacSuggestionCard(item: item, suggestion: suggestion)
                }
            } else if mail.leserForMote.contains(item.id) {
                // Claude leser e-posten for møter – forslaget kommer her om noen sekunder (Tor 21.12.2026)
                MoteLeserLinje()
                    .frame(maxWidth: 640, alignment: .leading)
            }
        }
        .padding(20)
    }

    /// «Til deg og 14 andre» / «Til Kristian Wolner» – kort, som i Mail
    private func mottakerSammendrag(_ alle: [EmailAddress]) -> String {
        let egne = MailItem.egneAdresser
        let meg = alle.contains { egne.contains($0.address.lowercased()) }
        let andre = alle.filter { !egne.contains($0.address.lowercased()) }
        func navn(_ a: EmailAddress) -> String { a.name?.isEmpty == false ? a.name! : a.address }
        if meg {
            return andre.isEmpty ? "Til deg" : "Til deg og \(andre.count) \(andre.count == 1 ? "annen" : "andre")"
        }
        guard let første = andre.first else { return "" }
        return andre.count == 1 ? "Til \(navn(første))" : "Til \(navn(første)) og \(andre.count - 1) \(andre.count == 2 ? "annen" : "andre")"
    }

    /// Vedleggene nederst, etter teksten (Tor 3.12.2026)
    @ViewBuilder
    private var vedleggNederst: some View {
        if let message {
            let filer = vedlegg(message)
            if !filer.isEmpty {
                VStack(alignment: .leading, spacing: 0) {
                    Divider()
                    MacAttachmentsRow(parts: filer, nøkkel: item.id)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                }
            }
        }
    }

    private var content: some View {
        // HTML-e-post ruller i sin egen visning, så vedleggene ligger rett under den.
        // Ren tekst: vedleggene kommer etter teksten, før svarknappene.
        VStack(spacing: 0) {
            innhold
            if let message, Self.visning(item.id, message) != nil { vedleggNederst }
            // Reaksjonene og «reager»-knappen under e-posten (Tor 6.12.2026)
            if message != nil {
                HStack {
                    ReaksjonsRad(item: item, reaksjoner: Reaksjon.på(item, i: samtale))
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
        }
    }

    /// Svar / Svar alle / Videresend helt nederst i e-posten, etter teksten, som i Spark (Tor 2.12.2026).
    /// De ruller med teksten og dekker aldri tekst eller lenker. «Svar alle» bare når andre også fikk den.
    private var svarKnapper: some View {
        HStack(spacing: 8) {
            Button { skriv { .reply(item, $0, all: false) } } label: {
                KnappEtikett(tekst: "Svar", symbol: "arrowshape.turn.up.left", hoyde: 22)
            }
            if !item.andreMottakere.isEmpty {
                Button { skriv { .reply(item, $0, all: true) } } label: {
                    KnappEtikett(tekst: "Svar alle", symbol: "arrowshape.turn.up.left.2", hoyde: 22)
                }
            }
            Button { skriv { .forward(item, $0) } } label: {
                KnappEtikett(tekst: "Videresend", symbol: "arrowshape.turn.up.right", hoyde: 22)
            }
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
    }

    /// Samme knapper inne i HTML-e-posten (WKWebView ruller selv, så de må ligge i siden)
    private var svarKnapperHTML: String {
        Self.svarKnapperHTML(item, visHistorikk: skjulHist && (message.map { Self.harHistorikk(item.id, $0) } ?? false))
    }

    static func svarKnapperHTML(_ item: MailItem, visHistorikk: Bool) -> String {
        var k: [(String, String)] = []
        if visHistorikk {
            k.append(("historikk", "Vis historikk"))
        }
        k.append(("svar", "↩︎ Svar"))
        if !item.andreMottakere.isEmpty { k.append(("svaralle", "↩︎↩︎ Svar alle")) }
        k.append(("videresend", "↪︎ Videresend"))
        return "<div class=\"brev-svar\">" + k.map { "<a href=\"brev-handling:\($0.0)\">\($0.1)</a>" }.joined() + "</div>"
    }

    private var avmeldTittel: String {
        switch avmelder.status[item.id] {
        case .done: "Meldt av"
        case .needsPage: "Siden må bekreftes"
        case .bekreftAdresse: "Send avmeldingen selv"
        case .failed: "Kunne ikke melde av"
        default: "Melder av"
        }
    }

    private var avmeldTekst: String {
        switch avmelder.status[item.id] {
        case .done(let t): t
        case .needsPage: "Avsenderen vil at du bekrefter på nettsiden deres."
        case .bekreftAdresse(let adresse, _): "Avmeldingen går til \(adresse). Send den fra linja øverst i e-posten."
        case .failed(let t): t
        default: ""
        }
    }

    @ViewBuilder
    private var innhold: some View {
        if let message, let html = Self.visning(item.id, message) {
            // Ren tekst som Brev har ryddet: «Vis original» viser teksten nøyaktig som den kom (Tor 9.12.2026)
            MacHTMLView(html: visOriginal ? Self.originalVisning(item.id, message) : medEmne(item, html),
                        bunn: (visOriginal ? MacHTMLView.originalLinje : "") + svarKnapperHTML, fullHøyde: iSamtale,
                        skjulHistorikk: skjulHist && !visOriginal, rydd: !visOriginal,
                        ferdigID: visOriginal ? nil : item.id, onVist: onKlar,
                        onHover: { LenkeSvev.delt.lenke = $0 }) { url in
                if url.scheme == "brev-handling" {
                    switch url.absoluteString.replacingOccurrences(of: "brev-handling:", with: "") {
                    case "historikk": visHistorikk = true
                    case "original": visOriginal.toggle()
                    case "kilde": originalArk = true
                    case "svar": skriv { .reply(item, $0, all: false) }
                    case "svaralle": skriv { .reply(item, $0, all: true) }
                    default: skriv { .forward(item, $0) }
                    }
                    return true
                }
                // Avmeldingslenker håndteres i bakgrunnen, som på iPhone
                if Unsubscriber.isUnsubscribe(url, info: item.info) {
                    avmeldLenke = url
                    return true
                }
                // Nettsider åpnes i Brev, så du kan gjøre ting uten å forlate appen (Tor 3.12.2026); e-postadresser som ny e-post
                if Nettleser.skalApnesIBrev(url) || url.scheme?.lowercased() == "mailto" {
                    apneLenke(url)
                    return true
                }
                return false
            }
            .id(visOriginal)   // nytt nettvindu uten/med ryddeskriptene
            .onAppear { if låstSkjul == nil { låstSkjul = skjulHistorikk } }
        } else if let message {
            let tekst = VStack(spacing: 0) {
                Text(RenTekst.lenket(message.textBody ?? ""))
                    .textSelection(.enabled)
                    .environment(\.openURL, OpenURLAction { url in
                        guard Nettleser.skalApnesIBrev(url) || url.scheme?.lowercased() == "mailto" else { return .systemAction }
                        apneLenke(url)
                        return .handled
                    })
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                vedleggNederst
                svarKnapper
            }
            if iSamtale { tekst } else { ScrollView { tekst } }
        } else if let loadError {
            // «Prøv igjen» henter e-posten på nytt (gk-brev-4-04)
            ContentUnavailableView {
                Label("Kunne ikke hente e-posten", systemImage: "exclamationmark.triangle")
            } description: {
                Text(loadError)
            } actions: {
                Button("Prøv igjen") { hentForsøk += 1 }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Tolkes én gang per e-post, ikke ved hver tegning (yt-brev-22) – som LeserCache.invitasjon på iPhone
    private var invitation: Invitation? {
        guard let message else { return nil }
        if let ferdig = Self.invitasjonHusk.object(forKey: item.id as NSString) { return ferdig.verdi }
        // Den første kalenderdelen som lar seg tolke, som på iPhone (LeserCache) – ikke bare den første
        var funnet: Invitation?
        for part in message.attachments where Self.erKalender(part) {
            if let data = part.decodedData(), let text = String(data: data, encoding: .utf8),
               let inv = Invitation.parse(text) { funnet = inv; break }
        }
        Self.invitasjonHusk.setObject(InvitasjonBoks(funnet), forKey: item.id as NSString)
        return funnet
    }
    private final class InvitasjonBoks {
        let verdi: Invitation?
        init(_ v: Invitation?) { verdi = v }
    }
    private static let invitasjonHusk: NSCache<NSString, InvitasjonBoks> = {
        let c = NSCache<NSString, InvitasjonBoks>()
        c.countLimit = 100
        return c
    }()

    private static func erKalender(_ part: MessagePart) -> Bool {
        part.contentType.lowercased().contains("calendar") || (part.filename ?? "").lowercased().hasSuffix(".ics")
    }

    /// Vedleggene, uten kalenderfilen (den vises som invitasjonskortet) og uten bilder inne i teksten
    /// HTML som skal vises. Bilder i e-posten vises med en gang, som i Spark (Tor 2.12.2026):
    /// cid:-bilder legges inn i teksten, og bilder som ikke står noe sted i teksten (f.eks. kvitteringer tatt
    /// med mobilen) vises i full bredde under teksten. Ren tekst med bilder gjøres om til HTML. nil = ren tekst uten bilder.
    /// Mellomlagret per e-post, så bildene ikke kodes på nytt hver gang visningen tegnes (f.eks. ved musepekeren)
    @MainActor private static var visningCache: [String: String?] = [:]
    /// E-posten med emnet lagt inn for ryddeskriptet. Mellomlagret: e-poster med bilder er flere MB, og den ble
    /// kopiert hver gang vinduet tegnet seg på nytt – også mange ganger mens en rad ble arkivert (Tor 17.12.2026)
    @MainActor private static var medEmneCache: [String: String] = [:]
    @MainActor private func medEmne(_ item: MailItem, _ html: String) -> String {
        let nøkkel = item.id + "\u{1}" + item.subject
        if let ferdig = Self.medEmneCache[nøkkel] { return ferdig }
        let inv = invitation
        let ut = Historikk.medEmne(html, item.subject, erInvitasjon: inv != nil, notater: inv?.notes)
        if Self.medEmneCache.count > 30 { Self.medEmneCache.removeAll() }
        Self.medEmneCache[nøkkel] = ut
        return ut
    }

    @MainActor static func visning(_ id: String, _ message: Message) -> String? {
        if let ferdig = visningCache[id] { return ferdig }
        let html = visningsHTML(id, message)
        huskVisning(id, html)
        return html
    }

    /// Tak på størrelsen, ikke bare antallet: e-poster med mange bilder kunne bli hundrevis av MB (yt-brev-08)
    @MainActor private static var visningByte = 0
    @MainActor private static func huskVisning(_ id: String, _ html: String?) {
        let størrelse = html?.utf8.count ?? 0
        if visningCache.count > 30 || visningByte + størrelse > 40_000_000 {
            visningCache.removeAll()
            medEmneCache.removeAll()
            visningByte = 0
        }
        visningCache[id] = html
        visningByte += størrelse
    }

    /// Bygger visningen (bilder dekodet og lagt inn som base64) utenfor hovedtråden når e-posten er hentet, før
    /// kortet får den – da finner `visning` svaret ferdig i stedet for å bygge det i body (yt-brev-08)
    @MainActor static func forvarmVisning(_ id: String, _ message: Message) async {
        guard visningCache[id] == nil else { return }
        let html = await Task.detached(priority: .userInitiated) { ReaderView.visningsHTML(id, message) }.value
        if visningCache[id] == nil { huskVisning(id, html) }
    }

    /// Har e-posten sitert historikk? Mellomlagret per e-post: sjekken går gjennom hele HTML-en med
    /// regulære uttrykk og ble før kjørt ved hver tegning av hver e-post i samtalen (gj-b14-02)
    @MainActor private static var historikkCache: [String: Bool] = [:]
    @MainActor static func harHistorikk(_ id: String, _ message: Message) -> Bool {
        if let svar = historikkCache[id] { return svar }
        let svar = visning(id, message).map { Historikk.finnes(i: $0) } ?? false
        if historikkCache.count > 60 { historikkCache.removeAll() }
        historikkCache[id] = svar
        return svar
    }

    /// E-posten uten Brevs rydding. Ren tekst som `SitatTekst` har ryddet, vises nøyaktig som den kom (Tor 9.12.2026)
    @MainActor static func originalVisning(_ id: String, _ message: Message) -> String {
        let html = visning(id, message) ?? ""
        guard message.htmlBody == nil, html.hasPrefix(SitatTekst.markør) else { return html }
        return SitatTekst.original(message.textBody ?? "")
    }

    /// Samme HTML som leseren får, til Ferdigstiller (Tor 23.12.2026). Må gi nøyaktig det `visning` og `medEmne` gir.
    @MainActor static func htmlTilLeseren(_ item: MailItem, _ message: Message) async -> String? {
        let id = item.id, emne = item.subject
        return await Task.detached(priority: .utility) { () -> String? in
            guard let html = ReaderView.visningsHTML(id, message) else { return nil }
            let inv = Invitation.første(i: message)
            return Historikk.medEmne(html, emne, erInvitasjon: inv != nil, notater: inv?.notes)
        }.value
    }

    nonisolated static func visningsHTML(_ id: String, _ message: Message) -> String? {
        // Utgaven med bildene inni når den finnes, som på iPhone: før hentet Mac-en bildene fra nettet ved hver åpning,
        // og teksten flyttet seg når de kom (Tor 23.12.2026)
        let html = message.htmlBody.flatMap { $0.isEmpty ? nil : (BodyDisk.inlinedHTML(id) ?? $0) }
        let bilder = message.attachments.filter { $0.contentType.lowercased().hasPrefix("image/") }
        var brukt = Set<String>()
        var ut = html ?? ""
        if html != nil, ut.contains("cid:") {
            for part in bilder + message.cids {
                guard let raw = part.contentId, let data = part.decodedData() else { continue }
                let id = raw.trimmingCharacters(in: CharacterSet(charactersIn: "<> "))
                guard ut.contains("cid:" + id) else { continue }
                let type = part.contentType.split(separator: ";").first.map(String.init) ?? "image/png"
                ut = ut.replacingOccurrences(of: "cid:" + id, with: "data:\(type);base64," + data.base64EncodedString())
                brukt.insert(id)
            }
        }
        let løse = bilder.filter { part in
            guard let id = part.contentId?.trimmingCharacters(in: CharacterSet(charactersIn: "<> ")) else { return true }
            return !brukt.contains(id)
        }
        // Ren tekst med sitert historikk ryddes og vises som HTML, som på iPhone (Tor 9.12.2026: «uleselig»)
        let sitat = html == nil ? SitatTekst.html(message.textBody ?? "") : nil
        guard html != nil || !løse.isEmpty || sitat != nil else { return nil }
        if html == nil {
            let tekst = RenTekst.ryddet(message.textBody ?? "")
                .replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            ut = sitat ?? "<div style=\"white-space: pre-wrap\">\(tekst)</div>"
        }
        for part in løse {
            guard let data = part.decodedData() else { continue }
            let type = part.contentType.split(separator: ";").first.map(String.init) ?? "image/jpeg"
            ut += "<div class=\"brev-bilde\"><img src=\"data:\(type);base64,\(data.base64EncodedString())\"></div>"
        }
        return ut
    }

    private func vedlegg(_ message: Message) -> [MessagePart] {
        message.attachments.filter { !Self.erKalender($0) && ($0.filename != nil || $0.disposition?.lowercased() == "attachment") }
    }

    private func nyEpost(_ adresse: String) {
        compose { _ in
            var c = ComposeContext.new(accountID: item.accountID)
            c.to = adresse
            return c
        }
    }

    private func compose(_ make: @escaping (Message?) -> ComposeContext) {
        åpneSvar(make(message), for: item)
    }

    /// Svar og videresend: er teksten ikke hentet ennå, hentes den først, så sitatet, teksten og vedleggene
    /// blir med (feiljakt gk-brev-30, 13.12.2026)
    private func skriv(_ make: @escaping (Message) -> ComposeContext) {
        if let message { åpneSvar(make(message), for: item); return }
        Task {
            guard let m = await mail.hentForSkriving(item, feiltekst: "Fikk ikke hentet e-posten") else { return }
            åpneSvar(make(m), for: item)
        }
    }

    /// I hovedvinduet står svaret under e-posten (som i Gmail); i et eget e-postvindu åpnes et skrivevindu
    private func åpneSvar(_ context: ComposeContext, for del: MailItem) {
        if iEgetVindu || context.replyItem == nil && context.subject.isEmpty && context.body.isEmpty {
            openWindow(id: "compose", value: state.newCompose(context))
        } else {
            withAnimation(.snappy) { state.svarInline(context, itemID: del.id, openWindow: openWindow, mail: mail) }
        }
    }

    /// Svar på en annen e-post i samme tråd (henter innholdet først, så sitatet blir riktig)
    private func svarPå(_ del: MailItem, alle: Bool) {
        Task {
            var m = del.id == item.id ? message : nil
            if m == nil { m = await mail.hentForSkriving(del, feiltekst: "Fikk ikke hentet e-posten") }
            guard let m else { return }
            åpneSvar(.reply(del, m, all: alle), for: del)
        }
    }

    private func videresend(_ del: MailItem) {
        Task {
            var m = del.id == item.id ? message : nil
            if m == nil { m = await mail.hentForSkriving(del, feiltekst: "Fikk ikke hentet e-posten") }
            guard let m else { return }
            åpneSvar(.forward(del, m), for: del)
        }
    }

    /// Flytt e-posten (til en mappe eller tilbake til innboksen): raden glir ut av lista, og neste e-post vises.
    /// I eget vindu lukkes vinduet.
    private func flytt(_ handling: @escaping (MailItem) async -> Void) {
        let denne = item
        if iEgetVindu {
            remove([denne], som: .move, handling)
        } else {
            state.fjern([denne], som: .move, handling)
        }
    }

    /// Arkiver/slett fra verktøylinja: samme vei som lista (E, Delete, meny) – neste rad i lista slik den vises
    /// (samtaler som én rad), og innstillingen «Etter arkivering» følges. Før valgte den naboen i en flat liste,
    /// som kunne gi «Ingen e-post valgt» (gk-brevmac-07, 13.12.2026).
    private func remove(_ mål: [MailItem], som: SwipeAction, _ handling: @escaping (MailItem) async -> Void) {
        if iEgetVindu {
            Task { for i in mål { await handling(i) } }
            lukkVindu()
            return
        }
        // Raden du ser på er med, også når den ikke selv flyttes (f.eks. ditt eget svar i Sendt øverst i samtalen)
        state.fjern(mål, som: som, ogsåRader: [item.id], handling)
    }
}

/// HTML-e-post. Lenker åpnes i nettleseren, ikke i appen. Skript er slått av.
struct MacHTMLView: NSViewRepresentable {
    let html: String
    /// HTML som legges til helt nederst (svar-knappene)
    var bunn: String = ""
    /// I samtalevisningen: hele e-posten vises uten egen rulling, og rullingen går til samtalen
    var fullHøyde = false
    /// Skjul den siterte historikken under svaret (se Historikk)
    var skjulHistorikk = false
    /// Rydd historikken (Historikk.ryddJS); av for «Vis original»
    var rydd = true
    /// E-postens id når den kan være satt opp på forhånd (Ferdigstiller, Tor 23.12.2026)
    var ferdigID: String? = nil
    /// E-posten er ferdig satt opp og synlig
    var onVist: (() -> Void)? = nil
    @State private var høyde: CGFloat?
    private var høydeNøkkel: String? { ferdigID.map { HTMLHeightCache.nøkkel($0, skjul: skjulHistorikk) } }
    /// Klikk på lenke: true = håndtert her (f.eks. avmelding), false = åpnes i nettleseren
    /// Lenken musa er over (nil når den går av), så den kan vises nederst i vinduet
    var onHover: (String?) -> Void = { _ in }
    var onLink: (URL) -> Bool = { _ in false }
    @Environment(\.colorScheme) private var scheme

    func makeCoordinator() -> Coordinator { Coordinator() }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: WKWebView, context: Context) -> CGSize? {
        guard fullHøyde else { return nil }
        return CGSize(width: proposal.width ?? 600, height: høyde ?? ferdigID.flatMap { HTMLHeightCache.start($0, skjul: skjulHistorikk) } ?? 200)
    }

    func makeNSView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        // Appens eget skript (e-postens skript er av): melder hvilken lenke musa er over
        let js = """
        document.addEventListener('mouseover', e => { const a = e.target.closest && e.target.closest('a[href]');
          window.webkit.messageHandlers.lenke.postMessage(a ? a.href : ''); });
        document.addEventListener('mouseleave', () => window.webkit.messageHandlers.lenke.postMessage(''));
        document.addEventListener('toggle', () => window.webkit.messageHandlers.lenke.postMessage('brev-handling:hoyde'), true);
        (function () {
          var t = null;
          function mål() { clearTimeout(t); t = setTimeout(function () { window.webkit.messageHandlers.lenke.postMessage('brev-handling:hoyde'); }, 150); }
          document.addEventListener('load', function (e) { if (e.target && e.target.tagName === 'IMG') mål(); }, true);
          var bredde = 0;
          if (window.ResizeObserver && document.body) new ResizeObserver(function (l) {
            var b = Math.round(l[0].contentRect.width); if (b !== bredde) { bredde = b; mål(); }
          }).observe(document.body);
        })();
        """
        config.userContentController.addUserScript(WKUserScript(source: js, injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: true, in: .defaultClient))
        // Lange mottakerlister i sitert historikk foldes sammen (Tor 7.12.2026)
        if rydd {
            config.userContentController.addUserScript(WKUserScript(source: Historikk.ryddJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
            config.userContentController.addUserScript(WKUserScript(source: Historikk.mottakereJS, injectionTime: .atDocumentEnd,
                                                                    forMainFrameOnly: true, in: .defaultClient))
            // «Ryddet av Brev · Vis original · Kilde …» over svarknappene når noe ble endret (Tor 7.12.2026)
            config.userContentController.addUserScript(WKUserScript(source: Self.ryddetLinjeJS, injectionTime: .atDocumentEnd,
                                                                    forMainFrameOnly: true, in: .defaultClient))
        }
        config.userContentController.addUserScript(WKUserScript(source: Self.mørkSjekkJS, injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: true, in: .defaultClient))
        config.userContentController.addUserScript(WKUserScript(source: Self.klarJS, injectionTime: .atDocumentEnd,
                                                                forMainFrameOnly: true, in: .defaultClient))
        config.userContentController.add(LenkeMottaker(context.coordinator), contentWorld: .defaultClient, name: "lenke")
        let view = SamtaleWebView(frame: NSRect(x: 0, y: 0, width: Ferdigstiller.bredde, height: 600), configuration: config)
        view.alphaValue = 0   // vises når teksten er ferdig satt opp (Coordinator.visNårKlar)
        view.sendRullingVidere = fullHøyde
        view.navigationDelegate = context.coordinator
        view.setValue(false, forKey: "drawsBackground")
        return view
    }

    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.onLink = onLink
        context.coordinator.onVist = onVist
        context.coordinator.onHover = onHover
        let nøkkel = høydeNøkkel
        context.coordinator.høyde = { h in
            if abs(h - (høyde ?? 0)) > 1 { høyde = h }
            if let nøkkel { HTMLHeightCache.set(nøkkel, h) }
        }
        // Uendret siden sist: ikke bygg siden på nytt (Historikk.skjult kjører regulære uttrykk over hele
        // e-posten, og dette skjedde for hver e-post i samtalen ved hver tegning, gj-b14-02)
        let inn = Coordinator.Inn(html: html, bunn: bunn, skjul: skjulHistorikk, mørk: scheme == .dark)
        guard context.coordinator.sisteInn != inn else { return }
        context.coordinator.sisteInn = inn
        let slutt = Self.slutt(bunn), mørk = scheme == .dark
        let side: Data
        if rydd, let id = ferdigID,
           let ferdig = BodyDisk.lesFerdig(id, skjul: skjulHistorikk, versjon: Ferdigstiller.versjon, bytes: html.utf8.count,
                                           slutt: slutt.utf8.count, mørk: mørk) {
            side = ferdig
        } else {
            side = Data((Self.start(skjul: skjulHistorikk, mørk: mørk)
                         + (skjulHistorikk ? Historikk.skjult(html) : html) + slutt).utf8)
        }
        guard context.coordinator.loaded != side else { return }
        context.coordinator.loaded = side
        context.coordinator.last(view, side)
        context.coordinator.startVakt(view)
    }

    /// Leseren slik Ferdigstiller trenger den: samme HTML, stil og skript som her
    static var tilFerdigstiller: Ferdigstiller.Leser {
        .init(html: { await ReaderView.htmlTilLeseren($0, $1) },
              ramme: { item, skjul, historikk in
                  .init(start: start(skjul: skjul, mørk: false),
                        slutt: slutt(ReaderView.svarKnapperHTML(item, visHistorikk: skjul && historikk)))
              },
              skript: [Historikk.ryddJS, Historikk.mottakereJS, ryddetLinjeJS], mål: Historikk.målJS,
              stil: start(skjul: true, mørk: false))
    }

    /// Sier fra når ryddingen er gjort og siden er lagt ut, så e-posten kan vises
    private static let klarJS = "requestAnimationFrame(function () { window.webkit.messageHandlers.lenke.postMessage('brev-handling:klar'); });"

    /// Linja nederst når e-posten vises uendret
    static let originalLinje = "<div class=\"brev-ryddet\"><span>Original, uendret</span>"
        + "<a href=\"brev-handling:original\">Vis ryddet</a><a href=\"brev-handling:kilde\">Kilde …</a></div>"

    /// Legger inn «Ryddet av Brev»-linja når ryddingen endret noe (kjøres etter ryddeskriptene)
    static let ryddetLinjeJS = """
    (function () {
      var d = document.documentElement;
      if (d.getAttribute('data-brev-endret') !== '1' || document.querySelector('.brev-ryddet')) return;
      var l = document.createElement('div'); l.className = 'brev-ryddet';
      l.innerHTML = '<span>Ryddet av Brev</span><a href="brev-handling:original">Vis original</a><a href="brev-handling:kilde">Kilde …</a>';
      var s = document.querySelector('.brev-svar');
      if (s) s.parentNode.insertBefore(l, s); else document.body.appendChild(l);
    })();
    """

    /// Hvor mye fargene snus i mørk modus, så hvit havner på nøyaktig vinduets mørke bakgrunn
    /// (bildene snus tilbake). Samme metode som på iPhone (HTMLView.invertLevel).
    private static let invertNivå: (p: Double, kontrast: Double) = {
        var r: CGFloat = 0.12, g: CGFloat = 0.12, b: CGFloat = 0.12
        NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
            NSColor.textBackgroundColor.usingColorSpace(.sRGB)?.getRed(&r, green: &g, blue: &b, alpha: nil)
        }
        let p = max(0.75, min(1, 1 - Double(r + g + b) / 3))
        return (p, 1 / (2 * p - 1))
    }()

    /// Mørk modus: e-poster som selv er mørke snus ikke (som på iPhone)
    static let mørkSjekkJS = """
    (function () {
      var d = document.documentElement, b = document.body;
      if (!b || !d.classList.contains('brev-dark')) return;
      function lum(c) {
        var m = (c || '').match(/[\\d.]+/g); if (!m || m.length < 3) return -1;
        if (m.length > 3 && +m[3] < 0.5) return -1;
        return (0.299 * m[0] + 0.587 * m[1] + 0.114 * m[2]) / 255;
      }
      var els = Array.prototype.slice.call(b.querySelectorAll('table,div,center')).slice(0, 8);
      for (var i = 0; i < els.length; i++) {
        if (els[i].closest('.brev-svar,.brev-ryddet')) continue;
        var l = lum(getComputedStyle(els[i]).backgroundColor);
        if (l >= 0) { if (l < 0.35) d.classList.remove('brev-dark'); break; }
      }
    })();
    """

    private static func slutt(_ bunn: String) -> String { bunn + "</body></html>" }

    private static func start(skjul: Bool, mørk: Bool) -> String {
        let p = String(format: "%.3f", invertNivå.p)
        let c = String(format: "%.3f", invertNivå.kontrast)
        return """
        <!doctype html><html class="\(mørk ? "brev-dark" : "")"><head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
          :root { color-scheme: light; }
          body { font: -apple-system-body; font-size: 14px; margin: 20px; word-wrap: break-word; background: #fff; color: #111; }
          .brev-svar { all: initial; display: flex !important; justify-content: center; gap: 8px; margin: 28px 0 12px !important;
                       clear: both; font: 13px -apple-system, sans-serif; }
          .brev-svar a { all: unset; cursor: pointer; padding: 6px 14px; border-radius: 999px; font: 500 13px -apple-system, sans-serif;
                         color: #0a63d6 !important; background: rgba(10, 99, 214, 0.10); }
          .brev-svar a:hover { background: rgba(10, 99, 214, 0.18); }
          .brev-ryddet { all: initial; display: flex !important; justify-content: center; gap: 14px; margin: 24px 0 0 !important;
                         clear: both; font: 12px -apple-system, sans-serif; color: #6b7280; }
          .brev-ryddet a { all: unset; cursor: pointer; color: #0a63d6 !important; }
          img { max-width: 100% !important; height: auto !important; }
          .brev-bilde { margin: 16px 0 !important; }
          .brev-bilde img { display: block; width: 100%; border-radius: 8px; }
          table { max-width: 100% !important; }
          blockquote { border-left: 3px solid #ccd; margin-left: 0; padding-left: 10px; color: #556; }
          html.brev-dark { filter: invert(\(p)) hue-rotate(180deg); }
          html.brev-dark img:not([style*="background-image"] img), html.brev-dark video, html.brev-dark picture img,
          html.brev-dark [style*="background-image"], html.brev-dark [background] {
            filter: invert(1) contrast(\(c)) hue-rotate(180deg);
          }
          \(skjul ? Historikk.skjulCSS : "")
        </style></head><body>
        """
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var onHover: (String?) -> Void = { _ in }
        var loaded: Data?
        var onLink: (URL) -> Bool = { _ in false }

        func last(_ web: WKWebView, _ side: Data) {
            web.load(side, mimeType: "text/html", characterEncodingName: "utf-8", baseURL: URL(string: "about:blank")!)
        }

        // MARK: Vises først når den er ferdig ryddet og målt, som på iPhone (Tor 23.12.2026)
        private var vist = false
        var onVist: (() -> Void)?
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
            web.alphaValue = 1
            onVist?()
            if web.window != nil { Ferdigstiller.bredde = web.bounds.width }
        }

        func visNårKlar(_ web: WKWebView) {
            guard !vist, !sjekker else { return }
            sjekker = true
            let bredde = web.bounds.width
            web.evaluateJavaScript(Historikk.målJS) { [weak self, weak web] svar, _ in
                if (web as? SamtaleWebView)?.sendRullingVidere == true, let h = svar as? Double { self?.høyde?(CGFloat(h)) }
                Task { @MainActor [weak self, weak web] in
                    try? await Task.sleep(for: .milliseconds(20))
                    guard let self, let web else { return }
                    self.sjekker = false
                    if web.window != nil, web.bounds.width == bredde { self.vis(web) } else { self.visNårKlar(web) }
                }
            }
        }
        var høyde: ((CGFloat) -> Void)?
        struct Inn: Equatable { let html: String; let bunn: String; let skjul: Bool; let mørk: Bool }
        var sisteInn: Inn?

        /// Nettprosessen ble avsluttet (minnemangel): last e-posten på nytt i stedet for å vise den tom, som på iPhone
        private var omlastinger = 0
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            guard omlastinger < 3, let loaded else { return }
            omlastinger += 1
            last(webView, loaded)
        }

        /// Måler hele siden (skript fra appen kjører selv om e-postens egne skript er slått av)
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            visNårKlar(webView)
            guard (webView as? SamtaleWebView)?.sendRullingVidere == true else { return }
            for forsinkelse in [0.0, 0.4, 1.5] {   // bilder kan laste etterpå
                DispatchQueue.main.asyncAfter(deadline: .now() + forsinkelse) { [weak self, weak webView] in
                    webView?.evaluateJavaScript(Historikk.målJS) { svar, _ in
                        if let h = svar as? Double { self?.høyde?(CGFloat(h)) }
                    }
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
            // Høyreklikk → «Last ned bilde» / «Last ned lenket fil»: lagres i Nedlastinger. Før havnet den i
            // «skal ikke navigere»-grenen under og ble avbrutt (Tor 21.12.2026)
            if action.shouldPerformDownload {
                decisionHandler(.download)
                return
            }
            if action.navigationType == .linkActivated, let url = action.request.url {
                // Bare vanlige lenker åpnes utenfor Brev: aldri file:, smb:, vnc: o.l. fra en e-post (gjennomgangen 7.12.2026)
                if !onLink(url), ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") {
                    NSWorkspace.shared.open(url)
                }
                decisionHandler(.cancel)
            } else if action.targetFrame?.isMainFrame == false {
                decisionHandler(.allow)   // innhold i rammer inne i e-posten
            } else if action.navigationType == .other, ["about", "data"].contains(action.request.url?.scheme?.lowercased() ?? "about") {
                decisionHandler(.allow)   // selve e-posten (lastet med loadHTMLString)
            } else {
                // Skjema, meta refresh og omdirigering skal ikke kunne sende e-postvisningen til en nettside
                decisionHandler(.cancel)
            }
        }

        func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
            download.delegate = MacNedlaster.delt
        }

        func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
            download.delegate = MacNedlaster.delt
        }
    }
}


/// WKWebView som sender rullingen videre til samtalen rundt (i stedet for å svelge den)
final class SamtaleWebView: WKWebView {
    var sendRullingVidere = false
    override func scrollWheel(with event: NSEvent) {
        if sendRullingVidere { nextResponder?.scrollWheel(with: event) } else { super.scrollWheel(with: event) }
    }
}

/// Verktøylinja bare på den valgte e-posten i samtalen
struct BetingetVerktøylinje<Innhold: ToolbarContent>: ViewModifier {
    let vis: Bool
    @ToolbarContentBuilder let innhold: () -> Innhold
    func body(content: Content) -> some View {
        if vis { content.toolbar { innhold() } } else { content }
    }
}

/// Hele samtalen etter hverandre, eldste øverst og den nyeste åpen nederst, som i Spark og på iPhone
/// (Tor 3.12.2026). Klikk på en lukket e-post for å åpne den, på avataren for å lukke den.
struct MacSamtaleView: View {
    let item: MailItem
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var state: MacState
    @State private var åpne: Set<String> = []
    /// Signaturen samtalen sist ble regnet ut for (yt-brev-09)
    @State private var samtaleSignatur: Int?
    /// E-postene som var i samtalen da den ble åpnet, og svar som kom etterpå og ikke er sett (Tor 8.12.2026)
    @State private var kjente: Set<String>?
    /// «↑ N eldre i samtalen» øverst til den eldste er sett (Tor 10.12.2026)
    @State private var visEldre = false
    @State private var eldsteSynlig = false
    /// E-posten samtalen åpnes på, holdt øverst til Tor selv ruller – som på iPhone (Tor 23.12.2026)
    @State private var mål: String?
    @State private var holderMål = false
    @State private var hold = Samtalehold()
    @State private var nyeSvar: [String] = []
    /// Samtalen vises i ett når teksten er ferdig, så kortene ikke bygges mens du ser på – som på iPhone (Tor 23.12.2026)
    @State private var klar = false
    /// Magasin (Tor 13.12.2026): emnet stort i serif, med datoen over
    @Environment(\.brevMagasin) private var magasin

    /// Samtalen med svarene dine fra Sendt, eldste først. Mellomlagret og regnet ut på nytt bare når
    /// e-postene endres – før ble den regnet ut ved hver tegning, i tillegg én gang per e-post i samtalen
    /// (hakking i lange samtaler, gj-b14-02).
    @State private var samtaleLagret: [MailItem]?
    private var samtale: [MailItem] { samtaleLagret ?? mail.samtale(for: item) }
    /// Åpnet fra Sendt: da er det svaret ditt som skal vises, ikke det du svarte på
    private var iSendt: Bool { mail.scope == .folder(.sent) }
    /// Åpnet fra et søk: da er det treffet som skal vises (Tor 23.12.2026)
    private var fraSøk: Bool { !mail.searchedText.isEmpty && mail.searchResults.contains { $0.id == item.id } }

    private func holdMål(_ rull: ScrollViewProxy, _ deler: [MailItem]) {
        guard holderMål, let mål, deler.first?.id != mål else { return }
        var uten = Transaction()
        uten.disablesAnimations = true
        hold.holdt()
        withTransaction(uten) { rull.scrollTo(mål, anchor: .top) }
    }

    /// Må teksten hentes fra serveren, vises samtalen likevel etter et sekund
    private func visUansett() async {
        try? await Task.sleep(for: .seconds(1))
        klar = true
    }

    /// Hvilke kort som står åpne (egen funksjon, så kompilatoren klarer uttrykket – bygget 17.12 feilet)
    private func erÅpen(_ del: MailItem, bareSvar: Bool, nyeste: String?) -> Bool {
        if bareSvar { return åpne.contains(del.id) }
        // I Sendt: e-posten du sendte står åpen, de andre lukket (Tor 17.12.2026)
        if iSendt { return del.id == item.id || åpne.contains(del.id) }
        return del.id == nyeste || !del.isSeen || åpne.contains(del.id)
    }

    var body: some View {
        let samtale = self.samtale
        // Reaksjoner vises som merker under e-posten de hører til, ikke som egne e-poster (Tor 6.12.2026)
        let deler = Reaksjon.utenReaksjoner(samtale)
        let nyesteFørst = Array(samtale.reversed())
        let nyeste = deler.last?.id
        let ider = Set(deler.compactMap { $0.info.messageId?.description })
        let utgående = mail.outgoing(inThreadWith: ider, except: ider)
        ScrollViewReader { rull in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    samtaleTopp
                    // Alle vedleggene i samtalen på ett sted, og om de ligger i møtet (Tor 9.12.2026)
                    if deler.count > 1 {
                        SamtaleVedlegg(samtale: deler) { del in
                            holderMål = false
                            withAnimation(.snappy) {
                                åpne.insert(del.id)
                                rull.scrollTo(del.id, anchor: .top)
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 8)
                    }
                    let bareSvar = MailStore.svarOppsummering(deler) != nil
                    ForEach(deler) { del in
                        // Bare møtesvar: alle er korte linjer til du klikker på en (Tor 16.12.2026)
                        let åpen = erÅpen(del, bareSvar: bareSvar, nyeste: nyeste)
                        ReaderView(item: del, iSamtale: true, verktøylinje: del.id == item.id,
                                   åpen: åpen,
                                   moteSvar: bareSvar,
                                   onVeksle: {
                                       holderMål = false
                                       withAnimation(.snappy) {
                                           if åpne.contains(del.id) { åpne.remove(del.id) } else { åpne.insert(del.id) }
                                       }
                                   },
                                   skjulHistorikk: deler.count > 1,
                                   samtaleListe: nyesteFørst,
                                   onKlar: { if bareSvar || del.id == (iSendt || fraSøk ? item.id : nyeste) { klar = true } })
                            .id(del.id)
                            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("samtale")).minY } action: { _ in
                                if del.id == mål { holdMål(rull, deler) }
                            }
                            // Nytt svar rullet fram: boblen trengs ikke lenger
                            .onScrollVisibilityChange(threshold: 0.25) { synlig in
                                if synlig, nyeSvar.contains(del.id) {
                                    withAnimation(.snappy) { nyeSvar.removeAll { $0 == del.id } }
                                }
                                if del.id == deler.first?.id { eldsteSynlig = synlig }
                                if synlig, del.id == deler.first?.id, visEldre, !holderMål {
                                    withAnimation(.snappy) { visEldre = false }
                                }
                            }
                        Divider().padding(.horizontal, 20)
                    }
                    // Svaret ditt står i samtalen med en gang, før det er hentet fra Sendt (Tor 2.12.2026)
                    utgaendeRader(utgående)
                    // Svaret skrives her, under samtalen, som i Gmail (Tor 3.12.2026)
                    if let svar = state.inlineSvar, deler.contains(where: { $0.id == svar.itemID }),
                       let ctx = state.composeContexts[svar.id] {
                        MacComposeView(windowID: svar.id, initial: ctx, inline: true)
                            .id(svar.id)
                            .frame(minHeight: 420)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator))
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    Color.clear.frame(height: 1).id("bunn")
                }
                .coordinateSpace(.named("samtale"))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in holdMål(rull, deler) }
            }
            .opacity(klar ? 1 : 0)
            .task { await visUansett() }
            .background(.background)
            .onScrollPhaseChange { _, fase in if hold.torRuller(fase) { holderMål = false } }
            // Arkiverte e-poster tidligere i samtalen hentes og legges øverst, som i Spark (Tor 9.12.2026)
            .task(id: item.id) { await mail.hentTidligereISamtale(item) }
            .onChange(of: state.inlineSvar) { _, ny in
                guard let ny else { return }
                holderMål = false
                // Rull så hele svarfeltet synes, også når det vokser etter at det er tegnet (signatur, sitat).
                // Før rullet den bare til bunnen 0,15 s etter, og svarfeltet lå halvveis under kanten
                // (Tor 21.12.2026: «åpnet nytt vindu helt i bunn istedenfor å scrolle ned til det»).
                for forsinkelse in [0.15, 0.45, 0.9] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + forsinkelse) {
                        guard state.inlineSvar?.id == ny.id else { return }
                        withAnimation(.snappy) { rull.scrollTo(ny.id, anchor: .top) }
                    }
                }
            }
            // Svar som kommer mens samtalen er åpen: nederst med en gang, og boblen sier fra (Tor 8.12.2026)
            .onChange(of: deler.map(\.id)) { _, ny in
                guard let gamle = kjente else { kjente = Set(ny); return }
                // Eldre e-poster hentet fra arkivet er ikke nye svar (Tor 9.12.2026)
                let nyesteKjente = deler.filter { gamle.contains($0.id) }.map(\.date).max() ?? .distantPast
                let tilkomne = deler.filter { !gamle.contains($0.id) && $0.date > nyesteKjente }
                kjente = gamle.union(ny)
                guard !tilkomne.isEmpty else { return }
                withAnimation(.snappy) { nyeSvar += tilkomne.filter(NyeSvarBoble.erNyttSvar).map(\.id) }
            }
            .onChange(of: item.id) { _, _ in kjente = Set(deler.map(\.id)); nyeSvar = [] }
            .overlay(alignment: .bottom) { nyeSvarBoble(rull, deler) }
            .overlay(alignment: .top) {
                if visEldre, !eldsteSynlig, deler.count > 1, deler.first?.id != mål, let eldste = deler.first {
                    EldreBoble(antall: deler.firstIndex { $0.id == mål } ?? deler.count - 1) {
                        holderMål = false
                        withAnimation(.snappy) {
                            rull.scrollTo(eldste.id, anchor: .top)
                            visEldre = false
                        }
                    }
                }
            }
            .animation(klar ? .snappy : nil, value: visEldre)
            .task(id: mail.endringer) {
                // Litt etter siste endring (en ny endring avbryter ventingen)
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                // Samme e-poster som sist: bare lest/flagg/forhåndsvisning friskes opp (yt-brev-09)
                let signatur = mail.samtaleSignatur()
                let ny: [MailItem]
                if signatur == samtaleSignatur, let lagret = samtaleLagret {
                    ny = mail.ferske(lagret)
                } else {
                    ny = mail.samtale(for: item)
                    samtaleSignatur = signatur
                }
                if ny != samtaleLagret { samtaleLagret = ny }
            }
            .onAppear {
                if samtaleLagret == nil { samtaleLagret = samtale }
                kjente = Set(deler.map(\.id))
                // Det som var ulest da samtalen ble åpnet, holdes åpent – ellers lukket kortene seg selv
                // etter ett sekund, når lista merket dem som lest
                if !iSendt { åpne.formUnion(deler.filter { !$0.isSeen }.map(\.id)) }
                if fraSøk { åpne.insert(item.id) }
                guard let nyeste, MailStore.svarOppsummering(deler) == nil else { klar = true; return }
                mål = iSendt || fraSøk ? item.id : nyeste
                holderMål = true
                visEldre = true
                holdMål(rull, deler)
            }
        }
    }

    @ViewBuilder private func nyeSvarBoble(_ rull: ScrollViewProxy, _ deler: [MailItem]) -> some View {
        let nye = deler.filter { nyeSvar.contains($0.id) }
        if !nye.isEmpty {
            NyeSvarBoble(nye: nye) {
                holderMål = false
                withAnimation(.snappy) {
                    rull.scrollTo(nye[0].id, anchor: .top)
                    nyeSvar = []
                }
            }
        }
    }

    /// Dato og emne øverst i samtalen (delt ut av body 15.12.2026)
    @ViewBuilder private var samtaleTopp: some View {
        // Bare møtesvar: «Kanskje på 8 møter» som overskrift, som raden i lista (Tor 16.12.2026)
        let svar = MailStore.svarOppsummering(Reaksjon.utenReaksjoner(samtale))?.tittel
        // I Magasin står dato og emne i den blå toppen (Tor 23.12.2026)
        if !magasin || svar != nil {
            Text(svar ?? item.subject)
                .font(magasin ? Magasin.serif(22) : .title2.weight(.semibold))
                .textSelection(.enabled)
                .padding(.horizontal, 20)
                .padding(.top, 20)
                .padding(.bottom, 8)
        } else {
            Color.clear.frame(height: 8)
        }
    }

    /// Svaret ditt i samtalen før det er hentet fra Sendt (delt ut av body 15.12.2026)
    @ViewBuilder private func utgaendeRader(_ utgående: [OutboxEntry]) -> some View {
        ForEach(utgående) { e in
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(systemName: e.delivered == true ? "paperplane.fill" : "clock").foregroundStyle(.green)
                    Text("Du").fontWeight(.semibold)
                    Text(e.textBody.replacingOccurrences(of: "\n", with: " ")).foregroundStyle(.secondary).lineLimit(1) // kutt-ok: forhåndsvisning av svaret ditt, hele teksten står i e-posten
                    Spacer()
                    Text(e.delivered == true ? "Sendt" : (e.scheduled == true ? "Planlagt" : "Sendes"))
                        .foregroundStyle(.secondary)
                }
                // Mottakerne som bobler, som i de andre e-postene (Tor 7.12.2026)
                let nyEpost: (String) -> Void = { adresse in
                    var c = ComposeContext.new(accountID: e.accountID)
                    c.to = adresse
                    mail.reopenCompose = c
                }
                if !e.recipients.isEmpty { MacMottakerLinje(etikett: "Til", adresser: e.recipients, nyEpost: nyEpost) }
                if !e.cc.isEmpty { MacMottakerLinje(etikett: "Kopi", adresser: e.cc, nyEpost: nyEpost) }
            }
            .font(.callout)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
    }
}


/// Tar imot «musa er over denne lenken» fra e-posten. Svak, så e-postvisningen kan frigjøres.
@MainActor
private final class LenkeMottaker: NSObject, WKScriptMessageHandler {
    weak var mål: MacHTMLView.Coordinator?
    init(_ mål: MacHTMLView.Coordinator) { self.mål = mål }
    func userContentController(_ c: WKUserContentController, didReceive message: WKScriptMessage) {
        let tekst = message.body as? String ?? ""
        if tekst == "brev-handling:klar" {
            if let web = message.webView { mål?.visNårKlar(web) }
            return
        }
        if tekst == "brev-handling:hoyde" {
            // Mottakerlista ble åpnet/lukket: mål høyden på nytt (Tor 7.12.2026)
            message.webView?.evaluateJavaScript(Historikk.målJS) { [weak self] svar, _ in
                if let h = svar as? Double { self?.mål?.høyde?(CGFloat(h)) }
            }
            return
        }
        mål?.onHover(tekst.isEmpty || tekst.hasPrefix("brev-handling:") ? nil : Self.vis(tekst))
    }
    /// Viser lenken uten sporingsinnpakning når den kan pakkes ut (samme rens som i teksten)
    static func vis(_ lenke: String) -> String {
        RenTekst.ekteAdresse(lenke)
    }
}
