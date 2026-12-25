import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var accounts: AccountStore
    @EnvironmentObject var calendar: CalendarStore
    @EnvironmentObject var settings: SettingsStore
    @Environment(\.dismiss) private var dismiss
    /// Ukelista er skjult bak denne bryteren (Tor 20.12.2026)
    @AppStorage("almanakkListeKnapp") private var listeKnapp = false
    @AppStorage(FlytendeIDag.nokkel) private var flytendeIDag = true
    @AppStorage("almanakkVisning") private var visning = AlmanakkVisning.maned.rawValue
    @State private var error: String?
    @State private var working = false
    /// Kontoen som er bedt fjernet – spør først (Tor 12.12.2026)
    @State private var fjernKonto: Account?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(accounts.accounts) { account in
                        HStack {
                            Circle().fill(account.color).frame(width: 10, height: 10)
                            Text(account.email)
                            Spacer()
                            if calendar.needsAccess.contains(account.id) {
                                Button("Gi tilgang") { Task { await calendar.grantAccess(account) } }
                                    .font(.caption)
                                    .buttonStyle(.borderless)
                            }
                            // Synlig knapp, ikke bare sveip – og den spør først (Tor 12.12.2026)
                            Button("Fjern", role: .destructive) { fjernKonto = account }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Fjern \(account.email)")
                        }
                    }
                    .onDelete { offsets in
                        if let i = offsets.first, accounts.accounts.indices.contains(i) {
                            fjernKonto = accounts.accounts[i]
                        }
                    }
                    Button {
                        Task {
                            working = true
                            error = await GoogleAccounts.add(accounts: accounts, calendar: calendar)
                            working = false
                        }
                    } label: {
                        HStack {
                            Label("Legg til Google-konto", systemImage: "plus")
                            if working { Spacer(); ProgressView() }
                        }
                    }
                } header: {
                    Text("Google-kontoer")
                } footer: {
                    Text("Kalendere som er delt med kontoen, vises også.")
                }

                Section {
                    NavigationLink { CalendarSettingsView() } label: {
                        Label("Kalendere og sett", systemImage: "square.stack.3d.up")
                    }
                    // «Standardkalender» står bare ett sted: i «Kalendere og sett» (Tor 12.12.2026)
                    NavigationLink { WeatherSettingsView() } label: {
                        Label("Vær", systemImage: "cloud.sun")
                    }
                    NavigationLink { AlertSettingsView() } label: {
                        Label("Varsler", systemImage: "bell")
                    }
                    NavigationLink { AlmanakkSynkView() } label: {
                        Label("Synk med Mac", systemImage: "arrow.triangle.2.circlepath")
                    }
                }

                Section {
                    Stepper(value: $settings.visibleWeeks, in: 2...6) {
                        LabeledContent("Uker på skjermen", value: "\(settings.visibleWeeks)")
                    }
                    Toggle("Skjul bursdager", isOn: $settings.hideBirthdays)
                    Picker("I dag-knappen", selection: $flytendeIDag) {
                        Text("Flytende").tag(true)
                        Text("I søylen").tag(false)
                    }
                    VaktsluttValg()
                    MaanedTilKanten()
                    Toggle("Liste-knapp i søylen", isOn: $listeKnapp)
                        .onChange(of: listeKnapp) { _, paa in
                            if !paa { visning = AlmanakkVisning.maned.rawValue }
                        }
                } header: {
                    Text("Månedsvisning")
                } footer: {
                    Text("**Færre uker** gir plass til flere hendelser per dag.\n**Bursdager** er hendelser med «bursdag» i navnet eller beskrivelsen.\n**Flytende I dag** vises bare når dagen i dag er utenfor skjermen.\n**Kort slutt** lar turer med overnatting slutte tidlig den siste dagen når du er ferdig før kl. 12.\n**Vaktslutt på mandag** er resten av en vakt som begynte på søndag.\n**Helt ut til kanten** lar måneden gå under knappene til høyre.\n**Liste-knappen** bytter mellom måned og liste.")
                }

                // Tor 7.12.2026: velg hvordan klokkeslettene står i ukevisningen på klokka
                Section {
                    Picker("Klokkeslett", selection: $settings.klokkeTider) {
                        Text("Sluttid til høyre under").tag("A")
                        Text("Start og slutt på én linje").tag("B")
                    }
                    .onChange(of: settings.klokkeTider) { _, _ in KalenderApp.oppdatert() }
                } header: {
                    Text("Apple Watch")
                } footer: {
                    Text(settings.klokkeTider == "B"
                         ? "Start til venstre og slutt til høyre over navnet, hele timer uten «:00». Får plass til flere hendelser."
                         : "Starttid over navnet og sluttid høyrestilt under, så den ikke blandes med neste hendelse.")
                }

                Section("Utseende") {
                    AppearancePicker()
                }

                Section {
                    LabeledContent("Versjon", value: Bundle.main.versionText)
                }
            }
            .confirmationDialog("", isPresented: Binding(get: { fjernKonto != nil }, set: { if !$0 { fjernKonto = nil } }),
                                presenting: fjernKonto) { konto in
                Button("Fjern kontoen fra denne iPhonen", role: .destructive) {
                    accounts.delete(konto)
                    Task { await calendar.reload(around: calendar.vistMaaned ?? Date()) }
                }
                Button("Avbryt", role: .cancel) {}
            } message: { konto in
                Text(konto.email)
            }
            .feilbanner($error, tjeneste: "Google-innlogging", sted: "konto-legg-til")
            .navigationTitle("Innstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
            }
        }
    }
}

extension Bundle {
    var versionText: String {
        let v = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let b = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(v) (\(b))"
    }
}

struct AlertSettingsView: View {
    @EnvironmentObject var settings: SettingsStore
    @EnvironmentObject var calendar: CalendarStore
    @ObservedObject private var manager = NotificationManager.shared
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Form {
            Section {
                Toggle("Varsle før hendelser", isOn: $settings.eventAlerts)
                    .onChange(of: settings.eventAlerts) { _, on in
                        Task {
                            if on { await manager.requestPermission() }
                            await calendar.scheduleAlerts()
                        }
                    }
                if settings.eventAlerts {
                    Picker("Hvor lenge før", selection: $settings.eventAlertMinutes) {
                        ForEach([0, 5, 10, 15, 30, 60, 120], id: \.self) { m in
                            Text(m == 0 ? "Når den starter" : m < 60 ? "\(m) min" : "\(m / 60) t").tag(m)
                        }
                    }
                    .onChange(of: settings.eventAlertMinutes) { _, _ in Task { await calendar.scheduleAlerts() } }
                }
            } footer: {
                Text("Gjelder kalenderne i settet som vises. Heldagshendelser varsles kl. 09.")
            }
            if settings.eventAlerts && !manager.authorized {
                Section {
                    Label("Varsler er slått av for Almanakk.", systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                    Button {
                        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                    } label: { Label("Slå på varsler", systemImage: "bell.badge") }
                }
            }
        }
        .navigationTitle("Varsler")
        .navigationBarTitleDisplayMode(.inline)
        // Tilbake fra iPhone-innstillingene: les tillatelsen på nytt og sett opp varslene
        .onChange(of: scenePhase) { _, fase in
            guard fase == .active else { return }
            Task { await manager.refreshStatus(); await calendar.scheduleAlerts() }
        }
    }
}
