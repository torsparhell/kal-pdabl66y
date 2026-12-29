import SwiftUI

struct Forside: View {
    let iDag: Dag, lagre: (String) -> Void
    @State private var alle: [Abonnement]; @State private var ny = false; @State private var foer: [Abonnement]?
    @State private var navn = ""; @State private var pris = ""
    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) { self.iDag = iDag; self.lagre = lagre; _alle = State(initialValue: Lagring.les(lagret)) }
    private let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    private func sett(_ l: [Abonnement]) { alle = l; lagre(Lagring.skriv(l)) }
    private var vis: [(Abonnement, Dag)] { alle.filter { $0.stoppet == nil }.compactMap { a in Regler.nesteTrekk(a, iDag: iDag).map { (a, $0) } }.sorted { $0.1 < $1.1 } }
    var body: some View {
        NavigationStack {
            List {
                Text("Denne måneden: \(Regler.beloep(Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore }))").font(.title3.bold())
                if vis.isEmpty { VStack(alignment: .leading) { Text("Ingen abonnementer ennå"); Text("Trykk på «Nytt abonnement» for å legge til det første.").foregroundStyle(.secondary) } }
                ForEach(vis, id: \.0.id) { a, d in
                    HStack { VStack(alignment: .leading) { Text(a.navn); Text(Regler.beloep(Regler.minAndel(a))); Text("Trekkes \(d.dag). \(maaneder[d.maaned - 1])").foregroundStyle(.secondary) }; Spacer()
                        Button("Stopp") { foer = alle; sett(alle.map { var b = $0; if b.id == a.id { b.stoppet = iDag }; return b }) }.buttonStyle(.bordered).accessibilityLabel("Stopp \(a.navn)") }
                }
                Button("Nytt abonnement") { navn = ""; pris = ""; ny = true }
            }
            .navigationTitle("Abonnementer").navigationBarTitleDisplayMode(.inline)
            .overlay(alignment: .bottom) { if let f = foer { Button("Angre") { sett(f); foer = nil }.buttonStyle(.borderedProminent).padding() } }
            .sheet(isPresented: $ny) { NavigationStack { Form { TextField("Navn", text: $navn); TextField("Pris", text: $pris).keyboardType(.decimalPad); Button("Lagre abonnementet") { sett(alle + [Abonnement(id: UUID().uuidString, navn: navn, prisOre: Lagring.ore(pris) ?? 0, start: iDag)]); ny = false }.disabled(navn.isEmpty || Lagring.ore(pris) == nil) } } }
        }
    }
}
