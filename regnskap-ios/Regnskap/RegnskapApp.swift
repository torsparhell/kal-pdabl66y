import Felles
import SwiftUI
#if os(iOS)
import UIKit
#endif

// Samme start på iPhone og Mac. Macens eget (vindusstørrelse, menyer, sidemeny) ligger i regnskap-mac/RegnskapMac/.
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
        // Feilloggen sender med Tors innlogging, så databasen merker radene som hans (app_feil.fra_eier, 21.12.2026)
        Feillogg.tilgang = { await API.innlogging.tilgang() }
        GoogleDisk.start()
        // Bakgrunnshentingen planlegges først når appen går i bakgrunnen (ikke her i oppstarten):
        // 2.29 krasjet ved åpning, og oppstarten skal ikke røre BGTaskScheduler (Tor 19.12.2026)
    }

    var body: some Scene {
        #if os(macOS)
        vindu
            .defaultSize(width: 1180, height: 680)
            .commands { MacKommandoer(store: store, superforing: superforing) }
        #else
        vindu
            // Banklinjene hentes i bakgrunnen omtrent én gang i døgnet (Tor 19.12.2026, BanklinjeHenter.swift)
            .backgroundTask(.appRefresh(BanklinjeHenter.oppgave)) { await BanklinjeHenter.bakgrunn() }
        #endif
    }

    private var vindu: some Scene {
        WindowGroup {
            Group {
                if store.innlogget {
                    Hovedvisning()
                } else {
                    LoggInnView()
                }
            }
            #if os(macOS)
            // Sidemenyen på sitt bredeste (260) + banklinjene (260) + føringen og bilaget (610) + skillelinjene (ca. 10)
            // = 1140. Med 1060 var delen «Regnskap» fortsatt for bred: sidemenyen er 200 som standard og kan dras til 260,
            // og føringen (360) + bilaget (240) + skillelinja er mer enn de 600 som var satt av – da ble sidemenyen
            // skjøvet ut og teksten kuttet i venstrekanten («uperføring», «ppfølging») (Tor 17.12 og 20.12.2026).
            .frame(minWidth: 1140, minHeight: 540)
            #endif
            // Sendingsvakten leser store/web/disk fra miljøet, så den MÅ stå innenfor .environmentObject-linjene under.
            // Sto den utenfor (6c4ea0a, iOS 2.3), fant den ikke Store og appen krasjet ved oppstart (Tor 15.12.2026).
            .modifier(SendingsvaktBanner())
            .environmentObject(store)
            .environmentObject(web)
            .environmentObject(superforing)
            .environmentObject(klareBilag)
            .environmentObject(disk)
            // Tor 13.12.2026: ikke en «Noe gikk galt»-boks som står i veien – et banner øverst som sier hva som feilet,
            // med Prøv igjen. Feilen lagres i app_feil, så Claude finner den uten at Tor må skrive den av.
            .overlay(alignment: .top) {
                if let f = store.feil, f != avbruttTekst {
                    FeilBanner(tekst: f) {
                        store.feil = nil
                        Task { await store.last() }
                    } lukk: { store.feil = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            // Feil Google-konto valgt (Tor 16.12.2026): si hvilken konto som trengs, Prøv igjen åpner Google på nytt
            .overlay(alignment: .top) {
                if store.feil == nil, let f = disk.kontoFeil {
                    FeilBanner(tekst: f) {
                        Task { try? await disk.loggInn() }
                    } lukk: { disk.kontoFeil = nil }
                    .padding(.horizontal, 12).padding(.top, 4)
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: disk.kontoFeil)
            .animation(.spring(duration: 0.3), value: store.feil)
            .onChange(of: store.feil) { _, ny in
                if ny == avbruttTekst { store.feil = nil } else if let ny { API.loggFeil(ny) }
            }
            // Banklinjer serveren alt har koblet til et bilag: forarbeidet hopper over dem (gk-regnskap-2-08)
            .onChange(of: store.data.innboks, initial: true) { _, innboks in
                superforing.koblet = Set(innboks.compactMap(\.bank_linje))
            }
            .onChange(of: fase) { _, ny in
                // Appen går bort fra skjermen: det som venter på at angre-boblen skal gå ut (sletting av utkast,
                // flytting til annen konto), utføres nå – ellers ble det borte om appen ble lukket i angrefristen
                // (gjennomgang 21.12.2026, gk-regnskap-1-12)
                // iPhone: også ved «inaktiv» (appveksleren), der appen kan bli lukket uten å gå i bakgrunnen.
                // Mac: bare i bakgrunnen – vinduet blir inaktivt hver gang Tor bytter app, og da skal boblen stå.
                #if os(iOS)
                if ny != .active { utforVentende() }
                #else
                if ny == .background { utforVentende() }
                #endif
                // Tor 13.12.2026: «aldri bytt hvor på en side jeg ser når appen åpner». Hver gang appen kom tilbake ble
                // alt hentet på nytt, og siden hoppet. Nå hentes det bare når dataene er over 10 min gamle
                // (dra ned for å oppdatere med en gang).
                if ny == .active { Task { await Sendingsvakt.delt.sjekk(); await KvitteringSaker.delt.last() } }
                // Bilag som ikke kom opp sist (uten nett, appen ble lukket): prøv igjen når appen kommer fram (22.12.2026)
                if ny == .active { Task { await VentendeBilag.delt.provAlle(store: store) } }
                // Banklinjer: logget henting når Tor åpner appen selv (kilde app-forgrunn), Tor 19.12.2026
                if ny == .active { Task { await BanklinjeHenter.forgrunn() } }
                #if os(iOS)
                if ny == .background { BanklinjeHenter.planlegg() }
                #endif
                if ny == .active, (store.sistHentet.map { Date().timeIntervalSince($0) > 600 } ?? true) {
                    Task { await store.last() }
                }
            }
            // Kald oppstart: fasen kan stå som aktiv fra start uten at onChange slår til. Venter 20 s, så
            // hentingen ikke går samtidig med resten av oppstarten (2.29 krasjet ved åpning, Tor 19.12.2026)
            .task { try? await Task.sleep(for: .seconds(20)); await BanklinjeHenter.forgrunn() }
        }
    }

    /// Angre-boblen har en handling som venter på fristen (`Angre.utfor`): ta boblen bort og utfør den med en gang.
    /// På iPhone bes det om litt ekstra tid i bakgrunnen, så kallet til Fiken rekker å gå ferdig.
    private func utforVentende() {
        guard let a = store.angre, let utfor = a.utfor else { return }
        store.angre = nil   // boblens egen frist ser at den er borte, og utfører den ikke en gang til
        #if os(iOS)
        let bakgrunn = UIApplication.shared.beginBackgroundTask(withName: "Angrefrist", expirationHandler: nil)
        Task {
            await utfor()
            UIApplication.shared.endBackgroundTask(bakgrunn)
        }
        #else
        Task { await utfor() }
        #endif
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

    /// iPhone: fanelinja. Mac: sidemenyen (`MacHoved`) med de samme fem delene og de samme merkene.
    @ViewBuilder private var deler: some View {
        #if os(macOS)
        MacHoved(merker: merker)
        #else
        // Merkene regnes én gang per tegning (før: hele utregningen for hver fane, gjennomgang 21.12.2026)
        let mk = merker
        TabView(selection: $store.fane) {
            // Tor 10.12.2026: forsiden (kort og fliser) er igjen først og heter Superføring;
            // Fiken-lista med banklinjer er nr. 2 og heter Regnskap.
            Tab("Superføring", systemImage: "bolt.shield.fill", value: Store.Fane.superforing) { SuperforingView() }
            Tab("Regnskap", systemImage: "building.columns", value: Store.Fane.fiken) { FikenSuperforingView() }
                .badge(mk[.fiken] ?? 0)
            Tab("Innboks", systemImage: "tray", value: Store.Fane.innboks) { InnboksView() }
                .badge(mk[.innboks] ?? 0)
            Tab("Salg", systemImage: "doc.text", value: Store.Fane.salg) { SalgView() }
                .badge(mk[.salg] ?? 0)
            // Tor 11.12.2026: het Oversikt
            Tab("Oppfølging", systemImage: "chart.bar.doc.horizontal", value: Store.Fane.oversikt) { OversiktView() }
                .badge(mk[.oversikt] ?? 0)
        }
        #endif
    }

    /// Merkene på delene (fanene på iPhone, sidemenyen på Mac) – regnes ett sted, så tallene er like
    var merker: [Store.Fane: Int] {
        [
            // Tor 11.12.2026: det som mangler i alle kontoer, ikke bare valgt konto
            .fiken: superforing.samlet.filter { !$0.ignorert }.count,
            // Bare det som faktisk står i Innboks: bilag som er flyttet til flisene i Superføring (Tor 9.12.2026)
            // trekkes fra, så tallet stemmer med «N i Fiken · M fra e-post» (funksjonsgjennomgangen 12.12.2026)
            .innboks: {
                // Settet lages én gang, ikke et søk i klare bilag for hvert bilag i innboksen (gjennomgang 21.12.2026)
                let klare = Set(klareBilag.klare.map(\.id))
                return max(0, store.innboksAntall - store.data.innboks.filter { b in
                    !store.iSoknad(b) && (b.fest_kjop != nil || klare.contains(b.document_id))
                }.count)
            }(),
            // Tor 11.12.2026: fakturering og viderefaktureringer som må gjøres
            .salg: kursModell.maaFaktureres(utkast: fakturautkast.rader, usendte: usendte.rader.count),
            // Tor 11.12.2026: forfalte fakturaer som må purres
            .oversikt: store.data.utestaende.filter { FakturaStatus.skalPurres($0, m: superforing) }.count,
        ]
    }

    /// Bakgrunnsarbeidet etter hver henting. Før var det sju .task(id: sistHentet) hver for seg; når synken av hvor
    /// bilagene kom fra fant noe nytt, hentet den dataene på nytt mens de seks andre allerede jobbet med de gamle –
    /// og alt ble gjort to ganger. Nå går synken først; finner den noe, hentes dataene og resten kjøres én gang
    /// med de nye (oppgaven startes på nytt når sistHentet endres). Resten går samtidig, som før.
    private func etterHenting() async {
        let data = store.data
        // Les alle bilag i bakgrunnen, så føringssiden er klar når Tor trykker (Tor 8.12.2026)
        async let tekster: Void = BilagTekstLager.forhandsles(
            bilag: data.innboks.map(\.document_id),
            vedlegg: data.epost.flatMap { $0.ubehandlede.map(\.id) })
        guard store.sistHentet != nil else { await tekster; return }
        // Nye bilag: banklinjer uten bilagstreff søkes på nytt (ytelse 2026-12-22-yt-regnskap-22, se BanklinjeForarbeid.levetid)
        BanklinjeForarbeid.delt.bilagEndret(Set(data.innboks.map { "b\($0.document_id)" })
            .union(data.epost.flatMap { $0.ubehandlede.map { "v\($0.id)" } }))
        // Hvor bilagene kom fra (Tor 12.12.2026): lagres én gang per bilag, hentes så med dataene
        let hentet = store.sistHentet
        if await InnboksKildeSynk.synk(web: web, store: store) {
            await store.last()
            // Nye data: oppgaven startes på nytt med dem. Feilet hentingen, kjøres resten med dataene vi har.
            if store.sistHentet != hentet { await tekster; return }
        }
        // Kurssiden hentes i bakgrunnen, så den er klar når Tor åpner den (Tor 10.12.2026)
        async let kurs: Void = KursModell.delt.oppdaterIBakgrunnen(web: web, disk: GoogleDisk.delt, data: data)
        // E-postforslagene, KI-status og bilagsinfoen bygger på bilagene (Fiken-innboksen og e-postvedleggene). De hentes
        // bare når bilagene er endret siden sist, eller det er over 5 minutter siden – før gikk de etter HVER henting,
        // også når Tor bare ignorerte en linje eller lukket et ark (ytelse 2026-12-22-yt-regnskap-01: 2,5–3 s databasetid
        // og 8–10 nettkall per lille endring). Alt serveren kobler, kommer med i bilagene (bank_linje, fest_kjop, sendt),
        // så en ny kobling gir nytt avtrykk. Utkast og usendte fakturaer står ikke i dataene og hentes derfor alltid.
        var avtrykk = Hasher()
        avtrykk.combine(data.innboks); avtrykk.combine(data.epost)
        let bilagAvtrykk = avtrykk.finalize()
        let bilagNytt = EtterHentingVakt.avtrykk != bilagAvtrykk
            || EtterHentingVakt.sist.map { Date().timeIntervalSince($0) > 5 * 60 } ?? true
        async let bilagDel: Void = etterBilag(kjor: bilagNytt, avtrykk: bilagAvtrykk)
        // Merket på Salg-fanen trenger utkastene og de usendte fakturaene før Salg åpnes
        await Fakturautkastene.delt.last()
        await UsendteFakturaer.delt.last()
        await tekster; await kurs; await bilagDel
    }

    /// Delene som bare bygger på bilagene (se etterHenting). Går samtidig, som før.
    private func etterBilag(kjor: Bool, avtrykk: Int) async {
        guard kjor else { return }
        // Bilag fra e-posten for alle banklinjene på én gang, lagret (Tor 10.12.2026)
        async let epost: Void = EpostForslag.delt.oppdater()
        async let ki: Void = KIKonto.delt.hent()
        // Felles bilagsvisning (Tor 13.12.2026): dato, beløp, status og navn for alle åpne bilag i ett kall
        async let info: Void = BilagInfoLager.delt.hent()
        await epost; await ki; await info
        // Huskes først når alt er hentet. Kom det en ny henting imens, er denne oppgaven avbrutt – før ble avtrykket satt på
        // forhånd, og da ble dato, beløp og status for nye bilag borte i opptil fem minutter (feiljakt 2026-12-22-ko-regnskap-6)
        guard !Task.isCancelled else { return }
        EtterHentingVakt.avtrykk = avtrykk
        EtterHentingVakt.sist = Date()
    }

    var body: some View {
        deler
        // Kvitteringer («Ført», «Fakturaen er sendt») er en boble nederst, ikke en boks som må trykkes bort (Tor 12.12.2026)
        .overlay(alignment: .bottom) {
            VStack(spacing: 0) {
                KvitteringBoble()
                AngreBoble()
            }
            .padding(.bottom, Self.bobleAvstand)
            .animation(.spring, value: store.melding)
        }
        .sensoryFeedback(.success, trigger: store.melding) { _, ny in ny != nil }
        .task {
            await store.last()
            await KvitteringSaker.delt.last()
            Task { await VentendeBilag.delt.provAlle(store: store) }
            // Fiken-innloggingen trengs for banklinjer og Superføring: spør ved oppstart hvis den mangler
            await web.sjekk(forny: true)
            if web.innlogget == false { fikenInnlogging = true }
            // Google-innloggingen trengs for kalenderen (kursene) og Disk: spør ved oppstart hvis den mangler,
            // i stedet for at kurssiden stille gjetter kursene (Tor 11.12.2026)
            else if !GoogleDisk.delt.innlogget { try? await GoogleDisk.delt.loggInn() }
            // «Kvittering ettersendes» (Tor 15.12.2026): en kvittering venter på å bli sendt fra kasserer-kontoen, og
            // innloggingen har ikke e-posttilgang ennå – spør ved oppstart, flisen sier det også
            else if !KvitteringSaker.delt.venterPaaEpost.isEmpty && !GoogleDisk.delt.klarTilEpost {
                try? await GoogleDisk.delt.loggInn()
            }
            await KursModell.delt.oppdaterIBakgrunnen(web: web, disk: GoogleDisk.delt, data: store.data)
        }
        // Alt som hentes i bakgrunnen etter en ny henting, i én oppgave (gjennomgang 21.12.2026, gk-regnskap-1-17)
        .task(id: store.sistHentet) { await etterHenting() }
        .sheet(isPresented: $fikenInnlogging) { FikenInnlogging {}.arkStorrelse() }
        .sheet(item: Binding(get: { fraBrev.map { FraBrevArk(u: $0) } }, set: { if $0 == nil { fraBrev = nil } })) { a in
            FraBrevView(utfylling: a.u).arkStorrelse()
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
    /// Riktig passord, men koden fra Proton mangler – også når kontoen har fått tofaktor siden sist (29.12.2026)
    @State private var halv = API.innlogging.ventende

    var body: some View {
        NavigationStack {
            Form {
                if let halv {
                    KodeDel(halv, tilbake: { self.halv = nil }) { await inne($0) }
                } else {
                    felter
                }
            }
            // Feilen som banner øverst med Prøv igjen, lagret i app_feil (gjennomgang 21.12.2026)
            .feilBanner($feil, sted: "innlogging") {
                if !epost.isEmpty && !passord.isEmpty { Task { await loggInn() } }
            }
            .navigationTitle("Regnskap")
        }
    }

    @ViewBuilder private var felter: some View {
        Section {
            PasskeyDel { await inne($0) }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
        Section {
            TextField("E-post", text: $epost)
                .textContentType(.username)
                .tastatur(.epost)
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
    }

    /// Ferdig innlogget: først nå lagres økta, og Fiken hentes
    private func inne(_ okt: SupabaseOkt) async {
        API.innlogging.lagre(okt)
        UserDefaults.standard.set(okt.email, forKey: "epost")
        passord = ""
        store.innlogget = true
        await store.last()
    }

    private func loggInn() async {
        jobber = true
        defer { jobber = false }
        do {
            if let h = try await API.innlogging.loggInn(epost: epost, passord: passord) { passord = ""; halv = h; return }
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

extension Hovedvisning {
    /// Boblene står over fanelinja på iPhone; Mac har ingen fanelinje
    static var bobleAvstand: CGFloat {
        #if os(iOS)
        return 56
        #else
        return 16
        #endif
    }
}

/// Arket for «Fortsett i Regnskap» (en ny utfylling åpner arket på nytt)
private struct FraBrevArk: Identifiable {
    let u: Forhandsutfylling
    var id: Int { u.hashValue }
}


// FeilBanner er flyttet til felles/Regnskap/RegnskapFeil.swift (21.12.2026), så Brev og føringssiden bruker den samme.

/// Husker hvilke bilag bakgrunnsarbeidet sist ble kjørt for (se etterHenting)
@MainActor
enum EtterHentingVakt {
    static var avtrykk: Int?
    static var sist: Date?
}
