import SwiftUI
import Charts

struct GraferSide: View {
    let lager: Lager
    let iDag: Dag
    let meg: Person
    @State private var aar: Int
    @State private var maaned: Int

    init(lager: Lager, iDag: Dag, meg: Person) {
        self.lager = lager
        self.iDag = iDag
        self.meg = meg
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }

    var perDagData: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    var samletData: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }

    var annaTotal: Int { perDagData.reduce(0) { $0 + $1.anna } }
    var bjornTotal: Int { perDagData.reduce(0) { $0 + $1.bjorn } }

    func forrigeMaaned() {
        if maaned == 1 {
            maaned = 12
            aar -= 1
        } else {
            maaned -= 1
        }
    }

    func nesteMaaned() {
        if maaned == 12 {
            maaned = 1
            aar += 1
        } else {
            maaned += 1
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Button {
                        forrigeMaaned()
                    } label: {
                        Label("Forrige måned", systemImage: "chevron.left")
                    }
                    .accessibilityLabel("Forrige måned")
                    Spacer()
                    Text(månedNavn[maaned - 1] + " " + String(aar))
                    Spacer()
                    Button {
                        nesteMaaned()
                    } label: {
                        Label("Neste måned", systemImage: "chevron.right")
                    }
                    .accessibilityLabel("Neste måned")
                }
                HStack {
                    Text("Anna " + String(annaTotal))
                    Text("Bjørn " + String(bjornTotal))
                }
                Text("Per dag")
                Chart {
                    ForEach(perDagData, id: \.dag) { sum in
                        RectangleMark(x: .value("Dag", sum.dag), yStart: .value("Antall", 0), yEnd: .value("Antall", sum.anna))
                            .foregroundStyle(.blue)
                        RectangleMark(x: .value("Dag", sum.dag), yStart: .value("Antall", sum.anna), yEnd: .value("Antall", sum.anna + sum.bjorn))
                            .foregroundStyle(.green)
                    }
                }
                .frame(height: 180)
                Text("Samlet i måneden")
                Chart {
                    ForEach(samletData, id: \.dag) { sum in
                        RectangleMark(x: .value("Dag", sum.dag), yStart: .value("Antall", 0), yEnd: .value("Antall", sum.anna))
                            .foregroundStyle(.blue)
                        RectangleMark(x: .value("Dag", sum.dag), yStart: .value("Antall", sum.anna), yEnd: .value("Antall", sum.anna + sum.bjorn))
                            .foregroundStyle(.green)
                    }
                }
                .frame(height: 180)
            }
            .padding()
        }
        .navigationTitle("Grafer")
    }
}
