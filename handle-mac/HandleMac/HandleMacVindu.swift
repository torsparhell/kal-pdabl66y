import AppKit
import Felles
import SwiftUI

/// Hva som har markøren i vinduet.
enum HandleFokus: Hashable { case felt, liste }

/// Hele vinduet. Smalt: feltet, lista og «Pleier å kjøpe» under (A). Bredt: det samme feltet og den samme lista, med
/// «Pleier å kjøpe» og «Handlet» ved siden av (B). Feltet og lista er de samme visningene i begge – bare det rundt
/// endrer seg – så tekst, markør, valg og rulleposisjon blir stående når han drar i vinduet.
struct HandleMacVindu: View {
    @ObservedObject private var lager = HandleLager.felles
    @EnvironmentObject private var vindu: HandleMacTilstand
    @Environment(\.scenePhase) private var fase
    @FocusState private var fokus: HandleFokus?
    @State private var maalt = false
    @State private var forslagNr: Int?
    @State private var fantes: String?

    /// Bredt fra 780 punkter, smalt igjen under 730: litt avstand mellom, så oppsettet ikke blafrer på grensen.
    private static let blirBred = 780.0, blirSmal = 730.0
    /// På veldig brede skjermer blir innholdet stående i midten med denne bredden.
    private static let storsteBredde = 1120.0

