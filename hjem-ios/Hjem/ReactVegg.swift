import Combine
import CryptoKit
import Felles
import HjemRNBibliotek
import SwiftUI

// Prøveveggen i React Native (Tor 28.12.2026): koden kan byttes over nett, så nye funksjoner ikke trenger nytt bygg.
// Raden «hjem.prove.rn» i hjem_innstillinger peker på koden: {"v": {"kode": adresse, "sha": sha256, "motor": …}}.
// Bare Tor kan skrive raden, og koden kjøres bare når innholdet stemmer med sha og er laget for motoren i appen.

@MainActor
final class RNKode: ObservableObject {
    static let shared = RNKode()

    struct Utgave: Decodable, Equatable { var kode: String, sha: String, motor: String; var bro: Int?; var tilBro: Int? }
    /// Øk den når koden som følger med appen, eller broen, er nyere enn det som ligger på nettet. Kode over nett for et annet
    /// tall (uten tall: 1) brukes ikke, ellers ville gammel nettkode slått ut den nye i appen (28.12.2026). Raden kan ha flere
    /// utgaver, én for hver versjon som er i bruk («utgaver»), og «tilBro» sier at den også passer for nyere apper.
    static let bro = 6
    private struct Rad: Decodable {
        struct V: Decodable { var ene: Utgave?; var utgaver: [Utgave]
            enum Felt: String, CodingKey { case utgaver }
            init(from d: Decoder) throws {
                ene = try? Utgave(from: d)
                utgaver = (try? d.container(keyedBy: Felt.self).decode([Utgave].self, forKey: .utgaver)) ?? []
                if ene == nil, utgaver.isEmpty { throw DecodingError.dataCorrupted(.init(codingPath: d.codingPath, debugDescription: "Ingen utgaver")) }
            }
        }
        var v: V
    }
    /// Den nyeste denne appen kan kjøre. Den første i lista vinner når flere passer like godt.
    private func beste(_ v: Rad.V) -> Utgave? {
        let passer = (v.utgaver + [v.ene].compactMap { $0 }).filter { u in
            let fra = u.bro ?? 1
            return u.motor == ReactNativeHostManager.motor && fra <= Self.bro && Self.bro <= (u.tilBro ?? fra) && u.sha != lager.string(forKey: Self.dårligNøkkel)
        }
        return passer.max { ($0.bro ?? 1) < ($1.bro ?? 1) }
    }

    /// Øker når det er ny kode å vise
    @Published private(set) var runde = 0
    /// Startet ikke, heller ikke med koden som fulgte med appen
    @Published private(set) var stoppet = false

    private static let innebygd = "innebygd", aktivNøkkel = "hjem.rn.aktiv", prøverNøkkel = "hjem.rn.prover", dårligNøkkel = "hjem.rn.darlig",
                               historikkNøkkel = "hjem.rn.historikk", valgNøkkel = "hjem.rn.valgt"
    @Published private(set) var startet = false
    private var henter: String?
    private var loggetFeil: String?
    /// Den nyeste raden vil ha denne. Et eldre svar som kommer sent, brukes ikke.
    private var ønsket: String?
    private let lager = UserDefaults.standard

    private static var mappe: URL {
        let m = URL.applicationSupportDirectory.appending(path: "hjem-rn")
        try? FileManager.default.createDirectory(at: m, withIntermediateDirectories: true)
        return m
    }
    private static func fil(_ sha: String) -> URL { mappe.appending(path: sha + ".jsbundle") }

    private init() {
        BrownfieldMessaging.addListener { melding in
            guard let json = melding["json"] as? String else { return }
            Task { @MainActor in RNBro.shared.ta(json) }
        }
    }

