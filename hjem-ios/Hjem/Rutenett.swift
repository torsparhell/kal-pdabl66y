import SwiftUI

/// Veggen som rutenett, 3 kolonner × 4 rader (Tor godkjente skissen 27.12.2026). Seks faste størrelser.
/// Hold på en flis: flytt (dra), endre størrelse, legg til og ta bort. Alt lagres med en gang.
enum FlisType: String, Codable, CaseIterable, Identifiable {
    case klokke, vaer, gjoremal, kalender, prikkalender, brev, handle, beskjed, bilder, jobb, sparemal, formue, budsjett, profil
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .klokke: "Klokke"
        case .vaer: "Vær"
        case .gjoremal: "Gjøremål"
        case .kalender: "Almanakk"
        case .prikkalender: "Liten måned"
        case .brev: "Brev"
        case .handle: "Handleliste"
        case .beskjed: "Beskjeder"
        case .bilder: "Bilder"
        case .jobb: "Jobb"
        case .sparemal: "Sparemål"
        case .formue: "Formue"
        case .budsjett: "Budsjett"
        case .profil: "Profil"
        }
    }
    /// Viser Tors egne ting. Elisabeths profil får dem ikke før hennes egen innhenting er satt opp (Tor 27.12.2026)
    var kunTor: Bool { [.gjoremal, .kalender, .prikkalender, .brev, .jobb, .sparemal, .formue, .budsjett].contains(self) }
    /// Penger finnes bare i oppsettet for når Tor er nær (Tor 27.12.2026)
    var kunNær: Bool { self == .sparemal || self == .formue || self == .budsjett }
}

enum FlisStr: String, CaseIterable, Identifiable {
    case liten = "Liten", medium = "Medium", lang = "Lang", bred = "Bred", stor = "Stor", full = "Full"
    var id: String { rawValue }
    var mål: (b: Int, h: Int) {
        switch self {
        case .liten: (1, 1)
        case .medium: (1, 2)
        case .lang: (1, 3)
        case .bred: (2, 2)
        case .stor: (2, 4)
        case .full: (3, 4)
        }
    }
}

struct VeggFlis: Codable, Identifiable, Equatable {
    var type: FlisType
    var x: Int, y: Int, b: Int, h: Int
    // Innstillinger for flisa
    var skjulte: [String]?
    var bareHus: Bool?
    var album: String?
    var sekunder: Int?
    var tilfeldig: Bool?
    var poster: [String]?
    var visning: String?
    var maneder: Int?
    /// Utseendet på pengeflisene: nil = stort (den første skissen), «kompakt»
    var stil: String?
    /// Profilflisa: flisa som ga fra seg en rad for å gi den plass
    var lånt: FlisType?

    var id: FlisType { type }
    var full: Bool { b == 3 && h == 4 }
    func overlapper(_ o: VeggFlis) -> Bool { x < o.x + o.b && o.x < x + b && y < o.y + o.h && o.y < y + h }
}

/// Tre måter å bytte profil på, alle til utprøving (Tor 27.12.2026). Velges i Innstillinger.
enum Profilbytte: String, CaseIterable, Identifiable {
    case knapp, linje, flis
    static let nøkkel = "veggProfilbytte"
    var id: String { rawValue }
    var navn: String {
        switch self {
        case .knapp: "Knapp"
        case .linje: "Linje"
        case .flis: "Flis"
        }
    }
}

/// To oppsett (Tor 27.12.2026): ett for når han er nær, ett ellers
enum VeggOppsett: String, CaseIterable, Identifiable {
    case nær = "Nær", borte = "Borte"
    var id: String { rawValue }
}

