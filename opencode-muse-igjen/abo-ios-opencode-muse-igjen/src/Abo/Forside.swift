import SwiftUI
import Foundation

/// Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring.
struct Forside: View {
    let lagret: String, iDag: Dag, lagre: (String) -> Void
    @State private var alle: [Abonnement]
    @State private var visSkjema: Bool
    @State private var navn: String
    @State private var prisTekst: String
    @State private var angreId: String?
    @State private var angreTidligereStopp: Dag?

    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) {
        self.lagret = lagret
        self.iDag = iDag
        self.lagre = lagre
        _alle = State(initialValue: Lagring.les(lagret))
        _visSkjema = State(initialValue: false)
        _navn = State(initialValue: "")
        _prisTekst = State(initialValue: "")
        _angreId = State(initialValue: nil)
        _angreTidligereStopp = State(initialValue: nil)
    }

    private static let maaneder = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

    private var aktive: [Abonnement] {
        alle.filter { $0.stoppet == nil }.sorted(by: { (x: Abonnement, y: Abonnement) -> Bool in
            let dx = Regler.nesteTrekk(x, iDag: iDag)
            let dy = Regler.nesteTrekk(y, iDag: iDag)
            if dx != dy { return (dx ?? Dag(9999, 12, 31)) < (dy ?? Dag(9999, 12, 31)) }
            return x.navn.compare(y.navn, locale: Locale(identifier: "nb_NO")) == .orderedAscending
        })
    }

    private var sumDenneMaaneden: Int {
        Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore }
    }

    private func prisTilOre(_ tekst: String) -> Int? {
        let renset = tekst.split(separator: " ", omittingEmptySubsequences: true).joined(separator: "")
        guard !renset.isEmpty, !renset.hasPrefix("-") else { return nil }
        let normalisert = renset.replacingOccurrences(of: ",", with: ".")
        let deler = normalisert.split(separator: ".", omittingEmptySubsequences: false)
        guard deler.count <= 2, deler[0].allSatisfy({ $0.isNumber }), !deler[0].isEmpty else { return nil }
        guard let kroner = Int(deler[0]) else { return nil }
        var ore = kroner * 100
        if deler.count == 2 {
            let brøk = deler[1]
            guard brøk.allSatisfy({ $0.isNumber }) else { return nil }
            if brøk.isEmpty {
            } else if brøk.count == 1 {
                ore += Int(brøk)! * 10
            } else {
                ore += Int(String(brøk.prefix(2)))!
                if brøk.count > 2 && brøk[brøk.index(brøk.startIndex, offsetBy: 2)] >= Character("5") {
                    ore += 1
                }
            }
        }
        return ore
    }

    private func stopp(_ a: Abonnement) {
        angreId = a.id
        angreTidligereStopp = a.stoppet
        alle = alle.map { if $0.id == a.id { var ny = $0; ny.stoppet = iDag; return ny } else { return $0 } }
        lagre(Lagring.skriv(alle))
    }

    private func angre() {
        guard let id = angreId else { return }
        let tidligere = angreTidligereStopp
        alle = alle.map { if $0.id == id { var ny = $0; ny.stoppet = tidligere; return ny } else { return $0 } }
        angreId = nil
        angreTidligereStopp = nil
        lagre(Lagring.skriv(alle))
    }

    private func lagreNytt() {
        guard !navn.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, let ore = prisTilOre(prisTekst) else { return }
        let nytt = Abonnement(id: UUID().uuidString, navn: navn, prisOre: ore, start: iDag, hverMaaned: 1, delesMed: 1, stoppet: nil)
        alle.append(nytt)
        visSkjema = false
        navn = ""
        prisTekst = ""
        lagre(Lagring.skriv(alle))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Abonnementene mine").font(.largeTitle.bold())
                    Text("Denne måneden: \(Regler.beloep(sumDenneMaaneden))").font(.headline)
                    if aktive.isEmpty {
                        Text("Ingen abonnementer ennå").font(.headline)
                        Text("Trykk «Nytt abonnement» for å legge til et abonnement.")
                    } else {
                        ForEach(aktive, id: \.id) { a in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(a.navn).font(.headline)
                                        Text(Regler.beloep(Regler.minAndel(a)))
                                        if let dato = Regler.nesteTrekk(a, iDag: iDag) {
                                            Text("Trekkes \(dato.dag). \(Self.maaneder[dato.maaned - 1])")
                                        }
                                    }
                                    Spacer()
                                    Button { stopp(a) } label: { Text("Stopp") }
                                        .accessibilityLabel("Stopp \(a.navn)")
                                }
                                Divider()
                            }
                        }
                    }
                    Button("Nytt abonnement") { visSkjema = true }
                    if visSkjema {
                        VStack(alignment: .leading, spacing: 12) {
                            TextField("Navn", text: $navn)
                            TextField("Pris", text: $prisTekst)
                            Button("Lagre abonnementet") { lagreNytt() }
                        }
                    }
                }
                .padding()
            }
            if angreId != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Abonnementet er stoppet.")
                    Button("Angre") { angre() }
                }
                .padding()
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal)
                .padding(.bottom)
            }
        }
    }
}
