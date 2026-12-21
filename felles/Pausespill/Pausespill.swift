// Pausespill (Tor 21.12.2026): små spill å kaste bort fem minutter på i en pause.
// «Lag de spillene som en felles kodeblokk vi kan putte inn andre steder også senere.»
// Ingen nett, ingen KI-kreditt, ingen poengpress og ingen rødfarge. Alt lagres med en gang (autolagring),
// så et spill kan legges fra seg midt i og tas opp igjen der du slapp.
//
// Bruk i en app: legg mappa felles/Pausespill inn i appens mål og vis `PausespillView()` (gjerne med appens farge:
// `PausespillView(farge: accent)`). Den har sin egen NavigationStack.
import SwiftUI

/// Spillene i pakken. Rekkefølgen er rekkefølgen i lista.
enum PausespillType: String, CaseIterable, Identifiable {
    case ordet, sudoku, brikker, tall2048, miner
    var id: String { rawValue }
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

/// Lista med spillene. Trykk på et spill åpner det.
public struct PausespillView: View {
    var farge: Color
    @State private var vei: [PausespillType] = []

    public init(farge: Color = Color(red: 0.12, green: 0.42, blue: 0.33)) { self.farge = farge }

    public var body: some View {
        NavigationStack(path: $vei) {
            List {
                Section {
                    ForEach(PausespillType.allCases) { s in
                        NavigationLink(value: s) {
                            HStack(spacing: 14) {
                                Image(systemName: s.symbol)
                                    .font(.title2)
                                    .foregroundStyle(.white)
                                    .frame(width: 44, height: 44)
                                    .background(farge.gradient, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.navn).font(.headline)
                                    Text(s.undertekst).font(.subheadline).foregroundStyle(.secondary)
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
                }
            }
            .navigationTitle("Pausespill")
            .navigationDestination(for: PausespillType.self) { s in
                spill(s)
                    .modifier(PausespillRoligBevegelse())
                    .navigationTitle(s.navn)
            }
        }
        .tint(farge)
        .environment(\.pausespillFarge, farge)
        // Ordlistene (ca. 250 kB tekst) gjøres klare i bakgrunnen, så første gjetning ikke hakker (gjennomgang 21.12.2026)
        .task { await Task.detached(priority: .utility) { _ = Ordlister.gjett.count; _ = Ordlister.ordbok.count }.value }
    }

    @ViewBuilder
    private func spill(_ s: PausespillType) -> some View {
        switch s {
        case .ordet: OrdetView()
        case .sudoku: SudokuView()
        case .brikker: BrikkeView()
        case .tall2048: TallSpillView()
        case .miner: MineView()
        }
    }
}

// MARK: - Felles hjelpere

/// Lagrer og henter et spills tilstand som JSON i UserDefaults («autolagring»).
enum PausespillLager {
    static func les<T: Decodable>(_ nokkel: String, _ type: T.Type) -> T? {
        guard let d = UserDefaults.standard.data(forKey: "pausespill." + nokkel) else { return nil }
        return try? JSONDecoder().decode(T.self, from: d)
    }
    static func lagre<T: Encodable>(_ nokkel: String, _ verdi: T) {
        if let d = try? JSONEncoder().encode(verdi) { UserDefaults.standard.set(d, forKey: "pausespill." + nokkel) }
    }
}

/// En liten grønn linje når et spill er vunnet – ingen popup som står i veien.
struct PausespillFeiring: View {
    @Environment(\.pausespillFarge) private var farge
    let tekst: String
    var body: some View {
        Label(tekst, systemImage: "sparkles")
            .font(.headline)
            .foregroundStyle(farge)
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(farge.opacity(0.12), in: Capsule())
            .transition(.scale(scale: 0.6).combined(with: .opacity))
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
