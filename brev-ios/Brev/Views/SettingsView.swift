import SwiftUI

struct SettingsView: View {
    @AppStorage(Nettleser.nokkel) private var lenkerIBrev = true
    @AppStorage(NesteGjoremalStore.visKey) private var visNesteGjoremal = true
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore
    @EnvironmentObject var settings: SettingsStore
    @AppStorage(Theme.darkStyleKey) private var darkStyle = Theme.DarkStyle.spark.rawValue
    @AppStorage(Theme.fontStyleKey) private var fontStyle = Theme.FontStyle.spark.rawValue
    @EnvironmentObject var calendar: CalendarStore
    @Environment(\.dismiss) private var dismiss
    @State private var adding: Account?
    /// Kontoen du er i ferd med å slette – spør først (Tor 12.12.2026)
    @State private var sletterKonto: Account?
    @State private var endrer: EditMode = .inactive
    @State private var angre: Angring?

    private func setPaused(_ acc: Account, _ paused: Bool) {
        accounts.setPaused(acc.id, paused)
        if paused {
            mail.pause(acc.id)
        } else {
            Task { await mail.refresh() }
        }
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
        bodyDel1Lag1
    }

    // bodyDel1 er delt i biter så kompilatoren klarer den (15.12.2026) – rekkefølgen er den samme som før
    @ViewBuilder private var bodyDel1Kjerne: some View {
        List {
            bodyDel1Del1
            bodyDel1Del2
            bodyDel1Del3
            bodyDel1Del4
        }
    }

    /// Gjøreliste-innloggingen leses fra nøkkelringen; husket i to sekunder, så den ikke leses ved hver tegning
    /// mens innboksen oppdateres i bakgrunnen (yt-brev-17)
    private static var gjorelisteHusket: (verdi: String?, tid: Date)?
    private static func gjorelisteKonto() -> String? {
        if let h = gjorelisteHusket, Date().timeIntervalSince(h.tid) < 2 { return h.verdi }
        let verdi = GjorelisteInnlogging.innloggetSom
        gjorelisteHusket = (verdi, Date())
        return verdi
    }

