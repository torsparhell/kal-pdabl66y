// Pausespill (Tor 21.12.2026): små spill å kaste bort fem minutter på i en pause.
// «Lag de spillene som en felles kodeblokk vi kan putte inn andre steder også senere.»
// Ingen nett, ingen KI-kreditt, ingen poengpress og ingen rødfarge. Alt lagres med en gang (autolagring),
// så et spill kan legges fra seg midt i og tas opp igjen der du slapp.
//
// Appen Spill (spill-ios, spill-mac) EIER denne koden (Tor 22.12.2026: «Lag en egen spill app som er dedikert kun til
// spillene som er den som «eier» felleskoden som de andre henter spill fra»). Nye spill og endringer hører til Spill;
// Gjøreliste og andre apper viser det samme herfra. Les spill-ios/DESIGN.md før du endrer noe.
//
// Bruk i en app: legg mappa felles/Pausespill inn i appens mål og vis `PausespillView()` (gjerne med appens farge:
// `PausespillView(farge: accent)`). Den har sin egen NavigationStack. Spill bruker `SpillForside` nederst i fila: de samme
// radene og spillene, med lista til venstre når det er plass. Lagringen står i PausespillLager.swift.
import SwiftUI

/// Spillene i pakken. Rekkefølgen er rekkefølgen i lista.
enum PausespillType: String, CaseIterable, Identifiable {
    case ordet, sudoku, brikker, tall2048, miner
    var id: String { rawValue }
    /// Navnet i lageret. Endres aldri – det er filformatet på enhetene.
    var lagernavn: String { self == .tall2048 ? "2048" : rawValue }
    var navn: String {
        switch self {
        case .ordet: return "Ordet"
        case .sudoku: return "Sudoku"
        case .brikker: return "Bokstavbrikker"
        case .tall2048: return "2048"
        case .miner: return "Minesveiper"
        }
    }
    var undertekst: String {
        switch self {
        case .ordet: return "Gjett dagens ord på seks forsøk"
        case .sudoku: return "Fyll rutene med 1 til 9"
        case .brikker: return "Lag ord av sju brikker"
        case .tall2048: return "Skyv og slå sammen like tall"
        case .miner: return "Finn alle rutene uten miner"
        }
    }
    var symbol: String {
        switch self {
        case .ordet: return "character.textbox"
        case .sudoku: return "square.grid.3x3"
        case .brikker: return "textformat.abc"
        case .tall2048: return "square.grid.2x2"
        case .miner: return "flag"
        }
    }
}

/// Fargen spillene bruker. Settes av appen (Gjøreliste: den grønne).
private struct PausespillFargeKey: EnvironmentKey { static let defaultValue = Color(red: 0.12, green: 0.42, blue: 0.33) }
extension EnvironmentValues {
    var pausespillFarge: Color {
        get { self[PausespillFargeKey.self] }
        set { self[PausespillFargeKey.self] = newValue }
    }
}

/// Radene på forsiden og teksten under. Samme rader i alle appene.
private struct PausespillRader: View {
    let farge: Color
    /// Symbolruta følger skriftstørrelsen, så symbolet ikke kuttes i kantene
    @ScaledMetric(relativeTo: .title2) private var rute: CGFloat = 44
    var body: some View {
        Section {
            ForEach(PausespillType.allCases) { s in
                NavigationLink(value: s) {
                    HStack(spacing: 14) {
                        Image(systemName: s.symbol)
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: rute, height: rute)
                            .background(farge.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.navn).font(.headline)
                            Text(s.undertekst).font(.spillTekst).foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("Alt lagres med en gang, så du kan gå fra et spill og fortsette der du slapp.")
                // Navngivelsen lisensen krever (CC BY-SA 4.0, gjennomgang 21.12.2026)
                Text("Ordlistene er laget fra wordfreq av Robyn Speer m.fl., CC BY-SA 4.0.")
            }
            #if os(macOS)
            .font(.spillFot)
            #endif
        }
    }
}

/// Ett spill, med tittelen sin
private struct PausespillSide: View {
    let s: PausespillType
    var body: some View {
        spill
            .modifier(PausespillRoligBevegelse())
            .navigationTitle(s.navn)
    }

