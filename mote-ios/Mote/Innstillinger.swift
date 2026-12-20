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

    var body: some View {
        Form {
            Section("Konto") {
                LabeledContent("Logget inn som", value: API.shared.email ?? "–")
                Button("Logg ut", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    API.shared.signOut()
                    NotificationCenter.default.post(name: .loggetUt, object: nil)
                    innlogget = false
                }
                .disabled(!innlogget)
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
