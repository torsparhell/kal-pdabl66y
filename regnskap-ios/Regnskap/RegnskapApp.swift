import Felles
import SwiftUI

@main
struct RegnskapApp: App {
    @StateObject var store = Store()
    @StateObject var web = FikenWeb.delt
    @StateObject var superforing = SuperforingModell()
    @StateObject var klareBilag = KlareBilagModell()
    @Environment(\.scenePhase) var fase

    @StateObject var disk = GoogleDisk.delt

    init() {
        Krasjrapport.start(app: "regnskap")
        GoogleDisk.start()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if store.innlogget {
                    Hovedvisning()
                } else {
                    LoggInnView()
                }
            }
            .environmentObject(store)
            .environmentObject(web)
            .environmentObject(superforing)
            .environmentObject(klareBilag)
            .environmentObject(disk)
            .alert("Noe gikk galt", isPresented: Binding(get: { store.feil != nil }, set: { if !$0 { store.feil = nil } })) {
                Button("Lukk", role: .cancel) {}
            } message: { Text(store.feil ?? "") }
            .onChange(of: fase) { _, ny in
                if ny == .active { Task { await store.last() } }
            }
        }
    }
}

struct Hovedvisning: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var web: FikenWeb
    @EnvironmentObject var superforing: SuperforingModell
    @EnvironmentObject var klareBilag: KlareBilagModell
    @ObservedObject private var kursModell = KursModell.delt
    @ObservedObject private var fakturautkast = Fakturautkastene.delt
    @ObservedObject private var usendte = UsendteFakturaer.delt
    @State private var fikenInnlogging = false
    /// «Fortsett i Regnskap» fra Brev (regnskap://bokfor?d=…)
    @State private var fraBrev: Forhandsutfylling?

    var body: some View {
        TabView(selection: $store.fane) {
            // Tor 10.12.2026: forsiden (kort og fliser) er igjen først og heter Superføring;
            // Fiken-lista med banklinjer er nr. 2 og heter Regnskap.
            Tab("Superføring", systemImage: "bolt.shield.fill", value: Store.Fane.superforing) { SuperforingView() }
            Tab("Regnskap", systemImage: "building.columns", value: Store.Fane.fiken) { FikenSuperforingView() }
                // Tor 11.12.2026: merket skal vise det som mangler i alle kontoer, ikke bare valgt konto
                .badge(superforing.samlet.filter { !$0.ignorert }.count)
            Tab("Innboks", systemImage: "tray", value: Store.Fane.innboks) { InnboksView() }
                // Merket teller bare det som faktisk står i Innboks: bilag som er flyttet til flisene i Superføring
                // (Tor 9.12.2026) trekkes fra, så tallet stemmer med «N i Fiken · M fra e-post» (funksjonsgjennomgangen 12.12.2026)
                .badge(max(0, store.innboksAntall - store.data.innboks.filter { b in
                    !store.iSoknad(b) && (b.fest_kjop != nil || klareBilag.klare.contains { $0.id == b.document_id })
                }.count))
            Tab("Salg", systemImage: "doc.text", value: Store.Fane.salg) { SalgView() }
                // Tor 11.12.2026: fakturering og viderefaktureringer som må gjøres
                .badge(kursModell.maaFaktureres(utkast: fakturautkast.rader, usendte: usendte.rader.count))
            // Tor 11.12.2026: het Oversikt; merket viser forfalte fakturaer som må purres
            Tab("Oppfølging", systemImage: "chart.bar.doc.horizontal", value: Store.Fane.oversikt) { OversiktView() }
                .badge(store.data.utestaende.filter { FakturaStatus.skalPurres($0, m: superforing) }.count)
        }
        // Kvitteringer («Ført», «Fakturaen er sendt») er en boble nederst, ikke en boks som må trykkes bort (Tor 12.12.2026)
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                KvitteringBoble()
                AngreBoble()
            }
            .padding(.bottom, 56)
            .animation(.spring, value: store.melding)
        }
        .sensoryFeedback(.success, trigger: store.melding) { _, ny in ny != nil }
        .task {
            await store.last()
            // Fiken-innloggingen trengs for banklinjer og Superføring: spør ved oppstart hvis den mangler
            await web.sjekk(forny: true)
            if web.innlogget == false { fikenInnlogging = true }
            // Google-innloggingen trengs for kalenderen (kursene) og Disk: spør ved oppstart hvis den mangler,
            // i stedet for at kurssiden stille gjetter kursene (Tor 11.12.2026)
            else if !GoogleDisk.delt.innlogget { try? await GoogleDisk.delt.loggInn() }
            await KursModell.delt.oppdaterIBakgrunnen(web: web, disk: GoogleDisk.delt, data: store.data)
        }
        // Kurssiden hentes i bakgrunnen, så den er klar når Tor åpner den (Tor 10.12.2026)
        .task(id: store.sistHentet) {
            guard store.sistHentet != nil else { return }
            await KursModell.delt.oppdaterIBakgrunnen(web: web, disk: GoogleDisk.delt, data: store.data)
        }
        // Hvor bilagene kom fra (Tor 12.12.2026): lagres én gang per bilag, hentes så med dataene
        .task(id: store.sistHentet) {
            guard store.sistHentet != nil else { return }
            if await InnboksKildeSynk.synk(web: web, store: store) { await store.last() }
        }
        // Les alle bilag i bakgrunnen, så føringssiden er klar når Tor trykker (Tor 8.12.2026)
        .task(id: store.sistHentet) {
            await BilagTekstLager.forhandsles(
                bilag: store.data.innboks.map(\.document_id),
                vedlegg: store.data.epost.flatMap { $0.ubehandlede.map(\.id) })
        }
        // Bilag fra e-posten for alle banklinjene på én gang, lagret (Tor 10.12.2026)
        .task(id: store.sistHentet) { await EpostForslag.delt.oppdater() }
        .task(id: store.sistHentet) { await KIKonto.delt.hent() }
        // Merket på Salg-fanen trenger utkastene og de usendte fakturaene før Salg åpnes
        .task(id: store.sistHentet) { await Fakturautkastene.delt.last(); await UsendteFakturaer.delt.last() }
        .sheet(isPresented: $fikenInnlogging) { FikenInnlogging {} }
        .sheet(item: Binding(get: { fraBrev.map { FraBrevArk(u: $0) } }, set: { if $0 == nil { fraBrev = nil } })) { a in
            FraBrevView(utfylling: a.u)
        }
        .onOpenURL { url in
            if let u = Forhandsutfylling(url: url) { fraBrev = u }
        }
    }
}

