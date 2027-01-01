import Felles
import SwiftUI
#if os(iOS)
import UIKit
#endif

// MARK: - Hovedlista «Handle» (skisse 3A, skjerm 1)
//
// Samme side i Handle, Hjem og Gjøreliste. Har ingen egen NavigationStack – appen rundt eier den
// (Handle: roten i appen, de andre: åpnet fra en rad eller flis), så knappene havner i søylen til høyre.

struct HandleListeView: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.scenePhase) private var fase
    @State private var visNy = false
    @State private var visHandlet = false
    @State private var visInnstillinger = false
    @State private var visLoggInn = false
    @State private var flytt: HandleVare?
    #if os(iOS)
    @ObservedObject private var ekstra = HandleEkstra.felles
    @State private var rett: HandleRett?
    #endif

    var body: some View {
        List {
            if lager.utlogget, HandleOppsett.loggInnArk != nil {
                // Lista blir stående når innloggingen går ut, også midt i butikken (Tor 2.12.2026)
                Section {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Du er logget ut").font(.handleLes.weight(.semibold))
                            Text("Det du endrer, sendes når du logger inn.").font(.handleLes)
                        }
                    } icon: {
                        Image(systemName: "person.crop.circle.badge.exclamationmark").foregroundStyle(.orange)
                    }
                    Button { visLoggInn = true } label: { KnappEtikett(tekst: "Logg inn", symbol: "person") }
                        .buttonStyle(.borderedProminent)
                        .handleKnappFarge()
                }
            }
            HandleStatusrader()
            #if os(iOS)
            if HandleOppsett.telefon {
                HandleTopp { rett = $0 }
                if lager.telefonDeler.isEmpty {
                    vareDel
                } else {
                    ForEach(lager.telefonDeler) { HandleTelefonDelView(del: $0, flytt: { flytt = $0 }) }
                }
            } else {
                HandleMiddager { rett = $0 }
                vareDel
                HandleForeslaatt()
                handletNaaDel
            }
            #else
            vareDel
            #endif
            if !HandleOppsett.telefon, !lager.pleier.isEmpty {
                Section("Pleier å kjøpe") {
                    HandlePleier()
                        .buttonStyle(.bordered)
                        .padding(.vertical, 2)
                }
            }
        }
        .huskerHandleSted()   // åpner nøyaktig der han slapp (Tor 25.12.2026)
        .navigationTitle("Handle")
        #if os(iOS)
        .modifier(HandleEgenTittel())
        #endif
        .refreshable { await lager.last(alt: true) }
        .sensoryFeedback(.success, trigger: lager.handlet.first?.id)
        .sensoryFeedback(.impact, trigger: lager.nye) { gammel, ny in !ny.subtracting(gammel).isEmpty }
        .toolbar {
            #if os(iOS)
            // «Ny vare» uthevet nederst i søylen, der tommelen hviler (designreglene punkt 2)
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button { visNy = true } label: { Label("Ny vare", systemImage: "plus") }   // sjekk-ok: knapp i søylen – systemet viser symbolet, tittelen er til VoiceOver (som «Ny beskjed» i Hjem)
                    .buttonStyle(.glassProminent)
                    .tint(.green)   // «store fine grønne» legg til (Tor 31.12.2026)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                Button { visHandlet = true } label: { Label("Handlet", systemImage: "clock") }
            }
            #else
            ToolbarItemGroup(placement: .primaryAction) {
                Button { visHandlet = true } label: { Label("Handlet", systemImage: "clock") }
                Button { visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                Button { visNy = true } label: { Label("Ny vare", systemImage: "plus") }
                    .keyboardShortcut("n", modifiers: .command)
            }
            #endif
        }
        .overlay(alignment: .bottom) { HandleAngreboble() }
        .sheet(isPresented: $visNy) { HandleNyVare() }
        .sheet(isPresented: $visHandlet) { HandleHandletView() }
        .sheet(isPresented: $visInnstillinger) { HandleInnstillinger() }
        .sheet(isPresented: $visLoggInn) { HandleOppsett.loggInnArk?() }
        #if os(iOS)
        .sheet(item: $flytt) { HandleFlytt(vare: $0) }
        .sheet(item: $rett) { HandleRettArk(rett: $0) }
        #endif
        .onChange(of: lager.utlogget) { _, ute in
            if !ute { visLoggInn = false }
        }
        // Henter når appen kommer fram og hvert minutt mens lista er åpen, så det den andre legger inn dukker opp.
        .task(id: fase) {
            guard fase == .active else { return }
            while !Task.isCancelled {
                await lager.last()
                #if os(iOS)
                await ekstra.last()
                Task { await ekstra.hentMiddag() }   // tar noen sekunder første gang om dagen; lista venter ikke
                try? await Task.sleep(for: .seconds(15))   // det Elisabeth legger til mens han handler, skal synes fort
                #else
                try? await Task.sleep(for: .seconds(60))   // rolig henting i bakgrunnen, ikke venting på noe Tor har trykket
                #endif
            }
        }
        .onChange(of: fase) { _, ny in
            guard ny != .active else { return }
            #if os(iOS)
            ekstra.fullforKryss()
            #endif
            lager.fullforAngre()   // slettingen i angre-boblen legges i køen nå
        }
    }

    @ViewBuilder private var vareDel: some View {
        if lager.varer.isEmpty {
            Section {
                if lager.lastet {
                    ContentUnavailableView("Ingenting å handle", systemImage: "cart",
                                           description: Text("Legg til varer med pluss, eller trykk på en vare du pleier å kjøpe."))
                } else {
                    HStack(spacing: 10) { ProgressView(); Text("Henter lista").foregroundStyle(.secondary) }
                }
            }
        } else {
            // Én del per butikk (Tor 31.12.2026). Uten butikker (Mac) er det én del uten overskrift, som før.
            ForEach(lager.seksjoner) { s in
                if let navn = s.navn {
                    Section(navn) { rader(s.varer) }
                } else {
                    Section { rader(s.varer) }
                }
            }
        }
    }

    #if os(iOS)
    @ViewBuilder private var handletNaaDel: some View {
        if !naaHandlet.isEmpty {
            Section("Handlet nå") {
                ForEach(naaHandlet) { handletNaaRad($0) }
            }
        }
    }

    private func handletNaaRad(_ v: HandleVare) -> some View {
        let navn = HandleLenke.kortnavn(v.tekst)
        return Button { lager.leggPaaIgjen(v.tekst) } label: {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.title2).frame(minWidth: 32)
                Text(navn).strikethrough()
                Spacer()
            }
            .foregroundStyle(.secondary)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(.vertical, 4)
        .accessibilityLabel("Legg \(navn) på lista igjen")
    }
    #endif

    private var naaHandlet: [HandleVare] {
        let paa = Set(lager.varer.map { $0.tekst.lowercased() })
        var sett = Set<String>()
        return lager.handletNaa.filter { !paa.contains($0.tekst.lowercased()) && sett.insert($0.tekst.lowercased()).inserted }
    }

    private func rader(_ varer: [HandleVare]) -> some View {
        ForEach(varer) { v in
            HandleRad(vare: v, flytt: { flytt = v })
                #if os(iOS)
                // Tettere rader (Tor 25.12.2026, 4A): lista la sin egen luft utenpå de 44 punktene, så raden ble 74 høy
                .listRowInsets(.vertical, 4)
                .listRowBackground(lager.nye.contains(v.id) ? Color.accentColor.opacity(0.16) : nil)
                #endif
        }
    }
}

