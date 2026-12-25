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
    /// Radene som synes nå – til å huske hvor på lista han var (Tor 13.12.2026: aldri bytt hvor på siden han ser).
    @State private var synlige: Set<String> = []
    @State private var harRullet = false
    @AppStorage("handle.rullTil") private var rullTil = ""

    var body: some View {
        ScrollViewReader { rull in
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
                    Section {
                        ForEach(lager.varer) { v in
                            HandleRad(vare: v)
                                .id(v.id)
                                .onAppear { synlige.insert(v.id) }
                                .onDisappear { synlige.remove(v.id) }
                        }
                    }
                }
                if !lager.pleier.isEmpty {
                    Section("Pleier å kjøpe") {
                        HandlePleier()
                            .buttonStyle(.bordered)
                            .padding(.vertical, 2)
                    }
                }
            }
            .onAppear {
                guard !harRullet else { return }
                harRullet = true
                if !rullTil.isEmpty, lager.varer.first?.id != rullTil, lager.varer.contains(where: { $0.id == rullTil }) {
                    rull.scrollTo(rullTil, anchor: .top)
                }
            }
        }
        .navigationTitle("Handle")
        .refreshable { await lager.last(alt: true) }
        .sensoryFeedback(.success, trigger: lager.handlet.first?.id)
        .toolbar {
            #if os(iOS)
            // «Ny vare» uthevet nederst i søylen, der tommelen hviler (designreglene punkt 2)
            ToolbarItemGroup(placement: .bottomBar) {
                Spacer()
                Button { visNy = true } label: { Label("Ny vare", systemImage: "plus") }   // sjekk-ok: knapp i søylen – systemet viser symbolet, tittelen er til VoiceOver (som «Ny beskjed» i Hjem)
                    .buttonStyle(.glassProminent)
                    .handleKnappFarge()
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
        .onChange(of: lager.utlogget) { _, ute in
            if !ute { visLoggInn = false }
        }
        // Henter når appen kommer fram og hvert minutt mens lista er åpen, så det den andre legger inn dukker opp.
        .task(id: fase) {
            guard fase == .active else { return }
            while !Task.isCancelled {
                await lager.last()
                try? await Task.sleep(for: .seconds(60))   // rolig henting i bakgrunnen, ikke venting på noe Tor har trykket
            }
        }
        .onChange(of: fase) { _, ny in
            guard ny != .active else { return }
            // Slettingen i angre-boblen legges i køen nå, og plassen på lista huskes til neste gang.
            lager.fullforAngre()
            rullTil = lager.varer.first(where: { synlige.contains($0.id) })?.id ?? ""
        }
    }
}

// MARK: - Rad

