import SwiftUI

/// Legg til eller bytt øvelse selv under økta (designgjennomgangen 20.12.2026, som i Hevy):
/// søk i øvelsene du har gjort før, utstyret på senteret og et lite grunnbibliotek. Skriv et nytt navn for å lage en egen.
struct OvelseVelger: View {
    enum Modus: Equatable { case leggTil, bytt }

    @EnvironmentObject var lager: Lager
    @Environment(\.dismiss) var lukk
    var modus: Modus
    @State var sok = ""

    var body: some View {
        let treff = Self.forslag(lager: lager).filter { sok.isEmpty || $0.navn.localizedCaseInsensitiveContains(sok) }
        let nytt = sok.trimmingCharacters(in: .whitespaces)
        NavigationStack {
            List {
                if !nytt.isEmpty, !treff.contains(where: { $0.navn.lowercased() == nytt.lowercased() }) {
                    Section {
                        Button { velg(Kandidat(navn: nytt, muskler: [], utstyr: nil, kilde: "Ny")) } label: {
                            Label("Ny øvelse: \(nytt)", systemImage: "plus.circle")
                        }
                    }
                }
                Section(sok.isEmpty ? "Øvelser" : "Treff") {
                    ForEach(treff, id: \.navn) { k in
                        Button { velg(k) } label: {
                            HStack(spacing: 10) {
                                Ovelsesbilde(navn: k.navn, hoyde: 36)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(k.navn).foregroundStyle(.primary)
                                    Text(([k.kilde] + k.muskler.prefix(2).map { $0.capitalized }).joined(separator: " · "))
                                        .font(.caption).foregroundStyle(Farge.dempet)
                                }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Farge.bakgrunn)
            .searchable(text: $sok, placement: .navigationBarDrawer(displayMode: .always), prompt: "Søk eller skriv en ny øvelse")
            .navigationTitle(modus == .bytt ? "Bytt \(lager.aktiv?.aktivOvelse?.navn ?? "øvelse")" : "Legg til øvelse")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } }
            }
        }
        .presentationDetents([.large])
    }

    private func velg(_ k: Kandidat) {
        if modus == .bytt { lager.byttOvelse(til: k.navn, muskler: k.muskler, utstyr: k.utstyr) }
        else { lager.leggTilOvelse(k.navn, muskler: k.muskler, utstyr: k.utstyr) }
        lukk()
    }

    struct Kandidat { var navn: String; var muskler: [String]; var utstyr: String?; var kilde: String }

    /// Øvelser du har gjort (oftest først), så utstyret på senteret, så grunnbiblioteket. Ingen dubletter.
    @MainActor static func forslag(lager: Lager) -> [Kandidat] {
        var sett = Set<String>()
        var ut: [Kandidat] = []
        func legg(_ k: Kandidat) {
            let n = k.navn.lowercased()
            guard !n.isEmpty, !sett.contains(n) else { return }
            sett.insert(n)
            ut.append(k)
        }
        var ofte: [String: (Int, Ovelse)] = [:]
        for o in lager.okter { for ov in o.ovelser { ofte[ov.navn.lowercased(), default: (0, ov)].0 += 1 } }
        for (_, v) in ofte.sorted(by: { $0.value.0 > $1.value.0 }) {
            legg(Kandidat(navn: v.1.navn, muskler: v.1.muskler, utstyr: v.1.utstyr, kilde: "Gjort \(v.0) \(v.0 == 1 ? "gang" : "ganger")"))
        }
        for u in lager.utstyr { for n in u.ovelser { legg(Kandidat(navn: n, muskler: muskler(for: n), utstyr: u.navn, kilde: u.navn)) } }
        for (n, m) in bibliotek { legg(Kandidat(navn: n, muskler: m, utstyr: nil, kilde: "Bibliotek")) }
        return ut
    }

    static func muskler(for navn: String) -> [String] {
        bibliotek.first { $0.0.lowercased() == navn.lowercased() }?.1 ?? []
    }

    /// Grunnbiblioteket (muskelnavnene er de samme som i kroppskartet, Lager.muskler).
    static let bibliotek: [(String, [String])] = [
        ("Benkpress", ["bryst", "triceps", "skuldre"]), ("Skrå benkpress med manualer", ["bryst", "skuldre", "triceps"]),
        ("Brystpress i maskin", ["bryst", "triceps"]), ("Flyes i kabel", ["bryst"]), ("Push-ups", ["bryst", "triceps"]),
        ("Skulderpress", ["skuldre", "triceps"]), ("Sidehev", ["skuldre"]), ("Face pulls", ["skuldre", "rygg"]),
        ("Nedtrekk", ["rygg", "biceps"]), ("Sittende roing", ["rygg", "biceps"]), ("Roing med manual", ["rygg", "biceps"]),
        ("Pull-ups", ["rygg", "biceps"]), ("Markløft", ["hamstrings", "sete", "rygg"]), ("Rumensk markløft", ["hamstrings", "sete"]),
        ("Knebøy", ["lår", "sete"]), ("Beinpress", ["lår", "sete"]), ("Utfall", ["lår", "sete"]), ("Bulgarsk utfall", ["lår", "sete"]),
        ("Leg extension", ["lår"]), ("Leg curl", ["hamstrings"]), ("Hip thrust", ["sete", "hamstrings"]),
        ("Tåhev", ["legger"]), ("Bicepscurl", ["biceps"]), ("Hammercurl", ["biceps"]), ("Triceps pushdown", ["triceps"]),
        ("Fransk press", ["triceps"]), ("Planke", ["mage"]), ("Cable crunch", ["mage"]), ("Hengende beinhev", ["mage"]),
    ]
}

extension OvelseVelger.Modus: Identifiable { var id: Self { self } }
