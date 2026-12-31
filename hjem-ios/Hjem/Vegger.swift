import Felles
import SwiftUI

// Hver iPad har sin egen vegg (Tor 28.12.2026: «alle iPadene skal ha sin egen skjerm. iPhone skal da kunne velge hvilken»).
// En vegg har en fast id og et navn. Eget for hver vegg: flisene for Nær og Borte og begge profilene, valgene i dem, målet på
// skjermen og hvilken veggtype den viser. Felles: innholdet i lister og notater, profilenes utseende, åpning og besøk.
//
// Rader i hjem_innstillinger:
//   hjem.vegger.<id>                              navn, når den ble laget, og enheten som eier den
//   hjem.vegger.<id>.fliser[.naer][.Elisabeth]    flisene på den vanlige veggen (før: hjem.vegg.fliser…)
//   hjem.vegger.<id>.skjerm og .valg              målet, og «vanlig», «prove» eller «rn»
//   hjem.prove.rn.vegg.<id>.<profil>.<oppsett>    flisene på React Native-veggen (før: uten id)
// De gamle radene står urørt. En eldre versjon leser og skriver bare dem, og kan aldri endre de nye.

/// Navnene på radene. Rene funksjoner, så de kan prøves for seg.
enum VeggNokkel {
    static let gammel = "hjem.vegg.", ny = "hjem.vegger.", rn = "hjem.prove.rn.vegg."
    /// Veggen som fantes før det kunne være flere, tar denne id-en
    static let første = "gang"

    static func info(_ vegg: String) -> String { ny + vegg }
    /// «hjem.vegg.fliser.naer» på veggen «a1» er «hjem.vegger.a1.fliser.naer»
    static func rad(_ n: String, _ vegg: String) -> String { ny + vegg + "." + n.dropFirst(gammel.count) }
    /// Hvilken vegg en rad hører til, og den gamle nøkkelen (nil: raden med navnet)
    static func tolk(_ id: String) -> (vegg: String, n: String?)? {
        guard id.hasPrefix(ny) else { return nil }
        let deler = id.dropFirst(ny.count).split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard let v = deler.first, !v.isEmpty, v.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return (v, deler.count == 2 ? gammel + deler[1] : nil)
    }
    static func rnRad(_ vegg: String?, _ profil: String, _ oppsett: String) -> String { rn + (vegg.map { $0 + "." } ?? "") + profil + "." + oppsett }
    /// Et navn ingen annen vegg har: «iPad», «iPad 2»
    static func ledigNavn(_ tatt: [String]) -> String { (1...).lazy.map { $0 == 1 ? "iPad" : "iPad \($0)" }.first { !tatt.contains($0) }! }
}

@MainActor
final class Vegger: ObservableObject {
    static let shared = Vegger()

    struct Info: Codable, Equatable {
        var navn: String
        var laget: String
        var enhet: String
        /// Den gamle veggen, før iPaden i gangen er oppdatert: bare de gamle radene finnes
        var gammel: Bool? = nil
    }
    private struct Pakke<T: Decodable>: Decodable { var v: T }

    @Published private(set) var alle: [String: Info]
    /// Radene for alle veggene, slik serveren sist hadde dem: til miniatyrene, og så et bytte er ferdig med en gang
    @Published private(set) var rader: [String: Data]
    /// Veggen som vises. iPaden: sin egen (nil til den er registrert). iPhone: den som er valgt.
    @Published private(set) var vist: String?
    /// En ny iPad kan starte med flisene fra en annen vegg
    @Published private(set) var kanStarteMed = UserDefaults.standard.bool(forKey: "hjem.vegger.ny")

    nonisolated static var vistNøkkel: String { "hjem.vegger.vist" }
    static let erPad = UIDevice.current.userInterfaceIdiom == .pad
    /// Denne iPaden hadde en vegg før det kunne være flere. Avgjøres første gang denne versjonen starter, før noe er endret.
    let hadde: Bool