    /// Veggen er tegnet uten feil: koden virker
    func oppe() {
        // En side på telefonen sier ingenting om veggen
        guard veggFramme > 0 else { return }
        kjørt = true
        lager.removeObject(forKey: Self.prøverNøkkel)
    }
    private var kjørt = false
    /// Veggen er på skjermen. Bare den kan avgjøre om koden er dårlig, aldri en side på telefonen.
    private var veggFramme = 0
    func veggen(_ på: Bool) {
        veggFramme = max(0, veggFramme + (på ? 1 : -1))
        if på, startet, !stoppet, !kjørt { noterForsøk() }
    }
    private var feil = 0
    /// Koden kastet en feil. Kommer den før veggen er tegnet, teller det som en mislykket start. Etter to går appen tilbake
    /// til koden som fulgte med. Før ble veggen stående på feilskjermen (28.12.2026).
    func feilet() {
        guard veggFramme > 0, !kjørt, startet, !stoppet, ReactNativeHostManager.kode != nil else { return }
        feil += 1
        if feil < 2 { let n = feil; bytt(); feil = n; return }   // ett nytt forsøk først
        guard let sha = aktiv?["sha"] else { return }
        Feillogg.logg("vegg.rn.byttet", "Koden feilet to ganger før veggen var tegnet, og er tatt ut: \(sha.prefix(12))")
        lager.set(sha, forKey: Self.dårligNøkkel)
        lager.removeObject(forKey: Self.aktivNøkkel)
        bytt()
    }

    enum Velg: String { case forrige, nyeste, innebygd }
    /// «Det forrige var bedre»: bytter mellom kodene som ligger på enheten, uten nytt bygg. Gjelder til det kommer en ny.
    func velg(_ v: Velg) {
        let andre = (lager.array(forKey: Self.historikkNøkkel) as? [String] ?? []).filter { finnes($0) }
        lager.set(v.rawValue, forKey: Self.valgNøkkel)
        switch v {
        case .innebygd: guard aktiv != nil else { return }; lager.removeObject(forKey: Self.aktivNøkkel)
        case .forrige:
            guard let sha = andre.first(where: { $0 != aktiv?["sha"] }) else { return }
            lager.set(["sha": sha, "motor": ReactNativeHostManager.motor, "bro": String(Self.bro)], forKey: Self.aktivNøkkel)
        case .nyeste:
            guard let sha = andre.first, sha != aktiv?["sha"] else { return }
            lager.set(["sha": sha, "motor": ReactNativeHostManager.motor, "bro": String(Self.bro)], forKey: Self.aktivNøkkel)
        }
        if startet, !stoppet { bytt() }
        Feillogg.logg("vegg.rn.byttet", "Valgt på skjermen: \(v.rawValue)")
    }
    /// Det skjermen kjører nå, til React Native og til chatten
    var info: [String: Any] {
        ["sha": ReactNativeHostManager.kode?.deletingPathExtension().lastPathComponent ?? Self.innebygd, "motor": ReactNativeHostManager.motor, "bro": Self.bro,
         "valgt": lager.string(forKey: Self.valgNøkkel) ?? Velg.nyeste.rawValue]
    }

    /// Kalles før siden tegnes. Kode som to ganger ikke kom i gang (appen krasjet), brukes ikke mer.
    func start() {
        guard !startet else { return }
        startet = true
        // Ny utgave av appen: begynn med koden som fulgte med
        let bygg = ["CFBundleShortVersionString", "CFBundleVersion"].map { Bundle.main.object(forInfoDictionaryKey: $0) as? String ?? "" }.joined(separator: " ")
        if lager.string(forKey: "hjem.rn.bygg") != bygg {
            for n in [Self.aktivNøkkel, Self.dårligNøkkel, Self.prøverNøkkel, Self.historikkNøkkel, Self.valgNøkkel] { lager.removeObject(forKey: n) }
            lager.set(bygg, forKey: "hjem.rn.bygg")
        }
        if let p = lager.dictionary(forKey: Self.prøverNøkkel), let sha = p["sha"] as? String, (p["ganger"] as? Int ?? 0) >= 2 {
            Feillogg.logg("vegg.rn.start", "Koden kom ikke i gang: \(sha)")
            lager.removeObject(forKey: Self.prøverNøkkel)
            if sha == Self.innebygd { stoppet = true; return }
            lager.set(sha, forKey: Self.dårligNøkkel)
            lager.removeObject(forKey: Self.aktivNøkkel)
        }
        velg()
        Self.varmOppTekst()
        ReactNativeHostManager.shared.initialize()
    }

