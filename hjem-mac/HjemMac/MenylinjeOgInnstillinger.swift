import SwiftUI
import EventKit
import ServiceManagement
import Felles

// MARK: - Menylinjen

/// Lite vindu fra hus-ikonet i menylinjen: været, husk i dag, rask handleliste og siste beskjed.
struct Menylinje: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var data: MacData
    @EnvironmentObject var synk: Synk
    @Environment(\.openWindow) private var openWindow
    @State private var ny = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            WifiRad()
            if !store.innlogget {
                Text("Du er ikke logget inn.").foregroundStyle(.secondary)
                Button("Åpne Hjem og logg inn") { apne(nil) }
            } else {
                if let v = store.vaer, let n = VaerHjelp.naa(v) {
                    HStack(spacing: 10) {
                        VaerSymbol(kode: n.symbol).font(.title)
                        Text("\(Int(n.temp.rounded()))°").font(.title.weight(.light)).monospacedDigit()
                        Text(VaerTjeneste.navn(n.symbol)).foregroundStyle(.secondary)
                    }
                    if let varsel = VaerHjelp.varsel(v) { Label(varsel, systemImage: "umbrella.fill").foregroundStyle(.blue) }
                } else if let kode = store.vaerFeil {
                    Text("Fikk ikke hentet været (\(kode))").foregroundStyle(.secondary)
                    Button("Prøv igjen") { Task { await store.hentVaer(tving: true) } }
                }
                let huske = store.liste.filter { $0.liste == "huske" && !$0.done && ($0.frist ?? "9") <= Dato.idag }
                if !huske.isEmpty {
                    Divider()
                    Text("Husk i dag").font(.headline)
                    ForEach(huske) { ListeRadMac(rad: $0, visFrist: false) }
                }
                EgneIMenylinja()
                Divider()
                let h = store.liste.filter { $0.liste == "handle" && !$0.done }
                Text("Handleliste · \(h.count)").font(.headline)
                if !h.isEmpty {
                    Text(h.map(\.tekst).joined(separator: ", ")).foregroundStyle(.secondary)
                }
                TextField("Legg til vare", text: $ny)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { let t = ny; ny = ""; Task { await store.leggTil(t, liste: "handle", frist: nil) } }
                if let b = store.beskjeder.first {
                    Divider()
                    Text("Beskjed fra \(b.fra ?? "?") · \(Dato.naar(b.created_at))").font(.headline)
                        .onAppear { store.beskjedSynes(b.id, true) }
                        .onDisappear { store.beskjedSynes(b.id, false) }
                        // Ny beskjed øverst mens siden står åpen: uten egen identitet ble onAppear aldri kalt for den nye,
                        // så den ble ikke merket «Sett» før Tor byttet side (kontroll 26.12.2026)
                        .id(b.id)
                    if let t = b.tekst, !t.isEmpty { Text(t) }
                    if let t = b.tegning, !t.strokes.isEmpty { TegningVisning(tegning: t).equatable().frame(maxHeight: 120) }
                }
                Divider()
                HStack {
                    Button("Ny beskjed") { apne(nil); synk.visNyBeskjed = true }
                    Spacer()
                    Button("Åpne Hjem") { apne(.oversikt) }
                }
            }
            HStack {
                Spacer()
                Button("Avslutt Hjem") { NSApplication.shared.terminate(nil) }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private func apne(_ s: Seksjon?) {
        if let s { synk.valgt = s }
        openWindow(id: "hoved")
        NSApplication.shared.activate()
    }
}

/// Egne fliser fra veggen («Lag din egen», Tor 28.12.2026): én linje hver. Bare de som regner av egne tellere og datoer; resten
/// trenger det veggen henter. Hentes når menyen åpnes, så en ny flis er her uten nytt bygg.
private struct EgneIMenylinja: View {
    private struct Linje: Identifiable { let id: String, navn: String, symbol: String, tekst: String }
    @State private var linjer: [Linje] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !linjer.isEmpty { Divider() }
            ForEach(linjer) { l in
                HStack(alignment: .firstTextBaseline) { Label(l.navn, systemImage: l.symbol); Spacer(); Text(l.tekst).foregroundStyle(.secondary).monospacedDigit() }
            }
        }
        .task {
            let sp = [URLQueryItem(name: "id", value: "like.hjem.prove.rn.innhold.*"), URLQueryItem(name: "data->v->>type", value: "eq.egen"), URLQueryItem(name: "select", value: "id,data"), URLQueryItem(name: "order", value: "id")]
            // Uten nett blir linjene fra sist stående
            guard let d = try? await API.shared.rest("GET", "hjem_innstillinger", query: sp), let alle = try? JSONSerialization.jsonObject(with: d) as? [JSONRad] else { return }
            linjer = alle.compactMap { r in
                guard let id = r["id"] as? String, let v = (r["data"] as? JSONRad)?["v"] as? JSONRad, let b = v["beskrivelse"] as? JSONRad, EgenFlis.kilder(b).isEmpty,
                      let f = EgenFlis(beskrivelse: b, valg: v), f.vises, let k = f.kort else { return nil }
                return Linje(id: id, navn: f.navn, symbol: EgenFlis.symboler[f.utseende.symbol] ?? "star.fill", tekst: k)
            }
        }
    }
}

// MARK: - Innstillinger (⌘,)

