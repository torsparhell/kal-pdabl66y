import SwiftUI

/// Arbeidsområdet til en modell: hvor mye tekst den har plass til å holde i hodet (Tor 27.12.2026)
struct Arbeidsomraade {
    var gb: Double
    var ord: Int
    var best: Int
    var godt: Bool
    var tekst: String {
        godt ? "Arbeidsområde: godt, ca. \(ord.formatted()) ord" : "Arbeidsområde: ca. \(ord.formatted()) ord, best er \(best.formatted())"
    }
}

extension Motor {
    func arbeidsomraade(_ id: String) -> Arbeidsomraade? {
        guard let m = tilstand?.modell(id), let vanlig = m.kontekstvalg.first(where: { $0.id == "vanlig" }) else { return nil }
        let tokens = (huk.inn.contains(id) ? valg.kontekst[id] : tilstand?.lastet(id)?.kontekst ?? valg.kontekst[id]) ?? vanlig.tokens
        let k = m.kontekstvalg.first { $0.tokens == tokens } ?? vanlig
        func ord(_ t: Int) -> Int { Int((Double(t) * 0.75 / 1000).rounded()) * 1000 }
        return Arbeidsomraade(gb: k.gb, ord: ord(k.tokens), best: ord(vanlig.tokens), godt: k.tokens >= vanlig.tokens)
    }
    /// Hele modellen ligger på skjermkortet, og arbeidsområdet er stort nok
    var minnetHolder: Bool {
        guard let m = mottaker else { return true }
        return m.prosentPaaKort >= 100 && !m.trappetNed && arbeidsomraade(m.id)?.godt != false
    }
    /// Noe annet bruker regnekraften, eller en del av modellen går på prosessoren
    var gaarBegrenset: Bool {
        guard let m = mottaker else { return false }
        return m.prosentPaaKort < 100 || (svarer == nil && m.status == .klar && (tilstand?.gpu.last ?? 0) >= 50)
    }
}

/// De to ikonene ved tittelen. Trykk åpner oversikten.
struct Statusikoner: View {
    let motor: Motor
    let vis: () -> Void
    var body: some View {
        Button(action: vis) {
            HStack(spacing: 10) {
                Image(systemName: "memorychip").foregroundStyle(motor.minnetHolder ? AnyShapeStyle(.tint) : AnyShapeStyle(.orange))
                Image(systemName: "gauge.with.needle").foregroundStyle(motor.gaarBegrenset ? AnyShapeStyle(.orange) : AnyShapeStyle(.tint))
            }
            .frame(minWidth: 44, minHeight: 36).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(motor.minnetHolder ? "Nok minne" : "Lite minne"), \(motor.gaarBegrenset ? "går begrenset" : "full fart"). Vis oversikten")
    }
}

/// Oversikten bak ikonene: samme stolpe som på Modeller, og hvor opptatt skjermkortet er
struct Statusark: View {
    let motor: Motor
    @Environment(\.dismiss) private var lukk
    var body: some View {
        NavigationStack {
            List {
                if let t = motor.tilstand {
                    Stolpe(motor: motor, navn: "Skjermkort", minne: t.gpu, felt: \.gpu)
                    if let last = t.gpu.last {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Regnekraft").font(.subheadline.weight(.semibold))
                                Spacer()
                                Text("\(motor.svarer == nil ? "opptatt" : "svarer, bruker") \(Int(last)) %").font(.footnote)
                                    .foregroundStyle(motor.gaarBegrenset ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                            }
                            ProgressView(value: min(max(last, 0), 100), total: 100).tint(motor.gaarBegrenset ? .orange : .accentColor)
                        }
                    }
                    if let m = motor.mottaker, m.prosentPaaKort < 100 {
                        Label("\(Int(100 - m.prosentPaaKort)) % av modellen går på prosessoren, så den er tregere", systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(.orange)
                    }
                }
            }
            .navigationTitle(motor.gaarBegrenset || !motor.minnetHolder ? "Går begrenset" : "Går for fullt").tittelInline()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Lukk", systemImage: "xmark") { lukk() } } }
        }
        .presentationDetents([.medium])
        .arkstorrelse(420, 300)
    }
}
