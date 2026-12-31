import Combine
import SwiftUI
import Felles
import GjorelisteKjerne

struct HjemView: View {
    @EnvironmentObject var store: Store
    @State private var visInnst = false
    @Environment(\.scenePhase) private var fase
    @Environment(\.horizontalSizeClass) private var bredde
    @Environment(\.verticalSizeClass) private var høyde

    /// Den indre skjermen på iPhone Duo viser iPad-veggen (Tor 28.12.2026). Den ytre har sin egen visning.
    private var indre: Bool { UIDevice.current.userInterfaceIdiom == .phone && bredde == .regular && høyde == .regular }
    private var vegg: Bool { store.erFastVegg && !indre }
    private var klokkelinje: Bool { vegg && bredde == .regular }

    var body: some View {
        NavigationStack {
            Group {
                if vegg {
                    // Veggskjerm: store fliser som leses med et blikk (Tor 30.11.2026, se hjem-ios/DESIGN.md).
                    // Bare når «Visning: Veggskjerm» er valgt, ikke etter skjermbredden (Tor 12.12.2026, valg A).
                    VeggValg(innstillinger: { visInnst = true })
                        // Målet på veggen, så iPhone Duo tegner den i samme størrelse
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { VeggSynk.shared.meldSkjerm($0) }
                } else {
                    List {
                        FrakobletSeksjon()
                        VaerSeksjon()
                        HuskSeksjon()
                        BeskjedSeksjon()
                        ListeSeksjon()
                        FliserSeksjon()
                        MerSeksjon()
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .refreshable { await store.last(); await MacData.shared.lastAlt(alt: false) }
            .navigationTitle(vegg ? "" : Dato.overskrift())
            .toolbar {
                // På veggen ligger tannhjulet i redigeringslinja (Tor 27.12.2026)
                if !klokkelinje {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { visInnst = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                    }
                }
            }
            // Veggen: én tynn linje med klokke, profil og lås i stedet for egne rader (Tor 27.12.2026)
            .toolbar(klokkelinje ? .hidden : .automatic, for: .navigationBar)
            .statusBarHidden(klokkelinje)
            .overlay(alignment: .bottom) { AngreBobler() }
        }
        // Ligger oppå, så siden på den ytre skjermen står der han forlot den når telefonen lukkes
        .accessibilityHidden(indre)
        .overlay { if indre { VeggSpeil(innstillinger: { visInnst = true }) } }
        .onChange(of: indre, initial: true) { store.speiler = indre }
        .sheet(isPresented: $visInnst) { InnstillingerView().environmentObject(store) }
        // Sparing, Julegaver, Huset og Gjøremål som på Mac (forslag 20.12.2026)
        .environmentObject(MacData.shared)
        // Hentes på nytt hver gang appen kommer fram (gk-hjem-04: før bare én gang, så tallene ble gamle).
        // iPhone henter bare innstillinger og gjøremål her; resten når siden åpnes (gk-hjem-23).
        .task(id: fase) { if fase == .active { await MacData.shared.lastAlt(alt: false) } }
    }
}

/// Angre-boblen nederst: avkrysset gjøremål, fjernet beskjed, slettet rad og slettet sparemål. Ligger også på sidene som
/// åpnes fra «Mer» – der er forsiden dekket, så boblen (og Angre) syntes ikke (kontroll 22.12.2026).
struct AngreBobler: View {
    @EnvironmentObject var store: Store
    @ObservedObject private var data = MacData.shared
    @ObservedObject private var handle = HandleLager.felles
    @ObservedObject private var bro = RNBro.shared
    var body: some View {
        // Veggen i React Native viser den samme angringen i sin egen boble (SwiftGjort)
        if store.erVegg, bro.tarGjort {
            EmptyView()
        } else if let o = data.angreOppgave {
            // Gjøremål krysset av: samme boble som beskjeder og listerader (fl-hjem-01)
            boble("«\(o.t)» er krysset av") { data.angreFullfor() }
        } else if let r = store.angreHusk {
            boble("«\(r.tekst)» er krysset av") { Task { await store.angreKryss() } }
        } else if let b = store.angreBeskjed {
            boble("Beskjeden \(b.fra.map { "fra \($0) " } ?? "")er fjernet") { store.angreFjern() }
        } else if let r = store.angreRad {
            boble(Angrebunke.tekst(antall: store.angreBunke.count, siste: r.tekst)) { store.angreSletting() }
        } else if let a = data.angreSparemal {
            // Slettet sparemål, som på Mac (kontroll 22.12.2026)
            boble("Sparemålet «\(a.mal.navn.isEmpty ? "Mål" : a.mal.navn)» er slettet") { Task { await data.angreSlettSparemal() } }
        } else if store.erVegg, handle.angre != nil {
            // Krysset av på handleliste-flisa: den samme boblen som i Handle
            HandleAngreboble()
        }
    }

    private func boble(_ tekst: String, angre: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            Text(tekst).font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)   // lange varer bryter i stedet for å kuttes (designgjennomgangen 20.12.2026)
                .padding(.vertical, 8)
            Button("Angre", action: angre).font(.subheadline.bold()).fixedSize().frame(minHeight: 44)
        }
        .padding(.horizontal, 18)
        // Med én linje ser dette ut som pillen før; med flere linjer havner ikke teksten utenfor runde ender
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}


/// «Fliser til iPaden» (Tor 28.12.2026 kl. 12.40): velge, lage og sende fliser fra telefonen. Siden er React Native og kommer
/// over nett; raden vises når serveren sier at den er klar («hjem.tillatt», feltet telefon).
private struct FliserSeksjon: View {
    @State private var sider = RNTillatt.shared.sider
    var body: some View {
        Section {
            if Naerhet.erTelefon {
                ForEach(sider, id: \.side) { s in NavigationLink { RNSidevisning(side: s.side) } label: { Label(s.navn, systemImage: s.ikon) } }
            }
        }
        .task { await ProveData.shared.hent(); sider = RNTillatt.shared.sider }
    }
}

// MARK: - Mer (Tor sa ja 20.12.2026)

/// De samme delene som Mac har i sidepanelet, med de samme sidene (Seksjoner.swift er delt med Mac).
/// Står nederst i lista; veggvisningen er ikke endret.
struct MerSeksjon: View {
    @EnvironmentObject var data: MacData
    var body: some View {
        Section {
            NavigationLink { GjoremalView().overlay(alignment: .bottom) { AngreBobler() } } label: {
                LabeledContent { Text("\(data.oppgaver.count)").monospacedDigit() } label: { Label("Gjøremål", systemImage: "checkmark.circle") }
            }
            NavigationLink { SparingView().overlay(alignment: .bottom) { AngreBobler() } } label: { Label("Sparing", systemImage: "chart.line.uptrend.xyaxis") }
            NavigationLink { JulegaverView() } label: { Label("Julegaver", systemImage: "gift") }
            NavigationLink { HusetView() } label: { Label("Huset", systemImage: "house") }
        }
    }
}

// MARK: - Uten nett

/// Vises øverst når siste henting feilet: hvor gamle dataene er, og om noe venter på å bli sendt.
struct FrakobletSeksjon: View {
    @EnvironmentObject var store: Store

    var body: some View {
        if let grunn = store.frakoblet {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(grunn).font(.headline)
                        Group {
                            if let t = store.oppdatert {
                                Text("Viser det som var oppdatert \(t.formatted(.relative(presentation: .named).locale(Dato.norsk))).")
                            } else {
                                Text("Har ikke hentet noe ennå.")
                            }
                            if !store.ventende.isEmpty {
                                Text(store.ventende.count == 1 ? "1 endring sendes når nettet er tilbake." : "\(store.ventende.count) endringer sendes når nettet er tilbake.")
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "wifi.slash").foregroundStyle(.orange)
                }
                .accessibilityElement(children: .combine)
                Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await store.last() } }   // gk-hjem-18
            }
        }
    }
}

