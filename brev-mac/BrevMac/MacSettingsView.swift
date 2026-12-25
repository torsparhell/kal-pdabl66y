import SwiftUI

/// Brev → Innstillinger (⌘,), med faner som i Apple Mail
struct MacSettingsView: View {
    var body: some View {
        TabView {
            Tab("Kontoer", systemImage: "at") { AccountsPane() }
            Tab("Generelt", systemImage: "gearshape") { GeneralPane() }
            Tab("Signatur", systemImage: "signature") { SignaturePane() }
            Tab("Hurtigtaster", systemImage: "keyboard") { HurtigtasterPane() }
            Tab("Regler", systemImage: "wand.and.stars") { MacRulesPane() }
            Tab("Filtre", systemImage: "line.3.horizontal.decrease.circle") { MacFiltersPane() }
            Tab("Gjøreliste", systemImage: "checklist") { GjorelisteInnloggingView().formStyle(.grouped) }
        }
        .frame(width: 720, height: 520)
    }
}

// MARK: Generelt

private struct GeneralPane: View {
    @AppStorage(Nettleser.nokkel) private var lenkerIBrev = true
    @AppStorage(NesteGjoremalStore.visKey) private var visNesteGjoremal = true
    @EnvironmentObject var settings: SettingsStore
    @ObservedObject private var notifications = NotificationManager.shared
    @EnvironmentObject var mail: MailStore
    @State private var angre: Angring?

