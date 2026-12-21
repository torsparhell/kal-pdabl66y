import Foundation
import SwiftUI

/// KI-sjekken av kontoene (Tor 11.12.2026: «Tror du vi spiser avispapir?» – Klassekampen ble foreslått på 7710).
/// Claude leser bilaget og historikken for alle åpne banklinjer på serveren (edge `regnskap-kikonto`) og lagrer
/// konto + beskrivelse i `regnskap_ki_konto`. Appen henter alt i ett kall og bruker forslaget før det den har lært.
@MainActor
final class KIKonto: ObservableObject {
    static let delt = KIKonto()

    struct Forslag: Codable, Hashable {
        let linje_id: Int
        let konto: String
        let beskrivelse: String?
        let hvorfor: String?
        let sikker: Bool?
    }
    struct Status: Codable { let sist: Double?; let jobber: Bool?; let feil: String?; let oppsummering: String?; let billig: Double?; let dyr: Double?
        let live_sist: Double?; let live_venter: Int?
        // Kortet (Tor 21.12.2026): den grundige KI-sjekken og det som venter på den
        let grundig_sist: Double?; let grundig_oppsummering: String?; let grundig_detaljer: [Detalj]?
        let grundig_jobber: Bool?; let grundig_auto: Double?; let venter: [Vent]?; let leser: Int? }
    struct Detalj: Codable, Hashable { let navn: String?; let utfall: String? }
    struct Vent: Codable, Hashable { let navn: String?; let hvorfor: String? }

    @Published private(set) var forslag: [Int: Forslag] = [:]
    @Published private(set) var sist: Date?
    /// Hva hele KI-sjekken fant sist, f.eks. «Ingenting nytt» (Tor 13.12.2026: vil alltid se det på Forsiden)
    @Published private(set) var oppsummering: String?
    /// Tor 13.12.2026: «nedtelling for når sist billige sjekk gikk og når den dyre gikk»
    @Published private(set) var billig: Date?
    @Published private(set) var dyr: Date?
    /// Regnskap live (Tor 18.12.2026): når nye bilag og banklinjer sist ble vurdert, og hvor mange som venter
    @Published private(set) var liveSist: Date?
    @Published private(set) var liveVenter = 0
    /// Den grundige KI-sjekken (Tor 21.12.2026: «gjør det tydelig at dette er en grundig KI-sjekk så jeg har tillit til den»)
    @Published private(set) var grundigSist: Date?
    @Published private(set) var grundigOppsummering: String?
    @Published private(set) var grundigDetaljer: [Detalj] = []
    @Published private(set) var grundigAuto: Date?
    @Published private(set) var venter: [Vent] = []
    /// Bilag serveren leser nå (Haiku) eller live vurderer
    @Published private(set) var leser = 0
    @Published private(set) var jobber = false
    /// Feilen fra siste kjøring – lagres i app_feil når den kommer, så Claude finner den (gjennomgang 21.12.2026)
    @Published private(set) var feil: String? {
        didSet { if let feil, feil != oldValue { API.loggFeil("KI-sjekken (regnskap-kikonto) feilet: \(feil)", sted: "regnskap-ki-sjekk") } }
    }
    /// «Kjør nå» trykket på denne telefonen og ikke ferdig ennå
    private var kjorerHer = false

    private let fil = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("ki-konto-v1.json")

    private init() {
        if let d = try? Data(contentsOf: fil), let f = try? JSONDecoder().decode([Int: Forslag].self, from: d) { forslag = f }
    }

    /// Forslaget for en banklinje – bare når kontoen finnes i kontoplanen
    func forslag(for linje: Banklinje, store: Store) -> Forslag? {
        guard let f = forslag[linje.id], store.konto(f.konto) != nil else { return nil }
        return f
    }

    func hent() async {
        if let d = try? await API.rpc("regnskap_ki_konto_alle"),
           let liste = try? JSONDecoder().decode([Forslag].self, from: d) {
            forslag = Dictionary(liste.map { ($0.linje_id, $0) }, uniquingKeysWith: { a, _ in a })
            if let ut = try? JSONEncoder().encode(forslag) { try? ut.write(to: fil, options: .atomic) }
        }
        await hentStatus()
    }