struct HandleRad: View {
    let vare: HandleVare
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.dynamicTypeSize) private var skrift

    /// Hvem som la den inn, bare når det er den andre
    private var lagtInnAv: String? {
        guard let av = vare.laget_av, !av.isEmpty, av != lager.hvem else { return nil }
        return av
    }

    var body: some View {
        HStack(spacing: 12) {
            Button { lager.kryssAv(vare) } label: {
                Image(systemName: "circle")
                    .font(.title2)
                    .foregroundStyle(.tertiary)
                    .frame(minWidth: 32, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kryss av \(vare.tekst)")
            if skrift.isAccessibilitySize {
                // Med den største skriften får navnet ikke plass ved siden av uten å deles midt i ordet
                VStack(alignment: .leading, spacing: 2) {
                    Text(vare.tekst)
                    if let av = lagtInnAv { Text(av).font(.handleTillegg).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(vare.tekst)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let av = lagtInnAv { Text(av).font(.handleTillegg).foregroundStyle(.secondary) }
            }
            // Synlig Slett i tillegg til sveip og langt trykk, som i Hjem i dag; angres i boblen nederst.
            Button { lager.slett(vare) } label: { Image(systemName: "trash") }
                .buttonStyle(.borderless)
                .foregroundStyle(.tertiary)
                .accessibilityLabel("Slett \(vare.tekst)")
        }
        .frame(minHeight: 44)
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { lager.kryssAv(vare) } label: { Label("Handlet", systemImage: "checkmark") }.tint(.green)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive) { lager.slett(vare) } label: { Label("Slett", systemImage: "trash") }
        }
        .contextMenu {
            Button { lager.kryssAv(vare) } label: { Label("Handlet", systemImage: "checkmark") }
            Button(role: .destructive) { lager.slett(vare) } label: { Label("Slett", systemImage: "trash") }
        }
    }
}

// MARK: - Feil og uten nett (rader øverst i lista, ingen popup)

struct HandleStatusrader: View {
    @ObservedObject private var lager = HandleLager.felles
    @Environment(\.openURL) private var aapne

    /// Posisjonsbanneret fra «Ring meg»: lovnaden kan bare endres i iOS, så knappen går rett til appens side der.
    @ViewBuilder private func forsteKnapp(_ f: HandleFeil) -> some View {
        #if os(iOS)
        if f.kode == "posisjon" {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { aapne(url) }
                withAnimation(.snappy) { lager.feil = nil }
            } label: { KnappEtikett(tekst: "Åpne Innstillinger", symbol: "gear") }
        } else {
            provIgjenKnapp
        }
        #else
        provIgjenKnapp
        #endif
    }

    private var provIgjenKnapp: some View {
        Button { lager.provIgjen() } label: { KnappEtikett(tekst: "Prøv igjen", symbol: "arrow.clockwise") }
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
                HStack(spacing: 10) {
                    forsteKnapp(f)
                        .buttonStyle(.bordered)
                    Button { withAnimation(.snappy) { lager.feil = nil } } label: { KnappEtikett(tekst: "Skjul", symbol: "xmark") }
                        .buttonStyle(.bordered)
                }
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

    var body: some View {
        if let a = lager.angre {
            HStack(spacing: 12) {
                Text(a.art == .handlet ? "«\(a.vare.tekst)» er handlet" : "«\(a.vare.tekst)» er slettet")
                    .font(.handleLes)
                    .fixedSize(horizontal: false, vertical: true)   // lange varenavn bryter i stedet for å kuttes
                    .padding(.vertical, 8)
                Button("Angre") { lager.angreSiste() }.font(.handleLes.bold()).fixedSize().frame(minHeight: 44)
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
    @FocusState private var fokus: Bool

    private var tom: Bool { tekst.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 10) {
                        TextField("Vare", text: $tekst)
                            .focused($fokus)
                            .submitLabel(.done)
                            .onSubmit { leggTil(tekst) }
                        Button { leggTil(tekst) } label: { KnappEtikett(tekst: "Legg til", symbol: "plus") }
                            .buttonStyle(.borderedProminent)
                            .handleKnappFarge()
                            .disabled(tom)
                    }
                    .alignmentGuide(.listRowSeparatorLeading) { d in d[.leading] }   // hel skillelinje, ikke bare under knappen
                    if !lagtTil.isEmpty {
                        (Text("Lagt til: ").foregroundStyle(.secondary) + Text(HandleLager.varetekst(lagtTil)).fontWeight(.semibold))
                            .font(.handleLes)
                    }
                    if let fantes {
                        Text("«\(fantes)» står på lista fra før.").font(.handleLes).foregroundStyle(.secondary)
                    }
                }
                let forslag = lager.forslag(tekst)
                if !forslag.isEmpty {
                    Section("Kjøpt før") {
                        ForEach(forslag) { k in
                            Button { leggTil(k.tekst) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "plus.circle").foregroundStyle(.tint)
                                    Text(k.tekst).foregroundStyle(.primary)
                                    Spacer(minLength: 0)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Legg \(k.tekst) på lista")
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
        .onAppear {
            fokus = true
            #if DEBUG
            let d = UserDefaults.standard   // bare skjermbildegrenen
            if let t = d.string(forKey: "test.tekst") { tekst = t }
            if let l = d.stringArray(forKey: "test.lagtTil") { lagtTil = l }
            fantes = d.string(forKey: "test.fantes")
            #endif
        }
        // Det som står i feltet når arket lukkes, legges også til – ingenting han har skrevet går tapt.
        .onDisappear { if !tom { lager.leggTil(tekst) } }
    }

    private func leggTil(_ t: String) {
        let navn = t.trimmingCharacters(in: .whitespacesAndNewlines)
        switch lager.leggTil(navn) {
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
                Text(vare.tekst)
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
                    .accessibilityLabel("Legg \(vare.tekst) på lista igjen")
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
                Section {
                    Picker("Hvem bruker denne enheten", selection: Binding(get: { lager.hvem }, set: { lager.hvem = $0 })) {
                        Text("Tor").tag("Tor")
                        Text("Elisabeth").tag("Elisabeth")
                    }
                    .pickerStyle(.segmented)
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

    var body: some View {
        HandleFlyt {
            ForEach(lager.pleierAaKjope(antall)) { k in
                Button { lager.leggTil(k.tekst) } label: { HandleBrikkeEtikett(tekst: k.tekst) }
                    .accessibilityLabel("Legg \(k.tekst) på lista")
            }
        }
    }
}

/// Som KnappEtikett, men et langt varenavn bryter over flere linjer i stedet for å gå utenfor kortet.
private struct HandleBrikkeEtikett: View {
    let tekst: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "plus")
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
