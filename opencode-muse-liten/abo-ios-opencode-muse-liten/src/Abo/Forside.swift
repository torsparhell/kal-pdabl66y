import SwiftUI

/// Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring.
struct Forside: View {
    let lagret: String, iDag: Dag, lagre: (String) -> Void
    @State var alle: [Abonnement]
    @State var visSkjema = false
    @State var navn = ""
    @State var prisTekst = ""
    @State var angre: Abonnement? = nil

    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) {
        self.lagret = lagret
        self.iDag = iDag
        self.lagre = lagre
        self._alle = State(initialValue: Lagring.les(lagret))
    }

    private var sumDenneMaaneden: Int {
        Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore }
    }
    private var rader: [(Abonnement, Dag)] {
        var liste: [(Abonnement, Dag)] = []
        for a in alle {
            if let d = Regler.nesteTrekk(a, iDag: iDag) { liste.append((a, d)) }
        }
        let locale = Locale(identifier: "nb_NO")
        return liste.sorted { (x: (Abonnement, Dag), y: (Abonnement, Dag)) in
            if x.1 != y.1 { return x.1 < y.1 }
            return x.0.navn.compare(y.0.navn, locale: locale) == .orderedAscending
        }
    }
    private static let maanedNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Denne måneden: \(Regler.beloep(sumDenneMaaneden))")
                        .font(.headline)
                        .padding(.top)
                    if alle.isEmpty {
                        Text("Ingen abonnementer ennå")
                        Text("Bruk «Nytt abonnement» for å legge til et abonnement.")
                    }
                    ForEach(rader, id: \.0.id) { rad in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rad.0.navn).font(.headline)
                            Text(Regler.beloep(Regler.minAndel(rad.0)))
                            Text("Trekkes \(rad.1.dag). \(Self.maanedNavn[rad.1.maaned - 1])")
                            Button("Stopp") { stopp(rad.0) }
                                .accessibilityLabel("Stopp \(rad.0.navn)")
                                .accessibilityIdentifier("Stopp \(rad.0.navn)")
                        }
                        .padding(.vertical, 4)
                    }
                    Button("Nytt abonnement") { visSkjema = true }
                        .padding(.top)
                }
                .padding(.horizontal)
            }
            if let stoppet = angre {
                HStack(spacing: 12) {
                    Text("\(stoppet.navn) er stoppet")
                    Button("Angre") { angreTilbake() }
                        .accessibilityLabel("Angre")
                }
                .padding()
                .background(Color(UIColor.systemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .sheet(isPresented: $visSkjema) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Nytt abonnement").font(.headline)
                TextField("Navn", text: $navn)
                    .accessibilityLabel("Navn")
                    .accessibilityIdentifier("Navn")
                TextField("Pris", text: $prisTekst)
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Pris")
                    .accessibilityIdentifier("Pris")
                Button("Lagre abonnementet") { lagreAbonnement() }
                    .padding(.top)
                    .accessibilityLabel("Lagre abonnementet")
                    .accessibilityIdentifier("Lagre abonnementet")
                Spacer()
            }
            .padding()
        }
    }

    private func lagreAbonnement() {
        let navnTrimmet = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !navnTrimmet.isEmpty, let prisOre = Self.parsePris(prisTekst) else { return }
        alle.append(Abonnement(id: UUID().uuidString, navn: navnTrimmet, prisOre: prisOre, start: iDag, hverMaaned: 1, delesMed: 1, stoppet: nil))
        lagre(Lagring.skriv(alle))
        navn = ""
        prisTekst = ""
        visSkjema = false
    }
    private func stopp(_ a: Abonnement) {
        guard let indeks = alle.firstIndex(where: { $0.id == a.id }) else { return }
        let opprinnelig = alle[indeks]
        alle[indeks].stoppet = iDag
        angre = opprinnelig
        lagre(Lagring.skriv(alle))
    }
    private func angreTilbake() {
        guard let a = angre else { return }
        if let indeks = alle.firstIndex(where: { $0.id == a.id }) { alle[indeks].stoppet = nil }
        angre = nil
        lagre(Lagring.skriv(alle))
    }
    static func parsePris(_ tekst: String) -> Int? {
        let t = tekst.filter { !$0.isWhitespace }
        guard !t.isEmpty, !t.contains("-") else { return nil }
        let normalisert = t.replacingOccurrences(of: ".", with: ",")
        let deler = normalisert.split(separator: ",", omittingEmptySubsequences: false).map { String($0) }
        guard deler.count <= 2 else { return nil }
        let krTekst = deler[0]
        guard krTekst.isEmpty || krTekst.allSatisfy({ $0.isNumber }) else { return nil }
        let kroner = krTekst.isEmpty ? 0 : Int(krTekst) ?? 0
        if deler.count == 1 { return kroner * 100 }
        let oereTekst = deler[1]
        guard oereTekst.allSatisfy({ $0.isNumber }) else { return nil }
        if oereTekst.isEmpty { return kroner * 100 }
        guard let oereTall = Int(oereTekst) else { return nil }
        if oereTekst.count <= 2 {
            return kroner * 100 + (oereTekst.count == 1 ? oereTall * 10 : oereTall)
        }
        var divisor = 1
        for _ in 0..<oereTekst.count - 2 { divisor *= 10 }
        let q = oereTall / divisor
        let r = oereTall % divisor
        return kroner * 100 + (2 * r >= divisor ? q + 1 : q)
    }
}