// MARK: - Klokke (iPad)

struct KlokkeSeksjon: View {
    var stor: Bool
    var body: some View {
        Section {
            TimelineView(.everyMinute) { ctx in
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk))
                        .font(.system(size: stor ? 64 : 34, weight: .bold))
                        .monospacedDigit()
                    Text(Dato.overskrift(ctx.date))
                        .font(stor ? .title3 : .body)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
        }
    }
}

// MARK: - Vær

struct VaerSeksjon: View {
    @EnvironmentObject var store: Store
    /// Følger tekststørrelsen, så «-12°» ikke deles over to linjer
    @ScaledMetric private var timeBredde: CGFloat = 52

    var body: some View {
        Section("Været") {
            if store.sted == nil {
                Text("Velg hvor været skal vises fra.").foregroundStyle(.secondary)
                Button("Bruk posisjonen til denne enheten") { Task { await store.settPosisjon() } }
            } else if let v = store.vaer, let naa = VaerHjelp.naa(v) {
                let idag = VaerHjelp.resten(v)
                HStack(spacing: 14) {
                    VaerSymbol(kode: naa.symbol)
                        .font(.system(size: 48))
                        .frame(width: 64)
                    Text("\(Int(naa.temp.rounded()))°")
                        .font(.system(size: 48, weight: .light))
                        .monospacedDigit()
                    VStack(alignment: .leading, spacing: 2) {
                        Text(VaerTjeneste.navn(naa.symbol))
                        Text(oppsummering(idag)).font(.subheadline).foregroundStyle(.secondary)
                        Text("Vind \(Int(naa.vind.rounded())) m/s").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(Array(VaerHjelp.timeliste(v).enumerated()), id: \.element.id) { i, t in
                            VStack(spacing: 6) {
                                Text(i == 0 ? "Nå" : t.tid.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(Dato.norsk)))
                                    .font(.footnote).foregroundStyle(.secondary)
                                VaerSymbol(kode: t.symbol)
                                    .font(.title3)
                                    .frame(height: 26)
                                Text("\(Int(t.temp.rounded()))°").monospacedDigit()
                                Text(t.nedbor.map { $0 > 0 ? String(format: "%.1f", $0).replacingOccurrences(of: ".", with: ",") : " " } ?? " ")
                                    .font(.caption2).foregroundStyle(.tint)
                            }
                            .frame(width: timeBredde)
                        }
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            } else if let kode = store.vaerFeil {
                Label("Fikk ikke hentet været (\(kode))", systemImage: "exclamationmark.icloud").foregroundStyle(.secondary)
                Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await store.hentVaer(tving: true) } }
            } else {
                HStack { ProgressView(); Text("Henter været").foregroundStyle(.secondary) }
            }
        }
    }

    private func oppsummering(_ t: [Vaer.Time]) -> String {
        guard let lo = t.map(\.temp).min(), let hi = t.map(\.temp).max() else { return "" }
        let mm = t.compactMap(\.nedbor).reduce(0, +)
        let regn = mm >= 0.1 ? String(format: "%.1f mm", mm).replacingOccurrences(of: ".", with: ",") : "oppholdsvær"
        return "Resten av dagen \(Int(lo.rounded()))° til \(Int(hi.rounded()))°, \(regn)"
    }
}

// MARK: - Husk i dag

struct HuskSeksjon: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let huske = store.liste.filter { !$0.done && $0.liste == "huske" && ($0.frist ?? "9") <= Dato.idag }
        let handle = store.liste.filter { !$0.done && $0.liste == "handle" }
        let nye = store.beskjeder.filter { $0.sett_at == nil && store.erTilMeg($0) }
        Section("Husk i dag") {
            ForEach(huske) { r in ListeRadView(rad: r, visFrist: false) }
            if !handle.isEmpty {
                Label {
                    Text("**Handle:** \(handleTekst(handle))")
                } icon: {
                    Image(systemName: "cart.fill").foregroundStyle(.green)
                }
            }
            if !nye.isEmpty {
                Label(nye.count == 1 ? "Ny beskjed fra \(nye[0].fra ?? "")" : "\(nye.count) nye beskjeder", systemImage: "heart.fill")
                    .foregroundStyle(.pink)
            }
            if huske.isEmpty && handle.isEmpty && nye.isEmpty {
                Text("Ingenting å huske i dag.").foregroundStyle(.secondary)
            }
        }
    }
}

private func handleTekst(_ h: [ListeRad]) -> String {
    h.prefix(4).map(\.tekst).joined(separator: ", ") + (h.count > 4 ? " og \(h.count - 4) til" : "")
}

// MARK: - Lister

