import SwiftUI
import Felles

struct InnstillingerView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var varsler = Varsler.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage("topp.klokke") private var toppKlokke = false
    @State private var henter = false
    @State private var sporLoggUt = false
    @State private var kontoMelding = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Hvem bruker den", selection: $store.hvem) {
                        Text("Tor").tag("Tor")
                        Text("Elisabeth").tag("Elisabeth")
                    }
                    Picker("Visning", selection: $store.visning) {
                        Text("Vanlig").tag("auto")
                        Text("Veggskjerm").tag("vegg")
                    }
                } header: {
                    Text("Denne enheten")
                } footer: {
                    Text("Veggskjerm holder skjermen på.")
                }

                if Vegger.erPad, store.erFastVegg { DenneSkjermen() }

                if store.hvem == "Tor", store.erFastVegg || UIDevice.current.userInterfaceIdiom == .phone { ProveValg() }
                if store.hvem == "Tor", Naerhet.erTelefon, !store.erFastVegg { FingerRad() }
                if store.hvem == "Tor" { BilRad() }

                Section {
                    if let s = store.sted {
                        LabeledContent("Posisjon", value: s.navn ?? "Lagret")
                    }
                    Button {
                        Task { henter = true; await store.settPosisjon(); henter = false }
                    } label: {
                        HStack { Text("Bruk posisjonen til denne enheten"); if henter { Spacer(); ProgressView() } }
                    }
                    .disabled(henter)   // gk-hjem-24
                } header: {
                    Text("Været")
                } footer: {
                    Text("Trykk her mens du er hjemme. Deles av alle enhetene.")
                }

                Section {
                    Toggle("Nye beskjeder og ting på listene", isOn: $varsler.pa)
                    if let f = varsler.feil { Text(f).font(.footnote).foregroundStyle(.orange) }
                } header: {
                    Text("Varsler")
                } footer: {
                    Text("Varsel om beskjeder til deg og nye ting på handle- og huskelista.")
                }

                Section {
                    NavigationLink { TilgangerSide() } label: { Label("Tilganger", systemImage: "hand.raised") }
                    // Hva profilen hennes kan bruke: bare Tor, bare fra telefonen (Tor 28.12.2026)
                    if store.hvem == "Tor", Naerhet.erTelefon { NavigationLink { RNSidevisning(side: "tilgang") } label: { Label("Elisabeths fliser", systemImage: "person.crop.circle.badge.checkmark") } }
                    NavigationLink { ElisabethSide() } label: { Label("Elisabeths innlogging", systemImage: "person.crop.circle") }
                    Toggle("Klokke i toppmenyen", isOn: $toppKlokke)
                }

                if store.hvem == "Tor" { JobbStatusRad() }

                if store.erVegg { ApningValg() }
                // Bluetooth gjelder bare selve veggskjermen, ikke speilet på iPhone Duo
                if store.erFastVegg { NaerhetRad(); NaerhetEnheter() }

                Section {
                    LabeledContent("Logget inn som", value: API.shared.email ?? "")
                    Button("Logg ut", role: .destructive) {
                        // Utlogging tømmer køen: spør først når noe ikke er sendt (feiljakt gj-b22-04, samme mønster som Gjøreliste)
                        // En sletting som står i angre-boblen legges i køen først, ellers kom raden tilbake etter utlogging
                        _ = store.leggSlettingIKo()
                        if store.harVentende { sporLoggUt = true } else { Task { await Varsler.shared.avregistrer(); store.loggUt(); dismiss() } }
                    }
                    .confirmationDialog("Endringer er ikke sendt ennå", isPresented: $sporLoggUt, titleVisibility: .hidden) {
                        Button("Send endringene først, så logg ut") {
                            Task {
                                if await store.sendForUtlogging() { await Varsler.shared.avregistrer(); store.loggUt(); dismiss() }
                                else { kontoMelding = "Endringene kunne ikke sendes nå. Du er fortsatt logget inn." }
                            }
                        }
                        Button("Logg ut og forkast \(store.ventendeTekst)") { Task { await Varsler.shared.avregistrer(); store.loggUt(); dismiss() } }
                        Button("Avbryt", role: .cancel) {}
                    }
                    if !kontoMelding.isEmpty {
                        Text(kontoMelding).font(.footnote).foregroundStyle(.secondary)
                    }
                }

                Section {
                    LabeledContent("Versjon", value: (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") + " (" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") + ")")
                }
            }
            // Feil fra arket vises i arket, ikke bak det
            .overlay(alignment: .top) { Feilbanner().environmentObject(store) }
            .onAppear { NaerhetListe.shared.vises = true; Naerhet.shared.vurder() }
            .onDisappear { NaerhetListe.shared.vises = false }
            .navigationTitle("Innstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
            }
        }
    }
}