    @ViewBuilder
    private var spill: some View {
        switch s {
        case .ordet: OrdetView()
        case .sudoku: SudokuView()
        case .brikker: BrikkeView()
        case .tall2048: TallSpillView()
        case .miner: MineView()
        }
    }
}

/// Det som er likt rundt spillene i alle appene
private struct PausespillRamme: ViewModifier {
    let farge: Color
    func body(content: Content) -> some View {
        content
            .tint(farge)
            .environment(\.pausespillFarge, farge)
            // Ordlistene (ca. 250 kB tekst) gjøres klare i bakgrunnen, så første gjetning ikke hakker (gjennomgang 21.12.2026)
            .task { await Task.detached(priority: .utility) { _ = Ordlister.gjett.count; _ = Ordlister.ordbok.count }.value }
    }
}

/// Lista med spillene, til å vise inne i en annen app. Trykk på et spill åpner det.
public struct PausespillView: View {
    var farge: Color
    @State private var vei: [PausespillType] = []

    /// Vises spillene i et ark, får lista systemets lukkeknapp – ellers må man vite at arket kan dras ned
    private let lukkeknapp: Bool
    @Environment(\.dismiss) private var lukk

    public init(farge: Color = Color(red: 0.12, green: 0.42, blue: 0.33), lukkeknapp: Bool = false) {
        self.farge = farge; self.lukkeknapp = lukkeknapp
    }