    /// Tegner litt tekst før React Native startes. Første gang tekst måles, gjør systemet klar flere klasser som venter på hverandre.
    /// Skjedde det samtidig her (SwiftUI) og på React Natives tråd, ventet begge for alltid og appen frøs ved start (28.12.2026: ni av
    /// tretti starter i simulatoren, med fliser fra Swift i React Native-veggen).
    private static func varmOppTekst() {
        let t = NSAttributedString(string: "Hjemme\n12:34 å", attributes: [.font: UIFont.preferredFont(forTextStyle: .body)])
        _ = t.boundingRect(with: CGSize(width: 40, height: CGFloat.greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: NSStringDrawingContext())
        _ = t.size()
        let lager = NSTextStorage(attributedString: t), oppsett = NSLayoutManager(), ramme = NSTextContainer(size: CGSize(width: 40, height: 200))
        oppsett.addTextContainer(ramme)
        lager.addLayoutManager(oppsett)
        oppsett.ensureLayout(for: ramme)
    }

    /// Peker biblioteket på koden som skal kjøre, og noterer forsøket til siden melder at den er oppe
    private func velg() {
        var sha = Self.innebygd
        if let s = aktiv?["sha"], !finnes(s) { Feillogg.logg("vegg.rn.start", "Koden som var hentet, mangler på disken: \(s.prefix(12))") }
        if let a = lager.dictionary(forKey: Self.aktivNøkkel) as? [String: String], let s = a["sha"], a["motor"] == ReactNativeHostManager.motor, (a["bro"] ?? "1") == String(Self.bro),
           FileManager.default.fileExists(atPath: Self.fil(s).path) { sha = s }
        ReactNativeHostManager.kode = sha == Self.innebygd ? nil : Self.fil(sha)
        notert = false
        if veggFramme > 0 { noterForsøk() }
    }
    /// Ett forsøk for hver start av koden, også når veggen kommer og går mens den starter
    private var notert = false
    private func noterForsøk() {
        guard !notert else { return }
        notert = true
        let sha = ReactNativeHostManager.kode?.deletingPathExtension().lastPathComponent ?? Self.innebygd
        let p = lager.dictionary(forKey: Self.prøverNøkkel)
        let ganger = p?["sha"] as? String == sha ? (p?["ganger"] as? Int ?? 0) : 0
        lager.set(["sha": sha, "ganger": ganger + 1], forKey: Self.prøverNøkkel)
    }

    private var aktiv: [String: String]? { lager.dictionary(forKey: Self.aktivNøkkel) as? [String: String] }
    private func finnes(_ sha: String) -> Bool { FileManager.default.fileExists(atPath: Self.fil(sha).path) }

    /// Skriver fila og tar bort de gamle, bortsett fra den som er i bruk. Navnene sammenlignes, aldri hele adressen: på
    /// telefonen svarer mappa med «/private/var», og da ble den nye fila slettet med en gang (0.5.1, funnet 28.12.2026).
    static func skriv(_ d: Data, sha: String, i mappe: URL, iBruk: URL?, behold: [String] = []) throws {
        let navn = sha + ".jsbundle"
        try d.write(to: mappe.appending(path: navn), options: .atomic)
        for f in (try? FileManager.default.contentsOfDirectory(at: mappe, includingPropertiesForKeys: nil)) ?? []
        where f.lastPathComponent != navn && f.lastPathComponent != iBruk?.lastPathComponent && !behold.contains(f.deletingPathExtension().lastPathComponent) { try? FileManager.default.removeItem(at: f) }
    }

    /// Tar i bruk kode som er hentet. Er siden framme, byttes den med en gang, uten å starte appen på nytt.
    func bruk(_ d: Data, sha: String) throws {
        // De tre siste ligger igjen, så han kan gå tilbake
        let siste = Array(([sha] + (lager.array(forKey: Self.historikkNøkkel) as? [String] ?? []).filter { $0 != sha }).prefix(3))
        try Self.skriv(d, sha: sha, i: Self.mappe, iBruk: ReactNativeHostManager.kode, behold: siste)
        lager.set(siste, forKey: Self.historikkNøkkel)
        lager.set(Velg.nyeste.rawValue, forKey: Self.valgNøkkel)
        lager.set(["sha": sha, "motor": ReactNativeHostManager.motor, "bro": String(Self.bro)], forKey: Self.aktivNøkkel)
        guard startet, !stoppet else {
            Feillogg.logg("vegg.rn.byttet", "Ny kode hentet, brukes neste gang veggen vises: \(sha.prefix(12))")
            return
        }
        bytt()
        if ReactNativeHostManager.kode != nil { Feillogg.logg("vegg.rn.byttet", "Ny kode i bruk: \(sha.prefix(12))") }
    }

    private func bytt() {
        ReactNativeHostManager.shared.cleanupPreviousInstance()
        RNBro.shared.nyKode()
        velg()
        kjørt = false; feil = 0
        ReactNativeHostManager.shared.initializeInstance()
        runde += 1
    }

    /// Raden «hjem.prove.rn» er slettet: tilbake til koden som fulgte med appen
    func tilInnebygd() {
        ønsket = nil
        guard aktiv != nil else { return }
        lager.removeObject(forKey: Self.aktivNøkkel)
        if startet, !stoppet, ReactNativeHostManager.kode != nil { bytt() }
        Feillogg.logg("vegg.rn.byttet", "Tilbake til koden som fulgte med appen")
    }

    /// Prøver på nytt etter at ingen kode kom i gang
    func prøvIgjen() {
        stoppet = false
        startet = false
        start()
    }

    /// Ny rad fra serveren
    func ta(_ raw: Data) {
        guard let v = try? JSONDecoder().decode(Rad.self, from: raw).v else {
            Feillogg.logg("vegg.rn.lesing", "Raden lot seg ikke lese")
            return
        }
        // Har han valgt en eldre, står den til det kommer noe nytt
        guard let u = beste(v), henter != u.sha,
              lager.string(forKey: Self.valgNøkkel) ?? Velg.nyeste.rawValue == Velg.nyeste.rawValue || (lager.array(forKey: Self.historikkNøkkel) as? [String])?.first != u.sha,
              aktiv?["sha"] != u.sha || !finnes(u.sha),
              u.sha.count == 64, u.sha.allSatisfy(\.isHexDigit), let url = URL(string: u.kode), url.scheme == "https" else { return }
        henter = u.sha
        ønsket = u.sha
        Task {
            defer { if henter == u.sha { henter = nil } }
            do {
                let (d, svar) = try await URLSession.shared.data(from: url)
                // Serverfeil er ikke feil kode: prøves igjen om et minutt, som ved nettfeil
                if let kode = (svar as? HTTPURLResponse)?.statusCode, kode >= 500 { throw APIError.http(kode, "") }
                guard (svar as? HTTPURLResponse)?.statusCode == 200,
                      SHA256.hash(data: d).map({ String(format: "%02x", $0) }).joined() == u.sha else {
                    Feillogg.logg("vegg.rn.henting", "Koden stemmer ikke med sha: \(u.sha)")
                    return
                }
                if ønsket == u.sha { try bruk(d, sha: u.sha) }
            } catch {
                guard !erAvbrutt(error) else { return }
                // Uten adressen, og bare første gang for hver kode
                if loggetFeil != u.sha {
                    loggetFeil = u.sha
                    Feillogg.logg("vegg.rn.henting", "\(hjemFeilkode(error)) for \(u.sha.prefix(12))")
                }
                // Med direkte forbindelse leses raden ikke på nytt av seg selv
                Task { try? await Task.sleep(for: .seconds(60)); if ønsket == u.sha { ta(raw) } }
            }
        }
    }
}

struct ReactVegg: View {
    var innstillinger: () -> Void
    @ObservedObject private var kode = RNKode.shared
    @ObservedObject private var bro = RNBro.shared
    @ObservedObject private var vegg = Vegg.shared
    @ObservedObject private var nærhet = Naerhet.shared
    @EnvironmentObject private var store: Store
    @Environment(\.scenePhase) private var fase
    @Environment(\.colorScheme) private var skjema

