import SwiftUI

/// Innstillinger – den samme siden på iPhone (tannhjulet i møtelista) og Mac (⌘,).
/// Designgjennomgangen 20.12.2026 (ctx designgj-moter pkt. 2): før lå «Logg ut» i filtermenyen og
/// OpenAI-nøkkelen i en popup på iPhone. Alt lagres med en gang – ingen Lagre-knapp.
struct Innstillinger: View {
    @State private var innlogget = API.shared.isLoggedIn
    @State private var openaiNokkel = Nokkel.hent("openai")
    @AppStorage(Varsler.startNokkel) private var varselStart = true
    @AppStorage(Varsler.papirNokkel) private var varselPapirer = true
    @AppStorage("moteIphoneMagasin") private var magasin = false
    #if os(iOS)
    @Environment(\.dismiss) private var lukk
    #endif

    @State private var sporLoggUt = false
    @State private var venterPaSending = false
    private var usendt: Int { (Varsler.shared.store?.antallVentende ?? 0) + OpptakStore.shared.antallUsynket }

    private func loggUt() {
        API.shared.signOut()
        NotificationCenter.default.post(name: .loggetUt, object: nil)
        innlogget = false
    }

    /// Sender det som venter, og logger ut når alt er sendt. Uten nett: banner, og Tor er fortsatt logget inn.
    private func loggUtNarSendt() async {
        venterPaSending = true
        defer { venterPaSending = false }
        await Varsler.shared.store?.sendVentende()
        await OpptakStore.shared.hent()   // sender også opptak som ikke er i skyen
        for _ in 0..<10 where usendt > 0 { try? await Task.sleep(for: .seconds(1)) }
        if usendt == 0 { loggUt() } else {
            Feilbanner.shared.vis(tjeneste: "Logg ut", feil: nil,
                                  melding: "\(usendt) \(usendt == 1 ? "endring er" : "endringer er") ikke sendt ennå. Du er fortsatt logget inn.",
                                  sted: "Innstillinger logg ut") { Task { await loggUtNarSendt() } }
        }
    }

    var body: some View {
        Form {
            Section("Konto") {
                LabeledContent("Logget inn som", value: API.shared.email ?? "–")
                // Valgboks bare når noe ikke er sendt (skissevalg 1 A, Tor 21.12.2026, gk-mote-1-25)
                Button("Logg ut", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    if usendt > 0 { sporLoggUt = true } else { loggUt() }
                }
                .disabled(!innlogget || venterPaSending)
                .confirmationDialog("", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                    Button("Logg ut når de er sendt") { Task { await loggUtNarSendt() } }
                    Button("Logg ut og kast \(usendt) \(usendt == 1 ? "endring" : "endringer")", role: .destructive) {
                        Varsler.shared.store?.kastVentende()
                        OpptakStore.shared.kastUsynket()
                        loggUt()
                    }
                    Button("Avbryt", role: .cancel) {}
                }
                if venterPaSending {
                    KIVenter(tekst: "Sender \(usendt) \(usendt == 1 ? "endring" : "endringer") før du logges ut", liten: true)
                }
            }
            Section {
                SecureField("OpenAI-nøkkel", text: $openaiNokkel, prompt: Text("sk-"))
                    .textContentType(.password)
                    .autocorrectionDisabled()
                    .onChange(of: openaiNokkel) { _, ny in
                        Nokkel.lagre("openai", ny.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
            } header: {
                Text("Opptak")
            } footer: {
                Text("Trengs bare når du velger OpenAI som taletjeneste i opptaket. Nøkkelen lagres bare i nøkkelringen på denne enheten.")
            }
            Section {
                Toggle("Når møtet starter", isOn: $varselStart)
                Toggle("Nye sakspapirer", isOn: $varselPapirer)
            } header: {
                Text("Varsler")
            } footer: {
                Text("Møtestart varsles 15 minutter før. Nye sakspapirer lastes ned med en gang, så du kan lese dem uten nett.")
            }
            .onChange(of: varselStart) { Task { @MainActor in Varsler.shared.store.map { Varsler.shared.planlegg($0.kommende) } } }
            #if os(iOS)
            Section {
                Picker("Møtesiden", selection: $magasin) {
                    Text("Klassisk liste").tag(false)
                    Text("Magasin").tag(true)
                }
            } header: {
                Text("Utseende")
            } footer: {
                Text("Magasin har den mørke toppen og den røde opptakstripa fra Mac. Sakslista og notatene er de samme.")
            }
            #endif
            #if os(macOS)
            Section {
                Picker("Vis sakene", selection: Binding(get: { MacVisning.shared.standard }, set: { MacVisning.shared.standard = $0 })) {
                    ForEach(SakVisning.allCases) { Text($0.navn).tag($0) }
                }
                .pickerStyle(.radioGroup)
            } header: {
                Text("Saksliste")
            } footer: {
                Text("Standard for alle møter. Du kan velge noe annet for ett møte med «Visning» i verktøylinja i møtet.")
            }
            #endif
            Section {
                Text("Møter på Macen og iPhonen bruker de samme dataene. Standpunkt, notater og nye dokumenter synkes med en gang.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .feilbanner()
        .onReceive(NotificationCenter.default.publisher(for: .loggetUt)) { _ in innlogget = false }
        #if os(iOS)
        .navigationTitle("Innstillinger")
        .innebygdTittel()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Ferdig") { lukk() }
            }
        }
        #else
        .frame(width: 460)
        .padding(.vertical)
        #endif
    }
}
