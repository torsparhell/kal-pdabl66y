import SwiftUI

/// Grafana per månad: samandrag, stolper per dag og samla stolper.
struct Grafer: View {
    let lager: Lager
    let iDag: Dag
    @State private var aar: Int
    @State private var maaned: Int

    init(lager: Lager, iDag: Dag) {
        self.lager = lager
        self.iDag = iDag
        _aar = State(initialValue: iDag.aar)
        _maaned = State(initialValue: iDag.maaned)
    }

    private var perDag: [DagSum] { Regler.perDag(lager.innhold.gjort, aar: aar, maaned: maaned) }
    private var samlet: [DagSum] { Regler.samlet(lager.innhold.gjort, aar: aar, maaned: maaned) }
    private var totAnna: Int { perDag.reduce(0) { $0 + $1.anna } }
    private var totBjorn: Int { perDag.reduce(0) { $0 + $1.bjorn } }

    var body: some View {
        NavigationStack {
            List {
                Section("Oppsummert") {
                    LabeledContent("Anna", value: String(totAnna))
                    LabeledContent("Bjørn", value: String(totBjorn))
                }
                Section("Per dag") {
                    Stolper(data: perDag)
                }
                Section("Samlet i måneden") {
                    Stolper(data: samlet)
                }
            }
            .navigationTitle(Hjelp.maaneder[maaned - 1] + " " + String(aar))
            .refreshable { _ = await lager.synk() }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { forrigeMaaned() } label: {
                        Label("Forrige måned", systemImage: "chevron.left")
                    }
                    .labelStyle(.iconOnly)
                    Button { nesteMaaned() } label: {
                        Label("Neste måned", systemImage: "chevron.right")
                    }
                    .labelStyle(.iconOnly)
                }
            }
        }
    }

    private func forrigeMaaned() {
        if maaned == 1 { maaned = 12; aar -= 1 } else { maaned -= 1 }
    }

    private func nesteMaaned() {
        if maaned == 12 { maaned = 1; aar += 1 } else { maaned += 1 }
    }
}

/// Stablede stolpar: Anna (blå) nederst og Bjørn (grøn) oppe på, med litle datomerkjar.
struct Stolper: View {
    let data: [DagSum]

    var body: some View {
        Canvas { ctx, size in
            guard !data.isEmpty else { return }
            let maks = max(data.map { $0.anna + $0.bjorn }.max() ?? 0, 1)
            let labelH: CGFloat = 18
            let chartH = size.height - labelH
            let b = size.width / CGFloat(data.count)
            for (i, d) in data.enumerated() {
                let x = CGFloat(i) * b
                let ha = chartH * CGFloat(d.anna) / CGFloat(maks)
                let hb = chartH * CGFloat(d.bjorn) / CGFloat(maks)
                ctx.fill(Path(CGRect(x: x, y: chartH - ha, width: b, height: ha)), with: .color(.blue))
                ctx.fill(Path(CGRect(x: x, y: chartH - ha - hb, width: b, height: hb)), with: .color(.green))
                if d.dag == 1 || d.dag % 5 == 0 {
                    ctx.draw(Text(verbatim: String(d.dag)).font(.caption2), at: CGPoint(x: x + b / 2, y: chartH + labelH / 2))
                }
            }
        }
        .frame(height: 180)
    }
}