    var body: some View {
        VStack(spacing: 10) {
            if !bro.egenTopp || kode.stoppet || !kode.startet { Klokkelinje(innstillinger: innstillinger) }
            // Som på den vanlige veggen
            if let grunn = store.frakoblet {
                Label(grunn, systemImage: "wifi.slash").font(.headline).foregroundStyle(.orange)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16)
            }
            if kode.stoppet {
                ContentUnavailableView {
                    Label("Prøveskjermen startet ikke", systemImage: "exclamationmark.triangle")
                } actions: {
                    Button { kode.prøvIgjen() } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
                }
            } else if kode.startet {
                ReactFlate().id(kode.runde)
            }
        }
        .overlay(alignment: .bottomLeading) { MikrofonMerke() }
        // Plakaten (se RNBro.egenPlakat): ny eller borte React Native-flate må si fra på nytt
        .onChange(of: kode.runde) { bro.egenPlakat = false }
        .onAppear { bro.siNår(["type": "hendelse", "hva": "plakat?"]) }
        .onDisappear { bro.egenPlakat = false }
        // Svarer ikke React Native, kommer menyen i appen tilbake, så han alltid når låsen og innstillingene
        .task { await RNPuls.shared.følg() }
        .task(id: kode.runde) { try? await Task.sleep(for: .seconds(20)); await Skjermstatus.meld() }
        // React Native løfter selv veggen så feltet han skriver i, synes (meny/tastatur.ts)
        .ignoresSafeArea(.keyboard)
        .background { VeggBakgrunn(valg: bro.bakgrunn).ignoresSafeArea() }
        .preferredColorScheme(bro.bakgrunn.modus == "mork" ? .dark : bro.bakgrunn.modus == "lys" ? .light : nil)
        .modifier(VeggHenting())
        // Dag og natt, batteri og nett meldes også
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in bro.meldTilstand() }
        .onChange(of: fase) { _, ny in
            bro.si(["type": "app", "framme": ny == .active])
            if ny != .active { Lytter.shared.stopp(); Tale.shared.stopp() }
        }
        .onChange(of: skjema) { bro.meldTilstand() }
        .sheet(item: $bro.flisvalg) { f in
            // «?? f»: innholdet står mens arket glir ned
            FlisInnstillinger(type: f.type, flis: Binding(get: { bro.flisvalg ?? f }, set: { if let ny = $0 { bro.endret(ny) } })) { bro.taBort(f.type) }
        }
        .sheet(item: $bro.størrelse) { t in
            FlisStorrelseArk(type: t) { bro.valgt($0) }.environmentObject(store).environmentObject(MacData.shared)
        }
        .sheet(isPresented: $bro.visVegger) { VeggerArk() }
        .sheet(item: $bro.visProfil) { ProfilSide(profil: $0.id) }
        .sheet(item: $bro.visSide) { RNSide(side: $0) }
        .onChange(of: bro.visInnstillinger) { if bro.visInnstillinger { bro.visInnstillinger = false; innstillinger() } }
        // Navn, ikon og farge på profilene lagres rett i UserDefaults, også fra den andre skjermen. Bare det som er nytt, sendes.
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .debounce(for: .milliseconds(300), scheduler: DispatchQueue.main)) { _ in bro.meldTilstand() }
        .onChange(of: nærhet.besøk) { bro.meldTilstand() }
        .onChange(of: nærhet.hvem) { bro.meldTilstand() }
        .onAppear { vegg.rediger = false; følgNærhet(); kode.veggen(true); kode.start() }
        .onChange(of: nærhet.nær) { følgNærhet(); bro.meldTilstand(); bro.si(["type": "hendelse", "hva": nærhet.nær ? "aapnet" : "laast"]) }
        .onChange(of: vegg.profil) { følgNærhet(); bro.meldTilstand() }
        .onChange(of: vegg.rediger) { følgNærhet(); bro.meldTilstand() }
        .onChange(of: vegg.oppsett) { bro.meldTilstand() }
        .onChange(of: vegg.visLeggTil) { if vegg.visLeggTil { vegg.visLeggTil = false; bro.leggTil() } }
        .onDisappear { vegg.rediger = false; kode.veggen(false); Lytter.shared.stopp(); Tale.shared.stopp() }
    }

    /// Oppsettet bytter av seg selv, men aldri midt i en redigering (som på den vanlige veggen)
    private func følgNærhet() {
        if !vegg.rediger { vegg.oppsett = nærhet.nær && vegg.profil == "Tor" ? .nær : .borte }
    }
}