struct ListeSeksjon: View {
    @EnvironmentObject var store: Store
    @AppStorage("valgtListe") private var valgt = "handle"
    var body: some View {
        Section {
            Picker("Liste", selection: $valgt) {
                Text("Handleliste").tag("handle")
                Text("Huskeliste").tag("huske")
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
        Section {
            // Handlelista er den felles lista (felles/Handle, Tor 21.12.2026 skisse 3A): én rad som åpner samme side
            // som Handle-appen og Gjøreliste – ingen egen kopi her.
            if valgt == "handle" {
                HandleGjoremalRad(poeng: nil, farge: .green, visTom: true)
            } else {
            ForEach(rader) { r in ListeRadView(rad: r, visFrist: true) }
            NyttAHuske()
            }
        }
    }

    private var rader: [ListeRad] {
        store.liste.filter { $0.liste == valgt }.sorted { a, b in
            if a.done != b.done { return !a.done }
            let fa = a.frist ?? "9", fb = b.frist ?? "9"
            if fa != fb { return fa < fb }
            return a.created_at < b.created_at
        }
    }
}

/// Feltet for noe nytt på huskelista, med dato. Det samme i lista på telefonen og på veggen (Tor 28.12.2026).
struct NyttAHuske: View {
    @EnvironmentObject var store: Store
    /// Arket på veggen: det som står i feltet når arket lukkes, legges også til
    var lagreVedLukking = false
    @State private var ny = ""
    @State private var frist: String? = Dato.idag
    @State private var velgDato = false
    @State private var dato = Date()
    @FocusState private var fokus: Bool
    /// Datoen som gjelder nå: «I dag» valgt i går (appen lå åpen over midnatt) er dagens dato (kontroll 22.12.2026)
    private var gyldigFrist: String? { frist.map { max($0, Dato.idag) } }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "plus.circle.fill")
                .font(.title2)
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            TextField("Legg til noe å huske", text: $ny)
                .focused($fokus)
                .submitLabel(.done)
                .onSubmit { leggTil(); fokus = true }
            Menu {
                Button("I dag") { frist = Dato.idag }
                Button("I morgen") { frist = Dato.imorgen }
                Button("Velg dato") { velgDato = true }
                Button("Ingen dato") { frist = nil }
            } label: {
                Label(gyldigFrist.map { Dato.fristTekst($0) } ?? "Dato", systemImage: "calendar")
                    .font(.subheadline)
            }
        }
        .frame(minHeight: 44)
        .onAppear { if lagreVedLukking { fokus = true } }
        .onDisappear { if lagreVedLukking { leggTil() } }
        .sheet(isPresented: $velgDato) {
            NavigationStack {
                DatePicker("Frist", selection: $dato, in: Date()..., displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .environment(\.locale, Dato.norsk)
                    .padding()
                    .navigationTitle("Velg dato")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { frist = Dato.dag(dato); velgDato = false } }
                        ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { velgDato = false } }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private func leggTil() {
        let t = ny.trimmingCharacters(in: .whitespacesAndNewlines), f = gyldigFrist
        ny = ""
        guard !t.isEmpty else { return }
        Task { await store.leggTil(t, liste: "huske", frist: f) }
    }
}

/// Feltet som ark fra huskeliste-flisa, så tastaturet aldri dekker det
struct HuskeArk: View {
    @Environment(\.dismiss) private var lukk
    var body: some View {
        NavigationStack {
            List { NyttAHuske(lagreVedLukking: true) }
                .navigationTitle("Huskeliste")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
        }
        .presentationDetents([.medium])
    }
}

/// Toppen på handleliste- og huskeliste-flisa: tittelen, og pluss øverst til høyre. React Native-veggen flytter Maksimer
/// til venstre for plussen (storHoyre i App.tsx).
private struct FlisTopp: View {
    let tittel, ikon, pluss: String
    var farge: Color = .secondary
    let leggTil: () -> Void
    @Environment(\.flisBlekk) private var blekk
    @Environment(\.flisTradisjonell) private var tradisjonell
    @Environment(\.flisTittel) private var egen

    /// Uten tittel tar toppen ingen plass, men plussen står der den sto. Radene holder seg unna den (`toppPlass`).
    var body: some View {
        if egen.vis {
            HStack {
                Label { Text((egen.tekst ?? tittel).uppercased()) } icon: { Image(systemName: egen.ikon ?? ikon) }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(egen.farge ?? (tradisjonell ? farge : .secondary))
                Spacer(minLength: 0)
                knapp
            }
        } else {
            Color.clear.frame(maxWidth: .infinity).frame(height: 0)
                .overlay(alignment: .topTrailing) { knapp }
                .padding(.bottom, -8)   // lufta mellom toppen og radene
                .zIndex(1)
        }
    }

