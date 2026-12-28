import Felles
import GjorelisteKjerne
import SwiftUI

// Nytt på veggen (Tor godkjente skissene 27.12.2026): åpninger, fullskjerm, «Legg til», profiler og smarthusflisa.

// MARK: Åpninger

/// Hvordan flisene kommer fram når veggen bytter mellom låst og åpen. Velges i Innstillinger.
enum Apning: String, CaseIterable, Identifiable {
    case vend = "Vend", gli = "Gli opp", bølge = "Bølge", gardin = "Gardin", kortstokk = "Kortstokk", fokus = "Fokus"
    var id: String { rawValue }
    static let nøkkel = "hjem.vegg.apning"
    /// Flisene kommer etter tur: kolonne + rad bestemmer ventetiden
    func venting(_ plass: Int) -> Double {
        let x = plass % 3, y = plass / 3
        return switch self {
        case .vend: Double(x + y) * 0.09
        case .gli: Double(plass) * 0.04
        case .bølge: Double(x + y) * 0.11
        case .gardin: Double(abs(x - 1)) * 0.16
        case .kortstokk: Double(plass) * 0.05
        case .fokus: 0
        }
    }
}

struct ApneFlis: ViewModifier {
    var stil: Apning
    var runde: Int
    var plass: Int
    /// Avstanden til midten av veggen (Kortstokk deler ut derfra)
    var midt: CGSize
    @Environment(\.accessibilityReduceMotion) private var roligere

    func body(content: Content) -> some View {
        if roligere {
            content
        } else {
            content.keyframeAnimator(initialValue: 1.0, trigger: runde) { flis, p in
                let r = 1 - p
                flis
                    .rotation3DEffect(.degrees(stil == .vend ? 90 * r : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.4)
                    .rotationEffect(.degrees(stil == .kortstokk ? Double(plass % 5 - 2) * 6 * r : 0))
                    .scaleEffect(stil == .bølge ? 1 - 0.7 * r : (stil == .fokus ? 1 + 0.12 * r : 1))
                    .offset(x: stil == .kortstokk ? midt.width * r : 0,
                            y: stil == .gli ? 260 * r : (stil == .kortstokk ? midt.height * r : 0))
                    .blur(radius: stil == .fokus ? max(0, 14 * r) : 0)
                    .mask { Rectangle().scaleEffect(x: stil == .gardin ? max(0.001, p) : 1.2, y: 1.2) }
                    .opacity(stil == .gli || stil == .bølge || stil == .fokus ? max(0, min(1, p)) : 1)
            } keyframes: { _ in
                MoveKeyframe(0.0)
                LinearKeyframe(0.0, duration: max(0.01, stil.venting(plass)))
                SpringKeyframe(1.0, duration: 0.6, spring: .smooth)
            }
        }
    }
}

struct ApningValg: View {
    @AppStorage(Apning.nøkkel) private var åpning = Apning.vend.rawValue
    var body: some View {
        Section {
            Picker("Åpning", selection: $åpning) {
                ForEach(Apning.allCases) { Text($0.rawValue).tag($0.rawValue) }
            }
        } header: {
            Text("Animasjon")
        } footer: {
            Text("Spilles når veggen låses opp og låses.")
        }
    }
}

// MARK: Legg til (som widgetgalleriet: først app, så størrelse)

private struct FlisApp: Identifiable {
    let navn, symbol: String
    let farge: Color
    let typer: [FlisType]
    var id: String { navn }

