import SwiftUI

struct StabeltGraf: View {
    let data: [DagSum]
    var body: some View {
        GeometryReader { proxy in
            let høyde = proxy.size.height
            let maks = max(data.map { $0.anna + $0.bjorn }.max() ?? 1, 1)
            let bredde = proxy.size.width / max(Double(data.count), 1)
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(data, id: \.dag) { d in
                    VStack(alignment: .center, spacing: 0) {
                        Spacer()
                        Rectangle().fill(.green).frame(width: max(bredde - 2, 1), height: høyde * Double(d.bjorn) / Double(maks))
                        Rectangle().fill(Color.accentColor).frame(width: max(bredde - 2, 1), height: høyde * Double(d.anna) / Double(maks))
                    }
                    .frame(width: bredde, height: høyde)
                }
            }
        }
        .frame(height: 180)
    }
}

struct GraferSide: View {
    let lager: Lager
    let iDag: Dag
    @State var aar: Int
    @State var maaned: Int

    init(lager: Lager, iDag: Dag) {
        self.lager = lager
        self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }

    private func flytt(_ steg: Int) {
        var a = aar, m = maaned + steg
        if m < 1 { m += 12; a -= 1 }
        if m > 12 { m -= 12; a += 1 }
        aar = a; maaned = m
    }

    private var perDagData: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    private var samletData: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }

    var body: some View {
        List {
            Section {
                HStack {
                    Button { flytt(-1) } label: {
                        Image(systemName: "chevron.left")
                    }
                    .accessibilityLabel("Forrige måned")
                    Text(verbatim: "\(["januar", "februar", "mars", "april", "mai", "juni", "juli", "august", "september", "oktober", "november", "desember"][maaned - 1]) \(String(aar))")
                    Spacer()
                    Button { flytt(1) } label: {
                        Image(systemName: "chevron.right")
                    }
                    .accessibilityLabel("Neste måned")
                }
            }
            Section {
                Text(verbatim: "Anna \(String(perDagData.reduce(0) { $0 + $1.anna }))")
                Text(verbatim: "Bjørn \(String(perDagData.reduce(0) { $0 + $1.bjorn }))")
            }
            Section("Per dag") {
                StabeltGraf(data: perDagData)
                Text(verbatim: "Dag 1 til \(String(perDagData.last?.dag ?? 0))")
            }
            Section("Samlet i måneden") {
                StabeltGraf(data: samletData)
                Text(verbatim: "Dag 1 til \(String(samletData.last?.dag ?? 0))")
            }
        }
        .navigationTitle("Grafer")
    }
}