    func hentStatus() async {
        guard let d = try? await API.rpc("regnskap_ki_status"),
              let s = try? JSONDecoder().decode(Status.self, from: d) else { return }
        sist = s.sist.map { Date(timeIntervalSince1970: $0) }
        oppsummering = s.oppsummering
        billig = s.billig.map { Date(timeIntervalSince1970: $0) }
        dyr = s.dyr.map { Date(timeIntervalSince1970: $0) }
        liveSist = s.live_sist.map { Date(timeIntervalSince1970: $0) }
        liveVenter = s.live_venter ?? 0
        grundigSist = s.grundig_sist.map { Date(timeIntervalSince1970: $0) }
        grundigOppsummering = s.grundig_oppsummering
        grundigDetaljer = s.grundig_detaljer ?? []
        grundigAuto = s.grundig_auto.map { Date(timeIntervalSince1970: $0) }
        venter = s.venter ?? []
        leser = s.leser ?? 0
        // Serveren er fasit: står den ferdig, er raden ferdig – før ble «går» stående for alltid når appen
        // hadde sett en kjøring Claude startet (Tor 11.12.2026: «Har ikke KI-sjekken holdt på i en time nå?»)
        jobber = kjorerHer || (s.grundig_jobber ?? false)
    }

    /// «Sjekk nå» (Tor 21.12.2026): starter den grundige KI-sjekken på serveren med en gang. Kontoforslagene lages
    /// av seg selv hver time (regnskap-kontoforslag-live), så knappen trengs bare for den grundige sjekken.
    func kjor() async {
        guard !jobber else { return }
        jobber = true
        kjorerHer = true
        feil = nil
        do {
            _ = try await API.rpc("regnskap_grundig_start", ["p_tor": true])
        } catch {
            feil = norskFeil(error)
        }
        kjorerHer = false
        await hentStatus()
    }

    private func serverStatus() async -> Status? {
        guard let d = try? await API.rpc("regnskap_ki_status") else { return nil }
        return try? JSONDecoder().decode(Status.self, from: d)
    }
}

/// Statuskortet øverst i Superføring (Tor 21.12.2026, valgte skissen): ett kort, én beskjed.
/// A «Alt sjekket» (ingen knapp) · B «N bilag til grundig KI-sjekk» + «Sjekk nå» · C «Leser N nye bilag».
/// Tor: «jeg blir stresset av at om den står der så kan jeg ikke gjøre regnskapet om jeg ikke trykker på den først» –
/// knappen finnes bare når noe faktisk venter, og raden sier hva. Trykk på raden: hva den grundige sjekken så på og fant.
struct KIStatusKort: View {
    @ObservedObject private var ki = KIKonto.delt
    /// Filer telefonen selv leser nå (nye bilag i Fiken-innboksen og bilder i e-posten)
    var nyeHer: Int = 0

    var body: some View {
        // Raden åpner siden bak kortet; «Sjekk nå» er en egen knapp som ikke åpner siden (lenken ligger i bakgrunnen)
        HStack(spacing: 12) {
                ikon.frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tittel).font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                    TimelineView(.periodic(from: .now, by: 60)) { _ in
                        Text(undertekst).font(.footnote)
                            .foregroundStyle(ki.feil == nil ? Color.secondary : Color.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 4)
                if tilstand == .venter {
                    Button("Sjekk nå") { Task { await ki.kjor() } }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderedProminent).tint(.indigo).controlSize(.small)
                }
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
            .background(NavigationLink(value: SuperforingSide.grundig) { EmptyView() }.opacity(0))
        .task { await ki.hentStatus() }
        // Mens noe leses eller sjekkes: spør serveren hvert 10. sekund
        .task(id: tilstand) {
            guard tilstand == .sjekker || tilstand == .leser else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                await ki.hentStatus()
            }
        }
    }

    enum Tilstand { case sjekker, leser, venter, ferdig }

    private var tilstand: Tilstand {
        if ki.jobber { return .sjekker }
        if ki.leser + nyeHer > 0 { return .leser }
        if !ki.venter.isEmpty { return .venter }
        return .ferdig
    }

    @ViewBuilder private var ikon: some View {
        switch tilstand {
        case .sjekker: KIRing()
        case .leser: ProgressView().controlSize(.small)
        case .venter:
            Image(systemName: "sparkles").font(.title3).foregroundStyle(.indigo).accessibilityHidden(true)
        case .ferdig:
            Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.green).accessibilityHidden(true)
        }
    }

    private var tittel: String {
        switch tilstand {
        case .sjekker: return "Grundig KI-sjekk går"
        case .leser:
            let n = ki.leser + nyeHer
            return n == 1 ? "Leser 1 nytt bilag" : "Leser \(n) nye bilag"
        case .venter:
            let n = ki.venter.count
            return n == 1 ? "1 bilag til grundig KI-sjekk" : "\(n) bilag til grundig KI-sjekk"
        case .ferdig: return "Alt sjekket"
        }
    }

    private var undertekst: String {
        if let f = ki.feil { return "Fikk ikke startet sjekken: \(f)" }
        switch tilstand {
        case .sjekker, .leser: return "Du kan føre som vanlig imens"
        case .venter:
            if let t = ki.grundigAuto, t > Date() { return "Starter av seg selv ca. \(KISjekkTid.klokke(t))" }
            return "Starter av seg selv om litt"
        case .ferdig:
            guard let s = ki.grundigSist else { return "Grundig KI-sjekk ikke kjørt ennå" }
            let fant = (ki.grundigOppsummering ?? "").isEmpty ? "" : " · \(ki.grundigOppsummering!)"
            return "Grundig KI-sjekk \(KISjekkTid.klokke(s))\(fant)"
        }
    }
}