#if os(iOS)
/// På iPhone står navnet øverst i selve lista, ved siden av «Middager».
private struct HandleEgenTittel: ViewModifier {
    func body(content: Content) -> some View {
        if HandleOppsett.telefon {
            content.navigationBarTitleDisplayMode(.inline).toolbar(removing: .title).listSectionSpacing(10)
        } else {
            content
        }
    }
}
#endif

// MARK: - Rad

struct HandleRad: View {
    let vare: HandleVare
    /// Åpner «Flytt til butikk». nil = valget vises ikke.
    var flytt: (() -> Void)? = nil
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dynamicTypeSize) private var skrift
    #if os(iOS)
    @ObservedObject private var ekstra = HandleEkstra.felles
    @Environment(\.accessibilityReduceMotion) private var rolig
    #endif

    private func kryss() {
        #if os(iOS)
        ekstra.kryss(vare, rolig: rolig)
        #else
        lager.kryssAv(vare)
        #endif
    }

    /// Hvem som la den inn, bare når det er den andre
    private var lagtInnAv: String? {
        guard let av = vare.laget_av, !av.isEmpty, av != lager.hvem else { return nil }
        return lager.nye.contains(vare.id) ? "Nytt · \(av)" : av
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            linje
            #if os(iOS)
            if let flytt, vare.butikk == nil, let b = lager.butikk(vare.forslag_butikk) {
                HandleForslag(vare: vare, butikk: b, annen: flytt)
                    .padding(.leading, 44)
                    .padding(.bottom, 4)
            }
            #endif
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { kryss() } label: { Label("Handlet", systemImage: "checkmark") }.tint(.green)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { lager.slett(vare) } label: { Label("Slett", systemImage: "trash") }
        }
        #if os(iOS)
        .sensoryFeedback(.impact(weight: .medium), trigger: ekstra.krysses.contains(vare.id)) { _, ny in ny }
        #endif
        .contextMenu {
            Button { kryss() } label: { Label("Handlet", systemImage: "checkmark") }
            #if os(iOS)
            if let flytt, !lager.butikker.isEmpty {
                Button { flytt() } label: { Label("Flytt", systemImage: "arrow.right.square") }
            }
            #endif
            Button(role: .destructive) { lager.slett(vare) } label: { Label("Slett", systemImage: "trash") }
        }
    }

    private var linje: some View {
        HStack(spacing: 12) {
            Button { kryss() } label: {
                Group {
                    #if os(iOS)
                    HandleHake(paa: ekstra.krysses.contains(vare.id))
                    #else
                    Image(systemName: "circle").font(.title2).foregroundStyle(.tertiary)
                    #endif
                }
                .frame(minWidth: 32, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kryss av \(HandleLenke.kortnavn(vare.tekst))")
            if skrift.isAccessibilitySize {
                // Med den største skriften får navnet ikke plass ved siden av uten å deles midt i ordet
                VStack(alignment: .leading, spacing: 2) {
                    HandleVareNavn(tekst: vare.tekst)
                    if let av = lagtInnAv { Text(av).font(.handleTillegg).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HandleVareNavn(tekst: vare.tekst)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let av = lagtInnAv { Text(av).font(.handleTillegg).foregroundStyle(.secondary) }
            }
            // Synlig Slett i tillegg til sveip og langt trykk, som i Hjem i dag; angres i boblen nederst.
            Button { lager.slett(vare) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Slett \(HandleLenke.kortnavn(vare.tekst))")
        }
        .frame(minHeight: 44)
    }
}

// MARK: - Feil og uten nett (rader øverst i lista, ingen popup)

struct HandleStatusrader: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.openURL) private var aapne

    /// Posisjonsbanneret fra «Ring meg»: lovnaden kan bare endres i iOS, så knappen går rett til appens side der.
    @ViewBuilder private func forsteKnapp(_ f: HandleFeil, bryt: Bool = false) -> some View {
        #if os(iOS)
        if f.kode == "posisjon" {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { aapne(url) }
                withAnimation(.snappy) { lager.feil = nil }
            } label: { etikett("Åpne Innstillinger", "gear", bryt: bryt) }
        } else {
            provIgjenKnapp(bryt: bryt)
        }
        #else
        provIgjenKnapp(bryt: bryt)
        #endif
    }

    private func provIgjenKnapp(bryt: Bool) -> some View {
        Button { lager.provIgjen() } label: { etikett("Prøv igjen", "arrow.clockwise", bryt: bryt) }
    }

    @ViewBuilder private func skjulKnapp(bryt: Bool = false) -> some View {
        Button { withAnimation(.snappy) { lager.feil = nil } } label: { etikett("Skjul", "xmark", bryt: bryt) }
    }

    /// `bryt`: med den største skriften er knappen bredere enn kortet på én linje, så teksten brytes.
    @ViewBuilder private func etikett(_ tekst: String, _ symbol: String, bryt: Bool) -> some View {
        if bryt { HandleBrikkeEtikett(tekst: tekst, symbol: symbol) } else { KnappEtikett(tekst: tekst, symbol: symbol) }
    }

    var body: some View {
        if let f = lager.feil {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(f.tjeneste) feilet (\(f.kode))").font(.handleLes.weight(.semibold))
                        Text(f.tekst).font(.handleLes)
                    }
                } icon: {
                    Image(systemName: "exclamationmark.icloud").foregroundStyle(.orange)
                }
                // Får knappene ikke plass ved siden av hverandre (stor skrift), står de under hverandre
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) { forsteKnapp(f); skjulKnapp() }
                    VStack(alignment: .leading, spacing: 8) { forsteKnapp(f, bryt: true); skjulKnapp(bryt: true) }
                }
                .buttonStyle(.bordered)
            }
        }
        if let grunn = lager.frakoblet {
            Section {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(grunn).font(.handleLes.weight(.semibold))
                        if lager.ko.isEmpty {
                            Text("Lista virker som før. Det du endrer, sendes når nettet er tilbake.").font(.handleLes)
                        } else {
                            Text(lager.ventendeTekst).font(.handleLes)
                        }
                    }
                } icon: {
                    Image(systemName: "wifi.slash").foregroundStyle(.orange)
                }
            }
        }
    }
}