/// Mikrofonen er aldri på uten at det synes, og kan alltid slås av her
private struct MikrofonMerke: View {
    @ObservedObject private var lytter = Lytter.shared
    @ObservedObject private var tale = Tale.shared
    var body: some View {
        if lytter.paa || tale.paa {
            Button { lytter.stopp(); tale.stopp() } label: { KnappEtikett(tekst: tale.paa ? "Hører på deg" : "Følger musikken", symbol: "mic.fill", hoyde: 44).font(.footnote.weight(.semibold)).padding(.horizontal, 12) }
                .buttonStyle(.plain).foregroundStyle(.white).background(.orange.gradient, in: .capsule).padding(16)
                .accessibilityHint("Slår av mikrofonen")
        }
    }
}

/// Livstegn fra React Native-siden (Tor 28.12.2026: menyen tegnes der, men skal alltid finnes)
@MainActor
final class RNPuls {
    static let shared = RNPuls()
    private var venter = 0
    func svarte() { venter = 0 }
    func følg() async {
        venter = 0
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(4))
            guard RNBro.shared.egenTopp, UIApplication.shared.applicationState == .active else { venter = 0; continue }
            if venter >= 3 {
                venter = 0
                RNBro.shared.menyenTilbake()
                Feillogg.logg("vegg.rn.puls", "React Native svarte ikke på tolv sekunder. Menyen i appen vises.")
                continue
            }
            venter += 1
            RNBro.shared.si(["type": "puls"])
        }
    }
}

