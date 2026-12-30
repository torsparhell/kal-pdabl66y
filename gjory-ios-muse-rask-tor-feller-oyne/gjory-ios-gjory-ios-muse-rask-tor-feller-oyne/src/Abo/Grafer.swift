import SwiftUI

struct DagGraf: View {
    let sums: [DagSum]
    var maks: Int { sums.map { $0.anna + $0.bjorn }.max() ?? 0 }
    var body: some View {
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(sums, id: \.dag) { s in
                    VStack(spacing: 0) {
                        Rectangle().fill(Color.green).frame(width: geo.size.width / Double(max(sums.count, 1)), height: maks > 0 ? Double(s.bjorn) / Double(maks) * 160 : 0)
                        Rectangle().fill(Color.blue).frame(width: geo.size.width / Double(max(sums.count, 1)), height: maks > 0 ? Double(s.anna) / Double(maks) * 160 : 0)
                    }
                }
            }
        }
        .frame(height: 160)
    }
}

struct GraferView: View {
    let lager: Lager
    let iDag: Dag
    @State var aar: Int
    @State var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    func flytt(_ forrige: Bool) {
        if forrige {
            if maaned == 1 { aar -= 1; maaned = 12 } else { maaned -= 1 }
        } else {
            if maaned == 12 { aar += 1; maaned = 1 } else { maaned += 1 }
        }
    }
    var body: some View {
        NavigationStack {
            let per = Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned)
            let sam = Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned)
            let annaTotal = per.reduce(0) { $0 + $1.anna }
            let bjornTotal = per.reduce(0) { $0 + $1.bjorn }
            List {
                Section {
                    VStack(spacing: 6) {
                        Text(DatoHjelp.maanedTekst(aar, maaned))
                        Text("Anna " + String(annaTotal))
                        Text("Bjørn " + String(bjornTotal))
                        HStack {
                            Button("Forrige måned") { flytt(true) }.accessibilityLabel("Forrige måned")
                            Button("Neste måned") { flytt(false) }.accessibilityLabel("Neste måned")
                        }
                    }
                }
                Section("Per dag") {
                    DagGraf(sums: per)
                }
                Section("Samlet i måneden") {
                    DagGraf(sums: sam)
                }
            }
            .navigationTitle("Grafer")
            .refreshable { await lager.synk() }
        }
    }
}