    var body: some View {
        Form {
            Picker("Utseende", selection: $settings.appearance) {
                Text("Automatisk").tag("system")
                Text("Lys").tag("light")
                Text("Mørk").tag("dark")
            }
            Toggle("Merk som lest når jeg velger en e-post", isOn: $settings.markReadOnOpen)
            // Samme valg som på iPhone (25.12.2026: virket på Macen, men kunne ikke endres)
            Picker("Etter arkiver/slett", selection: $settings.afterAction) {
                ForEach(AfterAction.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Åpne lenker i Brev (eget vindu, innloggingen huskes)", isOn: $lenkerIBrev)
            Toggle("Vis ett gjøremål øverst i innboksen", isOn: $visNesteGjoremal)
            Picker("Angre sending", selection: $settings.undoSendSeconds) {
                Text("Av").tag(0)
                Text("6 sekunder").tag(6)
                Text("10 sekunder").tag(10)
                Text("20 sekunder").tag(20)
                Text("30 sekunder").tag(30)
            }
            // Bilder i HTML-e-post, samme valg som på iPhone (Tor 12.12.2026, gj-b06-09)
            Section("Hent bilder på forhånd") {
                Picker("Hent bilder på forhånd", selection: $settings.bilderPaForhand) {
                    ForEach(BilderPaForhand.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
                .labelsHidden()
                Text(BilderPaForhand.forklaring)
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("Varsler") {
                Toggle("Antall uleste på ikonet i Dock", isOn: $settings.badgeUnread)
                if !notifications.authorized {
                    Button("Slå på varsler for Brev") { Task { await notifications.requestPermission() } }
                }
                Text("Varsel om ny e-post slås på per konto under Kontoer. "
                     + (PushAPI.aktiv ? "Ny e-post kommer med en gang. Brev sjekker også selv hvert 2. minutt mens appen er åpen."
                                      : "Brev sjekker hvert 30. sekund mens appen er åpen."))
                    .font(.callout).foregroundStyle(.secondary)
            }
            // Samme to valg om lista som på iPhone (Tor 22.12.2026)
            Section("E-postlista") {
                Slider(value: $settings.eposterPaSkjermen, in: ListeLuft.grenser) {
                    Text("Luft mellom e-postene")
                } minimumValueLabel: { Text("Luftig") } maximumValueLabel: { Text("Tett") }
                Toggle("Samle samtaler", isOn: $settings.groupThreads)
                Toggle("Fiken-knapp i innboksen", isOn: $settings.fikenILista)
            }
            // Samme valg som i Almanakk og på iPhone (Tor 23.12.2026)
            Section("Kalender") {
                Toggle("Foreslå hendelser fra e-post", isOn: $settings.suggestEvents)
                VaktsluttValg()
            }
            Section {
                Toggle("Arkiver i alle kontoene", isOn: $settings.mirrorArchive)
                HStack {
                    Button("Rydd opp nå") { Task { await mail.catchUpMirrorArchive(force: true) } }
                        .disabled(!settings.mirrorArchive || mail.mirrorRunning)
                    if mail.mirrorRunning { ProgressView().controlSize(.small) }
                }
                if let status = mail.mirrorStatus {
                    Text(status).font(.callout).foregroundStyle(.secondary)
                }
            } header: {
                Text("Samme e-post i flere kontoer")
            } footer: {
                Text("**Arkiverer eller sletter du**, skjer det samme med kopien i de andre innboksene.\n**«Rydd opp nå»** arkiverer det du alt har ryddet i den andre kontoen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                Toggle("Søk i vedlegg", isOn: $settings.sokIVedlegg)
                Button("Tøm nylige søk", systemImage: "minus.circle") { MailStore.aktiv?.clearRecentSearches() }
            } header: {
                Text("Søk")
            } footer: {
                Text("Finner også ord som bare står inne i en PDF eller et annet vedlegg. Filnavn søkes det alltid i.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            VisningSeksjon(angre: $angre)
            Section {
                TextField("Fiken-adressen til NLF Oslo", text: $settings.fikenAddress)
                    .autocorrectionDisabled()
            } header: {
                Text("Fiken")
            } footer: {
                Text("Høyreklikk en faktura → **Send til Fiken**. E-posten videresendes hit med vedleggene.\n\n**Claude velger** hvilke e-poster som får valget.\nAvsender, emne, filnavn og litt av teksten sendes dit av seg selv når e-posten ligner et bilag. Det gjelder bare kasserer-kontoen.")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section {
                // Samme valg som på iPhone (Tor 3.12.2026)
                Toggle("Gjør handlingen med en gang", isOn: $settings.directSwipe)
                Picker(settings.directSwipe ? "Mot venstre" : "Mot venstre (helt over)", selection: $settings.swipeLeftFirst) { swipeOptions }
                if !settings.directSwipe {
                    Picker("Mot venstre (ekstra knapp)", selection: $settings.swipeLeftSecond) { swipeOptions }
                }
                Picker(settings.directSwipe ? "Mot høyre" : "Mot høyre (helt over)", selection: $settings.swipeRightFirst) { swipeOptions }
                if !settings.directSwipe {
                    Picker("Mot høyre (ekstra knapp)", selection: $settings.swipeRightSecond) { swipeOptions }
                }
            } header: {
                Text("Sveip på styreflaten")
            } footer: {
                Text(settings.directSwipe
                     ? "Handlingen skjer idet du slipper, uten knapper i mellom."
                     : "Sveiper du helt over, skjer handlingen med en gang. Sveiper du litt, ser du begge knappene.")
                    .font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        .task { await notifications.refreshStatus() }
    }

    @ViewBuilder private var swipeOptions: some View {
        ForEach([SwipeAction.none, .archive, .trash, .toggleRead, .flag, .snooze]) { Text($0.title).tag($0) }
    }
}

// MARK: Signatur

private struct SignaturePane: View {
    @EnvironmentObject var accounts: AccountStore

    var body: some View {
        Form {
            ForEach(accounts.accounts) { account in
                Section(account.label.isEmpty ? account.email : account.label) {
                    SignatureField(account: account)
                }
            }
            Text("Signaturen settes inn nederst i nye e-poster og over sitatet når du svarer.")
                .font(.callout).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

private struct SignatureField: View {
    let account: Account
    @EnvironmentObject var accounts: AccountStore
    @State private var text = ""

    var body: some View {
        TextEditor(text: $text)
            .frame(minHeight: 70)
            .onAppear { text = account.signature ?? "" }
            // Lagres litt etter siste tastetrykk og når feltet forsvinner – ikke per tegn (feiljakt b11-02)
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(800))
                guard !Task.isCancelled else { return }
                lagre()
            }
            .onDisappear { lagre() }
    }

    private func lagre() {
        guard var updated = accounts.account(account.id) else { return }
        let ny: String? = text.isEmpty ? nil : text
        guard updated.signature != ny else { return }
        updated.signature = ny
        accounts.upsert(updated)
    }
}

// MARK: Kontoer

private struct AccountsPane: View {
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore
    @State private var selected: UUID?
    @State private var draft: Account?
    /// Kontoen du er i ferd med å slette – spør først (Tor 12.12.2026: minus slettet straks)
    @State private var sletterKonto: Account?

    var body: some View {
        HSplitView {
            VStack(spacing: 0) {
                List(selection: $selected) {
                    ForEach(accounts.accounts) { acc in
                        HStack {
                            Circle().fill(acc.isPaused ? Color.gray : acc.color).frame(width: 10, height: 10)
                            VStack(alignment: .leading) {
                                Text(acc.label)
                                Text(acc.isPaused ? "Pauset" : acc.email).font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        .tag(acc.id)
                    }
                }
                HStack(spacing: 0) {
                    Menu {
                        Button("sparhell.no") { add(.sparhell()) }
                        Button("Gmail") { add(.gmail()) }
                        Button("Annen IMAP-konto") { add(.blank()) }
                    } label: { Image(systemName: "plus") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .padding(6)
                    Button {
                        if let id = selected, let acc = accounts.account(id) { sletterKonto = acc }
                    } label: { Image(systemName: "minus") }
                    .buttonStyle(.borderless)
                    .disabled(selected == nil)
                    .help("Slett kontoen")
                    .padding(6)
                    .confirmationDialog("",
                                        isPresented: Binding(get: { sletterKonto != nil }, set: { if !$0 { sletterKonto = nil } }),
                                        titleVisibility: .hidden, presenting: sletterKonto) { acc in
                        Button("Slett kontoen fra Brev", role: .destructive) {
                            accounts.delete(acc)
                            mail.reset(acc.id)
                            selected = nil
                        }
                        Button("Avbryt", role: .cancel) {}
                    } message: { acc in
                        Text(acc.email)
                    }
                    Spacer()
                }
            }
            .frame(minWidth: 200, maxWidth: 240)

            Group {
                if let draft {
                    MacAccountEditor(account: draft, isNew: true) { self.draft = nil; selected = draft.id }
                        .id(draft.id)
                } else if let id = selected, let acc = accounts.account(id) {
                    MacAccountEditor(account: acc, isNew: false) {}
                        .id(acc.id)
                } else {
                    ContentUnavailableView("Velg en konto", systemImage: "at",
                                           description: Text("Eller legg til en med +."))
                }
            }
            .frame(minWidth: 420, maxWidth: .infinity)
        }
    }

    private func add(_ account: Account) {
        selected = nil
        draft = account
    }
}

private struct MacAccountEditor: View {
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var settings: SettingsStore
    @State private var account: Account
    @State private var password: String
    /// Slik kontoen var da skjemaet ble åpnet (eller sist lagret): bare det Tor selv har endret, lagres når siden lukkes.
    /// Var kontoen eller passordet endret på iPhone imens, ble det nye byttet ut med det gamle (kontroll 22.12.2026)
    @State private var foer: Account
    @State private var foerPassord: String
    @State private var status: String?
    @State private var working = false
    /// Lagret mens «Test tilkobling» gikk: testen skal ikke legge det gamle passordet tilbake (som på iPhone)
    private final class LagretUnderTest { var ja = false }
    @State private var lagretUnderTest = LagretUnderTest()
    let isNew: Bool
    let onSaved: () -> Void

    init(account: Account, isNew: Bool, onSaved: @escaping () -> Void) {
        _account = State(initialValue: account)
        // Husket noen sekunder: init kjøres ved hver tegning av Innstillinger (yt-brev-17/25)
        let passord = Keychain.passordTilSkjema(for: account.id) ?? ""
        _password = State(initialValue: passord)
        _foer = State(initialValue: account)
        _foerPassord = State(initialValue: passord)
        self.isNew = isNew
        self.onSaved = onSaved
    }

    var body: some View {
        Form {
            Section("Konto") {
                TextField("Kort navn", text: $account.label)
                TextField("Ditt navn (avsender)", text: $account.displayName)
                TextField("E-postadresse", text: $account.email)
                    .onChange(of: account.email) { old, new in
                        if account.username.isEmpty || account.username == old { account.username = new }
                    }
                LabeledContent("Farge") { KontoFargeValg(valgt: $account.colorIndex).frame(width: 220) }
            }

            if account.usesGoogleLogin {
                Section("Innlogging") {
                    HStack {
                        Text(password.isEmpty ? "Ikke logget inn" : "Logget inn")
                            .foregroundStyle(password.isEmpty ? .secondary : .primary)
                        Spacer()
                        Button(password.isEmpty ? "Logg inn med Google" : "Logg inn på nytt") {
                            Task { await signIn() }
                        }
                        .disabled(working)
                    }
                }
            } else {
                Section("Innlogging") {
                    TextField("Brukernavn", text: $account.username)
                    SecureField("Passord", text: $password)
                }
                Section("Servere") {
                    TextField("IMAP-server", text: $account.imapHost)
                    TextField("IMAP-port", value: $account.imapPort, format: .number.grouping(.never))
                    TextField("SMTP-server", text: $account.smtpHost)
                    TextField("SMTP-port", value: $account.smtpPort, format: .number.grouping(.never))
                }
            }

            Section("Innboks og sending") {
                Toggle("Vis alt fra innboksen (av = skjul bare dubletter)", isOn: Binding(
                    get: { !account.inboxHidden },
                    set: { account.hideInbox = $0 ? nil : true }))
                Picker("Svar og send fra", selection: $account.sendFromID) {
                    Text("Denne kontoen").tag(UUID?.none)
                    ForEach(accounts.accounts.filter { $0.id != account.id }) { other in
                        Text(other.email).tag(UUID?.some(other.id))
                    }
                }
                Toggle("Pause kontoen", isOn: Binding(
                    get: { account.isPaused },
                    set: { account.paused = $0 ? true : nil }))
                Toggle("Varsle om ny e-post", isOn: Binding(
                    get: { settings.notify(for: account.id).enabled },
                    set: { on in
                        var n = settings.notify(for: account.id)
                        n.enabled = on
                        settings.setNotify(n, for: account.id)
                        if on { Task { await NotificationManager.shared.requestPermission() } }
                    }))
            }

            Section {
                HStack {
                    if let status { Text(status).font(.callout) }
                    Spacer()
                    if working { ProgressView().controlSize(.small) }
                    Button("Test tilkobling") { Task { await test() } }
                        .disabled(working || !isComplete)
                    Button(isNew ? "Legg til" : "Lagre") { save() }
                        .keyboardShortcut(.defaultAction)
                        .disabled(!isComplete || working)   // testen legger det gamle passordet tilbake når den er ferdig
                }
            }
        }
        .formStyle(.grouped)
        // Bytter du konto, fane eller lukker vinduet, lagres det du har endret, som på iPhone (gk-brev-2-05). Før var det borte
        // hvis du ikke trykket Lagre (kontroll 22.12.2026). En konto som er slettet, legges ikke til igjen.
        .onDisappear {
            guard !isNew, isComplete, accounts.account(account.id) != nil else { return }
            if account != foer || password != foerPassord { save() }
        }
    }

    private var isComplete: Bool {
        !account.email.isEmpty && !account.username.isEmpty && !password.isEmpty
            && !account.imapHost.isEmpty && !account.smtpHost.isEmpty
    }

    private func save() {
        // Lokal kopi: også når siden er på vei bort (onDisappear), der @State ikke lenger tar imot endringer
        var ny = account
        if ny.label.isEmpty { ny.label = ny.email }
        // Signaturen endres i en egen fane: den som står der nå gjelder, ikke den fra da skjemaet ble åpnet
        if let nå = accounts.account(ny.id) { ny.signature = nå.signature }
        account = ny
        // Uendret passord skrives ikke: på en annen enhet kan det være byttet
        if isNew || password != foerPassord {
            lagretUnderTest.ja = working
            Keychain.setPassword(password, for: ny.id)
        }
        foer = ny
        foerPassord = password
        let wasPaused = accounts.account(ny.id)?.isPaused ?? false
        accounts.upsert(ny)
        mail.reset(ny.id)
        if ny.isPaused { mail.pause(ny.id) }
        if ny.inboxHidden { mail.hideInbox(ny.id) }
        if !ny.isPaused || wasPaused { Task { await mail.refresh() } }
        status = "Lagret."
        onSaved()
    }

    private func signIn() async {
        working = true
        defer { working = false }
        do {
            let result = try await GoogleAuth.signIn(hint: account.email, kreverKonto: false)
            account.email = result.email
            account.username = result.email
            password = result.refreshToken
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            status = "Logget inn som \(result.email). Trykk Lagre."
        } catch GoogleAuthError.cancelled {
        } catch {
            status = MailStore.describe(error)
        }
    }

    private func test() async {
        working = true
        // Passordet i feltet prøves, men det som lå i nøkkelringen settes tilbake etterpå: først Lagre
        // skal bytte det, ellers mistet kontoen et virkende passord ved en mislykket test (gj-b13-04)
        lagretUnderTest.ja = false
        let lagret = Keychain.password(for: account.id)
        defer {
            working = false
            if lagretUnderTest.ja { /* lagret imens – det nye passordet står */ }
            else if let lagret { Keychain.setPassword(lagret, for: account.id) } else { Keychain.deletePassword(for: account.id) }
        }
        Keychain.setPassword(password, for: account.id)
        do {
            let count = try await MailService(account: account).testConnection()
            status = "Virker: \(count) e-poster i innboksen, og sending er godkjent."
        } catch {
            status = MailStore.describe(error)
        }
    }
}
