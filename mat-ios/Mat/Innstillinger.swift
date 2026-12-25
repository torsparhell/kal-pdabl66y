import SwiftUI

struct Innstillinger: View {
    @EnvironmentObject var lager: Lager
    @EnvironmentObject var helse: Helse
    @Environment(\.dismiss) private var lukk

    @State private var sti: [Int] = Skjermbilde.begynner("maal") ? [1] : []

    var body: some View {
        NavigationStack(path: $sti) {
            Form {
                Section { NavigationLink { MaalSide() } label: { Label("Mål per dag", systemImage: "target") } }
                Section {
                    Toggle(isOn: $helse.paa) { Label("Skriv maten til Helse", systemImage: "heart") }
                } footer: { Text("Kalorier og næring legges i Helse, og vekta hentes derfra til Uka.") }
                Section("Hvor tallene er fra") {
                    Link(destination: URL(string: "https://www.matvaretabellen.no")!) { Text("Matvaretabellen 2026. Mattilsynet.") }
                    Link(destination: URL(string: "https://world.openfoodfacts.org")!) { Text("© Open Food Facts contributors (ODbL)") }
                    Text("Varer merket «anslag» er gjettet av Claude, fordi ingen av kildene hadde dem.").font(.subheadline).foregroundStyle(Farge.dempet)
                }
                Section {
                    LabeledContent("Konto", value: API.innlogging.innloggetSom ?? "")
                    Button { lukk(); lager.loggUt() } label: { Label("Logg ut", systemImage: "rectangle.portrait.and.arrow.right") }.foregroundStyle(Farge.dempet)
                } footer: {
                    Text("Versjon \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "") (\(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? ""))")
                }
            }
            .navigationDestination(for: Int.self) { _ in MaalSide() }
            .navigationTitle("Innstillinger").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { lukk() } label: { Label("Lukk", systemImage: "xmark") } } }
        }
    }
}

/// Mål per dag (skissen, skjerm 4): − og + på målene han har, og brikker for resten.
struct MaalSide: View {
    @EnvironmentObject var lager: Lager

    var body: some View {
        let uten = Naering.allCases.filter { n in !lager.profil.maal.contains { $0.naering == n } }
        Form {
            Section {
                ForEach(lager.profil.maal) { m in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(m.naering.navn)
                                Text(m.retning == .minst ? "Minst" : "Helst under").font(.caption).foregroundStyle(Farge.dempet)
                            }
                            Spacer()
                            Text("\(Regler.tall(m.verdi, m.naering)) \(m.naering.enhet)").font(.headline).monospacedDigit().contentTransition(.numericText())
                            Stegknapper(navn: m.naering.navn, ned: { endre(m, -1) }, opp: { endre(m, 1) })
                        }
                        Button { fjern(m) } label: { Text("Fjern målet").font(.caption).frame(minHeight: 44).contentShape(Rectangle()) }
                            .buttonStyle(.borderless).tint(Farge.dempet)
                            .padding(.top, -6).padding(.bottom, -10)
                    }
                    .swipeActions { Button { fjern(m) } label: { Label("Fjern", systemImage: "minus.circle") }.tint(Farge.rolig) }
                    .sensoryFeedback(.selection, trigger: m.verdi)
                }
            } footer: { Text("Tallene er et sted å begynne. Still dem slik de passer deg. Sukker er alle sukkerarter, slik det står på pakka, også fra frukt og melk.") }
            if !uten.isEmpty {
                Section("Uten mål") {
                    Flyt { ForEach(uten) { n in Brikke(tekst: n.navn, symbol: "plus") { lager.settMaal(lager.profil.maal + [.nytt(n)]) } } }.padding(.vertical, 4)
                }
            }
        }
        .testbunn()
        .navigationTitle("Mål per dag").navigationBarTitleDisplayMode(.inline)
    }

    private func endre(_ m: Maal, _ retning: Double) {
        var alle = lager.profil.maal
        guard let i = alle.firstIndex(where: { $0.id == m.id }) else { return }
        alle[i].verdi = max(m.naering.minst, alle[i].verdi + retning * m.naering.steg)
        lager.settMaal(alle)
    }

    private func fjern(_ m: Maal) {
        let for_ = lager.profil.maal
        lager.settMaal(for_.filter { $0.id != m.id })
        lager.visAngre("Fjernet målet for \(m.naering.navn.lowercased())") { lager.settMaal(for_) }
    }
}
