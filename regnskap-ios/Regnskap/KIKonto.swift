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
        let live_sist: Double?; let live_venter: Int? }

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
        // Serveren er fasit: står den ferdig, er raden ferdig – før ble «går» stående for alltid når appen
        // hadde sett en kjøring Claude startet (Tor 11.12.2026: «Har ikke KI-sjekken holdt på i en time nå?»)
        jobber = kjorerHer || (s.jobber ?? false)
    }

    /// «Kjør nå»: hele sjekken på serveren, så nye forslag
    func kjor() async {
        guard !jobber else { return }
        jobber = true
        kjorerHer = true
        defer { kjorerHer = false }
        feil = nil
        defer { jobber = false }
        let start = Date()
        do {
            let d = try await API.kikonto()
            if let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let f = j["feil"] as? String { feil = f }
        } catch {
            // Tor 11.12.2026: «KI-sjekken feilet» selv om sjekken gikk fint på serveren (200, 30 s) – telefonen mistet
            // svaret (appen i bakgrunnen, nettet). Serveren er fasit: vent til den er ferdig og les utfallet der.
            // Tor 11.12.2026: mistet kontakt er ikke «feilet» – vis ventehjulet til serveren har svart
            var utfall: String? = norskFeil(error)
            for _ in 0..<36 {
                guard let s = await serverStatus() else { try? await Task.sleep(for: .seconds(5)); continue }
                if s.jobber == true { try? await Task.sleep(for: .seconds(5)); continue }
                if let t = s.sist, Date(timeIntervalSince1970: t) >= start.addingTimeInterval(-5) { utfall = nil }
                else if let f = s.feil { utfall = f }
                break
            }
            feil = utfall
        }
        jobber = false
        await hent()
    }

    private func serverStatus() async -> Status? {
        guard let d = try? await API.rpc("regnskap_ki_status") else { return nil }
        return try? JSONDecoder().decode(Status.self, from: d)
    }
}

/// Raden på forsiden av Superføring (skisse B, Tor 11.12.2026): når KI-sjekken sist gikk + «Kjør nå». Alltid på samme plass.
struct KISjekkRad: View {
    @ObservedObject private var ki = KIKonto.delt
    /// Kort ✓ som toner ut når sjekken er ferdig (gjennomgang 21.12.2026: presist, ikke lekent – ingen belønning)
    @State private var visFerdig = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.footnote).foregroundStyle(.indigo).accessibilityHidden(true)
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                // Oransje, ikke rødt: rødt er bare for det Tor selv har avvist
                Text(tekst).font(.footnote).foregroundStyle(ki.feil == nil ? Color.secondary : Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if ki.jobber {
                KIRing()
            } else if visFerdig {
                Image(systemName: "checkmark.circle")
                    .font(.footnote.weight(.semibold)).foregroundStyle(.green)
                    .transition(.opacity)
                    .accessibilityLabel("KI-sjekken er ferdig")
            } else {
                // Etter en feil er knappen «Prøv igjen» – den kjører sjekken på nytt (trygt: den bare leser og foreslår)
                Button(ki.feil == nil ? "Kjør nå" : "Prøv igjen") { Task { await ki.kjor() } }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderedProminent).tint(.indigo).controlSize(.small)
            }
        }
        .onChange(of: ki.jobber) { forrige, ny in
            guard forrige, !ny, ki.feil == nil else { return }
            withAnimation(.easeIn(duration: 0.2)) { visFerdig = true }
            Task {
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(.easeOut(duration: 0.5)) { visFerdig = false }
            }
        }
        .task { await ki.hentStatus() }
        // Mens den går: spør serveren hvert 10. sekund, og hent forslagene når den er ferdig
        .task(id: ki.jobber) {
            guard ki.jobber else { return }
            while ki.jobber && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                await ki.hentStatus()
            }
            if !Task.isCancelled { await ki.hent() }
        }
    }

    /// To linjer (Tor 13.12.2026): den billige sjekken (hver planlagte kjøring – ser om noe er nytt) med det den fant,
    /// og den dyre, hele KI-sjekken (bare når noe var nytt) + når neste kjøring er
    private var tekst: String {
        if ki.jobber { return "KI-sjekken går" }
        if let f = ki.feil { return "KI-sjekken feilet: \(f)" }
        let forste: String
        if let l = ki.liveSist {
            // Regnskap live (Tor 18.12.2026, skissen): nye bilag vurderes med en gang; KI-sjekken er ukentlig reserve
            forste = "Sist vurdert \(Self.klokke(l)) · \(ki.liveVenter) venter på Claude"
        } else if let b = ki.billig {
            forste = "Sjekk \(Self.siden(b))" + ((ki.oppsummering ?? "").isEmpty ? "" : ": \(ki.oppsummering!)")
        } else if let s = ki.sist {
            forste = "KI-sjekk \(Self.siden(s))"
        } else {
            forste = "KI-sjekk ikke kjørt"
        }
        let andre = "Ukessjekk " + (ki.dyr.map { Self.siden($0) } ?? "ikke kjørt ennå") + " · neste \(Self.neste())"
        return forste + "\n" + andre
    }

    static func siden(_ d: Date, na: Date = Date()) -> String {
        let min = Int(na.timeIntervalSince(d) / 60)
        if min < 1 { return "akkurat nå" }
        if min < 60 { return "for \(min) min siden" }
        let t = min / 60
        if t < 24 { return "for \(t) t siden" }
        return "for \(t / 24) d siden"
    }

    /// Klokkeslett i dag, ellers dag og klokkeslett
    static func klokke(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO"); f.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .current
        f.dateFormat = Calendar.current.isDateInToday(d) ? "HH:mm" : "d.M HH:mm"
        return f.string(from: d)
    }

    /// Den planlagte KI-sjekken går fredag kl. 20:41 (ukentlig reserve fra 18.12.2026; før tirsdag og fredag)
    static func neste(etter na: Date = Date()) -> String {
        var kal = Calendar(identifier: .gregorian)
        kal.timeZone = TimeZone(identifier: "Europe/Oslo") ?? .current
        let kandidater = [6].compactMap { ukedag in   // 6 = fredag
            kal.nextDate(after: na, matching: DateComponents(hour: 20, minute: 41, weekday: ukedag), matchingPolicy: .nextTime)
        }
        guard let d = kandidater.min() else { return "fredag 20:41" }
        if kal.isDateInToday(d) { return "i dag 20:41" }
        if kal.isDateInTomorrow(d) { return "i morgen 20:41" }
        let f = DateFormatter()
        f.locale = Locale(identifier: "nb_NO"); f.timeZone = kal.timeZone; f.dateFormat = "EEEE HH:mm"
        return f.string(from: d)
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