// MARK: - Angre-boblen nederst (som i Mail)

struct HandleAngreboble: View {
    @ObservedObject private var lager = HandleLager.felles
    #if os(iOS)
    @ObservedObject private var ekstra = HandleEkstra.felles
    #endif

    private var innhold: (tekst: String, angre: () -> Void)? {
        if let a = lager.angre { return (a.tekst, { lager.angreSiste() }) }
        #if os(iOS)
        if let s = ekstra.angreSvar { return (s.tekst, { ekstra.angreSisteSvar() }) }
        #endif
        return nil
    }

    var body: some View {
        if let a = innhold {
            HStack(spacing: 12) {
                Text(a.tekst)
                    .font(.handleLes)
                    .fixedSize(horizontal: false, vertical: true)   // lange varenavn bryter i stedet for å kuttes
                    .padding(.vertical, 8)
                Button("Angre", action: a.angre).font(.handleLes.bold()).fixedSize().frame(minHeight: 44)
            }
            .padding(.horizontal, 18)
            // Med én linje (44 høy) er dette den samme pillen som før; flere linjer havner ikke i runde ender
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

// MARK: - Arket «Ny vare» (skisse 3A, skjerm 2)

struct HandleNyVare: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @State private var tekst = ""
    @State private var lagtTil: [String] = []
    @State private var fantes: String?
    @State private var butikk = ""
    #if os(iOS)
    private struct Limt: Identifiable { let id = UUID(); var tekst: String }
    @State private var limt: Limt?
    #endif
    @FocusState private var fokus: Bool

    private var tom: Bool { tekst.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField(HandleOppsett.telefon ? "Hva trenger dere?" : "Vare", text: $tekst)
                            .focused($fokus)
                            .submitLabel(HandleOppsett.telefon ? .send : .done)
                            .onSubmit { leggTil(tekst) }
                        Button { leggTil(tekst) } label: {
                            if HandleOppsett.telefon {
                                Image(systemName: "arrow.up").accessibilityLabel("Legg til")
                            } else {
                                KnappEtikett(tekst: "Legg til", symbol: "plus")
                            }
                        }
                            .buttonStyle(.borderedProminent)
                            .handleKnappFarge()
                            .disabled(tom)
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }   // hel skillelinje, ikke bare under knappen
                    #if os(iOS)
                    if HandleOppsett.telefon, !lager.butikker.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Butikk").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            TextField("Claude bestemmer", text: $butikk)
                                .textFieldStyle(.roundedBorder)
                                .submitLabel(.send)
                                .onSubmit { leggTil(tekst) }
                        }
                    }
                    if let smartRad = HandleOppsett.smartRad {
                        smartRad({ navn in withAnimation(.snappy) { lagtTil.append(contentsOf: navn) } }, { lukk() })
                    }
                    #endif
                    if !lagtTil.isEmpty {
                        (Text("Lagt til: ").foregroundStyle(.secondary) + Text(HandleLager.varetekst(lagtTil)).fontWeight(.semibold))
                            .font(.handleLes)
                    }
                    if let fantes {
                        Text("«\(HandleLenke.kortnavn(fantes))» står på lista fra før.").font(.handleLes).foregroundStyle(.secondary)
                    }
                }
                let forslag = lager.forslag(tekst)
                if HandleOppsett.telefon, tom, !lager.pleierAaKjope(6).isEmpty {
                    Section("Pleier å kjøpe") {
                        HandlePleier(antall: 6)
                            .buttonStyle(.bordered)
                            .padding(.vertical, 2)
                    }
                } else if !forslag.isEmpty {
                    Section("Kjøpt før") {
                        ForEach(forslag) { k in
                            Button { leggTil(k.tekst) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus.circle").foregroundStyle(.tint)
                                    Text(HandleLenke.kortnavn(k.tekst)).foregroundStyle(.primary)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Legg \(HandleLenke.kortnavn(k.tekst)) på lista")
                        }
                    }
                }
            }
            .navigationTitle("Ny vare")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
        .sensoryFeedback(.success, trigger: lagtTil.count)
        .onAppear { fokus = true }
        #if os(iOS)
        // Limer han inn en melding eller oppskrift, leses varene ut av den (erstatter «Lim inn»-knappen på iPhone)
        .onChange(of: tekst) { gammel, ny in
            guard HandleOppsett.telefon, HandleOppsett.lesArk != nil, ny.count - gammel.count > 1,
                  ny.count > 60 || ny.contains("\n"), HandleLenke(ny) == nil else { return }
            limt = Limt(tekst: ny)
            tekst = ""
        }
        .sheet(item: $limt) { l in
            HandleOppsett.lesArk?(l.tekst) { navn in withAnimation(.snappy) { lagtTil.append(contentsOf: navn) } }
        }
        #endif
        // Det som står i feltet når arket lukkes, legges også til – ingenting han har skrevet går tapt.
        .onDisappear { if !tom { lager.leggTil(tekst, onske: butikk) } }
    }

    private func leggTil(_ t: String) {
        let navn = t.trimmingCharacters(in: .whitespacesAndNewlines)
        switch lager.leggTil(navn, onske: butikk) {
        case .ny: withAnimation(.snappy) { lagtTil.append(navn); fantes = nil }
        case .fantes: withAnimation(.snappy) { fantes = navn }
        case .tom: break
        }
        tekst = ""
        fokus = true
    }
}