@MainActor
final class Vegg: ObservableObject {
    static let shared = Vegg()
    /// «Borte» beholder nøkkelen fra før, så veggen han alt har satt opp står. Elisabeth har egne nøkler.
    private static let nøkkel = "hjem.vegg.fliser", nærNøkkel = "hjem.vegg.fliser.naer", profilNøkkel = "hjem.vegg.profil"
    static let profiler = ["Tor", "Elisabeth"]
    private static func nøkkel(_ grunn: String, _ profil: String) -> String { profil == "Tor" ? grunn : "\(grunn).\(profil)" }
    /// Hvem sine fliser veggen viser. Endrer ikke hvem enheten varsler; «Fra» på en ny beskjed følger med.
    @Published var profil: String {
        didSet {
            guard profil != oldValue else { return }
            UserDefaults.standard.set(profil, forKey: Self.profilNøkkel)
            UserDefaults.standard.set(profil, forKey: "sisteFra")
            if profil != "Tor" { oppsett = .borte }
            borte = Self.les(Self.nøkkel(Self.nøkkel, profil)) ?? Self.startFor(profil)
            nære = Self.lesNære(profil)
            angre = nil
            // Nærheten gjelder enhetene til den nye kontoen, med en gang
            Naerhet.shared.vurder()
        }
    }
    @Published private var borte: [VeggFlis] { didSet { Self.lagre(borte, Self.nøkkel(Self.nøkkel, profil)) } }
    @Published private var nære: [VeggFlis] { didSet { Self.lagre(nære, Self.nøkkel(Self.nærNøkkel, profil)) } }
    /// Oppsettet som vises (og redigeres) nå
    @Published var oppsett: VeggOppsett = .borte { didSet { if oppsett != oldValue { angre = nil } } }
    var fliser: [VeggFlis] {
        get { oppsett == .nær ? nære : borte }
        set { if oppsett == .nær { nære = newValue } else { borte = newValue } }
    }
    /// Oppsettet før siste endring som tok bort en flis: angre-boblen
    @Published var angre: [VeggFlis]?

