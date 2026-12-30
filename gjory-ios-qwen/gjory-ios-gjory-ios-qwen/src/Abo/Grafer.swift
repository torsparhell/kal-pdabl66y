import SwiftUI

struct GraferTab: View {
    let lager: Lager, iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int
    init(lager: Lager, iDag: Dag) {
        self.lager = lager; self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Button { forrige() } label: { Image(systemName: "chevron.left") }
                            .accessibilityLabel("Forrige måned")
                        Spacer()
                        Text("\(Nork.maaned(maaned)) \(aar)")
                            .font(.headline)
                        Spacer()
                        Button { neste() } label: { Image(systemName: "chevron.right") }
                            .accessibilityLabel("Neste måned")
                    }
                }
                Section("Per dag") {
                    StolpeGraf(data: perDag)
                }
                Section("Samlet i måneden") {
                    StolpeGraf(data: samlet)
                }
                Section {
                    HStack(spacing: 6) {
                        Circle().fill(Color.blue).frame(width: 10, height: 10)
                        Text("Anna \(totaltAnna)")
                        Spacer()
                        Circle().fill(Color.orange).frame(width: 10, height: 10)
                        Text("Bjørn \(totaltBjorn)")
                    }
                }
            }
            .navigationTitle("Grafer")
        }
    }
    private var perDag: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    private var samlet: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }
    private var totaltAnna: Int { samlet.last?.anna ?? 0 }
    private var totaltBjorn: Int { samlet.last?.bjorn ?? 0 }
    private func forrige() {
        if maaned == 1 { maaned = 12; aar -= 1 } else { maaned -= 1 }
    }
    private func neste() {
        if maaned == 12 { maaned = 1; aar += 1 } else { maaned += 1 }
    }
}

/// Tegnet stolpegraf: Anna nederst, Bjørn stablet oppå.
struct StolpeGraf: View {
    let data: [DagSum]
    var hoyde: CGFloat = 140
    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 1) {
                ForEach(data, id: \.dag) { d in
                    stolpe(d)
                }
            }
            .frame(height: hoyde)
            HStack(spacing: 1) {
                ForEach(data, id: \.dag) { d in
                    Text(maerke(d.dag))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 4)
    }
    private func stolpe(_ d: DagSum) -> some View {
        let a = hoyde * CGFloat(d.anna) / CGFloat(maks)
        let b = hoyde * CGFloat(d.bjorn) / CGFloat(maks)
        return VStack(spacing: 0) {
            Spacer(minLength: 0)
            if b > 0 {
                RoundedRectangle(cornerRadius: 2).fill(Color.orange).frame(height: max(2, b))
            }
            if a > 0 {
                RoundedRectangle(cornerRadius: 2).fill(Color.blue).frame(height: max(2, a))
            }
        }
        .frame(maxWidth: .infinity)
    }
    private var maks: Int { max(1, data.map { $0.anna + $0.bjorn }.max() ?? 1) }
    private func maerke(_ dag: Int) -> String {
        let siste = data.last?.dag ?? 0
        return dag == 1 || dag % 5 == 0 || dag == siste ? "\(dag)" : ""
    }
}