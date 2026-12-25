// Skisse 3: blokkerte nettsteder. Pluss nederst i søylen legger til; samme side (BlokkeringSkjerm) brukes for
// nye og eksisterende (aldri samme side to ganger).
import SwiftUI

struct FokusSkjerm: View {
    @EnvironmentObject var lager: Lager
    @State private var ny = Skjermbilde.navn.hasPrefix("blokk-ny")

    var body: some View {
        RoListe {
            Section {
                if lager.innst.blokkert.isEmpty {
                    ContentUnavailableView {
                        Label("Ingen blokkerte nettsteder", systemImage: "nosign")
                    } description: {
                        Text("Trykk + for å legge til et nettsted du vil holde deg unna.")
                    }
                    .listRowBackground(Color.clear)
                }
                ForEach(lager.innst.blokkert) { b in
                    NavigationLink(value: b.side) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.side).fixedSize(horizontal: false, vertical: true)
                                Text(b.beskrivelse).font(.footnote).foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: b.pusterom == true ? "hourglass" : "nosign")
                        }
                    }
                    .swipeActions {
                        Button("Slett", systemImage: "trash", role: .destructive) { slett(b) }
                    }
                }
            }
            // «Kan åpne likevel: Etter 10 s» er flyttet inn på hvert nettsted som Pusterom (Tor 20.12.2026),
            // så det finnes én funksjon for å åpne likevel, ikke to.
        }
        .navigationTitle("Fokus")
        .navigationDestination(for: String.self) { side in BlokkeringSkjerm(side: side) }
        .refreshable { lager.hentPaaNytt() }
        .toolbar {
            let k = Button { ny = true } label: { Label("Nytt nettsted", systemImage: "plus") }.buttonStyle(.borderedProminent)
            if Skjermbilde.navn == "fokus-v1" {
                ToolbarSpacer(.flexible, placement: .bottomBar)
                ToolbarItem(placement: .bottomBar) { k }
            } else if Skjermbilde.navn == "fokus-v2" {
                ToolbarItem(placement: .topBarTrailing) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }.sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .bottomBar) { k }
            } else if Skjermbilde.navn == "fokus-v3" {
                ToolbarItem(placement: .bottomBar) { Spacer() }
                ToolbarItem(placement: .bottomBar) { k }
            } else if Skjermbilde.navn == "fokus-v4" {
                ToolbarItem(placement: .topBarTrailing) { EmptyView() }
                ToolbarItem(placement: .bottomBar) { k }
            } else {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                ToolbarItem(placement: .bottomBar) { k }
            }
        }
        .sheet(isPresented: $ny) {
            NavigationStack { BlokkeringSkjerm(side: nil) }
                .environmentObject(lager)
                .presentationDetents([.medium, .large])
#if os(macOS)
                .frame(minWidth: 420, minHeight: 420)
#endif
        }
    }

#if os(macOS)
    private var leggTilPlass: ToolbarItemPlacement { .primaryAction }
#else
    private var leggTilPlass: ToolbarItemPlacement { .bottomBar }
#endif

    private func slett(_ b: Blokkering) {
        lager.endre("\(b.side) er fjernet") { $0.blokkert.removeAll { $0.side == b.side } }
    }
}

/// Ett blokkert nettsted – både nytt (side == nil, i et ark) og eksisterende. Endringer lagres med en gang.
struct BlokkeringSkjerm: View {
    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) private var lukk
    @Environment(\.dynamicTypeSize) private var skrift
    @Environment(\.colorScheme) private var fargevalg
    let side: String?
    @State private var adresse = Skjermbilde.adresse
    @State private var utkast = Skjermbilde.utkast
    @FocusState private var iFelt: Bool

    private var indeks: Int? { lager.innst.blokkert.firstIndex { $0.side == side } }
    private var regel: Binding<Blokkering> {
        Binding(
            get: { indeks.map { lager.innst.blokkert[$0] } ?? utkast },
            set: { ny in if let i = indeks { lager.innst.blokkert[i] = ny } else { utkast = ny } })
    }

    var body: some View {
        Form {
            if side == nil {
                Section {
                    TextField("Adresse", text: $adresse, prompt: Text("tiktok.com"))
#if os(iOS)
                        .keyboardType(.URL).textInputAutocapitalization(.never)
#endif
                        .autocorrectionDisabled()
                        .focused($iFelt)
                        .onSubmit(leggTil)
                } footer: {
                    let s = RoInnstillinger.renSide(adresse)
                    if !s.isEmpty && !RoInnstillinger.gyldigSide(s) {
                        Text("Skriv hele adressen, for eksempel tiktok.com.")
                    }
                }
            }
            if let s = side, LangtNavn.gjelder(s) {
                Section { Text(s).fixedSize(horizontal: false, vertical: true) }
            }
            Section {
                Picker("Når", selection: regel.modus) {
                    Text("Alltid").tag("alltid")
                    Text("Tider").tag("tider")
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            } footer: {
                Text(forklaring(regel.wrappedValue.modus))
            }
            if regel.wrappedValue.modus == "tider" {
                Section("Dager") {
                    // Stor skrift: to rader, så bokstavene ikke klemmes i stykker
                    if skrift.isAccessibilitySize {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))], spacing: 8) {
                            ForEach(1...7, id: \.self) { dagKnapp($0) }
                        }
                    } else {
                        HStack { ForEach(1...7, id: \.self) { dagKnapp($0) } }
                    }
                }
                Section("Tid") {
                    DatePicker("Fra", selection: klokke(regel.fra), displayedComponents: .hourAndMinute)
                    DatePicker("Til", selection: klokke(regel.til), displayedComponents: .hourAndMinute)
                }
            }
            Section {
                Toggle("Pusterom", isOn: Binding(
                    get: { regel.wrappedValue.pusterom ?? true },
                    set: { regel.wrappedValue.pusterom = $0 }))
            } footer: {
                Text("Kan åpnes likevel: du venter 10 sekunder, så er nettstedet åpent i 10 minutter.")
            }
            if let s = side, indeks != nil {
                Section {
                    Button("Slett", systemImage: "trash", role: .destructive) {
                        lager.endre("\(s) er fjernet") { $0.blokkert.removeAll { $0.side == s } }
                        lukk()
                    }
                }
            }
        }