    private static func startFor(_ profil: String) -> [VeggFlis] {
        profil == "Tor" ? [
            VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 1), VeggFlis(type: .vaer, x: 0, y: 1, b: 1, h: 3),
            VeggFlis(type: .gjoremal, x: 1, y: 0, b: 1, h: 3), VeggFlis(type: .beskjed, x: 1, y: 3, b: 1, h: 1),
            VeggFlis(type: .kalender, x: 2, y: 0, b: 1, h: 2), VeggFlis(type: .brev, x: 2, y: 2, b: 1, h: 2),
        ] : [
            VeggFlis(type: .klokke, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .vaer, x: 1, y: 0, b: 2, h: 2),
            VeggFlis(type: .handle, x: 0, y: 2, b: 1, h: 2), VeggFlis(type: .beskjed, x: 1, y: 2, b: 1, h: 2),
            VeggFlis(type: .bilder, x: 2, y: 2, b: 1, h: 2),
        ]
    }
    private static func nærStartFor(_ profil: String) -> [VeggFlis] {
        profil == "Tor" ? [
            VeggFlis(type: .jobb, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .formue, x: 0, y: 2, b: 1, h: 1),
            VeggFlis(type: .sparemal, x: 0, y: 3, b: 1, h: 1), VeggFlis(type: .gjoremal, x: 1, y: 0, b: 1, h: 3),
            VeggFlis(type: .budsjett, x: 1, y: 3, b: 1, h: 1), VeggFlis(type: .kalender, x: 2, y: 0, b: 1, h: 3),
            VeggFlis(type: .brev, x: 2, y: 3, b: 1, h: 1),
        ] : startFor(profil)
    }
    /// Standarden før 27.12 kl. 16. Står den urørt, byttes den med den nye.
    private static let forrigeNære = [
        VeggFlis(type: .jobb, x: 0, y: 0, b: 1, h: 2), VeggFlis(type: .sparemal, x: 1, y: 0, b: 1, h: 2),
        VeggFlis(type: .formue, x: 2, y: 0, b: 1, h: 2), VeggFlis(type: .budsjett, x: 0, y: 2, b: 2, h: 2),
        VeggFlis(type: .brev, x: 2, y: 2, b: 1, h: 2),
    ]
    private static func lesNære(_ profil: String) -> [VeggFlis] {
        guard let f = les(nøkkel(nærNøkkel, profil)), f != forrigeNære else { return nærStartFor(profil) }
        return f
    }

    private static func les(_ nøkkel: String) -> [VeggFlis]? {
        UserDefaults.standard.data(forKey: nøkkel).flatMap { try? JSONDecoder().decode([VeggFlis].self, from: $0) }
    }
    private static func lagre(_ f: [VeggFlis], _ nøkkel: String) {
        UserDefaults.standard.set(try? JSONEncoder().encode(f), forKey: nøkkel)
    }

    private init() {
        let p = UserDefaults.standard.string(forKey: Self.profilNøkkel) ?? "Tor"
        profil = p
        borte = Self.les(Self.nøkkel(Self.nøkkel, p)) ?? Self.startFor(p)
        nære = Self.lesNære(p)
    }

    /// Profilflisa finnes bare når bytte skjer med flis. Er veggen full, gir den største flisa fra seg en rad,
    /// og får den tilbake når flisa tas bort igjen.
    func sikreProfilflis(_ med: Bool) {
        let finnes = fliser.first { $0.type == .profil }
        if med, finnes == nil {
            if let f = ledig(VeggFlis(type: .profil, x: 0, y: 0, b: 1, h: 1), fliser.filter { !$0.full }) {
                fliser.append(f)
            } else if let i = fliser.indices.filter({ !fliser[$0].full && fliser[$0].h > 1 })
                        .max(by: { fliser[$0].b * fliser[$0].h < fliser[$1].b * fliser[$1].h }) {
                var alle = fliser
                alle[i].h -= 1
                var f = VeggFlis(type: .profil, x: alle[i].x, y: alle[i].y + alle[i].h, b: 1, h: 1)
                f.lånt = alle[i].type
                alle.append(f)
                fliser = alle
            }
        } else if !med, let p = finnes {
            var alle = fliser.filter { $0.type != .profil }
            if let i = alle.firstIndex(where: { $0.type == p.lånt }) {
                var f = alle[i]; f.h += 1
                if f.y + f.h <= 4, !alle.contains(where: { $0.type != f.type && !$0.full && $0.overlapper(f) }) { alle[i] = f }
            }
            fliser = alle
        }
    }

    /// Setter flisa på plass. De den havner oppå flyttes til første ledige sted; får de ikke plass, tas de bort (kan angres).
    func sett(_ flis: VeggFlis) {
        var f = flis
        f.x = max(0, min(f.x, 3 - f.b)); f.y = max(0, min(f.y, 4 - f.h))
        let før = fliser
        // Fullskjerm dekker bare over: de andre blir stående og kommer tilbake
        if f.full { fliser = fliser.map { $0.type == f.type ? f : $0 }; return }
        var andre = fliser.filter { $0.type != f.type && !$0.full }
        let truffet = andre.filter { $0.overlapper(f) }.sorted { $0.b * $0.h > $1.b * $1.h }
        andre.removeAll { $0.overlapper(f) }
        andre.append(f)
        var tapt = false
        for t in truffet {
            if let plass = ledig(t, andre) { andre.append(plass) } else { tapt = true }
        }
        fliser = andre
        angre = tapt ? før : nil
    }

    func ledig(_ flis: VeggFlis, _ andre: [VeggFlis]) -> VeggFlis? {
        for y in 0...(4 - flis.h) {
            for x in 0...(3 - flis.b) {
                var f = flis; f.x = x; f.y = y
                if !andre.contains(where: { $0.overlapper(f) }) { return f }
            }
        }
        return nil
    }

    /// Nye fliser får største ledige av Medium og Liten
    func plassFor(_ type: FlisType) -> VeggFlis? {
        let andre = fliser.filter { !$0.full }
        for s in [FlisStr.medium, .liten] {
            if let f = ledig(VeggFlis(type: type, x: 0, y: 0, b: s.mål.b, h: s.mål.h), andre) { return f }
        }
        return nil
    }

    func taBort(_ type: FlisType) {
        angre = fliser
        fliser.removeAll { $0.type == type }
    }
}