// MARK: - «Handlet» (klokka i søylen): det som er krysset av de siste ukene

struct HandleHandletView: View {
    /// Handle for Mac: «Handlet i dag» i stedet for datoen (skissen 22.12.2026). De andre viser datoen som før.
    var iDagMedOrd = false
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk

    var body: some View {
        let rader = lager.handletPerVare
        return NavigationStack {
            List {
                if rader.isEmpty {
                    ContentUnavailableView("Ingenting ennå", systemImage: "clock",
                                           description: Text("Varer du krysser av, havner her i 30 dager."))
                }
                ForEach(rader) { v in
                    HandleHandletRad(vare: v, iDagMedOrd: iDagMedOrd)
                        .buttonStyle(.bordered)
                }
            }
            .navigationTitle("Handlet")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 420)
        #endif
        .sensoryFeedback(.success, trigger: lager.varer.count)
        .task { await lager.last(alt: true) }
    }
}

/// Én rad i «Handlet»: varen, når den ble handlet, og «På lista». Brukes i arket over og i høyre side av Handle for Mac.
/// Knappestilen settes utenfra.
struct HandleHandletRad: View {
    let vare: HandleVare
    var iDagMedOrd = false
    @ObservedObject private var lager = HandleLager.felles

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HandleVareNavn(tekst: vare.tekst)
                if let d = HandleLager.dato(vare.done_at) {
                    Text(iDagMedOrd && Calendar.current.isDateInToday(d)
                         ? "Handlet i dag"
                         : "Handlet \(d.formatted(.dateTime.day().month(.wide).locale(Locale(identifier: "nb_NO"))))")
                        .font(.handleTillegg).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if lager.varer.contains(where: { $0.tekst.lowercased() == vare.tekst.lowercased() }) {
                Label("På lista", systemImage: "checkmark").font(.handleTillegg).foregroundStyle(.secondary)
            } else {
                Button { lager.leggPaaIgjen(vare.tekst) } label: { KnappEtikett(tekst: "På lista", symbol: "plus") }
                    .accessibilityLabel("Legg \(HandleLenke.kortnavn(vare.tekst)) på lista igjen")
            }
        }
        .frame(minHeight: 44)
        .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }   // hel skillelinje, ikke bare under «På lista»
    }
}