<<<<<<< ours
        .roSkjema()
=======
        .defaultScrollAnchor(Skjermbilde.anker)
>>>>>>> theirs
        .medFeilbanner()
        .navigationTitle(side.map(LangtNavn.tittel) ?? "Nytt nettsted")
#if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
#endif
        .toolbar {
            if side == nil {
                ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { lukk() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Legg til", action: leggTil).disabled(!RoInnstillinger.gyldigSide(RoInnstillinger.renSide(adresse)))
                }
            }
        }
        .onAppear { if side == nil { iFelt = true } }
        // Et sveip ned mister ikke adressen han har skrevet – bare «Avbryt» forkaster
        .interactiveDismissDisabled(side == nil && !adresse.isEmpty)
    }

    private func leggTil() {
        let s = RoInnstillinger.renSide(adresse)
        guard RoInnstillinger.gyldigSide(s) else { return }
        var r = utkast
        r.side = s
        if r.pusterom == nil { r.pusterom = true }
        // Står nettstedet der alt, byttes regelen på samme plass, og den gamle kan hentes tilbake i boblen
        if let i = lager.innst.blokkert.firstIndex(where: { $0.side == s }) {
            if lager.innst.blokkert[i] != r {
                lager.endre("Regelen for \(s) er byttet") { $0.blokkert[i] = r }
            }
        } else {
            lager.innst.blokkert.append(r)
        }
        lukk()
    }

    /// Siste valgte dag kan ikke slås av – da ville nettstedet aldri blitt blokkert.
    private func dagKnapp(_ d: Int) -> some View {
        let paa = regel.wrappedValue.dager.contains(d)
        return Button {
            var r = regel.wrappedValue
            if paa {
                guard r.dager.count > 1 else { return }
                r.dager.removeAll { $0 == d }
            } else {
                r.dager.append(d)
            }
            regel.wrappedValue = r
        } label: {
            let bokstav = Text(["M", "T", "O", "T", "F", "L", "S"][d - 1])
#if os(macOS)
            // Mac viser ikke .tint på .bordered, så valgte dager tegnes fylt (etter-ro-12)
            bokstav.fontWeight(paa ? .semibold : .regular)
                .foregroundStyle(!paa ? Color.primary : fargevalg == .dark ? Color.black : Color.white)
                .frame(width: 32, height: 26)
                .background(paa ? Color.accentColor : Color.secondary.opacity(0.15), in: .rect(cornerRadius: 7))
                .contentShape(.rect)
#else
            bokstav
#endif
        }
#if os(macOS)
        .buttonStyle(.plain)
#else
        .buttonStyle(.bordered)
        .tint(paa ? Color.accentColor : Color.secondary)
#endif
        .accessibilityLabel(["mandag", "tirsdag", "onsdag", "torsdag", "fredag", "lørdag", "søndag"][d - 1])
        .accessibilityAddTraits(paa ? .isSelected : [])
    }

    private func forklaring(_ modus: String) -> String {
        switch modus {
        case "tider": return "Blokkert bare de dagene og timene du velger."
        default: return "Blokkert hele tiden."
        }
    }

    private func klokke(_ minutter: Binding<Int>) -> Binding<Date> {
        Binding(
            // Klokkeslettet settes direkte: «midnatt + minutter» ble en time feil dagene klokka stilles
            get: { Calendar.current.date(bySettingHour: minutter.wrappedValue / 60, minute: minutter.wrappedValue % 60, second: 0, of: .now) ?? .now },
            set: { d in
                let k = Calendar.current.dateComponents([.hour, .minute], from: d)
                minutter.wrappedValue = (k.hour ?? 0) * 60 + (k.minute ?? 0)
            })
    }
}

/// Lange nettstednavn får ikke plass i tittelen uten å kuttes: da står navnet som første rad på siden.
enum LangtNavn {
    static func gjelder(_ side: String) -> Bool { side.count > 24 }
    static func tittel(_ side: String) -> String { gjelder(side) ? "Nettsted" : side }
}
