import SwiftUI

/// Hele appen. Signaturen kan ikke endres. lagret = teksten fra sist, lagre = kalles med ny tekst etter hver endring.
struct Forside: View {
    let lagret: String, iDag: Dag, lagre: (String) -> Void
    @State var alle: [Abonnement]
    @State var visSkjema = false
    @State var navn = ""
    @State var prisTekst = ""
    @State var angreId: String? = nil
    @State var angreNavn = ""
    @State var angreTidligere: Dag? = nil
    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) {
        self.lagret = lagret; self.iDag = iDag; self.lagre = lagre
        _alle = State(initialValue: Lagring.les(lagret))
    }
    private var sumOre: Int { Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore } }
    private var aktive: [Abonnement] {
        alle.filter { $0.stoppet == nil }.sorted(by: { (x: Abonnement, y: Abonnement) -> Bool in
            let a = Regler.nesteTrekk(x, iDag: iDag), b = Regler.nesteTrekk(y, iDag: iDag)
            if a != b { return (a ?? Dag(9999, 12, 31)) < (b ?? Dag(9999, 12, 31)) }
            return norskMindre(x.navn, y.navn)
        })
    }
    private static let maanedNavn = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"]
    private func lagreAlle(_ ny: [Abonnement]) { alle = ny; lagre(Lagring.skriv(ny)) }
    private func lagreSkjema() {
        let n = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, let ore = prisFraTekst(prisTekst) else { return }
        let ny = Abonnement(id: UUID().uuidString, navn: n, prisOre: ore, start: iDag, hverMaaned: 1, delesMed: 1, stoppet: nil)
        navn = ""; prisTekst = ""; visSkjema = false
        lagreAlle(alle + [ny])
    }
    private func stopp(_ id: String) {
        guard let i = alle.firstIndex(where: { $0.id == id }) else { return }
        angreId = id; angreNavn = alle[i].navn; angreTidligere = alle[i].stoppet
        var ny = alle; ny[i].stoppet = iDag
        lagreAlle(ny)
    }
    private func angre() {
        guard let id = angreId, let i = alle.firstIndex(where: { $0.id == id }) else { return }
        var ny = alle; ny[i].stoppet = angreTidligere
        angreId = nil; angreNavn = ""; angreTidligere = nil
        lagreAlle(ny)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Denne måneden: \(Regler.beloep(sumOre))").font(.title2.bold())
                    if alle.isEmpty {
                        Text("Ingen abonnementer ennå").font(.headline)
                        Text("Trykk «Nytt abonnement» for å legge til ditt første abonnement.")
                    }
                    ForEach(aktive) { a in
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(a.navn).font(.headline)
                                Text(Regler.beloep(Regler.minAndel(a)))
                                if let dato = Regler.nesteTrekk(a, iDag: iDag) {
                                    Text("Trekkes \(dato.dag). \(Self.maanedNavn[dato.maaned - 1])")
                                }
                            }
                            Spacer()
                            Button("Stopp") { stopp(a.id) }
                                .buttonStyle(.bordered)
                                .accessibilityLabel("Stopp \(a.navn)")
                        }
                        .padding(12)
                        .background(Color(uiColor: .secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    Button("Nytt abonnement") {
                        navn = ""; prisTekst = ""; visSkjema = true
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(16)
            }
            if angreId != nil {
                HStack(spacing: 12) {
                    Text("\(angreNavn) er stoppet")
                    Button("Angre") { angre() }
                        .buttonStyle(.bordered)
                }
                .padding(12)
                .background(Color(uiColor: .secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
        .background(Color(uiColor: .systemBackground))
        .sheet(isPresented: $visSkjema) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Nytt abonnement").font(.headline)
                TextField("Navn", text: $navn)
                TextField("Pris", text: $prisTekst).keyboardType(.decimalPad)
                Button("Lagre abonnementet") { lagreSkjema() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(20)
            .background(Color(uiColor: .systemBackground))
        }
    }
    private func norskMindre(_ a: String, _ b: String) -> Bool {
        func ranker(_ s: String) -> [Int] {
            s.lowercased().map { c in
                guard let scalar = c.unicodeScalars.first else { return 1000 }
                switch scalar.value {
                case 97...122: return Int(scalar.value - 96)
                case 230: return 27
                case 248: return 28
                case 229: return 29
                case 48...57: return Int(scalar.value - 48)
                default: return 1000 + Int(scalar.value)
                }
            }
        }
        let ra = ranker(a), rb = ranker(b)
        for i in 0..<min(ra.count, rb.count) { if ra[i] != rb[i] { return ra[i] < rb[i] } }
        if ra.count != rb.count { return ra.count < rb.count }
        return a < b
    }
    private func prisFraTekst(_ tekst: String) -> Int? {
        let s = tekst.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "\t", with: "")
        guard !s.isEmpty else { return nil }
        let tegn = s.hasPrefix("-") ? "-" : ""
        let rest = s.hasPrefix("-") || s.hasPrefix("+") ? String(s.dropFirst()) : s
        guard !rest.isEmpty else { return nil }
        var deler: [String] = []
        var nå = ""
        for c in rest {
            if c == "," || c == "." {
                guard !nå.isEmpty && deler.isEmpty else { return nil }
                deler.append(nå); nå = ""
            } else if c.isNumber { nå += String(c) } else { return nil }
        }
        deler.append(nå)
        guard deler.count == 1 || deler.count == 2, let helt = Int(deler[0]), deler[0].allSatisfy({ $0.isNumber }) else { return nil }
        if deler.count == 1 { return (tegn == "-" ? -1 : 1) * helt * 100 }
        let brøk = deler[1]
        guard brøk.allSatisfy({ $0.isNumber }) else { return nil }
        let brøkTall = brøk.isEmpty ? 0 : Int(brøk) ?? 0
        var skala = 1
        for _ in 0..<brøk.count { skala *= 10 }
        return (tegn == "-" ? -1 : 1) * (helt * 100 + (brøkTall * 100 + skala / 2) / skala)
    }
}