    private init() {
        let l = UserDefaults.standard
        func les<T: Decodable>(_ k: String, _ t: T.Type) -> T? { l.data(forKey: k).flatMap { try? JSONDecoder().decode(t, from: $0) } }
        alle = les("hjem.vegger.alle", [String: Info].self) ?? [:]
        rader = les("hjem.vegger.rader", [String: Data].self) ?? [:]
        vist = l.string(forKey: Self.vistNøkkel)
        if l.object(forKey: "hjem.vegger.hadde") == nil {
            l.set(["synk.hjem.vegg.skjerm", "hjem.vegg.fliser", "hjem.vegg.fliser.naer"].contains { l.object(forKey: $0) != nil }, forKey: "hjem.vegger.hadde")
        }
        hadde = l.bool(forKey: "hjem.vegger.hadde")
    }

    /// Hvor flisene ligger på enheten. iPaden har bare sin egen vegg; iPhone husker hver vegg for seg.
    static func lokal(_ n: String) -> String {
        guard !erPad, let v = UserDefaults.standard.string(forKey: vistNøkkel) else { return n }
        return "v.\(v).\(n)"
    }

    /// Raden på serveren for en nøkkel på veggen som vises
    func serverRad(_ n: String) -> String {
        guard let vist, alle[vist]?.gammel != true else { return n }
        return VeggNokkel.rad(n, vist)
    }

    /// Id-en React Native bruker. nil: de gamle radene
    var rnId: String? { vist.flatMap { alle[$0]?.gammel == true ? nil : $0 } }
    var navn: String { vist.flatMap { alle[$0]?.navn } ?? "" }
    var sortert: [String] { alle.keys.sorted { (alle[$0]!.laget, $0) < (alle[$1]!.laget, $1) } }

    private func lagre() {
        let l = UserDefaults.standard
        l.set(try? JSONEncoder().encode(alle), forKey: "hjem.vegger.alle")
        l.set(try? JSONEncoder().encode(rader), forKey: "hjem.vegger.rader")
    }

    // MARK: Fra serveren

    /// Alle radene er lest
    func hentet(_ nye: [String: Data]) {
        var a: [String: Info] = [:], r: [String: Data] = [:]
        for (id, raw) in nye {
            if let t = VeggNokkel.tolk(id) {
                if t.n == nil { a[t.vegg] = try? JSONDecoder().decode(Pakke<Info>.self, from: raw).v } else { r[id] = raw }
            } else {
                r[id] = raw
            }
        }
        // iPaden i gangen er ikke oppdatert ennå: vis den som før
        if a[VeggNokkel.første] == nil, nye["hjem.vegg.fliser"] != nil, !(Self.erPad && vist == VeggNokkel.første) {
            a[VeggNokkel.første] = Info(navn: "Gang", laget: "", enhet: "", gammel: true)
        }
        if a != alle { alle = a }
        r["hjem.prove.valg"] = rader["hjem.prove.valg"]   // hentes for seg (ProveData)
        if r != rader { rader = r }
        lagre()
        velgGyldig()
    }

    /// Én rad fra sanntid, eller en denne skjermen har skrevet
    func ta(_ id: String, _ raw: Data) {
        if let t = VeggNokkel.tolk(id), t.n == nil {
            guard let i = try? JSONDecoder().decode(Pakke<Info>.self, from: raw).v, alle[t.vegg] != i else { return }
            alle[t.vegg] = i
        } else {
            guard rader[id] != raw else { return }
            rader[id] = raw
        }
        lagre()
        velgGyldig()
    }

    /// Slettet på serveren. Er det veggen telefonen viser, går den over til en som finnes.
    func slettet(_ id: String) {
        guard let t = VeggNokkel.tolk(id) else { return }
        rader[id] = nil
        if t.n == nil {
            alle[t.vegg] = nil
            rader = rader.filter { VeggNokkel.tolk($0.key)?.vegg != t.vegg }
        }
        lagre()
        velgGyldig()
    }

    private func velgGyldig() {
        defer { RNBro.shared.meldTilstand() }
        guard !Self.erPad else { return }
        if let vist, alle[vist] != nil { return }
        guard let ny = alle[VeggNokkel.første] != nil ? VeggNokkel.første : sortert.first else { return }
        if vist != nil { Vegg.shared.rediger = false }
        VeggSynk.shared.bytt(til: ny)
    }

    /// Bare VeggSynk kaller denne
    func sett(vist id: String) {
        vist = id
        UserDefaults.standard.set(id, forKey: Self.vistNøkkel)
    }

    // MARK: iPaden