struct LoggInnView: View {
    @EnvironmentObject var store: Store
    @State private var epost = UserDefaults.standard.string(forKey: "epost") ?? ""
    @State private var passord = ""
    @State private var jobber = false
    @State private var feil: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("E-post", text: $epost)
                        .textContentType(.username)
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    SecureField("Passord", text: $passord)
                        .textContentType(.password)
                } footer: {
                    Text("Bruk samme innlogging som i Gjøreliste. Uten den kan ikke appen hente foreningens Fiken.")
                }
                Section {
                    Button {
                        Task { await loggInn() }
                    } label: {
                        HStack { Text("Logg inn"); if jobber { Spacer(); ProgressView() } }
                    }
                    .disabled(epost.isEmpty || passord.isEmpty || jobber)
                }
                if let feil { Section { Text(feil).foregroundStyle(.red) } }
            }
            .navigationTitle("Regnskap")
        }
    }

    private func loggInn() async {
        jobber = true
        defer { jobber = false }
        do {
            try await API.innlogging.loggInn(epost: epost, passord: passord)
            UserDefaults.standard.set(epost.lowercased(), forKey: "epost")
            store.innlogget = true
            await store.last()
        } catch {
            feil = norskFeil(error)
        }
    }
}

// MARK: Angre-boble (som Mail)

struct AngreBoble: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let a = store.angre {
            HStack(spacing: 16) {
                Text(a.tekst)
                Button("Angre") {
                    store.angre = nil
                    Task { await a.handling() }
                }
                .fontWeight(.semibold)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .sensoryFeedback(.success, trigger: a.id)
        }
    }
}

// MARK: Kvitteringsboble (Tor 12.12.2026: ingen OK-bokser)

/// Viser `store.melding` på samme plass og med samme utseende som angre-boblen, og tar den bort av seg selv.
/// Feil hører ikke hjemme her – de går til `store.feil` («Noe gikk galt»).
struct KvitteringBoble: View {
    @EnvironmentObject var store: Store
    var body: some View {
        if let m = store.melding {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text(m).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityElement(children: .combine)
            .task(id: m) {
                // Lange tekster får stå litt lenger, så de rekker å bli lest
                try? await Task.sleep(for: .seconds(m.count > 70 ? 9 : 6))
                if !Task.isCancelled, store.melding == m { store.melding = nil }
            }
        }
    }
}

/// Arket for «Fortsett i Regnskap» (en ny utfylling åpner arket på nytt)
private struct FraBrevArk: Identifiable {
    let u: Forhandsutfylling
    var id: Int { u.hashValue }
}
