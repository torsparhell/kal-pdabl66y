import SwiftUI
import EventKit

struct InnstillingerView: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var varsler = Varsler.shared
    @Environment(\.dismiss) private var dismiss
    @State private var henter = false
    @State private var sporLoggUt = false
    @State private var kontoMelding = ""
    @AppStorage(Profilbytte.nøkkel) private var bytte = Profilbytte.knapp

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

                if store.erVegg {
                    Section {
                        Picker("Bytte profil med", selection: $bytte) {
                            ForEach(Profilbytte.allCases) { Text($0.navn).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    } header: {
                        Text("Bytte profil med")
                    } footer: {
                        Text("Knapp øverst til høyre, fast linje over flisene, eller en flis med begge. Hver profil har sine egne fliser.")
                    }
                }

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

                KalenderValg()

                if store.erVegg { NaerhetRad(); NaerhetEnheter() }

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
            .navigationTitle("Innstillinger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } }
            }
        }
    }
}

/// Hvilke kalendere på denne enheten som vises på veggen (design-review 1.12.2026)
struct KalenderValg: View {
    @State private var kalendere: [EKCalendar] = []
    @State private var skjult = Set(UserDefaults.standard.stringArray(forKey: "skjulteKalendere") ?? [])

    var body: some View {
        Section {
            if kalendere.isEmpty {
                Text("Ingen kalendere funnet, eller Hjem har ikke tilgang ennå.").foregroundStyle(.secondary)
            }
            ForEach(kalendere, id: \.calendarIdentifier) { k in
                Toggle(isOn: Binding(get: { !skjult.contains(k.calendarIdentifier) }, set: { vis in
                    if vis { skjult.remove(k.calendarIdentifier) } else { skjult.insert(k.calendarIdentifier) }
                    UserDefaults.standard.set(Array(skjult), forKey: "skjulteKalendere")
                    NotificationCenter.default.post(name: .EKEventStoreChanged, object: nil)
                })) {
                    Label { Text(k.title) } icon: { Circle().fill(Color(cgColor: k.cgColor)).frame(width: 12, height: 12) }
                }
            }
        } header: {
            Text("Kalendere på veggen")
        } footer: {
            Text("Gjelder kalenderen på iPaden. Kalenderne hentes fra kontoene som er lagt inn på denne enheten.")
        }
        .task {
            if EKEventStore.authorizationStatus(for: .event) == .fullAccess {
                kalendere = EKEventStore().calendars(for: .event).sorted { $0.title < $1.title }
            }
        }
    }
}

private struct NaerhetRad: View {
    @ObservedObject private var naerhet = Naerhet.shared
    @AppStorage(Naerhet.btNøkkel) private var bt = true
    @AppStorage(Naerhet.innNøkkel) private var inn = Naerhet.innStandard
    @AppStorage(Naerhet.utNøkkel) private var ut = Naerhet.utStandard
    @AppStorage(Naerhet.minuttNøkkel) private var minutter = Naerhet.minuttStandard

    var body: some View {
        Section {
            Picker("Fingeren holder åpent i", selection: $minutter) {
                ForEach([1, 2, 5, 10, 30], id: \.self) { Text("\($0) min").tag($0) }
            }
            Toggle("Åpne også med Bluetooth", isOn: $bt)
            if bt {
                Stepper("Åpner ved \(inn)", value: $inn, in: -90 ... -25)
                Stepper("Låser under \(min(ut, inn))", value: Binding(get: { min(ut, inn) }, set: { ut = min($0, inn) }), in: -95 ... -25)
            }
            if !naerhet.hindring.isEmpty { Text(naerhet.hindring).foregroundStyle(.orange) }
            LabeledContent("Sterkeste signal nå", value: naerhet.signal.map { "\($0), \(naerhet.nær ? "åpent" : "låst")" } ?? "ingen")
        } header: {
            Text("Nærhet")
        } footer: {
            Text("Nærmere null er sterkere. Alt med Bluetooth som er sterkere enn grensen, åpner e-posten og pengene.")
        }
    }
}

/// Alle synlige Bluetooth-enheter og historikken. De man sperrer åpner ikke skjermen (Tor 27.12.2026).
private struct NaerhetEnheter: View {
    @ObservedObject private var naerhet = Naerhet.shared
    @ObservedObject private var liste = NaerhetListe.shared
    @AppStorage(Naerhet.btNøkkel) private var bt = true
    @AppStorage(Naerhet.gangerNøkkel) private var minst = 0
    @State private var alle = false
    @State private var heleHistorikken = false

    var body: some View {
        if bt {
            Section {
                Picker("Bluetooth åpner for", selection: $minst) {
                    Text("Alle").tag(0)
                    Text("Sett over 10 ganger").tag(10)
                    Text("Sett over 100 ganger").tag(100)
                }
            } footer: {
                Text("Telles på nytt når enheten har vært borte i fem minutter.")
            }
            if !naerhet.sperrede.isEmpty {
                Section("Åpner ikke skjermen") {
                    ForEach(naerhet.sperrede) { e in
                        rad(e, under: liste.enheter.first { e.treffer($0) }.map { "\($0.styrke)" } ?? "ikke i nærheten",
                            spor: liste.spor.first { $0.id == e.id }) {
                            Button("Tillat", systemImage: "arrow.uturn.backward") { naerhet.tillat(e) }
                        }
                    }
                }
            }
            Section {
                let åpne = liste.enheter.filter { !naerhet.erSperret($0) }
                ForEach(alle ? åpne : Array(åpne.prefix(6))) { e in
                    let s = liste.spor.first { $0.id == e.id }
                    rad(e, under: "\(e.styrke) · sett \(s?.ganger ?? 1) ganger", spor: s) {
                        Button("Ikke åpne", systemImage: "nosign") { naerhet.sperr(e) }
                    }
                }
                if åpne.count > 6 {
                    Button(alle ? "Se færre" : "Se alle \(åpne.count)", systemImage: alle ? "chevron.up" : "chevron.down") { alle.toggle() }
                }
            } header: {
                Text("Enheter i nærheten")
            } footer: {
                Text("Sterkeste øverst. Trykk på en enhet for å se alt den sender. Enheter med navn sperres på navnet, uten navn sperres hele merket. Ukjente og Apple-enheter uten navn kan bytte adresse og dukke opp igjen.")
            }
            Section("Historikk, oftest sett øverst") {
                ForEach(heleHistorikken ? liste.spor : Array(liste.spor.prefix(6))) { s in
                    rad(s.enhet, under: "sett \(s.ganger) ganger · sist \(tid(s.sist))", spor: s) { EmptyView() }
                }
                if liste.spor.count > 6 {
                    Button(heleHistorikken ? "Se færre" : "Se alle \(liste.spor.count)", systemImage: heleHistorikken ? "chevron.up" : "chevron.down") { heleHistorikken.toggle() }
                }
            }
            .onAppear { liste.vises = true }
            .onDisappear { liste.vises = false }
        }
    }

    private func tid(_ d: Date) -> String { d.formatted(date: .abbreviated, time: .shortened) }

    private func rad(_ e: Naerhet.Enhet, under: String, spor s: Naerhet.Spor?, @ViewBuilder knapp: () -> some View) -> some View {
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
                knapp().buttonStyle(.bordered)
            }
        }
    }
}