/// Bakgrunnen bak flisene: systemets grå, egne farger, eller et av bildene fra veggen
private struct VeggBakgrunn: View {
    let valg: RNBro.Bakgrunn
    var body: some View {
        ZStack {
            Color(.systemGroupedBackground)
            if valg.farger.count == 1 { Color(hex: valg.farger[0]) }
            if valg.farger.count > 1 { LinearGradient(colors: valg.farger.map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing) }
            if let b = valg.bilde, let url = URL(string: b), url.isFileURL || url.scheme == "https" {
                AsyncImage(url: url) { $0.resizable().aspectRatio(contentMode: .fill) } placeholder: { Color.clear }
            }
        }
        .clipped()
    }
}

/// En React Native-side for seg selv, som en vanlig side på telefonen (Tor 28.12.2026: velge og lage fliser på telefonen).
/// Koden får `side` i oppstartsverdiene og avgjør selv hva den tegner. Vises bare når serveren sier det («hjem.tillatt»).
struct RNSidevisning: View {
    let side: String
    @ObservedObject private var kode = RNKode.shared
    @State private var klar = false
    @Environment(\.dismiss) private var lukk
    /// Når siden ikke kommer i gang, må systemets tilbakeknapp finnes
    private var tegnes: Bool { klar && kode.startet && !kode.stoppet }
    var body: some View {
        Group {
            if kode.stoppet {
                ContentUnavailableView { Label("Siden startet ikke", systemImage: "exclamationmark.triangle") } actions: {
                    Button { kode.prøvIgjen() } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
                }
            } else if klar, kode.startet { Flate(side: side).id(kode.runde).ignoresSafeArea() } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .toolbar(tegnes ? .hidden : .automatic, for: .navigationBar)
        .background { GeometryReader { g in Color.clear.onChange(of: g.safeAreaInsets, initial: true) { _, i in RNBro.shared.kant = Self.kant(i) } } }
        .background { Tilbakesveip() }
        .onReceive(RNBro.shared.lukkSide) { lukk() }
        .onDisappear { RNBro.shared.kant = [:]; RNBro.shared.dybde = 0; Lytter.shared.stopp(); Tale.shared.stopp() }
        .task { await ProveData.shared.hent(); kode.start(); klar = true }
    }
    private static func kant(_ i: EdgeInsets) -> [String: Any] {
        var o: [String: Any] = ["topp": i.top, "bunn": i.bottom, "venstre": i.leading, "hoyre": i.trailing]
        // Systemets søyle til høyre på iPhone Duo: kamera og klokke øverst i den
        if i.trailing > 40 {
            let linje = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.statusBarManager?.statusBarFrame.maxY ?? 0
            o["soyle"] = ["b": i.trailing, "topp": max(linje, i.top)]
        }
        return o
    }
    /// Uten navigasjonslinje slår systemet av sveip tilbake. Her virker det, men bare på det første steget i siden.
    private struct Tilbakesveip: UIViewControllerRepresentable {
        @ObservedObject private var bro = RNBro.shared
        final class Vert: UIViewController, UIGestureRecognizerDelegate {
            private weak var gammel: UIGestureRecognizerDelegate?
            private weak var nav: UINavigationController?
            override func viewDidAppear(_ a: Bool) {
                super.viewDidAppear(a)
                guard let n = navigationController, nav == nil else { return }
                nav = n; gammel = n.interactivePopGestureRecognizer?.delegate
                n.interactivePopGestureRecognizer?.delegate = self
                sett()
            }
            override func viewDidDisappear(_ a: Bool) {
                super.viewDidDisappear(a)
                nav?.interactivePopGestureRecognizer?.delegate = gammel
                nav?.interactivePopGestureRecognizer?.isEnabled = true
                nav?.interactiveContentPopGestureRecognizer?.isEnabled = true
                nav = nil
            }
            func sett() {
                let på = RNBro.shared.dybde == 0
                nav?.interactivePopGestureRecognizer?.isEnabled = på
                nav?.interactiveContentPopGestureRecognizer?.isEnabled = på
            }
            func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool { RNBro.shared.dybde == 0 && (nav?.viewControllers.count ?? 0) > 1 }
        }
        func makeUIViewController(context: Context) -> Vert { Vert() }
        func updateUIViewController(_ v: Vert, context: Context) { v.sett() }
    }
    private struct Flate: UIViewRepresentable {
        let side: String
        func makeUIView(context: Context) -> UIView {
            let v = (try? ReactNativeHostManager.shared.loadView(moduleName: "main", initialProps: ["side": side], launchOptions: nil)) ?? UIView()
            v.backgroundColor = .clear
            return v
        }
        func updateUIView(_ v: UIView, context: Context) {}
    }
}

/// Swift-sidene React Native kan åpne
private struct RNSide: View {
    let side: RNBro.Side
    @Environment(\.dismiss) private var lukk
    @ObservedObject private var kalender = VeggKalender.shared