// MARK: - Innstillinger (tannhjulet i søylen) – alt ligger i appen

struct HandleInnstillinger: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dismiss) private var lukk
    @AppStorage(HandleOppsett.ringNokkel) private var ring = true

    var body: some View {
        NavigationStack {
            Form {
                if HandleOppsett.ringValg {
                    Section {
                        Toggle("Ring meg ved butikken", isOn: $ring)
                            .onChange(of: ring) { _, _ in Task { await HandleOppsett.ringEndret?() } }
                    } footer: {
                        Text("Telefonen ringer og leser opp lista når du kommer til butikken.")
                    }
                }
                #if os(iOS)
                HandleButikkValg()
                if HandleOppsett.telefon { HandleStilValg() }
                #endif
                Section {
                    Picker("Hvem bruker denne enheten", selection: Binding(get: { lager.hvem }, set: { lager.hvem = $0 })) {
                        Text("Tor").tag("Tor")
                        Text("Elisabeth").tag("Elisabeth")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()   // overskriften over sier det samme; på Mac sto teksten to ganger
                } header: {
                    Text("Hvem bruker denne enheten")
                } footer: {
                    Text("Varer den andre har lagt inn, får navnet i grått til høyre.")
                }
                Section("Synk") {
                    if let t = lager.oppdatert {
                        LabeledContent("Sist hentet", value: t.formatted(.relative(presentation: .named).locale(Locale(identifier: "nb_NO"))))
                    } else {
                        LabeledContent("Sist hentet", value: "Ikke ennå")
                    }
                    if !lager.ko.isEmpty { Text(lager.ventendeTekst).font(.handleLes) }
                }
                if let loggUt = HandleOppsett.loggUt {
                    Section {
                        Button(role: .destructive) { lukk(); loggUt() } label: { Text("Logg ut av Handle") }
                            .disabled(!lager.ko.isEmpty)
                    } footer: {
                        if !lager.ko.isEmpty { Text("Du kan logge ut når endringene som venter, er sendt.") }
                    }
                }
            }
            .navigationTitle("Innstillinger")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #else
            .formStyle(.grouped)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 360)
        #endif
        .onAppear { lager.fullforAngre() }   // en sletting i angre-boblen skal med i køen, så «Logg ut» ikke mister den (kontroll 22.12.2026)
    }
}