    /// Hvilken vegg denne iPaden skal være, første gang den har nett
    func forslag(enhet: String) -> (id: String, info: Info) {
        let g = alle[VeggNokkel.første]
        let laget = Dato.iso()
        if hadde, g == nil || g?.gammel == true || g?.enhet == enhet {
            return (VeggNokkel.første, Info(navn: "Gang", laget: laget, enhet: enhet))
        }
        let id = String(UUID().uuidString.lowercased().filter { $0 != "-" }.prefix(10))
        return (id, Info(navn: VeggNokkel.ledigNavn(alle.values.map(\.navn)), laget: laget, enhet: enhet))
    }

    func registrert(_ id: String, _ info: Info) {
        let ny = vist == nil
        alle[id] = info
        lagre()
        sett(vist: id)
        if ny { settKanStarteMed(!hadde) }
    }

    func settKanStarteMed(_ v: Bool) {
        kanStarteMed = v
        UserDefaults.standard.set(v, forKey: "hjem.vegger.ny")
    }

    func settNavn(_ navn: String) {
        let n = String(navn.trimmingCharacters(in: .whitespacesAndNewlines).prefix(20))
        guard let vist, var i = alle[vist], !n.isEmpty, i.navn != n else { return }
        i.navn = n
        alle[vist] = i
        lagre()
        VeggSynk.shared.sendInfo()
    }

    // MARK: Miniatyrene

    struct Rute { let x, y, b, h: Double; let farge: Color }

    /// Målet på den iPaden, i punkter
    func mål(_ id: String) -> CGSize {
        struct Mål: Decodable { let b: Double; let h: Double }
        struct Pakke: Decodable { let v: Mål }
        let raw = rader[alle[id]?.gammel == true ? "hjem.vegg.skjerm" : VeggNokkel.rad("hjem.vegg.skjerm", id)]
        return raw.flatMap { try? JSONDecoder().decode(Pakke.self, from: $0).v }.map { CGSize(width: $0.b, height: $0.h) } ?? CGSize(width: 1080, height: 810)
    }

    func viser(_ id: String) -> String {
        let n = alle[id]?.gammel == true ? "hjem.prove.valg" : VeggNokkel.rad(ProveData.valgNøkkel, id)
        return rader[n].flatMap { try? JSONDecoder().decode(Pakke<String>.self, from: $0).v } ?? "vanlig"
    }

    func ruter(_ id: String) -> [Rute] {
        let gammel = alle[id]?.gammel == true, profil = Vegg.shared.profil
        if viser(id) == "rn", let r = RNBro.shared.ruter(VeggNokkel.rnRad(gammel ? nil : id, profil, "borte")) { return r }
        let n = "hjem.vegg.fliser" + (profil == "Tor" ? "" : "." + profil)
        return (rader[gammel ? n : VeggNokkel.rad(n, id)].flatMap { VeggSynk.fliser($0) } ?? []).map {
            Rute(x: Double($0.x), y: Double($0.y), b: Double($0.b), h: Double($0.h), farge: $0.type.miniFarge)
        }
    }
}

extension FlisType {
    /// Fargen i miniatyrene, som ikonene i «Legg til»
    var miniFarge: Color {
        switch self {
        case .klokke: VeggFarge.klokke[1]
        case .vaer: Color(red: 0.18, green: 0.50, blue: 0.76)
        case .gjoremal: Color(red: 0.18, green: 0.55, blue: 0.34)
        case .husarbeid: Color(red: 0.12, green: 0.62, blue: 0.54)
        case .kalender: Color(red: 0.76, green: 0.25, blue: 0.05)
        case .prikkalender: Color(red: 0.83, green: 0.18, blue: 0.18)
        case .brev: VeggFarge.brev[1]
        case .handle, .tomtfor: VeggFarge.handle[1]
        case .beskjed: VeggFarge.beskjed[1]
        case .bilder: Color(red: 0.63, green: 0.23, blue: 0.69)
        case .jobb: VeggFarge.jobb[1]
        case .sparemal: VeggFarge.sparemal[0]
        case .formue: VeggFarge.formue[0]
        case .budsjett: VeggFarge.budsjett[1]
        case .smarthus: VeggFarge.smarthus[1]
        case .spotify: VeggFarge.spotify[1]
        case .huske: VeggFarge.huske[1]
        case .smart: .indigo
        case .profil: .gray
        }
    }
}

