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

    struct Utgave: Decodable, Equatable { var kode: String, sha: String, motor: String; var bro: Int? }
    /// Øk den når koden som følger med appen, eller broen, er nyere enn det som ligger på nettet. Kode over nett med et
    /// annet tall (uten tall: 1) brukes ikke, ellers ville gammel nettkode slått ut den nye i appen (28.12.2026).
    static let bro = 2
    private struct Rad: Decodable { var v: Utgave }

    /// Øker når det er ny kode å vise
    @Published private(set) var runde = 0
    /// Startet ikke, heller ikke med koden som fulgte med appen
    @Published private(set) var stoppet = false

    private static let innebygd = "innebygd", aktivNøkkel = "hjem.rn.aktiv", prøverNøkkel = "hjem.rn.prover", dårligNøkkel = "hjem.rn.darlig"
    @Published private(set) var startet = false
    private var henter: String?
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
            Task { @MainActor in
                RNKode.shared.klar()
                RNBro.shared.ta(json)
            }
        }
    }

    /// Siden er oppe: koden virker
    private func klar() { lager.removeObject(forKey: Self.prøverNøkkel) }

    /// Kalles før siden tegnes. Kode som to ganger ikke kom i gang (appen krasjet), brukes ikke mer.
    func start() {
        guard !startet else { return }
        startet = true
        // Ny utgave av appen: begynn med koden som fulgte med
        let bygg = ["CFBundleShortVersionString", "CFBundleVersion"].map { Bundle.main.object(forInfoDictionaryKey: $0) as? String ?? "" }.joined(separator: " ")
        if lager.string(forKey: "hjem.rn.bygg") != bygg {
            for n in [Self.aktivNøkkel, Self.dårligNøkkel, Self.prøverNøkkel] { lager.removeObject(forKey: n) }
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
        ReactNativeHostManager.shared.initialize()
    }

    /// Peker biblioteket på koden som skal kjøre, og noterer forsøket til siden melder at den er oppe
    private func velg() {
        var sha = Self.innebygd
        if let a = lager.dictionary(forKey: Self.aktivNøkkel) as? [String: String], let s = a["sha"], a["motor"] == ReactNativeHostManager.motor, (a["bro"] ?? "1") == String(Self.bro),
           FileManager.default.fileExists(atPath: Self.fil(s).path) { sha = s }
        ReactNativeHostManager.kode = sha == Self.innebygd ? nil : Self.fil(sha)
        let p = lager.dictionary(forKey: Self.prøverNøkkel)
        let ganger = p?["sha"] as? String == sha ? (p?["ganger"] as? Int ?? 0) : 0
        lager.set(["sha": sha, "ganger": ganger + 1], forKey: Self.prøverNøkkel)
    }

    /// Prøver på nytt etter at ingen kode kom i gang
    func prøvIgjen() {
        stoppet = false
        startet = false
        start()
    }

    /// Ny rad fra serveren
    func ta(_ raw: Data) {
        guard let u = try? JSONDecoder().decode(Rad.self, from: raw).v else {
            Feillogg.logg("vegg.rn.lesing", "Raden lot seg ikke lese")
            return
        }
        guard u.motor == ReactNativeHostManager.motor, (u.bro ?? 1) == Self.bro, u.sha != lager.string(forKey: Self.dårligNøkkel), henter != u.sha,
              (lager.dictionary(forKey: Self.aktivNøkkel) as? [String: String])?["sha"] != u.sha,
              u.sha.count == 64, u.sha.allSatisfy(\.isHexDigit), let url = URL(string: u.kode), url.scheme == "https" else { return }
        henter = u.sha
        Task {
            defer { henter = nil }
            do {
                let (d, svar) = try await URLSession.shared.data(from: url)
                guard (svar as? HTTPURLResponse)?.statusCode == 200,
                      SHA256.hash(data: d).map({ String(format: "%02x", $0) }).joined() == u.sha else {
                    Feillogg.logg("vegg.rn.henting", "Koden stemmer ikke med sha: \(u.sha)")
                    return
                }
                try d.write(to: Self.fil(u.sha), options: .atomic)
                lager.set(["sha": u.sha, "motor": u.motor, "bro": String(Self.bro)], forKey: Self.aktivNøkkel)
                for f in (try? FileManager.default.contentsOfDirectory(at: Self.mappe, includingPropertiesForKeys: nil)) ?? []
                where f != Self.fil(u.sha) && f != ReactNativeHostManager.kode { try? FileManager.default.removeItem(at: f) }
                // Siden er framme: bytt med en gang, uten å starte appen på nytt
                if startet, !stoppet {
                    ReactNativeHostManager.shared.cleanupPreviousInstance()
                    RNBro.shared.nyKode()
                    velg()
                    ReactNativeHostManager.shared.initializeInstance()
                    runde += 1
                }
            } catch {
                if !erAvbrutt(error), !(error is URLError) { Feillogg.logg("vegg.rn.henting", "\(error)") }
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

    var body: some View {
        VStack(spacing: 10) {
            Klokkelinje(innstillinger: innstillinger)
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
        .background { Color(.systemGroupedBackground).ignoresSafeArea() }
        .modifier(VeggHenting())
        .sheet(item: $bro.datovalg) { DatoArk(valg: $0) }
        .sheet(item: $bro.flisvalg) { f in
            // «?? f»: innholdet står mens arket glir ned
            FlisInnstillinger(type: f.type, flis: Binding(get: { bro.flisvalg ?? f }, set: { if let ny = $0 { bro.endret(ny) } })) { bro.taBort(f.type) }
        }
        .sheet(item: $bro.størrelse) { t in
            FlisStorrelseArk(type: t) { bro.valgt($0) }.environmentObject(store).environmentObject(MacData.shared)
        }
        .onAppear { vegg.rediger = false; følgNærhet(); kode.start() }
        .onChange(of: nærhet.nær) { følgNærhet() }
        .onChange(of: vegg.profil) { følgNærhet(); bro.meldTilstand() }
        .onChange(of: vegg.rediger) { følgNærhet(); bro.meldTilstand() }
        .onChange(of: vegg.oppsett) { bro.meldTilstand() }
        .onChange(of: vegg.visLeggTil) { if vegg.visLeggTil { vegg.visLeggTil = false; bro.leggTil() } }
        .onDisappear { vegg.rediger = false }
    }

    /// Oppsettet bytter av seg selv, men aldri midt i en redigering (som på den vanlige veggen)
    private func følgNærhet() {
        if !vegg.rediger { vegg.oppsett = nærhet.nær && vegg.profil == "Tor" ? .nær : .borte }
    }
}

/// Datoen til en nedtelling, med systemets egen kalender. Lagres når arket lukkes.
private struct DatoArk: View {
    @State var valg: RNBro.Dato_
    @Environment(\.dismiss) private var lukk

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
        .presentationDetents([.medium, .large])
        .onDisappear { RNBro.shared.ferdigMedDato(valg) }
    }
}
