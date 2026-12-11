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
    struct Status: Codable { let sist: Double?; let jobber: Bool?; let feil: String? }

    @Published private(set) var forslag: [Int: Forslag] = [:]
    @Published private(set) var sist: Date?
    @Published private(set) var jobber = false
    @Published private(set) var feil: String?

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
        if !jobber { jobber = s.jobber ?? false }
    }

    /// «Kjør nå»: hele sjekken på serveren, så nye forslag
    func kjor() async {
        guard !jobber else { return }
        jobber = true
        feil = nil
        defer { jobber = false }
        let start = Date()
        do {
            let d = try await API.kikonto()
            if let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any], let f = j["feil"] as? String { feil = f }
        } catch {
            // Tor 11.12.2026: «KI-sjekken feilet» selv om sjekken gikk fint på serveren (200, 30 s) – telefonen mistet
            // svaret (appen i bakgrunnen, nettet). Serveren er fasit: vent til den er ferdig og les utfallet der.
            feil = error.localizedDescription
            for _ in 0..<36 {
                guard let s = await serverStatus() else { break }
                if s.jobber == true { try? await Task.sleep(for: .seconds(5)); continue }
                if let t = s.sist, Date(timeIntervalSince1970: t) >= start.addingTimeInterval(-5) { feil = nil }
                else if let f = s.feil { feil = f }
                break
            }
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

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.footnote).foregroundStyle(.indigo).accessibilityHidden(true)
            TimelineView(.periodic(from: .now, by: 60)) { _ in
                Text(tekst).font(.footnote).foregroundStyle(ki.feil == nil ? Color.secondary : Color.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if ki.jobber {
                ProgressView().controlSize(.small)
            } else {
                Button("Kjør nå") { Task { await ki.kjor() } }
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderedProminent).tint(.indigo).controlSize(.small)
            }
        }
        .task { await ki.hentStatus() }
    }

    private var tekst: String {
        if ki.jobber { return "KI-sjekken går …" }
        if let f = ki.feil { return "KI-sjekken feilet: \(f)" }
        guard let s = ki.sist else { return "KI-sjekk ikke kjørt" }
        let min = Int(Date().timeIntervalSince(s) / 60)
        if min < 1 { return "KI-sjekk akkurat nå" }
        if min < 60 { return "KI-sjekk for \(min) min siden" }
        let t = min / 60
        if t < 24 { return "KI-sjekk for \(t) t siden" }
        return "KI-sjekk for \(t / 24) d siden"
    }
}