/// Navnet på veggen i toppmenyen, bare på iPhone. Trykk viser alle veggene.
struct VeggKnapp: View {
    @ObservedObject private var vegger = Vegger.shared
    @State private var vis = false

    var body: some View {
        if !Vegger.erPad, vegger.vist != nil {
            Button { vis = true } label: { KnappEtikett(tekst: vegger.navn, symbol: "rectangle.on.rectangle") }
                .accessibilityLabel("Bytt vegg. Viser \(vegger.navn)")
                .sheet(isPresented: $vis) { VeggerArk() }
        }
    }
}

/// Alle veggene som miniatyrer. Ett trykk bytter, og veggen kan redigeres med en gang.
struct VeggerArk: View {
    @ObservedObject private var vegger = Vegger.shared
    @ObservedObject private var bro = RNBro.shared
    @Environment(\.dismiss) private var lukk

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 16, alignment: .top)], spacing: 20) {
                    ForEach(vegger.sortert, id: \.self) { id in
                        let valgt = id == vegger.vist
                        Button { VeggSynk.shared.bytt(til: id); lukk() } label: {
                            VStack(spacing: 8) {
                                VeggMiniatyr(ruter: vegger.ruter(id))
                                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(valgt ? Color.blue : .clear, lineWidth: 4) }
                                Text(vegger.alle[id]?.navn ?? "").font(.headline).foregroundStyle(valgt ? Color.blue : .primary)
                                    .multilineTextAlignment(.center)
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(valgt ? .isSelected : [])
                    }
                }
                .padding(16)
            }
            .navigationTitle("Vegger")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { lukk() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Fliser i farger, ikke levende innhold
struct VeggMiniatyr: View {
    let ruter: [Vegger.Rute]

    var body: some View {
        Canvas { c, s in
            let luft = 4.0, b = (s.width - luft * 4) / 3, h = (s.height - luft * 5) / 4
            for r in ruter {
                let felt = CGRect(x: luft + r.x * (b + luft), y: luft + r.y * (h + luft), width: r.b * b + (r.b - 1) * luft, height: r.h * h + (r.h - 1) * luft)
                c.fill(Path(roundedRect: felt, cornerRadius: 6), with: .color(r.farge))
            }
        }
        .aspectRatio(4 / 3, contentMode: .fit)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 14))
        .accessibilityHidden(true)
    }
}

/// Innstillinger på iPaden: navnet på skjermen, og hvor en ny skjerm får flisene fra
struct DenneSkjermen: View {
    @ObservedObject private var vegger = Vegger.shared
    @State private var navn = ""
    /// Oppsettet før valget, til Angre
    @State private var før: VeggSynk.Kopi?

    var body: some View {
        Section {
            if vegger.vist == nil {
                Text("Får navn når skjermen har vært på nett.").foregroundStyle(.secondary)
            } else {
                LabeledContent("Navn") {
                    TextField("Navn", text: $navn).multilineTextAlignment(.trailing).submitLabel(.done)
                        .onSubmit { vegger.settNavn(navn) }
                }
            }
        } header: {
            Text("Denne skjermen")
        }
        .onAppear { navn = vegger.navn }
        .onChange(of: vegger.navn) { navn = vegger.navn }
        .onDisappear { vegger.settNavn(navn) }

        if vegger.vist != nil, vegger.kanStarteMed {
            Section {
                ForEach(vegger.sortert.filter { $0 != vegger.vist }, id: \.self) { id in
                    Button(vegger.alle[id]?.navn ?? "", systemImage: "rectangle.on.rectangle") { velg(id) }
                }
                Button("Tom vegg", systemImage: "rectangle.dashed") { velg(nil) }
                if let før { Button("Angre", systemImage: "arrow.uturn.backward") { VeggSynk.shared.legg(før); self.før = nil } }
            } header: {
                Text("Start med flisene fra")
            }
            .onDisappear { if før != nil { vegger.settKanStarteMed(false) } }
        }
    }

    private func velg(_ id: String?) {
        if før == nil { før = VeggSynk.shared.kopi() }
        VeggSynk.shared.startMed(id)
    }
}