    private var knapp: some View {
            Button(action: leggTil) {
                Image(systemName: "plus").font(.title3.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(blekk)
            .accessibilityLabel(pluss)
            .padding(-12)   // trykkflaten går ut i kanten av flisa, så tittellinja ikke blir høyere
    }
}

/// Uten tittel står plussen i samme høyde som den første raden
private struct ToppPlass: ViewModifier {
    @Environment(\.flisTittel) private var tittel
    func body(content: Content) -> some View { content.padding(.trailing, tittel.vis ? 0 : 36) }
}

struct ListeRadView: View {
    @EnvironmentObject var store: Store
    let rad: ListeRad
    let visFrist: Bool

    var body: some View {
        HStack(spacing: 12) {
            Button {
                Task { await store.veksle(rad) }
            } label: {
                Image(systemName: rad.done ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(rad.done ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(rad.done ? "Merk som ikke ferdig" : "Kryss av")
            Text(rad.tekst)
                .foregroundStyle(rad.done ? .secondary : .primary)
                .frame(maxWidth: .infinity, alignment: .leading)
            if visFrist, let f = rad.frist {
                Text(Dato.fristTekst(f))
                    .font(.subheadline)
                    .foregroundStyle(!rad.done && f <= Dato.idag ? Color.orange : Color.secondary)
            }
            // Synlig Slett i tillegg til sveip og langt trykk (gk-hjem-11); angres i boblen nederst.
            Button { Task { await store.slett(rad) } } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Slett «\(rad.tekst)»")
        }
        .frame(minHeight: 44)
        // Lista la sin egen luft utenpå de 44 punktene, så hver rad ble over 70 punkter høy
        .listRowInsets(.vertical, 4)
        .contentShape(Rectangle())
        .sensoryFeedback(.success, trigger: rad.done) { _, ny in ny }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { Task { await store.slett(rad) } } label: { Label("Slett", systemImage: "trash") }
        }
        .contextMenu {
            Button { Task { await store.veksle(rad) } } label: {
                Label(rad.done ? "Ikke ferdig" : "Ferdig", systemImage: rad.done ? "arrow.uturn.backward" : "checkmark")
            }
            Button(role: .destructive) { Task { await store.slett(rad) } } label: { Label("Slett", systemImage: "trash") }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { Task { await store.veksle(rad) } } label: {
                Label(rad.done ? "Ikke ferdig" : "Ferdig", systemImage: rad.done ? "arrow.uturn.backward" : "checkmark")
            }
            .tint(.green)
        }
    }
}

// MARK: - Beskjeder

struct BeskjedSeksjon: View {
    @EnvironmentObject var store: Store

    var body: some View {
        Section("Beskjeder") {
            if store.beskjeder.isEmpty {
                Text("Ingen beskjeder.").foregroundStyle(.secondary)
            }
            ForEach(store.beskjeder) { b in
                let ny = b.sett_at == nil && (store.erTilMeg(b) || store.erVegg)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Fra \(b.fra ?? "?") til \(b.til == "Alle" ? "alle" : (b.til ?? "alle"))")
                        Spacer()
                        Text(Dato.naar(b.created_at) + (b.fra == store.hvem && b.sett_at != nil ? " · Sett" : ""))
                        // Synlig knapp i tillegg til sveip og langt trykk (gk-hjem-11)
                        Button { Task { await store.fjern(b) } } label: { Image(systemName: "archivebox") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Fjern beskjeden")
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    if let t = b.tekst, !t.isEmpty {
                        Text(t).font(store.erVegg ? .title2 : .title3)
                    }
                    if let t = b.tegning, !t.strokes.isEmpty {
                        TegningVisning(tegning: t).equatable()
                            .frame(maxHeight: store.erVegg ? 340 : 260)
                    }
                }
                .padding(.vertical, 6)
                .onAppear { store.beskjedSynes(b.id, true) }
                .onDisappear { store.beskjedSynes(b.id, false) }
                .listRowBackground(ny ? Color.pink.opacity(0.12) : nil)
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    Button(role: .destructive) { Task { await store.fjern(b) } } label: { Label("Fjern", systemImage: "archivebox") }
                }
                .contextMenu {
                    Button(role: .destructive) { Task { await store.fjern(b) } } label: { Label("Fjern", systemImage: "archivebox") }
                }
            }
        }
    }
}

/// Tegner en lagret tegning (samme format som nettsiden).
struct TegningVisning: View, Equatable {
    let tegning: Tegning
    @Environment(\.colorScheme) private var skjema

    // Tegnes bare på nytt når tegningen er ny, ikke hver gang resten av skjermen oppdateres (yt-hjem-3)
    nonisolated static func == (a: Self, b: Self) -> Bool { a.tegning == b.tegning }

    var body: some View {
        let mork = skjema == .dark
        return Canvas { ctx, size in
            for s in tegning.strokes where !s.p.isEmpty {
                let pts = s.p.map { CGPoint(x: $0[0] * size.width, y: ($0.count > 1 ? $0[1] : 0) * size.height) }
                var path = Path()
                path.move(to: pts[0])
                if pts.count == 1 { path.addLine(to: CGPoint(x: pts[0].x + 0.1, y: pts[0].y)) }
                if pts.count > 2 {
                    for i in 1..<(pts.count - 1) {
                        let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
                        path.addQuadCurve(to: mid, control: pts[i])
                    }
                }
                if pts.count > 1 { path.addLine(to: pts[pts.count - 1]) }
                let snitt = s.p.reduce(0.0) { $0 + ($1.count > 2 ? $1[2] : 0.5) } / Double(s.p.count)
                let bredde = s.w * (0.6 + snitt) * 1.6 * size.width / 1000
                ctx.stroke(path, with: .color(strekFarge(s.c, mork: mork)), style: StrokeStyle(lineWidth: bredde, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(tegning.w / max(tegning.h, 0.1), contentMode: .fit)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        .accessibilityLabel("Tegning")
    }
}


// MARK: - Veggen (iPad)
// Tre kolonner liggende, to stående: klokke og vær · husk i dag og beskjed · kalender og handleliste.

/// Skrift med fast grunnstørrelse som likevel følger Dynamic Type (brukes til de store tallene på veggen).
@MainActor private func storSkrift(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    // Speilet på iPhone Duo følger ikke telefonens tekststørrelse, ellers blir det ulikt veggen
    let trekk = Store.shared.speiler ? UITraitCollection(preferredContentSizeCategory: .large) : nil
    return Font.system(size: UIFontMetrics(forTextStyle: .largeTitle).scaledValue(for: size, compatibleWith: trekk), weight: weight)
}

struct VeggView: View {
    var innstillinger: () -> Void
    @Environment(\.horizontalSizeClass) private var klasse
    @EnvironmentObject var store: Store
    @ObservedObject private var kalender = MacData.shared

    fileprivate func flisInnhold(_ f: VeggFlis) -> some View {
        vegginnhold(f)
            .modifier(LåstFlis(flis: f))
            .environment(\.flisTittel, FlisTittel(f))
            .environment(\.flisRader, f.tall("rader", 1...30).map(Int.init))
            .environment(\.flisLuft, f.tall("luft", 0...60) ?? 16)
            .environment(\.flisHjorne, f.tall("hjorne", 0...60) ?? 28)
            .environment(\.flisHoyde, f.h).environment(\.flisBredde, f.b)
            .environment(\.flisTradisjonell, f.tradisjonell)
            .environment(\.flisBlekk, f.tradisjonell ? Color.primary : .white)
    }

    var body: some View {
        GeometryReader { g in
            VStack(spacing: 10) {
                // Første rad i veggen: klokke, profil, lås og tegning (Tor 27.12.2026)
                if klasse == .regular { Klokkelinje(innstillinger: innstillinger).padding(.horizontal, -10) }
                if let grunn = store.frakoblet {
                    Label(grunn, systemImage: "wifi.slash")
                        .font(.headline)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if g.size.width < 600 {
                    // Smal skjerm (telefon): én kolonne som kan rulles – to kolonner ble uleselige
                    ScrollView {
                        VStack(spacing: 16) { KlokkeFlis(); VaerFlis(); GjoremalFlis(data: kalender); BeskjedFlis(); KalenderFlis(); BrevFlis(); HandleFlis() }
                    }
                } else {
                    VeggRutenett { flisInnhold($0) }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .background(Color(.systemGroupedBackground))
        .dynamicTypeSize(.xxLarge ... .accessibility3)
        .modifier(VeggHenting())
    }

    @ViewBuilder private func vegginnhold(_ f: VeggFlis) -> some View {
        switch f.type {
        case .klokke: KlokkeFlis()
        case .profil: EmptyView()   // bare i gamle oppsett, tas bort av fjernProfilflis
        case .vaer: VaerFlis()
        case .gjoremal, .husarbeid: GjøremålFlis(flis: f)
        case .smart: SmartFlis(flis: f)
        case .kalender:
            // Lave fliser har ikke plass til måneden
            if f.h >= 3 || (f.b >= 2 && f.h >= 2) { VeggAlmanakk(skjulte: Set(f.skjulte ?? [])) }
            else { KalenderFlis(skjulte: Set(f.skjulte ?? [])) }
        case .smarthus: Flis(tittel: "Hjemmet", ikon: "house.fill", farger: VeggFarge.smarthus) { SmarthusFlisInnhold(flis: f) }
        case .prikkalender: Flis(tittel: nil, ikon: nil) { VeggPrikkKalender(skjulte: Set(f.skjulte ?? [])) }
        case .brev: BrevFlis(antall: f.antall ?? 5)
        case .spotify: SpotifyFlis(flis: f)
        case .huske: HuskeFlis()
        case .handle: HandleFlis()
        case .tomtfor: TomtForFlis(flis: f)
        case .beskjed: BeskjedFlis()
        case .bilder: BilderInnhold(flis: f)
        case .jobb: JobbFlis(flis: f)
        case .sparemal: Flis(tittel: "Sparemål", ikon: "target", farger: VeggFarge.sparemal) { VeggSparemalInnhold(flis: f) }
        case .formue: Flis(tittel: "Formue", ikon: "chart.line.uptrend.xyaxis", farger: VeggFarge.formue) { VeggFormueInnhold(maneder: f.maneder ?? 12, kompakt: f.stil == "kompakt") }
        case .budsjett: Flis(tittel: (f.visning ?? "igjen") == "igjen" ? "Igjen denne måneden" : "Budsjett denne måneden", ikon: "creditcard", farger: VeggFarge.budsjett) { VeggBudsjettInnhold(flis: f) }
        }
    }
}

/// Gjørelistas egen kode (Tor 27.12.2026); innloggingen er Hjems
struct GjørelisteInnhold: View {
    let flis: VeggFlis
    let utenHusarbeid: Bool
    var body: some View {
        GjorelisteFlis(b: flis.b, h: flis.h, bareHus: flis.bareHus ?? false, husarbeid: flis.type == .husarbeid, tradisjonell: flis.tradisjonell,
                       utenHusarbeid: utenHusarbeid, visTittel: flis.visTittel ?? true, tittel: flis.tekst("tittel")) {
            let t = try await API.shared.token()
            return HjemOkt(tilgang: t, utloper: Date().timeIntervalSince1970 + 120, epost: await API.shared.email)
        }
    }
}

/// Tittelen på flisa: skjult, eller med egen tekst, symbol og farge (Tor 28.12.2026)
struct FlisTittel: Equatable {
    var vis = true
    var tekst: String?
    var ikon: String?
    var farge: Color?
    init() {}
    init(_ f: VeggFlis) {
        vis = f.visTittel ?? true
        tekst = f.tekst("tittel")
        ikon = f.tekst("tittelIkon")
        farge = f.tekst("tittelFarge").map { Color(hex: $0) }
    }
}

extension EnvironmentValues {
    @Entry var flisTittel = FlisTittel()
    /// Høyst så mange rader, valgt i React Native
    @Entry var flisRader: Int? = nil
    /// Lufta inne i flisa, og hvor runde hjørnene er
    @Entry var flisLuft: CGFloat = 16
    @Entry var flisHjorne: CGFloat = 28
}

/// Innholdet i én flis utenfor rutenettet (den låste fullskjermen)
struct VeggInnholdAlene: View {
    let flis: VeggFlis
    var body: some View { VeggView(innstillinger: {}).flisInnhold(flis) }
}

/// Felles flis: rolig, uten skygge, som en widget.
struct Flis<Innhold: View>: View {
    var tittel: String?
    var ikon: String?
    var farge: Color = .secondary
    var bakgrunn: AnyShapeStyle = AnyShapeStyle(Color(.secondarySystemGroupedBackground))
    /// Fargeflis: overgang bak hvit tekst
    var farger: [Color]? = nil
    @ViewBuilder var innhold: Innhold
    @Environment(\.colorScheme) var modus
    @Environment(\.flisTradisjonell) private var tradisjonell
    @Environment(\.flisFarger) private var fraServeren
    @Environment(\.flisTittel) private var egen
    @Environment(\.flisLuft) private var luft
    @Environment(\.flisHjorne) private var hjørne

    var body: some View {
        // Tradisjonell: hvit og svart etter systemet, uansett hvilke farger flisa har
        let farger = tradisjonell ? nil : fraServeren ?? self.farger
        let bakgrunn = tradisjonell ? AnyShapeStyle(Color(.secondarySystemGroupedBackground)) : self.bakgrunn
        VStack(alignment: .leading, spacing: 8) {
            // Uten tittel begynner innholdet helt øverst og får plassen
            if let tittel, egen.vis {
                Label { Text((egen.tekst ?? tittel).uppercased()) } icon: { if let ikon = egen.ikon ?? ikon { Image(systemName: ikon) } }
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(egen.farge ?? (farger == nil ? farge : .secondary))
            }
            innhold
        }
        .padding(luft)
        .fontDesign(tradisjonell ? .default : .rounded)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .environment(\.colorScheme, farger == nil ? modus : .dark)
        .background(farger.map { AnyShapeStyle(LinearGradient(colors: $0, startPoint: .topLeading, endPoint: .bottomTrailing)) } ?? bakgrunn,
                    in: .rect(cornerRadius: hjørne))
        .clipShape(.rect(cornerRadius: hjørne))
    }
}

private struct KlokkeFlis: View {
    var body: some View {
        Flis(farger: VeggFarge.klokke) {
            TimelineView(.everyMinute) { ctx in
                VStack(alignment: .leading, spacing: 4) {
                    Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk))
                        .font(storSkrift(88, .heavy))
                        .monospacedDigit()
                        .lineLimit(1) // kutt-ok: klokka (tt:mm) krymper med minimumScaleFactor i stedet for å kuttes
                        .minimumScaleFactor(0.5)
                    Text(Dato.overskrift(ctx.date))
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct VaerFlis: View {
    @EnvironmentObject var store: Store
    @Environment(\.flisHoyde) private var høyde
    @Environment(\.flisBlekk) private var blekk
    @Environment(\.flisTradisjonell) private var tradisjonell

    var body: some View {
        let natt = store.vaer.flatMap { VaerHjelp.naa($0) }?.symbol?.hasSuffix("_night") ?? false
        Flis(tittel: "Været" + (store.sted?.navn.map { " · \($0)" } ?? ""), farge: tradisjonell ? .secondary : .white.opacity(0.8),
             bakgrunn: AnyShapeStyle((natt ? Color.indigo : Color.blue).gradient)) {
            if store.sted == nil {
                Text("Velg posisjon i Innstillinger.").foregroundStyle(blekk)
            } else if let v = store.vaer, let n = VaerHjelp.naa(v) {
                // Smal skjerm og stor skrift: symbolet legger seg over, så temperaturen aldri deles
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 16) {
                        symbol(n)
                        VStack(alignment: .leading, spacing: 0) {
                            temperatur(n).fixedSize()
                            beskrivelse(n, v).frame(idealWidth: 140, alignment: .leading)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        symbol(n)
                        temperatur(n)
                            .lineLimit(1) // kutt-ok: tallet krymper med minimumScaleFactor i stedet for å kuttes
                            .minimumScaleFactor(0.5)
                        beskrivelse(n, v)
                    }
                }
                .foregroundStyle(blekk)
                .accessibilityElement(children: .combine)
                if høyde > 1, let varsel = VaerHjelp.varsel(v) {
                    Label(varsel, systemImage: "umbrella.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(blekk)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(blekk.opacity(0.1), in: .rect(cornerRadius: 16))
                }
                Spacer(minLength: 0)
                // Færre klokkeslett når de ikke får plass, heller enn at tallene deles over to linjer
                if høyde > 1 { ViewThatFits(in: .horizontal) {
                    timerad(VaerHjelp.hvert3(v))
                    timerad(Array(VaerHjelp.hvert3(v).prefix(4)))
                    timerad(Array(VaerHjelp.hvert3(v).prefix(3)))
                    timerad(Array(VaerHjelp.hvert3(v).prefix(2)))
                }
                .foregroundStyle(blekk) }
            } else if let kode = store.vaerFeil {
                Text("Fikk ikke hentet været (\(kode))").font(.title3).foregroundStyle(blekk)
                Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await store.hentVaer(tving: true) } }
                    .buttonStyle(.bordered).tint(blekk)
            } else {
                HStack { ProgressView().tint(blekk); Text("Henter været") }.foregroundStyle(blekk)
            }
        }
    }

    private func symbol(_ n: Vaer.Time) -> some View {
        Image(systemName: VaerTjeneste.sfSymbol(n.symbol))
            .symbolRenderingMode(.multicolor)
            .font(storSkrift(72))
    }

    private func temperatur(_ n: Vaer.Time) -> some View {
        Text("\(Int(n.temp.rounded()))°").font(storSkrift(76, .light)).monospacedDigit()
    }

    private func beskrivelse(_ n: Vaer.Time, _ v: Vaer) -> some View {
        Text(VaerTjeneste.navn(n.symbol) + VaerHjelp.spenn(v)).font(.title3.weight(.medium))
    }

    private func timerad(_ timer: [Vaer.Time]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(timer.enumerated()), id: \.element.id) { i, t in
                VStack(spacing: 6) {
                    Text(i == 0 ? "Nå" : t.tid.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).locale(Dato.norsk)))
                        .font(.subheadline).opacity(0.8).fixedSize()
                    Image(systemName: VaerTjeneste.sfSymbol(t.symbol)).symbolRenderingMode(.multicolor).font(.title2)
                    Text("\(Int(t.temp.rounded()))°").font(.title3.weight(.semibold)).monospacedDigit().fixedSize()
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

private struct GjoremalFlis: View {
    @EnvironmentObject var store: Store
    @ObservedObject var data: MacData
    var bareHus = false
    @Environment(\.flisHoyde) private var høyde
    var body: some View {
        let huske = store.liste.filter { $0.liste == "huske" && ($0.frist ?? "9") <= Dato.idag && !$0.done }
            .sorted { $0.created_at < $1.created_at }
        let alle = data.oppgaver.filter { !bareHus || $0.p == "hjem" }
        let rader = høyde >= 3 ? 9 : (høyde == 2 ? 4 : 1)
        // Fontenen aller øverst når den er forfalt (Tor 28.12.2026)
        let fontene = alle.filter(\.fonteneNaa).prefix(rader)
        let oppgaver = alle.filter { !$0.fonteneNaa }
        let visHuske = huske.prefix(min(3, rader - fontene.count))
        let plass = max(0, rader - fontene.count - visHuske.count)
        let flere = huske.count + alle.count - fontene.count - visHuske.count - oppgaver.prefix(plass).count
        Flis(tittel: "Gjøremål", ikon: "checklist") {
            if huske.isEmpty && alle.isEmpty {
                Text("Ingenting å gjøre i dag.").font(.title2).foregroundStyle(.secondary)
            }
            ForEach(fontene) { o in
                OppgaveRad(o: o).environmentObject(data).font(.title2.weight(.medium))
                Divider()
            }
            ForEach(visHuske) { r in
                ListeRadView(rad: r, visFrist: false).font(.title2.weight(.medium))
                Divider()
            }
            ForEach(oppgaver.prefix(plass)) { o in
                OppgaveRad(o: o).environmentObject(data).font(.title2.weight(.medium))
                Divider()
            }
            if flere > 0 {
                Text("og \(flere) til").font(.title3).foregroundStyle(.secondary)
            }
        }
    }
}

private struct BrevFlis: View {
    var antall = 5
    var body: some View { Flis(tittel: "Brev", ikon: "envelope", farger: VeggFarge.brev) { VeggBrevInnhold(ønsket: antall) } }
}

private struct BeskjedFlis: View {
    @EnvironmentObject var store: Store
    /// «+ N eldre» er trykket: alle beskjedene i flisa, til han trykker igjen
    @State private var alle = false

    var body: some View {
        if alle, store.beskjeder.count > 1 {
            Flis(tittel: "Beskjeder", ikon: "heart.fill", farge: .pink, bakgrunn: AnyShapeStyle(Color.pink.opacity(0.05)), farger: VeggFarge.beskjed) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(store.beskjeder) { b in
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(b.fra ?? "?") · \(Dato.naar(b.created_at))").font(.subheadline).foregroundStyle(.secondary)
                                if let t = b.tekst, !t.isEmpty { Text(t).font(.title3.weight(.semibold)) }
                                if let t = b.tegning, !t.strokes.isEmpty { TegningVisning(tegning: t).equatable().frame(maxHeight: 260) }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contextMenu {
                                Button(role: .destructive) { Task { await store.fjern(b) } } label: { Label("Fjern", systemImage: "archivebox") }
                            }
                        }
                    }
                }
                bytt("Bare den siste", "chevron.up")
            }
        } else if let b = store.beskjeder.first {
            Flis(tittel: "Beskjed fra \(b.fra ?? "?") · \(Dato.naar(b.created_at))", ikon: "heart.fill", farge: .pink,
                 bakgrunn: AnyShapeStyle(Color.pink.opacity(b.sett_at == nil ? 0.10 : 0.05)),
                 farger: VeggFarge.beskjed) {
                if let t = b.tekst, !t.isEmpty {
                    // En lang beskjed krymper før den kuttes; får den ikke plass da heller, kan den rulles
                    ViewThatFits(in: .vertical) {
                        ForEach([Font.largeTitle, .title, .title2, .title3], id: \.self) { Text(t).font($0.weight(.semibold)) }
                        ScrollView { Text(t).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading) }
                    }
                }
                if let t = b.tegning, !t.strokes.isEmpty { TegningVisning(tegning: t).equatable() }
                if store.beskjeder.count > 1 {
                    bytt("+ \(store.beskjeder.count - 1) eldre", "chevron.down")
                }
            }
            .contextMenu {
                Button(role: .destructive) { Task { await store.fjern(b) } } label: { Label("Fjern", systemImage: "archivebox") }
            }
        } else {
            Flis(tittel: "Beskjeder", ikon: "heart", farge: .pink, farger: VeggFarge.beskjed) {
                Text("Ingen beskjeder.").font(.title3).foregroundStyle(.secondary)
            }
        }
    }

    private func bytt(_ tekst: String, _ symbol: String) -> some View {
        Button { withAnimation(.snappy) { alle.toggle() } } label: {
            HStack(spacing: 6) { Text(tekst); Image(systemName: symbol) }
                .font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Huskelista som egen flis (Tor 28.12.2026): den samme lista som på telefonen og «Husk» til Siri. Det som haster, øverst.
private struct HuskeFlis: View {
    @EnvironmentObject var store: Store
    @Environment(\.flisBlekk) private var blekk
    @State private var nytt = false

    var body: some View {
        let rader = store.liste.filter { $0.liste == "huske" && !$0.done }
            .sorted { ($0.frist ?? "9", $0.created_at) < ($1.frist ?? "9", $1.created_at) }
        Flis(tittel: nil, ikon: nil, farger: VeggFarge.huske) {
            FlisTopp(tittel: "Huskeliste", ikon: "pin.fill", pluss: "Legg til noe å huske") { nytt = true }
            if rader.isEmpty {
                Text("Ingenting å huske.").font(.title2).foregroundStyle(.secondary)
            } else {
                SomFårPlass(antall: rader.count) { n in ForEach(rader.prefix(n)) { rad($0) } }.modifier(ToppPlass())
            }
        }
        .dynamicTypeSize(.large ... .xLarge)
        .sheet(isPresented: $nytt) { HuskeArk().environmentObject(store) }
    }

    private func rad(_ r: ListeRad) -> some View {
        Button { Task { await store.kryssAvHusk(r) } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "circle").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 0) {
                    Text(r.tekst).font(.title3.weight(.medium)).multilineTextAlignment(.leading)
                    if let f = r.frist, f != Dato.idag {
                        Text(Dato.fristTekst(f)).font(.subheadline).foregroundStyle(f < Dato.idag ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    }
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(blekk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Kryss av \(r.tekst)")
    }
}

/// Den felles handlelista (felles/Handle): trykk krysser av, med samme Angre-boble som i Handle. Pluss åpner «Ny vare».
private struct HandleFlis: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.flisBlekk) private var blekk
    @State private var ny = false

    var body: some View {
        let varer = lager.varer
        Flis(tittel: nil, ikon: nil, farger: VeggFarge.handle) {
            FlisTopp(tittel: varer.isEmpty ? "Handleliste" : "Handleliste · \(varer.count)", ikon: "cart.fill", pluss: "Ny vare", farge: .green) { ny = true }
            if varer.isEmpty {
                Text("Ingenting å handle.").font(.title2).foregroundStyle(.secondary)
            } else {
                // Hele rader: får ikke alle plass, står «og N til»
                SomFårPlass(antall: varer.count) { n in ForEach(varer.prefix(n)) { rad($0) } }.modifier(ToppPlass())
            }
        }
        .dynamicTypeSize(.large ... .xLarge)
        .sheet(isPresented: $ny) { HandleNyVare() }
    }

    private func rad(_ v: HandleVare) -> some View {
        Button { lager.kryssAv(v) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "circle").font(.title3).foregroundStyle(.secondary)
                Text(v.tekst).font(.title3.weight(.medium)).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(blekk)
            .fixedSize(horizontal: false, vertical: true)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Kryss av \(v.tekst)")
    }
}

// MARK: Kalender (fra kalenderne på iPaden)

// Hendelse og hentingen (MacData.lastKalender) ligger i HjemData.swift, delt med Mac – veggen bruker den samme
// fra 21.12.2026 (før en egen kopi, KalenderKilde – gk-hjem-27).

private struct KalenderFlis: View {
    var skjulte: Set<String> = []
    var body: some View {
        Flis(tittel: "Almanakk", ikon: "calendar", farge: .red) {
            VeggKalenderInnhold(skjulte: skjulte, almanakk: true)
        }
    }
}

extension EnvironmentValues {
    /// Flisa vises i den rolige iOS-stilen
    @Entry var flisTradisjonell = false
    /// Fargen på tekst og strek oppå flisas bakgrunn
    @Entry var flisBlekk = Color.white
}

private struct FlisBreddeKey: EnvironmentKey { static let defaultValue = 1 }
extension EnvironmentValues {
    /// Flisas bredde i rutenettet (1–3)
    var flisBredde: Int {
        get { self[FlisBreddeKey.self] }
        set { self[FlisBreddeKey.self] = newValue }
    }
}

private struct FlisHoydeKey: EnvironmentKey { static let defaultValue = 2 }
extension EnvironmentValues {
    /// Flisas høyde i rutenettet (1–4): styrer hvor mye som vises
    var flisHoyde: Int {
        get { self[FlisHoydeKey.self] }
        set { self[FlisHoydeKey.self] = newValue }
    }
}

/// Flisfargene fra skissen Tor godkjente 27.12.2026
enum VeggFarge {
    static let jobb = [Color(red: 0.17, green: 0.16, blue: 0.47), Color(red: 0.54, green: 0.29, blue: 0.68)]
    static let formue = [Color(red: 0.04, green: 0.51, blue: 0.47), Color(red: 0.15, green: 0.66, blue: 0.45)]
    static let sparemal = [Color(red: 0.91, green: 0.33, blue: 0.33), Color(red: 0.95, green: 0.55, blue: 0.20)]
    static let klokke = [Color(red: 0.08, green: 0.09, blue: 0.20), Color(red: 0.22, green: 0.24, blue: 0.48)]
    static let brev = [Color(red: 0.06, green: 0.33, blue: 0.66), Color(red: 0.12, green: 0.53, blue: 0.82)]
    static let beskjed = [Color(red: 0.62, green: 0.14, blue: 0.40), Color(red: 0.86, green: 0.30, blue: 0.53)]
    static let handle = [Color(red: 0.10, green: 0.42, blue: 0.24), Color(red: 0.20, green: 0.60, blue: 0.33)]
    static let budsjett = [Color(red: 0.30, green: 0.20, blue: 0.62), Color(red: 0.46, green: 0.33, blue: 0.80)]
    static let huske = [Color(red: 0.14, green: 0.25, blue: 0.34), Color(red: 0.25, green: 0.44, blue: 0.55)]
    static let spotify = [Color(red: 0.32, green: 0.10, blue: 0.24), Color(red: 0.68, green: 0.24, blue: 0.34)]
    static let smarthus = [Color(red: 0.55, green: 0.30, blue: 0.04), Color(red: 0.80, green: 0.50, blue: 0.08)]
}

/// Toppmenyen på veggen: klokke til venstre; profil, lås, rediger, innstillinger og besøk til høyre.
/// Mens flisene redigeres står «Legg til» og Nær/Borte her også (Tor 27.12.2026: alt i toppmenyen).
struct Klokkelinje: View {
    var innstillinger: () -> Void
    @AppStorage("topp.klokke") private var klokke = false
    /// Prøveveggen redigeres fra serveren; «Rediger» ville flyttet flisene på den vanlige veggen
    var prøve = false
    @ObservedObject var vegg = Vegg.shared
    @ObservedObject var nærhet = Naerhet.shared

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rad(kort: false)
            rad(kort: true)
        }
        .font(.subheadline.weight(.semibold))
        .dynamicTypeSize(.large)
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func rad(kort: Bool) -> some View {
        HStack(spacing: 10) {
            // Borte som standard (Tor 28.12.2026: «jeg trenger ikke klokka i menyen»). Kan slås på i Innstillinger.
            if klokke {
                TimelineView(.everyMinute) { ctx in
                    Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits).locale(Dato.norsk))
                        .font(.headline).monospacedDigit().fixedSize()
                }
            }
            if !vegg.rediger { VeggKnapp() }
            if vegg.rediger {
                leggTil
                // Elisabeth har bare ett oppsett: nærhet gjelder Tors e-post og penger
                if vegg.profil == "Tor" {
                    Picker("Oppsett", selection: $vegg.oppsett) {
                        ForEach(VeggOppsett.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .fixedSize()
                }
            }
            ProfilVelger(kort: kort)
            if !vegg.rediger {
                if vegg.profil == "Tor" && !nærhet.besøk {
                    Button { if nærhet.nær { nærhet.lås() } else { nærhet.medFinger() } } label: {
                        Image(systemName: nærhet.nær ? "lock.open.fill" : nærhet.ikon).frame(width: 28, height: 36)
                    }
                    .accessibilityLabel(nærhet.nær ? "Lås nå" : "Lås opp")
                }
                if !prøve { Button { vegg.rediger = true } label: { KnappEtikett(tekst: "Rediger", symbol: "square.grid.2x2") } }
            } else {
                Button { vegg.rediger = false } label: { KnappEtikett(tekst: "Ferdig", symbol: "checkmark") }
                    .buttonStyle(.borderedProminent)
            }
            Button(action: innstillinger) { Image(systemName: "gearshape").frame(width: 28, height: 36) }
                .accessibilityLabel("Innstillinger")
            // Besøk helt til høyre. Av: hva bryteren gjør, så det ikke glemmes (Tor 28.12.2026). På: bare bryteren,
            // så gjestene ikke ser at noe er skjult (Tor 27.12.2026).
            if !vegg.rediger {
                Divider().frame(height: 24)
                if !nærhet.besøk {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text("Besøk")
                        Text("Holder veggen låst").font(.caption2).foregroundStyle(.secondary)
                    }
                    .fixedSize()
                    .accessibilityHidden(true)
                }
                Toggle("Besøk", isOn: $nærhet.besøk).labelsHidden().tint(.orange)
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
    }

    private var leggTil: some View {
        Button { vegg.visLeggTil = true } label: { KnappEtikett(tekst: "Legg til", symbol: "plus") }
    }
}