struct VeggRutenett<Innhold: View>: View {
    @EnvironmentObject private var store: Store
    @ObservedObject private var vegg = Vegg.shared
    @State private var rediger = false
    @State private var valgt: FlisType?
    @State private var meny: FlisType?
    @State private var visInnst = false
    @State private var dra: (type: FlisType, hvor: CGSize)?
    /// Hjørnet som dras: bare omrisset følger fingeren, så innholdet ikke tegnes på nytt underveis
    @State private var strekk: (type: FlisType, str: FlisStr)?
    @ViewBuilder var innhold: (VeggFlis) -> Innhold
    @ObservedObject private var nærhet = Naerhet.shared
    @Environment(\.accessibilityReduceMotion) private var roligere
    @AppStorage(Profilbytte.nøkkel) private var bytte = Profilbytte.knapp

    private let luft: CGFloat = 10

    var body: some View {
        VStack(spacing: 10) {
            if rediger { linje }
            else if bytte == .linje { ProfilLinje() }
            GeometryReader { g in
                let cb = (g.size.width - luft * 2) / 3, ch = (g.size.height - luft * 3) / 4
                let vis = vegg.fliser.first(where: \.full).map { [$0] } ?? vegg.fliser
                ZStack(alignment: .topLeading) {
                    // Hold på en tom plass virker også, så veggen kan redigeres når alle flisene er borte
                    Color.clear.contentShape(.rect)
                        .onLongPressGesture(minimumDuration: 0.6) { rediger = true }
                    ForEach(vis) { f in
                        let dratt = dra?.type == f.type ? (dra?.hvor ?? .zero) : .zero
                        let b = cb * CGFloat(f.b) + luft * CGFloat(f.b - 1), h = ch * CGFloat(f.h) + luft * CGFloat(f.h - 1)
                        innhold(f)
                            .frame(width: b, height: h, alignment: .top)
                            // Innholdet holdes inne i ruta, så flis og redigeringsmerker alltid treffer
                            .clipShape(.rect(cornerRadius: 28))
                            .overlay { if rediger { redigerLag(f, cb: cb, ch: ch) } }
                            .contentShape(.rect)
                            .onLongPressGesture(minimumDuration: 0.6) { rediger = true }
                            .modifier(Vugging(på: rediger && !roligere && dra?.type != f.type, grader: f.b * f.h > 2 ? 0.35 : 0.8))
                            .overlay(alignment: .topLeading) { if let s = strekk, s.type == f.type { omriss(s.str, cb: cb, ch: ch) } }
                            .offset(x: CGFloat(f.x) * (cb + luft) + dratt.width, y: CGFloat(f.y) * (ch + luft) + dratt.height)
                            .zIndex(dra?.type == f.type || strekk?.type == f.type ? 1 : 0)
                    }
                }
                .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            }
            if let før = vegg.angre {
                Button { vegg.fliser = før; vegg.angre = nil } label: { KnappEtikett(tekst: "Angre", symbol: "arrow.uturn.backward") }
                    .buttonStyle(.bordered)
                    .task(id: før.map(\.id)) { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { vegg.angre = nil } }
            }
        }
        .sheet(item: $valgt) { FlisInnstillinger(type: $0) }
        .sheet(isPresented: $visInnst) { InnstillingerView().environmentObject(store) }
        .animation(roligere ? .easeInOut : .spring, value: vegg.oppsett)
        // Oppsettet bytter av seg selv, men aldri midt i en redigering
        .onChange(of: nærhet.nær, initial: true) { følgNærhet() }
        .onChange(of: rediger) { følgNærhet() }
        .onChange(of: vegg.profil) { følgNærhet(); vegg.sikreProfilflis(bytte == .flis) }
        .onChange(of: vegg.oppsett) { vegg.sikreProfilflis(bytte == .flis) }
        .onChange(of: bytte, initial: true) { vegg.sikreProfilflis(bytte == .flis) }
    }