    var body: some View {
        Group {
            if lager.maaLoggeInnForst {
                HandleMacInnlogging()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                hovedvindu
            }
        }
        .frame(minWidth: 400, maxWidth: .infinity, minHeight: 440, maxHeight: .infinity)
        .background(HandleFarge.bunn, ignoresSafeAreaEdges: .all)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nyBredde($0) }
        .windowFullScreenBehavior(.enabled)   // den grønne knappen gir fullskjerm, også for et enkelt vindu (Window)
        .navigationTitle("Handle")
        .toolbar { knapper }
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)   // vinduets egen farge går helt opp
        .toolbarColorScheme(vindu.bred && !lager.maaLoggeInnForst ? .dark : nil, for: .windowToolbar)
        .sheet(isPresented: $vindu.visHandlet) { HandleHandletView(iDagMedOrd: true) }
        .sheet(isPresented: $vindu.visInnstillinger) { HandleInnstillinger() }
        .sheet(isPresented: $vindu.visLoggInn) { HandleMacInnlogging(iArk: true) }
        .task { await hentJevnlig() }
        .onChange(of: fase) { _, ny in
            if ny == .active { Task { await lager.last() } }
        }
        .onChange(of: lager.utlogget) { _, ute in
            if !ute { vindu.visLoggInn = false }
        }
        .onChange(of: vindu.fokuserFelt) { _, _ in fokus = .felt }
    }

    private var hovedvindu: some View {
        VStack(spacing: 0) {
            felt
                .padding(.horizontal, vindu.bred ? 20 : 18)
                .padding(.top, 4)
                .padding(.bottom, vindu.bred ? 16 : 12)
                .frame(maxWidth: Self.storsteBredde)
                .frame(maxWidth: .infinity)
                .background(vindu.bred ? HandleFarge.topp : HandleFarge.bunn, ignoresSafeAreaEdges: .top)
            HStack(alignment: .top, spacing: 0) {
                venstre
                if vindu.bred {
                    HandleHoyreside()
                        .frame(width: 352)
                        .padding(.trailing, 20)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .frame(maxWidth: Self.storsteBredde, maxHeight: .infinity)
            .frame(maxWidth: .infinity)
            .clipped()
            if lager.utlogget { HandleUtloggetLinje() }
        }
        .defaultFocus($fokus, .liste)
    }

    private var venstre: some View {
        VStack(alignment: .leading, spacing: 8) {
            if vindu.bred {
                HandleDeltittel(tekst: "På lista").padding(.top, 16)
            }
            if let fantes {
                Text("«\(HandleLenke.kortnavn(fantes))» står på lista fra før.").foregroundStyle(.secondary).padding(.horizontal, 4)
            }
            HandleMacListe(fokus: $fokus)
        }
        .padding(.horizontal, vindu.bred ? 20 : 18)
        .overlay(alignment: .bottom) { HandleAngreboble().padding(.bottom, 8) }
        .overlay(alignment: .top) {
            if visForslag {
                HandleForslagspanel(forslag: forslag, valgt: forslagNr) { leggTil($0) }
                    .padding(.horizontal, vindu.bred ? 20 : 18)
            }
        }
    }

    // MARK: Feltet «Ny vare»

    private var tom: Bool { vindu.tekst.trimmingCharacters(in: .whitespaces).isEmpty }
    private var forslag: [HandleKjent] { tom ? [] : lager.forslag(vindu.tekst) }
    private var visForslag: Bool { fokus == .felt && !forslag.isEmpty }

    private var felt: some View {
        HStack(spacing: 9) {
            Image(systemName: "plus").foregroundStyle(HandleFarge.gronnTekst)
            TextField("Ny vare", text: $vindu.tekst)
                .textFieldStyle(.plain)
                .font(.title3)
                .focused($fokus, equals: .felt)
                .onSubmit { leggTilFraFeltet() }
                .onKeyPress(.downArrow) { pil(1); return .handled }
                .onKeyPress(.upArrow) { pil(-1); return .handled }
                .onExitCommand { fokus = .liste }
                .onChange(of: vindu.tekst) { _, ny in
                    forslagNr = nil
                    if !ny.isEmpty { fantes = nil }
                }
            if tom {
                Text("⌘N").foregroundStyle(.secondary).accessibilityHidden(true)
            } else {
                Button { leggTilFraFeltet() } label: { Image(systemName: "return") }
                    .buttonStyle(.borderless)
                    .help("Legg til (↩)")
                    .accessibilityLabel("Legg til")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: vindu.bred ? 42 : 38)
        .background(HandleFarge.kort, in: .rect(cornerRadius: 11))
        .overlay {
            RoundedRectangle(cornerRadius: 11)
                .strokeBorder(fokus == .felt ? Color.accentColor : HandleFarge.linje, lineWidth: fokus == .felt ? 2 : 1)
        }
        .contentShape(.rect)
        .onTapGesture { fokus = .felt }
    }

    /// Piltastene i feltet: ned til forslagene. Uten forslag går ↓ til lista.
    private func pil(_ steg: Int) {
        guard visForslag else {
            if steg > 0 { fokus = .liste; vindu.flytt(vindu.valgtVare == nil ? 1 : 0) }
            return
        }
        let ny = (forslagNr ?? -1) + steg
        forslagNr = ny < 0 ? nil : min(ny, forslag.count - 1)
    }

    private func leggTilFraFeltet() {
        if let nr = forslagNr, forslag.indices.contains(nr) { leggTil(forslag[nr].tekst) } else { leggTil(vindu.tekst) }
    }

    private func leggTil(_ tekst: String) {
        let navn = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        switch lager.leggTil(navn) {
        case .ny:
            fantes = nil
            vindu.rullTil = lager.varer.last?.id
        case .fantes:
            // Vis hvor den står: raden velges og rulles fram
            fantes = navn
            vindu.valgt = lager.varer.first { $0.tekst.lowercased() == navn.lowercased() }?.id
            vindu.rullTil = vindu.valgt
        case .tom: break
        }
        vindu.tekst = ""
        fokus = .felt
    }

    // MARK: Vinduet

    @ToolbarContentBuilder private var knapper: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            if !lager.maaLoggeInnForst {
                if !vindu.bred {
                    Button { vindu.visHandlet = true } label: { Label("Handlet", systemImage: "clock") }
                        .help("Handlet (⇧⌘H)")
                }
                Button { vindu.visInnstillinger = true } label: { Label("Innstillinger", systemImage: "gearshape") }
                    .help("Innstillinger (⌘,)")
            }
        }
    }

    private func nyBredde(_ bredde: CGFloat) {
        let ny = bredde >= (vindu.bred ? Self.blirSmal : Self.blirBred)
        defer { maalt = true }
        guard ny != vindu.bred else { return }
        // Første gang vinduet måles, står det riktig med en gang. Etterpå glir høyre side rolig inn og ut.
        if maalt { withAnimation(.smooth(duration: 0.3)) { vindu.bred = ny } } else { vindu.bred = ny }
        if ny { vindu.visHandlet = false }   // Handlet står framme nå
    }

    /// Henter hvert minutt så lenge vinduet synes, også når han står i et annet program: lista skal kunne stå ved siden
    /// av oppskriften og følge med når den andre legger inn noe.
    private func hentJevnlig() async {
        await lager.last(alt: true)
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(60))   // sjekk-ok: rolig henting i bakgrunnen, ikke venting på noe Tor har trykket
            let synes = NSApp.windows.contains { $0.isVisible && !$0.isMiniaturized && $0.occlusionState.contains(.visible) }
            if synes, !Task.isCancelled { await lager.last() }
        }
    }
}

// MARK: - Lista

/// Varene på lista. Den samme visningen i smalt og bredt vindu; raden er `HandleRad` fra felles/Handle.
private struct HandleMacListe: View {
    var fokus: FocusState<HandleFokus?>.Binding
    @ObservedObject private var lager = HandleLager.felles
    @EnvironmentObject private var vindu: HandleMacTilstand