// MARK: - Brikker som brytes over flere linjer («Pleier å kjøpe»)

/// Brikkene med det som er kjøpt oftest. Tre i lista; det brede vinduet i Handle for Mac viser seks.
/// Knappestilen settes utenfra.
struct HandlePleier: View {
    var antall = 3
    @ObservedObject private var lager = HandleLager.felles
    #if os(iOS)
    @ObservedObject private var ekstra = HandleEkstra.felles
    #endif

    /// Det «Claude foreslår» viser, står ikke her også.
    private var brikker: [HandleKjent] {
        #if os(iOS)
        let foreslaatt = Set(ekstra.kjopsforslag.map { $0.lowercased() })
        return Array(lager.pleierAaKjope(antall + foreslaatt.count).filter { !foreslaatt.contains($0.id) }.prefix(antall))
        #else
        return lager.pleierAaKjope(antall)
        #endif
    }

    var body: some View {
        HandleFlyt {
            ForEach(brikker) { k in
                Button { lager.leggTil(k.tekst) } label: { HandleBrikkeEtikett(tekst: HandleLenke.kortnavn(k.tekst)) }
                    .accessibilityLabel("Legg \(HandleLenke.kortnavn(k.tekst)) på lista")
            }
        }
    }
}

/// Som KnappEtikett, men et langt varenavn bryter over flere linjer i stedet for å gå utenfor kortet.
private struct HandleBrikkeEtikett: View {
    let tekst: String
    var symbol = "plus"

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
            Text(tekst)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
        .frame(minHeight: 36)
    }
}