    static let alle = [
        FlisApp(navn: "Gjøreliste", symbol: "checklist", farge: .green, typer: [.gjoremal, .husarbeid]),
        FlisApp(navn: "Almanakk", symbol: "calendar", farge: .red, typer: [.kalender]),
        FlisApp(navn: "Kalender", symbol: "calendar.circle", farge: .red, typer: [.prikkalender]),
        FlisApp(navn: "Jobb", symbol: "tram.fill", farge: .indigo, typer: [.jobb]),
        FlisApp(navn: "Brev", symbol: "envelope.fill", farge: .blue, typer: [.brev]),
        FlisApp(navn: "Hjemmet", symbol: "house.fill", farge: .orange, typer: [.smarthus, .handle, .beskjed]),
        FlisApp(navn: "Huskeliste", symbol: "pin.fill", farge: .teal, typer: [.huske]),
        FlisApp(navn: "Spotify", symbol: "music.note", farge: .pink, typer: [.spotify]),
        FlisApp(navn: "Vær", symbol: "cloud.sun.fill", farge: .cyan, typer: [.vaer]),
        FlisApp(navn: "Klokke", symbol: "clock.fill", farge: .gray, typer: [.klokke]),
        FlisApp(navn: "Bilder", symbol: "photo.fill", farge: .pink, typer: [.bilder]),
        FlisApp(navn: "Smartflis", symbol: "sparkles.rectangle.stack", farge: .indigo, typer: [.smart]),
        FlisApp(navn: "Penger", symbol: "creditcard.fill", farge: .purple, typer: [.sparemal, .formue, .budsjett]),
    ]

    @MainActor func ledige(_ vegg: Vegg) -> [FlisType] {
        typer.filter { t in
            (vegg.oppsett == .nær || !t.kunNær) && (vegg.profil == "Tor" || !t.kunTor) && !vegg.fliser.contains { $0.type == t }
        }
    }
}

struct LeggTilArk<Innhold: View>: View {
    var innhold: (VeggFlis) -> Innhold
    @ObservedObject private var vegg = Vegg.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(FlisApp.alle.filter { !$0.typer.allSatisfy { ($0.kunNær && vegg.oppsett != .nær) || ($0.kunTor && vegg.profil != "Tor") } }) { app in
                    let ledige = app.ledige(vegg)
                    NavigationLink {
                        FlisStorrelser(app: app, typer: ledige, innhold: innhold) { dismiss() }
                    } label: {
                        Label {
                            HStack {
                                Text(app.navn)
                                if ledige.isEmpty { Spacer(); Text("På veggen").foregroundStyle(.secondary) }
                            }
                        } icon: {
                            Image(systemName: app.symbol).foregroundStyle(app.farge)
                        }
                    }
                    .disabled(ledige.isEmpty)
                }
            }
            .navigationTitle("Legg til flis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } } }
        }
    }
}

private struct FlisStorrelser<Innhold: View>: View {
    let app: FlisApp
    let typer: [FlisType]
    var innhold: (VeggFlis) -> Innhold
    /// Settes av React Native-veggen, som har sitt eget oppsett. nil = rett på den vanlige veggen.
    var velg: ((VeggFlis) -> Void)?
    var ferdig: () -> Void
    @ObservedObject private var vegg = Vegg.shared
    @State private var valgt = 0
    private let cb: CGFloat = 240, ch: CGFloat = 165

    private var valg: [VeggFlis] {
        typer.flatMap { t in
            [FlisStr.medium, .liten, .lang, .bred, .stor].map { VeggFlis(type: t, x: 0, y: 0, b: $0.mål.b, h: $0.mål.h) }
        }
    }

    var body: some View {
        let alle = valg
        VStack(spacing: 12) {
            if alle.indices.contains(valgt) {
                let f = alle[valgt]
                Text("\(f.type.navn) · \(FlisStr.allCases.first { $0.mål.b == f.b && $0.mål.h == f.h }?.rawValue ?? "")")
                    .font(.headline)
            }
            TabView(selection: $valgt) {
                ForEach(Array(alle.enumerated()), id: \.offset) { i, f in
                    GeometryReader { g in
                        let b = cb * CGFloat(f.b), h = ch * CGFloat(f.h)
                        let skala = min(1, g.size.width / b, (g.size.height - 50) / h)
                        // Bare den synlige og naboene tegnes
                        if abs(i - valgt) <= 1 {
                            innhold(f)
                                .frame(width: b, height: h, alignment: .top)
                                .clipShape(.rect(cornerRadius: 28))
                                .scaleEffect(skala)
                                .allowsHitTesting(false)
                                .position(x: g.size.width / 2, y: (g.size.height - 40) / 2)
                        }
                    }
                    .tag(i)
                }
            }
            .tabViewStyle(.page)
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            Button {
                guard alle.indices.contains(valgt) else { return }
                var f = alle[valgt]
                if let velg { velg(f); ferdig(); return }
                let andre = vegg.fliser.filter { !$0.full }
                // Ledig plass hvis det finnes; ellers flyttes de som ligger i veien (kan angres)
                f = vegg.ledig(f, andre) ?? f
                vegg.sett(f)
                if !vegg.fliser.contains(where: { $0.type == f.type }) { vegg.fliser.append(f) }
                ferdig()
            } label: { KnappEtikett(tekst: "Legg til flis", symbol: "plus") }
                .buttonStyle(.borderedProminent)
        }
        .padding()
        .navigationTitle(app.navn)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Den samme størrelsessiden, åpnet rett på én flis fra «Legg til» i React Native-veggen (Tor 28.12.2026)
struct FlisStorrelseArk: View {
    let type: FlisType
    var velg: (VeggFlis) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FlisStorrelser(app: FlisApp.alle.first { $0.typer.contains(type) } ?? FlisApp(navn: type.navn, symbol: "square.grid.2x2", farge: .gray, typer: [type]),
                           typer: [type], innhold: { VeggInnholdAlene(flis: $0) }, velg: velg) { dismiss() }
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Avbryt") { dismiss() } } }
        }
    }
}