/// Siden bak kortet: hva som venter, og hva den grundige KI-sjekken så på sist og hva den gjorde
struct GrundigKISjekkView: View {
    @ObservedObject private var ki = KIKonto.delt

    var body: some View {
        List {
            if !ki.venter.isEmpty {
                Section {
                    ForEach(KISjekkTid.medId(ki.venter), id: \.id) { rad in
                        let v = rad.v
                        VStack(alignment: .leading, spacing: 2) {
                            Text(v.navn ?? "Bilag").fixedSize(horizontal: false, vertical: true)
                            Text(v.hvorfor ?? "").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("Venter på grundig KI-sjekk")
                } footer: {
                    Text("Live-sjekken fant ingen sikker kobling. Den grundige KI-sjekken leser bilaget, e-posten og det som er ført, og starter av seg selv en halvtime etter.")
                }
            }
            Section {
                if ki.grundigDetaljer.isEmpty {
                    Text(ki.grundigSist == nil ? "Ikke kjørt ennå" : (ki.grundigOppsummering ?? "Fant ingen feil"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(KISjekkTid.medId(ki.grundigDetaljer), id: \.id) { rad in
                        let d = rad.v
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d.navn ?? "Bilag").fixedSize(horizontal: false, vertical: true)
                            Text(d.utfall ?? "").font(.footnote)
                                .foregroundStyle((d.utfall ?? "").hasPrefix("Trenger deg") ? Color.orange : Color.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } header: {
                Text(ki.grundigSist.map { "Siste grundige KI-sjekk \(KISjekkTid.klokke($0))" } ?? "Siste grundige KI-sjekk")
            } footer: {
                Text("Ingenting føres i regnskapet uten at du trykker. Sjekken kobler bilag og sier fra om det som mangler.")
            }
        }
        .navigationTitle("Grundig KI-sjekk")
        .tittelInline()
        .refreshable { await ki.hentStatus() }
        .task { await ki.hentStatus() }
        .toolbar {
            if !ki.venter.isEmpty && !ki.jobber {
                ToolbarItem(placement: .soyleTopp) {
                    Button { Task { await ki.kjor() } } label: { Label("Sjekk nå", systemImage: "sparkles") }
                }
            }
        }
    }
}

/// Klokkeslett for kortet: «19:12» i dag, ellers «20.12 19:12»
enum KISjekkTid {
    // To faste formatere – før ble en ny laget for hvert kall, også hvert minutt i kortet (feiljakt 2026-12-22-fe-regnskap-11)
    private static func formaterer(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO"); f.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .current
        f.dateFormat = format
        return f
    }
    private static let iDag = formaterer("HH:mm")
    private static let annenDag = formaterer("d.M HH:mm")

    static func klokke(_ d: Date) -> String {
        (Calendar.current.isDateInToday(d) ? iDag : annenDag).string(from: d)
    }

    /// Fast id per rad ut fra innholdet (like rader får et løpenummer), så lista ikke bytter om på radene når den hentes på nytt
    static func medId<T: Hashable>(_ rader: [T]) -> [(id: String, v: T)] {
        var sett: [T: Int] = [:]
        return rader.map { r in
            let n = sett[r, default: 0]
            sett[r] = n + 1
            return (id: "\(r.hashValue)-\(n)", v: r)
        }
    }
}

/// Rolig, roterende ring mens KI-sjekken går (gjennomgang 21.12.2026). Står stille med «Reduser bevegelse».
private struct KIRing: View {
    @Environment(\.accessibilityReduceMotion) private var redusert
    @State private var vinkel = 0.0

    var body: some View {
        Circle()
            .trim(from: 0, to: 0.7)
            .stroke(Color.indigo, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            .frame(width: 14, height: 14)
            .rotationEffect(.degrees(vinkel))
            .onAppear {
                guard !redusert else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { vinkel = 360 }
            }
            .accessibilityLabel("KI-sjekken går")
    }
}