    var body: some View {
        switch side {
        case .tilganger: NavigationStack { TilgangerSide().toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } } }
        case .spillelister: SpotifyLister()
        case .hendelse(let id):
            NavigationStack { EventDetailView(eventID: id, fitsSheet: true) }
                .environmentObject(kalender.lager).environmentObject(kalender.lager.settings).environmentObject(kalender.vær)
        case .rediger(let id): hendelse(id) { Redigering(event: $0) }
        case .dupliser(let id): hendelse(id) { DupliserArk(event: $0) }
        case .del(let id): hendelse(id) { e in
            NavigationStack {
                ShareLink(item: Kalenderdeling(event: e), preview: SharePreview(e.title, image: Image(systemName: "calendar"))) { Label("Del «\(e.title)»", systemImage: "square.and.arrow.up").font(.title3) }
                    .buttonStyle(.borderedProminent)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
            }
            .presentationDetents([.medium])
        }
        case .slett(let id): hendelse(id) { SlettArk(event: $0) }
        case .nyVare: HandleNyVare()
        case .nyttAHuske: HuskeArk().environmentObject(Store.shared)
        case .sparing:
            NavigationStack { SparingView().navigationTitle("Sparing").toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } } }
                .environmentObject(MacData.shared).environmentObject(Store.shared)
        case .kamera: SelfieKamera { RNKamera.shared.ferdig($0); lukk() }.ignoresSafeArea().interactiveDismissDisabled().onDisappear { RNKamera.shared.ferdig(nil) }
        case .elisabeth: NavigationStack { ElisabethSide(ferdig: { lukk() }).toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } } }
        case .nyHendelse(let d, let tittel):
            EventEditorView(draft: { var u = EventDraft.at(d); u.title = tittel; return u }()).environmentObject(kalender.lager).environmentObject(kalender.lager.settings).environmentObject(kalender.vær)
        }
    }
}