    @ViewBuilder private var bodyDel1Del1: some View {
        Section("Kontoer") {
            ForEach(accounts.accounts) { acc in
                NavigationLink {
                    AccountEditView(account: acc, isNew: false)
                } label: {
                    HStack(spacing: 12) {
                        Circle().fill(acc.isPaused ? Color(.systemGray3) : acc.color).frame(width: 12, height: 12)
                        VStack(alignment: .leading) {
                            Text(acc.label).foregroundStyle(acc.isPaused ? .secondary : .primary)
                            Text(acc.email).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if acc.isPaused {
                            Text("Pauset").font(.subheadline).foregroundStyle(.secondary)
                        }
                        // Synlig knapp for pause/fortsett i tillegg til sveip (designgjennomgang 20.12.2026)
                        Button {
                            setPaused(acc, !acc.isPaused)
                        } label: {
                            Image(systemName: acc.isPaused ? "play.circle" : "pause.circle")
                                .font(.title3)
                                .foregroundStyle(acc.isPaused ? Color.green : Color.secondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(acc.isPaused ? "Slå på kontoen igjen" : "Sett kontoen på pause")
                    }
                }
                .swipeActions(edge: .leading) {
                    Button {
                        setPaused(acc, !acc.isPaused)
                    } label: {
                        Label(acc.isPaused ? "Slå på igjen" : "Pause",
                              systemImage: acc.isPaused ? "play.fill" : "pause.fill")
                    }
                    .tint(acc.isPaused ? .green : .orange)
                }
            }
            .onDelete { offsets in
                // Sletting av en konto kan ikke angres: spør først
                if let i = offsets.first, accounts.accounts.indices.contains(i) { sletterKonto = accounts.accounts[i] }
            }
            .onMove { accounts.move(from: $0, to: $1) }

            Menu {
                Button("sparhell.no") { adding = .sparhell() }
                Button("Gmail") { adding = .gmail() }
                Button("Annen IMAP-konto") { adding = .blank() }
            } label: {
                Label("Legg til konto", systemImage: "plus.circle.fill")
            }
        }

        Section {
            NavigationLink {
                SignaturesView()
            } label: {
                Label("Signatur", systemImage: "signature")
            }
            Picker(selection: $settings.undoSendSeconds) {
                Text("Av").tag(0)
                Text("6 sekunder").tag(6)
                Text("10 sekunder").tag(10)
                Text("20 sekunder").tag(20)
                Text("30 sekunder").tag(30)
            } label: {
                Label("Angre sending", systemImage: "arrow.uturn.backward")
            }
        } header: {
            Text("Skrive")
        } footer: {
            Text("Etter at du trykker send, holdes e-posten igjen så lenge, så du kan angre nederst på skjermen.")
        }

    }

    @ViewBuilder private var bodyDel1Del2: some View {
        Section {
            Toggle("Merk som lest når jeg åpner", isOn: $settings.markReadOnOpen)
            Toggle("Åpne lenker i Brev", isOn: $lenkerIBrev)
            Picker("Etter arkiver/slett", selection: $settings.afterAction) {
                ForEach(AfterAction.allCases) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Lesing")
        } footer: {
            Text("Langt trykk på en e-post lar deg titte på den uten at den blir merket som lest – uansett hva som er valgt her.")
        }

        // Bilder i HTML-e-post (Tor 12.12.2026, gj-b06-09): standard som før
        Section {
            Picker("Hent bilder på forhånd", selection: $settings.bilderPaForhand) {
                ForEach(BilderPaForhand.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Hent bilder på forhånd")
        } footer: {
            Text(BilderPaForhand.forklaring)
        }

        Section {
            Toggle("Gjør handlingen med en gang", isOn: $settings.directSwipe)
            if settings.directSwipe {
                swipePicker("Sveip mot venstre", $settings.swipeLeftFirst)
                swipePicker("Sveip mot høyre", $settings.swipeRightFirst)
            } else {
                swipePicker("Mot venstre (helt over)", $settings.swipeLeftFirst)
                swipePicker("Mot venstre (ekstra knapp)", $settings.swipeLeftSecond)
                swipePicker("Mot høyre (helt over)", $settings.swipeRightFirst)
                swipePicker("Mot høyre (ekstra knapp)", $settings.swipeRightSecond)
            }
        } header: {
            Text("Sveip")
        } footer: {
            if settings.directSwipe {
                Text("Et kort sveip holder – når fargen blir sterk, skjer handlingen idet du slipper. Ingen knapper.")
            } else {
                Text("Sveiper du helt over, skjer handlingen med en gang. Sveiper du litt, ser du begge knappene.")
            }
        }

        Section {
            Toggle("Foreslå hendelser fra e-post", isOn: $settings.suggestEvents)
            NavigationLink {
                CalendarSettingsView()
            } label: {
                Text("Kalendere")
            }
            VaktsluttValg()
            MaanedTilKanten()
        } header: {
            Text("Kalender")
        } footer: {
            Text("Brev foreslår en kalenderhendelse når en e-post foreslår et møte eller en dato. Er du logget inn i gjørelista, leser Claude et utdrag av e-posten for å finne møtet.")
        }

    }

    @ViewBuilder private var bodyDel1Del3: some View {
        Section {
            AppearancePicker()
            if settings.appearance != "light" {
                Picker("Mørk modus", selection: $darkStyle) {
                    ForEach(Theme.DarkStyle.allCases) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }
            }
            Picker("Skrift", selection: $fontStyle) {
                ForEach(Theme.FontStyle.allCases) { style in
                    Text(style.title)
                        .fontDesign(style.design)
                        .fontWeight(style.subjectWeight)
                        .tag(style.rawValue)
                }
            }
            .pickerStyle(.navigationLink)
        } header: {
            Text("Utseende")
        }

        Section {
            NavigationLink {
                NotificationSettingsView()
            } label: {
                Label("Varsler", systemImage: "bell.badge")
            }
            NavigationLink {
                WeatherSettingsView()
            } label: {
                LabeledContent {
                    Text(settings.showWeather ? "Yr" : "Av")
                } label: {
                    Label("Vær", systemImage: "cloud.sun")
                }
            }
        }

        Section {
            NavigationLink {
                GjorelisteInnloggingView()
            } label: {
                LabeledContent("Gjøreliste-konto", value: Self.gjorelisteKonto() ?? "Ikke logget inn")
            }
            Toggle("Ett gjøremål øverst i innboksen", isOn: $visNesteGjoremal)
            Toggle("Foreslå gjøremål fra e-post", isOn: $settings.suggestTasks)
        } header: {
            Text("Gjøremål")
        } footer: {
            Text("**Gjøremålet øverst:** valgt ut fra frister og hva du har gjort i dag. Trykk for å åpne, sirkelen huker av.\n**Forslag fra e-post:** du godkjenner, endrer eller avviser dem.\nLag selv: hold inne på en e-post.")
        }

        Section {
            TextField("Fiken-adressen til NLF Oslo", text: $settings.fikenAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        } header: {
            Text("Fiken")
        } footer: {
            Text("Fakturaer får knappen **Send til Fiken**. E-posten videresendes hit med vedleggene.\n\n**Claude velger** hvilke e-poster som får den.\nAvsender, emne, filnavn og litt av teksten sendes dit av seg selv når e-posten ligner et bilag. Det gjelder bare kasserer-kontoen.")
        }

        // Luften mellom e-postene, valgt som antall i stedet for piksler (Tor 22.12.2026)
        Section {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("E-poster på skjermen") {
                    Text(settings.eposterPaSkjermen, format: .number.precision(.fractionLength(1)).locale(Locale(identifier: "nb_NO")))
                        .monospacedDigit()
                }
                Slider(value: $settings.eposterPaSkjermen, in: ListeLuft.grenser) {
                    Text("E-poster på skjermen")
                } minimumValueLabel: {
                    Image(systemName: "rectangle.grid.1x2").foregroundStyle(.secondary).accessibilityHidden(true)
                } maximumValueLabel: {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.secondary).accessibilityHidden(true)
                }
                .accessibilityValue(settings.eposterPaSkjermen.formatted(.number.precision(.fractionLength(1))))
            }
        } footer: {
            Text("Færre e-poster gir mer luft mellom dem. Gjelder den ytre skjermen med vanlig tekststørrelse.")
        }

        Section {
            Toggle("Samle samtaler", isOn: $settings.groupThreads)
            Toggle("Fiken-knapp i innboksen", isOn: $settings.fikenILista)
        } footer: {
            Text("Svar på samme e-post vises som én rad i lista, med antallet ved datoen. Sveip arkiverer eller sletter hele samtalen.\n\nFiken-knappen står alltid inne i e-posten. Slå den på her for å ha den i lista også.")
        }

    }

    @ViewBuilder private var bodyDel1Del4: some View {
        Section {
            Picker("Søk", selection: $settings.searchPlacement) {
                ForEach(SearchPlacement.allCases) { Text($0.label).tag($0) }
            }
            Toggle("Søk i vedlegg", isOn: $settings.sokIVedlegg)
        } header: {
            Text("Søk")
        } footer: {
            Text("Søkefeltet i topplinjen ved siden av «Innboks», en søkeknapp øverst i menyen til høyre, eller begge deler. Mens du skriver, får søkefeltet hele linjen.\n\n**Søk i vedlegg** finner også ord som bare står inne i en PDF eller et annet vedlegg. Samme valg som bindersen under søkefeltet. Filnavn søkes det alltid i.")
        }

        VisningSeksjon(angre: $angre)

        Section {
            Toggle("Arkiver i alle kontoene", isOn: $settings.mirrorArchive)
            Button {
                Task { await mail.catchUpMirrorArchive(force: true) }
            } label: {
                HStack {
                    Text("Rydd opp nå")
                    Spacer()
                    if mail.mirrorRunning { ProgressView() }
                }
            }
            .disabled(!settings.mirrorArchive || mail.mirrorRunning)
            if let status = mail.mirrorStatus {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        } header: {
            Text("Samme e-post i flere kontoer")
        } footer: {
            Text("**Arkiverer eller sletter du**, skjer det samme med kopien i de andre innboksene.\n**«Rydd opp nå»** arkiverer det du alt har ryddet i den andre kontoen.")
        }

        Section("Sortering") {
            NavigationLink {
                RulesListView()
            } label: {
                LabeledContent("Regler", value: "\(settings.rules.filter(\.enabled).count) på")
            }
            NavigationLink {
                FiltersListView()
            } label: {
                LabeledContent("Filtre", value: "\(settings.filters.count)")
            }
        }

        Section {
            LabeledContent("Versjon", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "–")
        }
    }

    private var bodyDel1Lag1: some View {
        bodyDel1Kjerne
        .overlay(alignment: .bottom) { AngreBoble(angre: $angre) }
        .environment(\.editMode, $endrer)
        .navigationTitle("Innstillinger")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
            ToolbarItem(placement: .topBarLeading) { EndreKnapp(modus: $endrer) }
        }
        .sheet(item: $adding) { acc in
            NavigationStack { AccountEditView(account: acc, isNew: true) }
        }
        .confirmationDialog("", isPresented: Binding(get: { sletterKonto != nil }, set: { if !$0 { sletterKonto = nil } }),
                            titleVisibility: .hidden, presenting: sletterKonto) { acc in
            Button("Slett kontoen fra Brev", role: .destructive) {
                accounts.delete(acc)
                mail.reset(acc.id)
            }
            Button("Avbryt", role: .cancel) {}
        } message: { acc in
            Text(acc.email)
        }
    }


    private func swipePicker(_ title: String, _ value: Binding<SwipeAction>) -> some View {
        Picker(title, selection: value) {
            ForEach(SwipeAction.allCases) { Text($0.title).tag($0) }
        }
    }
}

struct AccountEditView: View {
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var mail: MailStore
    @Environment(\.dismiss) private var dismiss

    @State private var account: Account
    @State private var password: String
    /// Slik kontoen var da siden ble åpnet: bare det Tor selv har endret, lagres når han går Tilbake. Var kontoen eller
    /// passordet endret på Mac imens, ble det nye byttet ut med det gamle (kontroll 22.12.2026)
    @State private var foer: Account
    @State private var foerPassord: String
    @State private var testing = false
    /// Lagret med Lagre-knappen (ny konto), så Tilbake ikke lagrer en gang til
    @State private var lagret = false
    /// Lagret mens «Test tilkobling» gikk: testen skal ikke legge det gamle passordet tilbake (kontroll 22.12.2026)
    private final class LagretUnderTest { var ja = false }
    @State private var lagretUnderTest = LagretUnderTest()
    @State private var testResult: String?
    @State private var signingIn = false
    let isNew: Bool

    init(account: Account, isNew: Bool) {
        _account = State(initialValue: account)
        // Husket noen sekunder: init kjøres ved hver tegning av Innstillinger (yt-brev-17/25)
        let passord = Keychain.passordTilSkjema(for: account.id) ?? ""
        _password = State(initialValue: passord)
        _foer = State(initialValue: account)
        _foerPassord = State(initialValue: passord)
        self.isNew = isNew
    }

    var body: some View {
        Form {
            Section("Konto") {
                TextField("Kort navn (f.eks. Sparhell)", text: $account.label)
                TextField("Ditt navn (avsender)", text: $account.displayName)
                TextField("E-postadresse", text: $account.email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: account.email) { old, new in
                        if account.username.isEmpty || account.username == old { account.username = new }
                    }
                Picker("Farge", selection: $account.colorIndex) {
                    ForEach(Theme.accountColors.indices, id: \.self) { i in
                        Image(systemName: "circle.fill").foregroundStyle(Theme.accountColors[i]).tag(i)
                    }
                }
                .pickerStyle(.segmented)
            }

            if !isNew {
                Section {
                    Toggle("Vis alt fra innboksen (av = skjul bare dubletter)", isOn: Binding(
                        get: { !account.inboxHidden },
                        set: { show in
                            account.hideInbox = show ? nil : true
                            foer.hideInbox = account.hideInbox   // lagres med en gang, under
                            if var saved = accounts.account(account.id) {
                                saved.hideInbox = account.hideInbox
                                accounts.upsert(saved)
                            }
                            if show { Task { await mail.refresh() } } else { mail.hideInbox(account.id) }
                        }))
                    Picker("Svar og send fra", selection: Binding(
                        get: { account.sendFromID },
                        set: { id in
                            account.sendFromID = id
                            foer.sendFromID = id
                            if var saved = accounts.account(account.id) {
                                saved.sendFromID = id
                                accounts.upsert(saved)
                            }
                        })) {
                        Text("Denne kontoen").tag(UUID?.none)
                        ForEach(accounts.accounts.filter { $0.id != account.id }) { other in
                            Text(other.email).tag(UUID?.some(other.id))
                        }
                    }
                } header: {
                    Text("Innboks og sending")
                } footer: {
                    Text("**Vis innboksen av:** når kontoen videresendes til en annen, så du ikke ser alt to ganger.\n**Svar og send fra:** svar går ut fra en annen av adressene dine.")
                }

                Section {
                    Toggle("Pause kontoen", isOn: Binding(
                        get: { account.isPaused },
                        set: { paused in
                            account.paused = paused ? true : nil
                            foer.paused = account.paused
                            accounts.setPaused(account.id, paused)
                            if paused { mail.pause(account.id) } else { Task { await mail.refresh() } }
                        }))
                } footer: {
                    Text("**Pauset:** e-posten hentes og vises ikke. Ingenting slettes.")
                }
            }

            if account.usesGoogleLogin {
                Section {
                    Button {
                        Task { await signInWithGoogle() }
                    } label: {
                        HStack {
                            Image(systemName: password.isEmpty ? "person.badge.key" : "checkmark.seal.fill")
                                .foregroundStyle(password.isEmpty ? Theme.accent : Theme.archive)
                            Text(password.isEmpty ? "Logg inn med Google" : "Logget inn – logg inn på nytt")
                            Spacer()
                            if signingIn { ProgressView() }
                        }
                    }
                    .disabled(signingIn)
                } header: {
                    Text("Innlogging")
                } footer: {
                    Text("Første gang sier Google at appen «ikke er bekreftet». Det er normalt for en app bare du bruker: trykk «Fortsett».")
                }
            } else {
                Section("Innlogging") {
                    TextField("Brukernavn", text: $account.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $password)
                }
            }

            if !account.usesGoogleLogin {
            Section("Innkommende (IMAP)") {
                TextField("Server", text: $account.imapHost)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Port", value: $account.imapPort, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
            }

            Section {
                TextField("Server", text: $account.smtpHost)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Port", value: $account.smtpPort, format: .number.grouping(.never))
                    .keyboardType(.numberPad)
            } header: {
                Text("Utgående (SMTP)")
            } footer: {
                Text("Port 465 bruker kryptering fra start, 587 bruker STARTTLS.")
            }
            }

            Section {
                Button {
                    Task { await test() }
                } label: {
                    HStack {
                        Text("Test tilkobling")
                        Spacer()
                        if testing { ProgressView() }
                    }
                }
                .disabled(testing || !isComplete)
                if let testResult {
                    Text(testResult).font(.footnote)
                }
            }
        }
        .navigationTitle(isNew ? "Ny konto" : account.label)
        .navigationBarTitleDisplayMode(.inline)
        // En konto du har fra før, lagres av seg selv når du går Tilbake, som regler og filtre (gk-brev-2-05).
        // «Lagre» bare for nye kontoer; Avbryt forkaster.
        .onDisappear {
            // Slettet på den andre enheten mens siden sto åpen: ikke legg den til igjen
            guard !isNew, !lagret, isComplete, accounts.account(account.id) != nil else { return }
            if account != foer || password != foerPassord { save() }
        }
        .toolbar {
            if isNew {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lagre") { lagret = true; save(); dismiss() }.disabled(!isComplete)
                }
            }
        }
    }

    private var isComplete: Bool {
        !account.email.isEmpty && !account.username.isEmpty && !password.isEmpty
            && !account.imapHost.isEmpty && !account.smtpHost.isEmpty
    }

    private func save() {
        if account.label.isEmpty { account.label = account.email }
        // Uendret passord skrives ikke: på en annen enhet kan det være byttet
        if isNew || password != foerPassord {
            lagretUnderTest.ja = testing
            Keychain.setPassword(password, for: account.id)
        }
        accounts.upsert(account)
        mail.reset(account.id)
        Task { await mail.refresh() }
    }

    private func signInWithGoogle() async {
        signingIn = true
        testResult = nil
        defer { signingIn = false }
        do {
            let result = try await GoogleAuth.signIn(hint: account.email, kreverKonto: false)
            account.email = result.email
            account.username = result.email
            password = result.refreshToken
            Keychain.setPassword(result.refreshToken, for: account.id)
            await GoogleAuth.shared.remember(result, for: account.id)
            testResult = "✅ Logget inn som \(result.email)." + (isNew ? " Trykk Lagre." : "")
        } catch GoogleAuthError.cancelled {
            // brukeren lukket vinduet – ingen melding
        } catch {
            testResult = "❌ " + MailStore.describe(error)
        }
    }

    private func test() async {
        testing = true
        testResult = nil
        lagretUnderTest.ja = false
        // Passordet i feltet prøves, men det som lå i nøkkelringen settes tilbake etterpå: først Lagre
        // skal bytte det, ellers mistet kontoen et virkende passord ved en mislykket test (gj-b12-05)
        let lagret = Keychain.password(for: account.id)
        defer {
            testing = false
            if lagretUnderTest.ja { /* lagret imens – det nye passordet står */ }
            else if let lagret { Keychain.setPassword(lagret, for: account.id) } else { Keychain.deletePassword(for: account.id) }
        }
        Keychain.setPassword(password, for: account.id)
        do {
            let count = try await MailService(account: account).testConnection()
            testResult = "✅ Virker. \(count) e-poster i innboksen, og sending er godkjent."
        } catch {
            testResult = "❌ " + MailStore.describe(error)
        }
    }
}