/// Prøveveggen (Tor 28.12.2026): hva iPhone Duo og iPaden viser
private struct ProveValg: View {
    @ObservedObject private var data = ProveData.shared
    @ObservedObject private var vegger = Vegger.shared
    @AppStorage("hjem.prove.speil") private var speil = ""

    var body: some View {
        Section {
            if UIDevice.current.userInterfaceIdiom == .phone {
                Picker("Indre skjerm", selection: $speil) {
                    Text("Som iPaden").tag("")
                    Text("Ny (prøve)").tag("prove")
                    Text("React Native (prøve)").tag("rn")
                }
            }
            Picker(vegger.navn.isEmpty ? "iPaden viser" : "«\(vegger.navn)» viser", selection: Binding(get: { data.ipad }, set: { data.settIpad($0) })) {
                Text("Vanlig").tag("vanlig")
                Text("Prøve").tag("prove")
                Text("React Native (prøve)").tag("rn")
            }
            if let f = data.feil { Text(f).font(.footnote).foregroundStyle(.orange) }
        } header: {
            Text("Veggskjerm")
        } footer: {
            Text("iPaden bytter først når den har denne versjonen.")
        }
        .task { await data.hent() }
    }
}

/// Hvor lenge fingeren holder åpent. Det samme valget på veggskjermen og på telefonen.
private struct FingerValg: View {
    var tittel = "Fingeren holder åpent i"
    @AppStorage(Naerhet.minuttNøkkel) private var minutter = Naerhet.minuttStandard

    var body: some View {
        Picker(tittel, selection: $minutter) {
            ForEach(FingerTid.valg, id: \.self) {
                Text($0 == FingerTid.tilJegLåser ? "Til jeg låser selv" : "\($0) min").tag($0)
            }
        }
        .onChange(of: minutter) { Naerhet.shared.nyTid() }
    }
}

/// Låsen på den indre skjermen (Tor 28.12.2026: «når jeg driver med testing»)
private struct FingerRad: View {
    var body: some View {
        Section {
            FingerValg(tittel: "Holder veggen åpen i")
        } header: {
            Text("Låsen på veggen")
        } footer: {
            Text("«Lås nå», Besøk, bytte av profil og utlogging låser med en gang.")
        }
    }
}

private struct NaerhetRad: View {
    @ObservedObject private var naerhet = Naerhet.shared
    @AppStorage(Naerhet.btNøkkel) private var bt = true
    @AppStorage(Naerhet.innNøkkel) private var inn = Naerhet.innStandard
    @AppStorage(Naerhet.utNøkkel) private var ut = Naerhet.utStandard

    var body: some View {
        Section {
            FingerValg()
            Toggle("Åpne også med Bluetooth", isOn: $bt)
            if bt {
                Stepper("Åpner ved \(inn)", value: $inn, in: -90 ... -25)
                Stepper("Låser under \(min(ut, inn))", value: Binding(get: { min(ut, inn) }, set: { ut = min($0, inn) }), in: -95 ... -25)
            }
            if !naerhet.hindring.isEmpty { Text(naerhet.hindring).foregroundStyle(.orange) }
            LabeledContent("Signal fra knyttet enhet", value: naerhet.signal.map { "\($0), \(naerhet.nær ? "åpent" : "låst")" } ?? "ingen")
        } header: {
            Text("Nærhet")
        } footer: {
            Text("Nærmere null er sterkere. Bare enheter knyttet til kontoen som vises, åpner med Bluetooth. Fingeren virker uansett.")
        }
    }
}