// MARK: Profilene

/// Ikon, farge og navn på profilknappen. Nøkkelen («Tor», «Elisabeth») står fast; bare utseendet endres.
struct ProfilUtseende {
    struct Farge: Identifiable { let id: String; let bunn: Color; let tekst: Color }
    static let farger = [
        Farge(id: "bla", bunn: .blue, tekst: .white),
        // Elisabeths søte goth: nesten svart med rosa (samme som i appene hennes)
        Farge(id: "sotgoth", bunn: Color(red: 0.11, green: 0.07, blue: 0.14), tekst: Color(red: 1, green: 0.66, blue: 0.85)),
        Farge(id: "lilla", bunn: Color(red: 0.43, green: 0.29, blue: 0.82), tekst: .white),
        Farge(id: "rosa", bunn: Color(red: 0.76, green: 0.25, blue: 0.54), tekst: .white),
        Farge(id: "gronn", bunn: Color(red: 0.06, green: 0.48, blue: 0.33), tekst: .white),
        Farge(id: "oransje", bunn: Color(red: 0.91, green: 0.45, blue: 0.05), tekst: .white),
        Farge(id: "turkis", bunn: Color(red: 0.05, green: 0.54, blue: 0.58), tekst: .white),
        Farge(id: "gra", bunn: Color(white: 0.33), tekst: .white),
    ]
    static let ikoner = ["tram.fill", "moon.stars.fill", "heart.fill", "sparkles", "cat.fill", "bolt.heart.fill", "flame.fill",
                         "leaf.fill", "music.note", "figure.run", "star.fill", "person.fill", "gamecontroller.fill", "book.fill"]

    static func ikon(_ p: String) -> String { UserDefaults.standard.string(forKey: "profil.\(p).ikon") ?? (p == "Tor" ? "tram.fill" : "moon.stars.fill") }
    static func farge(_ p: String) -> Farge {
        let id = UserDefaults.standard.string(forKey: "profil.\(p).farge") ?? (p == "Tor" ? "bla" : "sotgoth")
        return farger.first { $0.id == id } ?? farger[0]
    }
    static func navn(_ p: String) -> String {
        let n = UserDefaults.standard.string(forKey: "profil.\(p).navn")?.trimmingCharacters(in: .whitespaces) ?? ""
        return n.isEmpty ? p : n
    }
}