    var body: some View {
        ScrollViewReader { rull in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if lager.feil != nil || lager.frakoblet != nil {
                        VStack(alignment: .leading, spacing: 10) { HandleStatusrader() }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .handleKort()
                    }
                    if lager.varer.isEmpty { tomListe } else { varene }
                    if !vindu.bred, !lager.pleier.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HandleDeltittel(tekst: "Pleier å kjøpe")
                            HandlePleier().buttonStyle(HandleBrikkestil())
                        }
                        .transition(.opacity)
                    }
                }
                .padding(.bottom, 72)   // plass til angre-boblen under den siste raden
            }
            .focusable(interactions: .edit)
            .focusEffectDisabled()   // den valgte raden er merket grønn
            .focused(fokus, equals: .liste)
            .onMoveCommand { retning in
                if retning == .up { vindu.flytt(-1) } else if retning == .down { vindu.flytt(1) }
            }
            .huskerHandleSted()   // åpner nøyaktig der han slapp (Tor 25.12.2026)
            .onChange(of: vindu.rullTil) { _, id in
                guard let id else { return }
                withAnimation(.snappy) { rull.scrollTo(id) }
                vindu.rullTil = nil
            }
        }
    }

    private var varene: some View {
        VStack(spacing: 0) {
            ForEach(lager.varer) { vare in
                HandleRad(vare: vare)
                    .padding(.horizontal, 12)
                    .background(vare.id == vindu.valgt ? HandleFarge.valgt : .clear)
                    .overlay(alignment: .top) {
                        if vare.id != lager.varer.first?.id {
                            HandleFarge.linje.frame(height: 1).padding(.leading, 46)
                        }
                    }
                    .contentShape(.rect)
                    .onTapGesture { vindu.valgt = vare.id; fokus.wrappedValue = .liste }
                    .accessibilityAddTraits(vare.id == vindu.valgt ? .isSelected : [])
                    .id(vare.id)
            }
        }
        .handleKort()
    }

    @ViewBuilder private var tomListe: some View {
        if lager.lastet {
            ContentUnavailableView("Ingenting å handle", systemImage: "cart",
                                   description: Text("Skriv en vare i feltet øverst, eller klikk på en vare dere pleier å kjøpe."))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        } else {
            HStack(spacing: 10) { ProgressView().controlSize(.small); Text("Henter lista").foregroundStyle(.secondary) }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        }
    }
}

// MARK: - Høyre side i det brede vinduet

/// «Pleier å kjøpe» og «Handlet». Plassen i «Handlet» huskes når vinduet gjøres smalt og bredt igjen.
private struct HandleHoyreside: View {
    @ObservedObject private var lager = HandleLager.felles
    @AppStorage("handle.mac.handletTopp") private var lagretTopp = ""
    @State private var harRullet = false

    var body: some View {
        let handlet = lager.handletPerVare
        VStack(alignment: .leading, spacing: 8) {
            if !lager.pleier.isEmpty {
                HandleDeltittel(tekst: "Pleier å kjøpe")
                HandlePleier(antall: 6)
                    .buttonStyle(HandleBrikkestil())
                    .padding(.bottom, 10)
            }
            HandleDeltittel(tekst: "Handlet")
            if handlet.isEmpty {
                Text("Varer du krysser av, havner her i 30 dager.")
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            } else {
                rader(handlet)
            }
        }
        .padding(.top, 16)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func rader(_ handlet: [HandleVare]) -> some View {
        ScrollViewReader { rull in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(handlet) { vare in
                        HandleHandletRad(vare: vare, iDagMedOrd: true)
                            .buttonStyle(HandleBrikkestil())
                            .padding(.leading, 14)
                            .padding(.trailing, 10)
                            .padding(.vertical, 5)
                            .overlay(alignment: .top) {
                                if vare.id != handlet.first?.id {
                                    HandleFarge.linje.frame(height: 1).padding(.leading, 14)
                                }
                            }
                            .id(vare.id)
                    }
                }
                .scrollTargetLayout()
                .handleKort()
                .padding(.bottom, 20)
            }
            .onScrollTargetVisibilityChange(idType: String.self, threshold: 0.5) { synlige in
                guard harRullet else { return }
                let sett = Set(synlige)
                let topp = handlet.first { sett.contains($0.id) }?.id ?? ""
                lagretTopp = topp == handlet.first?.id ? "" : topp
            }
            .onAppear {
                if !harRullet, !lagretTopp.isEmpty { rull.scrollTo(lagretTopp, anchor: .top) }
                harRullet = true
            }
        }
    }
}

// MARK: - Forslagene mens han skriver