/// Knyttede enheter, alle synlige Bluetooth-enheter og historikken. Bare knyttede åpner skjermen (Tor 27.12.2026).
private struct NaerhetEnheter: View {
    @ObservedObject private var naerhet = Naerhet.shared
    @ObservedObject private var liste = NaerhetListe.shared
    @AppStorage(Naerhet.btNøkkel) private var bt = true
    @State private var alle = false
    @State private var heleHistorikken = false

    var body: some View {
        if bt {
            Section {
                if naerhet.knyttet.isEmpty {
                    Text("Ingen ennå. Trykk «Knytt» ved klokka di under.").foregroundStyle(.secondary)
                }
                ForEach(naerhet.knyttet) { k in
                    rad(k.enhet, under: "\(k.konto) · " + (liste.enheter.first { k.enhet.treffer($0) }.map { "\($0.styrke)" } ?? "ikke i nærheten"),
                        spor: liste.spor.first { $0.id == k.enhet.id })
                }
            } header: {
                Text("Åpner skjermen")
            } footer: {
                Text("Tors enheter åpner e-posten og pengene. Elisabeths huskes til hennes egne fliser får innhold.")
            }
            Section {
                let andre = liste.enheter.filter { naerhet.konto($0) == nil }
                ForEach(alle ? andre : Array(andre.prefix(6))) { e in
                    let s = liste.spor.first { $0.id == e.id }
                    rad(e, under: "\(e.styrke) · sett \(s?.ganger ?? 1) ganger", spor: s)
                }
                if andre.count > 6 {
                    Button(alle ? "Se færre" : "Se alle \(andre.count)", systemImage: alle ? "chevron.up" : "chevron.down") { alle.toggle() }
                }
            } header: {
                Text("Andre enheter i nærheten")
            } footer: {
                Text("Sterkeste øverst. Trykk på en enhet for å se alt den sender. Enheter uten navn kan bytte adresse og må da knyttes på nytt.")
            }
            Section("Historikk, oftest sett øverst") {
                ForEach(heleHistorikken ? liste.spor : Array(liste.spor.prefix(6))) { s in
                    rad(s.enhet, under: "sett \(s.ganger) ganger · sist \(tid(s.sist))", spor: s, velg: false)
                }
                if liste.spor.count > 6 {
                    Button(heleHistorikken ? "Se færre" : "Se alle \(liste.spor.count)", systemImage: heleHistorikken ? "chevron.up" : "chevron.down") { heleHistorikken.toggle() }
                }
            }
        }
    }

    private func tid(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }

    private func rad(_ e: Naerhet.Enhet, under: String, spor s: Naerhet.Spor?, velg: Bool = true) -> some View {
        DisclosureGroup {
            if let s {
                LabeledContent("Produsent", value: s.merke ?? "sender ikke")
                LabeledContent("Tjenester", value: s.tjenester.isEmpty ? "sender ingen" : s.tjenester.joined(separator: "\n"))
                LabeledContent("Sendestyrke", value: s.sendestyrke.map { "\($0)" } ?? "sender ikke")
                LabeledContent("Kan kobles til", value: s.kanKobles.map { $0 ? "ja" : "nei" } ?? "ukjent")
                LabeledContent("Rådata", value: s.rådata ?? "ingen")
                LabeledContent("Sterkeste signal", value: "\(s.sterkest)")
                LabeledContent("Først sett", value: tid(s.først))
                LabeledContent("Sist sett", value: tid(s.sist))
                LabeledContent("Adresse her", value: s.id.uuidString)
            }
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(e.tittel)
                    Text(under).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
                Spacer()
                if velg {
                    Menu {
                        ForEach(Vegg.profiler, id: \.self) { navn in
                            Button(navn, systemImage: naerhet.konto(e) == navn ? "checkmark" : "person") { naerhet.knytt(e, til: navn) }
                        }
                        if naerhet.konto(e) != nil {
                            Button("Fjern koblingen", systemImage: "nosign") { naerhet.knytt(e, til: nil) }
                        }
                    } label: {
                        KnappEtikett(tekst: naerhet.konto(e) == nil ? "Knytt" : "Bytt", symbol: "link")
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
    }
}