/// Begge profilene i toppmenyen deler plassen som er til overs, hver med egen tegning, farge og ikon (Tor 28.12.2026). I redigering rister de og åpner Profil.
struct ProfilVelger: View {
    var kort = false
    @ObservedObject private var vegg = Vegg.shared
    /// Navn, ikon og farge kan være endret på den andre skjermen
    @ObservedObject private var synk = VeggSynk.shared
    @State private var endre: Valgt?
    /// Tegner knappene på nytt etter at profilsiden er lukket
    @State private var runde = 0
    @Environment(\.accessibilityReduceMotion) private var roligere
    private struct Valgt: Identifiable { let id: String }

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Vegg.profiler, id: \.self) { p in
                let aktiv = vegg.profil == p, f = ProfilUtseende.farge(p)
                Button { if vegg.rediger { endre = Valgt(id: p) } else { vegg.profil = p } } label: {
                    HStack(spacing: 8) {
                        Image(systemName: ProfilUtseende.ikon(p))
                        if !kort { Text(ProfilUtseende.navn(p)).fixedSize() }
                        if vegg.rediger { Image(systemName: "pencil").font(.headline) }
                    }
                    .font(.title2.weight(.bold))
                    .foregroundStyle(f.tekst)
                    .shadow(color: f.bunn, radius: 3)
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 56)
                    .background { ProfilTegning(profil: p, farge: f) }
                    .clipShape(.rect(cornerRadius: 20))
                    .overlay { if aktiv { RoundedRectangle(cornerRadius: 20).strokeBorder(.white, lineWidth: 3) } }
                    .saturation(aktiv || vegg.rediger ? 1 : 0.6)
                    .opacity(aktiv || vegg.rediger ? 1 : 0.5)
                    .contentShape(.rect(cornerRadius: 20))
                }
                .buttonStyle(.plain)
                .modifier(Vugging(på: vegg.rediger && !roligere, grader: 0.5))
                .accessibilityLabel(vegg.rediger ? "Rediger profilen \(ProfilUtseende.navn(p))" : ProfilUtseende.navn(p))
                .accessibilityAddTraits(aktiv ? .isSelected : [])
            }
        }
        .id(runde)
        .sheet(item: $endre, onDismiss: { runde += 1 }) { ProfilSide(profil: $0.id) }
    }
}

struct ProfilSide: View {
    let profil: String
    @AppStorage private var navn: String
    @AppStorage private var ikon: String
    @AppStorage private var farge: String
    @Environment(\.dismiss) private var dismiss

    init(profil: String) {
        self.profil = profil
        _navn = AppStorage(wrappedValue: profil, "profil.\(profil).navn")
        _ikon = AppStorage(wrappedValue: ProfilUtseende.ikon(profil), "profil.\(profil).ikon")
        _farge = AppStorage(wrappedValue: ProfilUtseende.farge(profil).id, "profil.\(profil).farge")
    }