struct InnstillingerVindu: View {
    var body: some View {
        TabView {
            GenereltInnst().tabItem { Label("Generelt", systemImage: "gearshape") }
            KalenderInnst().tabItem { Label("Kalendere", systemImage: "calendar") }
            KontoInnst().tabItem { Label("Konto", systemImage: "person.crop.circle") }
        }
        .frame(width: 480)
        .padding(20)
        // Feil fra Innstillinger vises her, ikke i hovedvinduet (som kan være lukket)
        .overlay(alignment: .top) { Feilbanner().environmentObject(Store.shared) }
    }
}

struct GenereltInnst: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var varsler: Varsler
    @AppStorage("menylinje") private var menylinje = true
    @State private var henter = false
    @ObservedObject private var wifi = WifiVakt.shared
    @State private var oppstart = SMAppService.mainApp.status == .enabled

    /// Hjem starter ved innlogging, så Wi-Fi-vakta og varslene alltid går (Tor 20.12.2026)
    private func settOppstart(_ pa: Bool) {
        do {
            if pa { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            // I banneret øverst med tjeneste, kode og «Prøv igjen» – ikke rød tekst med rå systemtekst (fe-hjem-05).
            // visFeil fører den også i feilloggen.
            store.visFeil("Start ved innlogging", pa ? "Fikk ikke satt Hjem til å starte ved innlogging." : "Fikk ikke slått av start ved innlogging.",
                          error, sted: "start ved innlogging") { settOppstart(pa) }
        }
        oppstart = SMAppService.mainApp.status == .enabled
    }

    var body: some View {
        Form {
            Picker("Hvem bruker Mac-en", selection: $store.hvem) {
                Text("Tor").tag("Tor")
                Text("Elisabeth").tag("Elisabeth")
            }
            Toggle("Vis Hjem i menylinjen", isOn: $menylinje)
            Toggle("Varsle om nye beskjeder og ting på listene", isOn: $varsler.pa)
            // Forklaring, ikke en feil med kode: grå tekst, aldri rødt (fe-hjem-05)
            if let f = varsler.feil { Text(f).foregroundStyle(.secondary).font(.caption) }
            Toggle("Varsle når Mac-en ikke er på 6 GHz", isOn: $wifi.pa)
            Toggle("Start Hjem ved innlogging", isOn: Binding(get: { oppstart }, set: { settOppstart($0) }))
            LabeledContent("Posisjon for været") {
                HStack {
                    Text(store.sted?.navn ?? "Ikke valgt").foregroundStyle(.secondary)
                    Button("Bruk denne Mac-en") { Task { henter = true; await store.settPosisjon(); henter = false } }
                        .disabled(henter)
                }
            }
            Text("Posisjonen deles av alle enhetene. Værdata fra MET Norway (yr).").font(.caption).foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

struct KalenderInnst: View {
    @EnvironmentObject var data: MacData
    @State private var skjult: [String] = UserDefaults.standard.stringArray(forKey: "skjulteKalendere") ?? []

    var body: some View {
        Form {
            if data.kalendere.isEmpty {
                Text("Hjem har ikke tilgang til kalenderne, eller det finnes ingen.").foregroundStyle(.secondary)
            }
            ForEach(data.kalendere, id: \.calendarIdentifier) { k in
                Toggle(isOn: Binding(get: { !skjult.contains(k.calendarIdentifier) }, set: { v in
                    if v { skjult.removeAll { $0 == k.calendarIdentifier } } else { skjult.append(k.calendarIdentifier) }
                    UserDefaults.standard.set(skjult, forKey: "skjulteKalendere")
                    Task { await data.lastKalender() }
                })) {
                    HStack { Circle().fill(Color(cgColor: k.cgColor)).frame(width: 10, height: 10); Text(k.title) }
                }
            }
        }
        .formStyle(.grouped)
    }
}

struct KontoInnst: View {
    @EnvironmentObject var store: Store
    @State private var sporLoggUt = false
    @State private var kontoMelding = ""
    var body: some View {
        Form {
            LabeledContent("Logget inn som", value: store.innlogget ? (API.shared.email ?? "") : "Ikke logget inn")
            if store.innlogget {
                Button("Logg ut", role: .destructive) {
                    // Utlogging tømmer køen: spør først når noe ikke er sendt (feiljakt gj-b22-04, samme mønster som Gjøreliste)
                    _ = store.leggSlettingIKo()   // sletting i angre-boblen skal med i køen før utlogging
                    if store.harVentende { sporLoggUt = true } else { store.loggUt() }
                }
                .confirmationDialog("Endringer er ikke sendt ennå", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                    Button("Send endringene først, så logg ut") {
                        Task {
                            if await store.sendForUtlogging() { kontoMelding = ""; store.loggUt() }
                            else { kontoMelding = "Endringene kunne ikke sendes nå. Du er fortsatt logget inn." }
                        }
                    }
                    Button("Logg ut og forkast \(store.ventendeTekst)") { store.loggUt() }
                    Button("Avbryt", role: .cancel) {}
                }
                if !kontoMelding.isEmpty {
                    Text(kontoMelding).font(.footnote).foregroundStyle(.secondary)
                }
            }
            LabeledContent("Versjon", value: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "")
                           + " (" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") + ")")
        }
        .formStyle(.grouped)
    }
}
