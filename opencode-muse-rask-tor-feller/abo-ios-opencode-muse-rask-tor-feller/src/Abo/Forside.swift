import SwiftUI

struct Forside: View {
    let lagret: String
    let iDag: Dag
    let lagre: (String) -> Void

    @State var alle: [Abonnement]
    @State var visNy = false
    @State var navn = ""
    @State var prisTekst = ""
    @State var angre: Abonnement? = nil

    init(lagret: String, iDag: Dag, lagre: @escaping (String) -> Void) {
        self.lagret = lagret
        self.iDag = iDag
        self.lagre = lagre
        _alle = State(initialValue: Lagring.les(lagret))
        _visNy = State(initialValue: false)
        _navn = State(initialValue: "")
        _prisTekst = State(initialValue: "")
        _angre = State(initialValue: nil)
    }

    var sumDenneMaaned: Int {
        Regler.iMaaned(alle, aar: iDag.aar, maaned: iDag.maaned).reduce(0) { $0 + $1.ore }
    }

    var synlige: [(Abonnement, Dag)] {
        alle.compactMap { a in
            guard let trekk = Regler.nesteTrekk(a, iDag: iDag) else { return nil }
            return (a, trekk)
        }.sorted(by: { x, y in
            if x.1 != y.1 { return x.1 < y.1 }
            return x.0.navn.compare(y.0.navn, options: [], locale: Locale(identifier: "nb_NO")) == .orderedAscending
        })
    }

    func dagTekst(_ dag: Dag) -> String {
        let maaned = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][dag.maaned - 1]
        return "\(dag.dag). \(maaned)"
    }

    func lagreNytt() {
        let navnTrimmet = navn.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalisert = prisTekst.replacingOccurrences(of: ",", with: ".")
        guard !navnTrimmet.isEmpty, let verdi = Double(normalisert), verdi > 0 else { return }
        let nytt = Abonnement(id: UUID().uuidString, navn: navnTrimmet, prisOre: Int((verdi * 100).rounded()), start: iDag)
        alle.append(nytt)
        lagre(Lagring.skriv(alle))
        navn = ""; prisTekst = ""; visNy = false
    }

    func stopp(_ id: String) {
        guard let indeks = alle.firstIndex(where: { $0.id == id }) else { return }
        angre = alle[indeks]
        alle[indeks].stoppet = iDag
        lagre(Lagring.skriv(alle))
    }

    func angreStopp() {
        guard let gammel = angre, let indeks = alle.firstIndex(where: { $0.id == gammel.id }) else { return }
        alle[indeks] = gammel
        angre = nil
        lagre(Lagring.skriv(alle))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Denne måneden: \(Regler.beloep(sumDenneMaaned))")
                }
                if alle.isEmpty {
                    Section {
                        Text("Ingen abonnementer ennå")
                        Text("Trykk på «Nytt abonnement» for å legge til ditt første abonnement.")
                    }
                } else {
                    ForEach(synlige, id: \.0.id) { par in
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(par.0.navn).font(.headline)
                                Text(Regler.beloep(Regler.minAndel(par.0))).monospacedDigit()
                                Text("Trekkes \(dagTekst(par.1))").foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button { stopp(par.0.id) } label: {
                                Label("Stopp", systemImage: "stop")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("Stopp \(par.0.navn)")
                        }
                    }
                }
            }
            .navigationTitle("Abonnementer")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { visNy = true } label: {
                        Label("Nytt abonnement", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $visNy) {
            NavigationStack {
                Form {
                    Section {
                        TextField("Navn", text: $navn)
                    }
                    Section {
                        TextField("Pris", text: $prisTekst).keyboardType(.numberPad)
                    }
                }
                .navigationTitle("Nytt abonnement")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Lagre abonnementet") { lagreNytt() }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Avbryt") { navn = ""; prisTekst = ""; visNy = false }
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            if let stoppetAbo = angre {
                VStack(spacing: 8) {
                    Text("\(stoppetAbo.navn) stoppet")
                    Button("Angre") { angreStopp() }.buttonStyle(.borderedProminent)
                }
                .padding(12)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                .padding(.bottom, 24)
            }
        }
        .task(id: angre?.id) {
            guard angre != nil else { return }
            try? await Task.sleep(for: .seconds(5))
            angre = nil
        }
    }
}