    var body: some View {
        let f = ProfilUtseende.farger.first { $0.id == farge } ?? ProfilUtseende.farger[0]
        NavigationStack {
            Form {
                Section {
                    Label(navn.isEmpty ? profil : navn, systemImage: ikon)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(f.tekst)
                        .padding(.horizontal, 20).padding(.vertical, 10)
                        .background(f.bunn, in: .capsule)
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
                Section("Navn") { TextField(profil, text: $navn) }
                Section("Ikon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 10) {
                        ForEach(ProfilUtseende.ikoner, id: \.self) { s in
                            Button { ikon = s } label: {
                                Image(systemName: s).font(.title2).frame(width: 44, height: 44)
                                    .overlay { if s == ikon { Circle().strokeBorder(Color.accentColor, lineWidth: 3) } }
                                    .contentShape(.circle)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(s == ikon ? .isSelected : [])
                        }
                    }
                }
                Section("Farge") {
                    HStack {
                        ForEach(ProfilUtseende.farger) { x in
                            Button { farge = x.id } label: {
                                Circle().fill(x.bunn).frame(width: 34, height: 34)
                                    .overlay { if x.id == "sotgoth" { Image(systemName: "heart.fill").foregroundStyle(x.tekst) } }
                                    .overlay { if x.id == farge { Circle().strokeBorder(Color.primary, lineWidth: 3) } }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(x.id == "sotgoth" ? "Søt goth" : x.id)
                        }
                    }
                }
            }
            .navigationTitle("Profil")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Ferdig") { dismiss() } } }
        }
    }
}

// MARK: Hjemmet (smarthus)

/// Knapper for lys, støvsuger, bil og musikk. Samme kall som siden «Huset»; rekkefølgen velges i innstillingene.
struct SmarthusFlisInnhold: View {
    let flis: VeggFlis
    static let standard = ["lys", "stovsuger", "bil", "musikk"]
    static func navn(_ id: String) -> String { ["lys": "Lys", "stovsuger": "Støvsuger", "bil": "Bilen", "musikk": "Musikk"][id] ?? id }
    @ObservedObject private var data = MacData.shared
    @Environment(\.flisBlekk) private var blekk

    private struct Knapp: Identifiable {
        let id, navn, symbol: String
        var på = false
        let gjør: () async -> Void
    }

    private var knapper: [Knapp] {
        (flis.poster ?? Self.standard).flatMap { del -> [Knapp] in
            switch del {
            case "lys":
                return data.lys.map { x in
                    Knapp(id: x.id, navn: x.navn, symbol: x.state == "on" ? "lightbulb.fill" : "lightbulb", på: x.state == "on") { await data.veksleLys(x) }
                } + (data.lys.contains { $0.state == "on" } ? [Knapp(id: "alle", navn: "Alle av", symbol: "lightbulb.slash") { await data.alleLysAv() }] : [])
            case "stovsuger":
                guard let v = data.stovsuger else { return [] }
                let aktiv = ["cleaning", "returning"].contains(v.state)
                return [Knapp(id: v.id, navn: aktiv ? "Send hjem" : "Støvsug", symbol: "fan.fill", på: aktiv) {
                    await data.haKall("vacuum", aktiv ? "return_to_base" : "start", ["entity_id": v.id])
                }]
            case "bil":
                guard let t = data.tesla, !t.utilgjengelig else { return [] }
                let på = t.state != "off"
                return [Knapp(id: t.id, navn: på ? "Stopp varmen" : "Forvarm bilen", symbol: "car.fill", på: på) {
                    await data.haKall("climate", på ? "turn_off" : "turn_on", ["entity_id": t.id], oppdaterEtter: 3)
                }]
            case "musikk":
                guard let m = data.musikk else { return [] }
                let spiller = m.state == "playing"
                return [Knapp(id: m.id, navn: spiller ? "Pause" : "Spill musikk", symbol: spiller ? "pause.fill" : "play.fill", på: spiller) {
                    await data.haKall("media_player", "media_play_pause", ["entity_id": m.id])
                }]
            default: return []
            }
        }
    }

    var body: some View {
        Group {
            switch data.ha {
            case .klar:
                SomFårPlass(antall: (knapper.count + 1) / 2) { rader in
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: flis.b > 1 ? 4 : 2), spacing: 8) {
                        ForEach(knapper.prefix(rader * (flis.b > 1 ? 4 : 2))) { k in
                            Button { Task { await k.gjør() } } label: {
                                VStack(spacing: 4) {
                                    Image(systemName: k.symbol).font(.title2)
                                    Text(k.navn).font(.caption.weight(.semibold)).multilineTextAlignment(.center)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(k.på ? Color.black : blekk)
                                .frame(maxWidth: .infinity, minHeight: 64)
                                .background(k.på ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(blekk.opacity(0.14)), in: .rect(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            case .ikkeOppsatt: Text("Home Assistant er ikke koblet til.")
            case .feil(let f):
                Text(f)
                Button("Prøv igjen", systemImage: "arrow.clockwise") { Task { await data.lastHA() } }.buttonStyle(.bordered).tint(blekk)
            case .henter: ProgressView()
            }
        }
        .task {
            while !Task.isCancelled {
                await data.lastInnstillinger(); await data.lastHA()
                try? await Task.sleep(for: .seconds(30))
            }
        }
    }
}

struct SmarthusRekkefolge: View {
    @Binding var poster: [String]

    var body: some View {
        Section("Rekkefølge") {
            ForEach(Array(poster.enumerated()), id: \.element) { i, id in
                HStack {
                    Text(SmarthusFlisInnhold.navn(id))
                    Spacer()
                    Button { poster.swapAt(i, i - 1) } label: { Image(systemName: "chevron.up").frame(width: 44, height: 36) }
                        .disabled(i == 0)
                        .accessibilityLabel("Flytt \(SmarthusFlisInnhold.navn(id)) opp")
                    Button { poster.swapAt(i, i + 1) } label: { Image(systemName: "chevron.down").frame(width: 44, height: 36) }
                        .disabled(i == poster.count - 1)
                        .accessibilityLabel("Flytt \(SmarthusFlisInnhold.navn(id)) ned")
                }
                .buttonStyle(.borderless)
            }
        }
    }
}