    private func følgNærhet() {
        if !rediger && valgt == nil { vegg.oppsett = nærhet.nær && vegg.profil == "Tor" ? .nær : .borte }
    }

    /// Som hjemskjermen (Tor 27.12.2026): minus øverst til venstre, dra-hjørne nede til høyre, trykk gir meny
    private func redigerLag(_ f: VeggFlis, cb: CGFloat, ch: CGFloat) -> some View {
        Button { meny = f.type } label: { Color.clear.contentShape(.rect) }
            .buttonStyle(.plain)
            .accessibilityLabel(f.type.navn)
            .highPriorityGesture(DragGesture(minimumDistance: 8, coordinateSpace: .global)
                .onChanged { dra = (f.type, $0.translation) }
                .onEnded { v in
                    dra = nil
                    guard !f.full else { return }
                    var ny = f
                    ny.x += Int((v.translation.width / (cb + luft)).rounded())
                    ny.y += Int((v.translation.height / (ch + luft)).rounded())
                    vegg.sett(ny)
                })
            .popover(isPresented: Binding(get: { meny == f.type }, set: { if !$0 { meny = nil } })) { flisMeny(f) }
            .overlay(alignment: .topLeading) {
                Button { vegg.taBort(f.type) } label: {
                    Image(systemName: "minus")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .background(.regularMaterial, in: .circle)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .offset(x: -14, y: -14)
                .accessibilityLabel("Fjern \(f.type.navn)")
            }
            .overlay(alignment: .bottomTrailing) {
                UnevenRoundedRectangle(bottomTrailingRadius: 22)
                    .trim(from: 0, to: 0.25)
                    .stroke(Color.secondary, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .frame(width: 44, height: 44)
                    .padding(6)
                    .contentShape(.rect)
                    .highPriorityGesture(DragGesture(minimumDistance: 4, coordinateSpace: .global)
                        .onChanged { v in
                            let str = nærmeste(f, v.translation, cb: cb, ch: ch)
                            if strekk?.str != str { strekk = (f.type, str) }
                        }
                        .onEnded { v in
                            strekk = nil
                            var ny = f
                            (ny.b, ny.h) = nærmeste(f, v.translation, cb: cb, ch: ch).mål
                            vegg.sett(ny)
                        })
                    .accessibilityHidden(true)
            }
    }

    private func nærmeste(_ f: VeggFlis, _ t: CGSize, cb: CGFloat, ch: CGFloat) -> FlisStr {
        let b = CGFloat(f.b) + t.width / (cb + luft), h = CGFloat(f.h) + t.height / (ch + luft)
        func avstand(_ s: FlisStr) -> CGFloat { abs(CGFloat(s.mål.b) - b) + abs(CGFloat(s.mål.h) - h) }
        return FlisStr.allCases.min { avstand($0) < avstand($1) } ?? .medium
    }

    private func omriss(_ s: FlisStr, cb: CGFloat, ch: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: 28)
            .strokeBorder(Color.accentColor, lineWidth: 3)
            .frame(width: cb * CGFloat(s.mål.b) + luft * CGFloat(s.mål.b - 1), height: ch * CGFloat(s.mål.h) + luft * CGFloat(s.mål.h - 1))
            .allowsHitTesting(false)
    }

    private func flisMeny(_ f: VeggFlis) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            menyRad("Rediger flisen", "info.circle") { valgt = f.type }
            Divider()
            ForEach(FlisStr.allCases) { s in
                menyRad(s.rawValue, s.mål.b == f.b && s.mål.h == f.h ? "checkmark" : nil) {
                    var ny = f; (ny.b, ny.h) = s.mål; vegg.sett(ny)
                }
            }
            Divider()
            menyRad("Fjern flisen", "minus.circle") { vegg.taBort(f.type) }
        }
        .frame(width: 240)
        .padding(.vertical, 6)
        .presentationCompactAdaptation(.popover)
    }

    private func menyRad(_ tekst: String, _ symbol: String?, _ gjør: @escaping () -> Void) -> some View {
        Button { meny = nil; gjør() } label: {
            HStack {
                Text(tekst)
                Spacer()
                if let symbol { Image(systemName: symbol) }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var linje: some View {
        ZStack {
            // Elisabeth har bare ett oppsett: nærhet gjelder Tors e-post og penger
            if vegg.profil == "Tor" {
                Picker("Oppsett", selection: $vegg.oppsett) {
                    ForEach(VeggOppsett.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
            }
            HStack(spacing: 10) {
                Menu {
                    ForEach(FlisType.allCases.filter { t in
                        (vegg.oppsett == .nær || !t.kunNær) && (vegg.profil == "Tor" || !t.kunTor) && (t != .profil || bytte == .flis)
                            && !vegg.fliser.contains { $0.type == t }
                    }) { t in
                        if let plass = vegg.plassFor(t) {
                            Button(t.navn) { vegg.fliser.append(plass) }
                        } else {
                            Button("\(t.navn): ta bort en flis først") {}.disabled(true)
                        }
                    }
                } label: { KnappEtikett(tekst: "Legg til", symbol: "plus") }
                Spacer()
                Button { visInnst = true } label: { Image(systemName: "gearshape") }
                    .accessibilityLabel("Innstillinger")
                Button { rediger = false } label: { KnappEtikett(tekst: "Ferdig", symbol: "checkmark") }
                    .buttonStyle(.borderedProminent)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
    }
}

/// Forbokstaven i en sirkel; fylt med farge for den aktive profilen.
struct ProfilMerke: View {
    let navn: String
    var aktiv: Bool
    var stor = false
    @ScaledMetric(relativeTo: .headline) private var liten: CGFloat = 32
    @ScaledMetric(relativeTo: .largeTitle) private var diger: CGFloat = 72

    var body: some View {
        Text(String(navn.prefix(1)))
            .font(stor ? .largeTitle.weight(.semibold) : .headline)
            .foregroundStyle(aktiv ? Color.white : Color.secondary)
            .frame(width: stor ? diger : liten, height: stor ? diger : liten)
            .background(aktiv ? Color.accentColor : Color.secondary.opacity(0.18), in: .circle)
    }
}

/// Variant A: begge på en flis, den aktive markert.
struct ProfilValg: View {
    var stor: Bool
    @ObservedObject private var vegg = Vegg.shared

    var body: some View {
        HStack(spacing: 8) {
            ForEach(Vegg.profiler, id: \.self) { navn in
                let aktiv = vegg.profil == navn
                Button { vegg.profil = navn } label: {
                    VStack(spacing: 8) {
                        ProfilMerke(navn: navn, aktiv: aktiv, stor: stor)
                        Text(navn).font(stor ? .title2.weight(aktiv ? .bold : .regular) : .headline)
                            .foregroundStyle(aktiv ? Color.primary : Color.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(aktiv ? .isSelected : [])
            }
        }
    }
}

/// Variant B: fast linje over flisene. Kompakt i klokkelinja.
struct ProfilLinje: View {
    var kompakt = false
    @ObservedObject private var vegg = Vegg.shared

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Vegg.profiler, id: \.self) { navn in
                let aktiv = vegg.profil == navn
                Button { vegg.profil = navn } label: {
                    HStack(spacing: 10) {
                        ProfilMerke(navn: navn, aktiv: aktiv)
                        Text(navn).font(kompakt ? .headline : .title3.weight(aktiv ? .semibold : .regular))
                    }
                    .padding(.horizontal, kompakt ? 12 : 0)
                    .frame(maxWidth: kompakt ? nil : .infinity, minHeight: kompakt ? 36 : 48)
                    .background(aktiv ? Color(.secondarySystemGroupedBackground) : .clear, in: .capsule)
                    .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(aktiv ? .isSelected : [])
            }
        }
        .padding(kompakt ? 3 : 5)
        .background(Color.secondary.opacity(0.12), in: .capsule)
    }
}

/// Vuggingen fra hjemskjermen. Bare den ferdige flisa vris; innholdet tegnes ikke på nytt.
/// Gjentas bare mens `på` er sann – en «repeatForever»-animasjon stoppet aldri (feil 27.12.2026).
private struct Vugging: ViewModifier {
    var på: Bool
    var grader: Double

    func body(content: Content) -> some View {
        content.keyframeAnimator(initialValue: 0.0, repeating: på) { flis, vinkel in
            flis.rotationEffect(.degrees(vinkel))
        } keyframes: { _ in
            CubicKeyframe(grader, duration: 0.07)
            CubicKeyframe(-grader, duration: 0.14)
            CubicKeyframe(0, duration: 0.07)
        }
    }
}

private struct FlisInnstillinger: View {
    let type: FlisType
    @ObservedObject private var vegg = Vegg.shared
    @ObservedObject private var kalendere = VeggKalender.shared.lager
    @Environment(\.dismiss) private var dismiss

    private var flis: VeggFlis? { vegg.fliser.first { $0.type == type } }

    private func felt<V>(_ sti: WritableKeyPath<VeggFlis, V?>, _ standard: V) -> Binding<V> {
        Binding(get: { flis?[keyPath: sti] ?? standard },
                set: { ny in
                    guard let i = vegg.fliser.firstIndex(where: { $0.type == type }) else { return }
                    vegg.fliser[i][keyPath: sti] = ny
                })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Størrelse") {
                    Picker("Størrelse", selection: Binding(
                        get: { FlisStr.allCases.first { $0.mål.b == flis?.b && $0.mål.h == flis?.h } ?? .medium },
                        set: { s in if var f = flis { f.b = s.mål.b; f.h = s.mål.h; vegg.sett(f) } })) {
                        ForEach(FlisStr.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                switch type {
                case .kalender, .prikkalender:
                    Section("Kalendere") {
                        ForEach(kalendere.calendars.filter { $0.eier == true }) { k in
                            Toggle(k.name, isOn: Binding(
                                get: { !(flis?.skjulte ?? []).contains(k.id) },
                                set: { på in
                                    var s = Set(flis?.skjulte ?? [])
                                    if på { s.remove(k.id) } else { s.insert(k.id) }
                                    felt(\.skjulte, []).wrappedValue = Array(s)
                                }))
                        }
                    }
                case .gjoremal:
                    Section { Toggle("Bare husarbeid og hjemmeoppgaver", isOn: felt(\.bareHus, false)) }
                case .bilder:
                    BilderValg(album: felt(\.album, ""), sekunder: felt(\.sekunder, 20), tilfeldig: felt(\.tilfeldig, true))
                case .sparemal: SparemalValg(skjulte: felt(\.skjulte, []), visning: felt(\.visning, "prosent"))
                case .formue:
                    Section("Periode") {
                        Picker("Periode", selection: felt(\.maneder, 12)) {
                            ForEach([6, 12, 24], id: \.self) { Text("\($0) måneder").tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                case .budsjett: BudsjettValg(poster: felt(\.poster, VeggBudsjett.standard), visning: felt(\.visning, "igjen"))
                default: EmptyView()
                }
                if type == .sparemal || type == .formue || type == .budsjett {
                    Section("Utseende") {
                        Picker("Utseende", selection: felt(\.stil, "stor")) {
                            Text("Stort").tag("stor")
                            Text("Kompakt").tag("kompakt")
                        }
                        .pickerStyle(.segmented)
                    }
                }
                Section {
                    Button("Ta bort fra veggen", role: .destructive) { dismiss(); vegg.taBort(type) }
                }
            }
            .navigationTitle(type.navn)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
    }
}