struct HandleFlyt: Layout {
    var avstand: CGFloat = 8

    /// En brikke som er bredere enn plassen, får plassens bredde og bryter teksten.
    private func storrelse(_ s: LayoutSubview, innenfor bredde: CGFloat) -> CGSize {
        let st = s.sizeThatFits(.unspecified)
        guard st.width > bredde else { return st }
        let trang = s.sizeThatFits(ProposedViewSize(width: bredde, height: nil))
        return CGSize(width: min(trang.width, bredde), height: trang.height)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let bredde = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, radHoyde: CGFloat = 0, bredest: CGFloat = 0
        for s in subviews {
            let st = storrelse(s, innenfor: bredde)
            if x > 0, x + st.width > bredde { x = 0; y += radHoyde + avstand; radHoyde = 0 }
            x += st.width
            bredest = max(bredest, x)
            x += avstand
            radHoyde = max(radHoyde, st.height)
        }
        return CGSize(width: bredest, height: y + radHoyde)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, radHoyde: CGFloat = 0
        for s in subviews {
            let st = storrelse(s, innenfor: bounds.width)
            if x > 0, x + st.width > bounds.width { x = 0; y += radHoyde + avstand; radHoyde = 0 }
            s.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: ProposedViewSize(st))
            x += st.width + avstand
            radHoyde = max(radHoyde, st.height)
        }
    }
}

// MARK: - Skrift og farge

extension Font {
    /// Det som skal leses: minst 13 punkter på Mac (designreglene punkt 6; .subheadline er bare 11 der).
    static var handleLes: Font {
        #if os(macOS)
        .body
        #else
        .subheadline
        #endif
    }
    /// Tillegg (dato, hvem, overskrifter): minst 12 punkter på Mac.
    static var handleTillegg: Font {
        #if os(macOS)
        .callout
        #else
        .subheadline
        #endif
    }
}

extension View {
    /// Fargen bak fylte knapper der appen har satt en (HandleOppsett.knappFarge). Ellers appens egen.
    @ViewBuilder func handleKnappFarge() -> some View {
        if let farge = HandleOppsett.knappFarge { tint(farge) } else { self }
    }
}