private struct HandleForslagspanel: View {
    let forslag: [HandleKjent]
    let valgt: Int?
    let velg: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Kjøpt før")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
            ForEach(forslag) { k in
                Button { velg(k.tekst) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "plus").foregroundStyle(HandleFarge.gronnTekst)
                        Text(HandleLenke.kortnavn(k.tekst))
                        Spacer(minLength: 0)
                    }
                    .font(.title3)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 36)
                    .background(erValgt(k) ? HandleFarge.valgt : .clear, in: .rect(cornerRadius: 8))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Legg \(HandleLenke.kortnavn(k.tekst)) på lista")
            }
        }
        .padding(6)
        .background(HandleFarge.kort, in: .rect(cornerRadius: 13))
        .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(HandleFarge.linje) }
        .shadow(color: .black.opacity(0.25), radius: 16, y: 8)
    }

    private func erValgt(_ k: HandleKjent) -> Bool {
        guard let valgt, forslag.indices.contains(valgt) else { return false }
        return forslag[valgt].id == k.id
    }
}

// MARK: - Innlogging

/// Fast linje nederst når innloggingen er gått ut. Lista blir stående.
private struct HandleUtloggetLinje: View {
    @EnvironmentObject private var vindu: HandleMacTilstand

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person").font(.title3).foregroundStyle(HandleFarge.gronnTekst)
            VStack(alignment: .leading, spacing: 2) {
                Text("Du er logget ut").fontWeight(.semibold)
                Text("Det du endrer, sendes når du logger inn.").font(.callout).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { vindu.visLoggInn = true } label: { KnappEtikett(tekst: "Logg inn", symbol: nil, hoyde: 32) }
                .buttonStyle(HandleHovedknapp())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(HandleFarge.kort)
        .overlay(alignment: .top) { HandleFarge.linje.frame(height: 1) }
    }
}

/// Logg inn med samme konto som i Gjøreliste og Hjem. Første gang fyller den vinduet; senere åpnes den som ark fra
/// linja nederst.
struct HandleMacInnlogging: View {
    var iArk = false
    @StateObject private var skjema = HandleInnloggingsskjema()
    @Environment(\.dismiss) private var lukk
    @FocusState private var iPassord: Bool

    var body: some View {
        Group {
            if let halv = skjema.halv {
                VStack(spacing: 0) {
                    Form { KodeDel(halv, farge: HandleFarge.gronnTekst, tilbake: { skjema.halv = nil }) { await skjema.taInn($0) } }
                        .formStyle(.grouped)
                        .scrollContentBackground(.hidden)
                        .frame(height: 280)
                    if iArk { avbryt }
                }
            } else {
                felter
            }
        }
        .frame(maxWidth: 340)
        .padding(iArk ? 28 : 40)
        .background(iArk ? HandleFarge.bunn : .clear)
    }

    private var avbryt: some View {
        Button("Avbryt") { lukk() }
            .keyboardShortcut(.cancelAction)
            .padding(.top, 12)
    }

    private var felter: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 88, height: 88)
                .accessibilityHidden(true)
            Text("Logg inn for å hente lista").font(.title2.weight(.semibold)).padding(.top, 12)
            Text("Bruk samme innlogging som i Gjøreliste.").foregroundStyle(.secondary).padding(.top, 4)
            PasskeyDel(farge: Color(red: 0x23 / 255, green: 0x79 / 255, blue: 0x4A / 255)) { await skjema.taInn($0) }
                .padding(.top, 20)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Text("E-post").accessibilityHidden(true)
                    TextField("E-post", text: $skjema.epost, prompt: Text("navn@eksempel.no"))
                        .textContentType(.username)
                        .autocorrectionDisabled()
                        .onSubmit { iPassord = true }
                }
                .padding(12)
                HandleFarge.linje.frame(height: 1).padding(.leading, 12)
                HStack(spacing: 12) {
                    Text("Passord").accessibilityHidden(true)
                    SecureField("Passord", text: $skjema.passord, prompt: Text("Passord"))
                        .textContentType(.password)
                        .focused($iPassord)
                        .onSubmit { Task { await skjema.loggInn() } }
                }
                .padding(12)
            }
            .textFieldStyle(.plain)
            .multilineTextAlignment(.trailing)
            .handleKort()
            .padding(.top, 20)
            if let feil = skjema.feil {
                Label(feil, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 12)
            }
            Button { Task { await skjema.loggInn() } } label: {
                KnappEtikett(tekst: skjema.jobber ? "Logger inn" : "Logg inn", symbol: nil, fyll: true)
            }
            .buttonStyle(HandleHovedknapp())
            .disabled(!skjema.klar)
            .padding(.top, 16)
            if iArk { avbryt }
        }
    }
}