    public var body: some View {
        NavigationStack(path: $vei) {
            List { PausespillRader(farge: farge) }
                .navigationTitle("Pausespill")
                .toolbar {
                    if lukkeknapp {
                        ToolbarItem(placement: .cancellationAction) { Button(role: .close) { lukk() } }
                    }
                }
                .navigationDestination(for: PausespillType.self) { PausespillSide(s: $0) }
        }
        .modifier(PausespillRamme(farge: farge))
    }
}

/// Hele appen Spill (22.12.2026): de samme radene og spillene som `PausespillView`. På den ytre skjermen åpner et trykk
/// spillet; på den indre skjermen og på Mac står lista til venstre og spillet til høyre. Appen åpner der Tor var sist.
struct SpillForside: View {
    static let valgtNokkel = "spill.valgt"
    var farge = Color(red: 0.12, green: 0.42, blue: 0.33)
    @AppStorage(SpillForside.valgtNokkel) private var valgt: PausespillType?
    @State private var kolonne: NavigationSplitViewColumn =
        UserDefaults.standard.string(forKey: SpillForside.valgtNokkel) == nil ? .sidebar : .detail
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var bredde
    #endif

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $kolonne) {
            List(selection: $valgt) { PausespillRader(farge: farge) }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #endif
                .navigationTitle("Spill")
                // Smal liste: spillene trenger bredden (sju brikker ved siden av hverandre)
                .navigationSplitViewColumnWidth(min: 240, ideal: 270, max: 320)
        } detail: {
            NavigationStack {
                if let s = valgt {
                    PausespillSide(s: s).id(s)
                } else {
                    ContentUnavailableView("Velg et spill", systemImage: "puzzlepiece")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .modifier(PausespillRamme(farge: farge))
        .onChange(of: valgt) { _, ny in if ny != nil { kolonne = .detail } }
        #if os(iOS)
        // Tilbake til lista på den ytre skjermen: da er det lista han skal komme tilbake til neste gang
        .onChange(of: kolonne) { _, ny in if ny == .sidebar, bredde == .compact { valgt = nil } }
        #endif
    }
}

// MARK: - Felles hjelpere

/// Tekst i spillene. På Mac er .caption og .footnote bare 10 pt, så der brukes større stiler
/// (IOS-DESIGNREGLER 6: minst 13 pt for det som skal leses, 12 pt for tilleggsinfo).
extension Font {
    #if os(macOS)
    static let spillInfo = Font.callout
    static let spillFot = Font.callout
    static let spillTekst = Font.body
    #else
    static let spillInfo = Font.caption
    static let spillFot = Font.footnote
    static let spillTekst = Font.subheadline
    #endif
}

/// Grønnfargen når den brukes som tekst: lysere i mørk modus, ellers er den vanskelig å lese på svart.
func pausespillTekstfarge(_ farge: Color, _ modus: ColorScheme) -> Color {
    modus == .dark ? Color(red: 0.18, green: 0.59, blue: 0.45) : farge
}

/// En liten grønn linje når et spill er vunnet – ingen popup som står i veien.
struct PausespillFeiring: View {
    @Environment(\.pausespillFarge) private var farge
    @Environment(\.colorScheme) private var modus
    let tekst: String
    var body: some View {
        Label(tekst, systemImage: "sparkles")
            .font(.headline)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(pausespillTekstfarge(farge, modus))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(farge.opacity(0.12), in: Capsule())
            .transition(.scale(scale: 0.6).combined(with: .opacity))
    }
}

/// Stor skrift: spillet kan rulles i stedet for å presses sammen, så ingenting kuttes eller forsvinner.
/// Mac: spillet får nøyaktig plassen i ruta. Uten GeometryReader spurte vinduet spillet om minste størrelse, og en tekst som
/// brytes, svarte med høyden den har når den er ett tegn bred: hele spillet ble høyere enn vinduet og skjøvet opp under
/// tittellinja når det kom en beskjed (feilregisteret 25.12.2026).
struct PausespillRulling: ViewModifier {
    @Environment(\.dynamicTypeSize) private var skrift
    func body(content: Content) -> some View {
        if skrift >= .xxLarge {
            ScrollView { content }.scrollBounceBehavior(.basedOnSize)
        } else {
            #if os(macOS)
            GeometryReader { geo in
                content.frame(width: geo.size.width, height: geo.size.height, alignment: .top)
            }
            .frame(minWidth: 362)   // sju bokstavbrikker ved siden av hverandre
            #else
            content
            #endif
        }
    }
}

/// Angre-boblen i seks sekunder etter noe som kastet et spill eller en runde. Den samme i alle spillene.
/// Har `PausespillRulling` innebygd. Med stor skrift har boblen fast plass under spillet, og siden ruller bare så langt at den
/// synes. Da dekker den verken knappene eller toppraden (nivå, poeng, flagg), og ingenting i spillet flytter seg.
private struct PausespillAngre<T: Equatable>: ViewModifier {
    let tekst: String
    @Binding var forrige: T?
    let angre: (T) -> Void
    @Environment(\.dynamicTypeSize) private var skrift

    func body(content: Content) -> some View {
        if skrift >= .xxLarge {
            ScrollViewReader { rull in
                ScrollView {
                    VStack(spacing: 0) {
                        content
                        ZStack {
                            Button { } label: { etikett }.buttonStyle(.borderedProminent).hidden()   // holder av plassen
                            boble
                        }
                        .padding(.bottom, 8)
                        .id("angre")
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .onChange(of: forrige) { _, ny in if ny != nil { withAnimation { rull.scrollTo("angre") } } }
            }
        } else {
            content.modifier(PausespillRulling()).overlay(alignment: .bottom) { boble }
        }
    }

    private var etikett: some View {
        HStack(spacing: 6) { Image(systemName: "arrow.uturn.backward"); Text(tekst) }.fixedSize()
    }

    @ViewBuilder private var boble: some View {
        if let gammelt = forrige {
            Button {
                withAnimation { angre(gammelt); forrige = nil }
            } label: {
                etikett
            }
            .buttonStyle(.borderedProminent).tint(.gray)
            .clipShape(Capsule())
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .task(id: gammelt) {
                try? await Task.sleep(for: .seconds(6))
                if !Task.isCancelled { withAnimation { forrige = nil } }
            }
        }
    }
}

extension View {
    func pausespillAngre<T: Equatable>(_ tekst: String, _ forrige: Binding<T?>, angre: @escaping (T) -> Void) -> some View {
        modifier(PausespillAngre(tekst: tekst, forrige: forrige, angre: angre))
    }
}

/// Dagens dato som tall (dager siden 1.1.2026), for «dagens» spill som er likt hele dagen.
enum PausespillDag {
    static var nummer: Int {
        let c = Calendar(identifier: .gregorian)
        let start = c.date(from: DateComponents(year: 2026, month: 1, day: 1)) ?? Date()
        return max(0, c.dateComponents([.day], from: c.startOfDay(for: start), to: c.startOfDay(for: Date())).day ?? 0)
    }
    static var iso: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date())
    }
}

/// Enkel tilfeldighetsgenerator med frø, så «dagens» brett blir det samme hele dagen.
struct PausespillTilfeldig: RandomNumberGenerator {
    private var s: UInt64
    init(_ fro: UInt64) { s = fro &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// «Reduser bevegelse» (gjennomgang 21.12.2026): uten vending, risting, sprett og skalering i spillene når den er på.
struct PausespillRoligBevegelse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var rolig
    func body(content: Content) -> some View {
        content.transaction { if rolig { $0.animation = nil; $0.disablesAnimations = true } }
    }
}