extension RNSide {
    @ViewBuilder fileprivate func hendelse(_ id: String, @ViewBuilder _ innhold: (CalEvent) -> some View) -> some View {
        if let e = kalender.lager.event(id) {
            innhold(e).environmentObject(kalender.lager).environmentObject(kalender.lager.settings).environmentObject(kalender.vær)
        } else {
            ContentUnavailableView("Fant ikke hendelsen", systemImage: "calendar")
        }
    }
}

/// Det samme skjemaet som i Almanakk. Gjentakelsen hentes først, så serien ikke mister den.
private struct Redigering: View {
    let event: CalEvent
    @EnvironmentObject private var lager: CalendarStore
    @State private var utkast: EventDraft?
    var body: some View {
        if let utkast { EventEditorView(draft: utkast, focus: .title) } else {
            ProgressView().task { utkast = .editing(event, recurrence: event.recurring ? await lager.recurrence(for: event) : nil) }
        }
    }
}

/// Serie eller møte med andre: de samme valgene som i Almanakk
private struct SlettArk: View {
    let event: CalEvent
    @EnvironmentObject private var lager: CalendarStore
    @Environment(\.dismiss) private var lukk
    @State private var spør = false
    var body: some View {
        VStack(spacing: 16) {
            Text(event.title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
            Button("Slett", role: .destructive) { spør = true }.buttonStyle(.borderedProminent)
            Button("Avbryt") { lukk() }.buttonStyle(.bordered)
        }
        .padding()
        .presentationDetents([.medium])
        .onAppear { spør = true }
        .slettValg(event, vises: $spør,
                   slett: { e, omfang in lager.slettIBakgrunnen(e, scope: omfang, send: SlettValg.senderAvlysning(e)); lukk() },
                   skjul: { e, serie in lager.skjul(e, serie: serie); lukk() })
    }
}

/// Datoen til en nedtelling, med systemets egen kalender. Lagres når arket lukkes.
struct DatoArk: View {
    @State var valg: RNBro.Dato_
    var lukk: () -> Void

    var body: some View {
        NavigationStack {
            DatePicker("Dato", selection: $valg.dato, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .environment(\.locale, Dato.norsk)
                .padding(.horizontal)
                .navigationTitle("Velg dato")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button { lukk() } label: { KnappEtikett(tekst: "Ferdig", symbol: "checkmark") } } }
        }
        .onDisappear { RNBro.shared.ferdigMedDato(valg) }
    }
}
