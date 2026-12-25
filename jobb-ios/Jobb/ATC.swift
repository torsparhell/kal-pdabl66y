import SwiftUI

/// ATC-tabellen fra arbeidsgiverens prosedyre. Tallene står IKKE i koden (repoet er offentlig, Tor 21.12.2026):
/// Tor limer dem inn én gang under Innstillinger → Interne adresser, og de ligger bare i nøkkelringen (Oppsett.atc).
/// Formatet er JSON: {"t": [[til meter, T P-R, T G]], "r": [[fra %, til %, R P-R, R G]], "los": [[type, brutto, dyn, G, P, R, %P, %R]], "kilde": "…"}
enum ATCTabell {
    struct Tabell {
        /// [til meter, T for P-R, T for G]
        var t: [(Int, Int, Int)]
        /// [fra %, til %, R for P-R, R for G]
        var r: [(Int, Int, Int, Int?)]
        /// type, brutto, dynamisk, bremset G, P, R, bremse-% P, R
        var los: [(String, Int, Int, Int, Int, Int?, Int, Int?)]
        var kilde: String
    }

    /// Tabellen fra nøkkelringen, eller nil når den ikke er lagt inn (eller ikke kan leses)
    static func last() -> Tabell? { les(Oppsett.atc) }

    static func les(_ tekst: String) -> Tabell? {
        guard let d = tekst.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        func i(_ x: Any?) -> Int? { (x as? NSNumber)?.intValue }
        let t: [(Int, Int, Int)] = (o["t"] as? [[Any]] ?? []).compactMap { x in
            guard x.count >= 3, let a = i(x[0]), let b = i(x[1]), let c = i(x[2]) else { return nil }; return (a, b, c)
        }
        let r: [(Int, Int, Int, Int?)] = (o["r"] as? [[Any]] ?? []).compactMap { x in
            guard x.count >= 3, let a = i(x[0]), let b = i(x[1]), let c = i(x[2]) else { return nil }; return (a, b, c, x.count > 3 ? i(x[3]) : nil)
        }
        let los: [(String, Int, Int, Int, Int, Int?, Int, Int?)] = (o["los"] as? [[Any]] ?? []).compactMap { x in
            guard x.count >= 8, let n = x[0] as? String, let a = i(x[1]), let b = i(x[2]), let c = i(x[3]), let e = i(x[4]), let g = i(x[6]) else { return nil }
            return (n, a, b, c, e, i(x[5]), g, i(x[7]))
        }
        guard !t.isEmpty, !r.isEmpty else { return nil }
        return Tabell(t: t, r: r, los: los, kilde: o["kilde"] as? String ?? "")
    }

    static func pad(_ n: Int, _ w: Int) -> String { String(format: "%0\(w)d", n) }

    struct Verdier { var sth: String?; var lengde: String?; var t: String?; var r: String?; var gruppe: String }

    static func beregn(_ v: VognInfo, _ tab: Tabell?) -> Verdier {
        let g = (v.bremsegruppe ?? "").uppercased().hasPrefix("G") ? "G" : "P"
        var out = Verdier(gruppe: g)
        let t = tab?.t ?? [], r = tab?.r ?? []
        if let s = v.sth { out.sth = pad(min(12, s / 10), 2) }
        if let l = v.lengde {
            out.lengde = l > 900 ? nil : String(Int((Double(l) / 100).rounded(.up)))
            if let row = t.first(where: { l <= $0.0 }) { out.t = pad(g == "G" ? row.2 : row.1, 2) }
        }
        if let b = v.bremseprosent {
            if let row = r.first(where: { b >= $0.0 && b <= $0.1 }) { out.r = (g == "G" ? row.3 : row.2).map { pad($0, 3) } }
            if b > 142 { out.r = pad(104, 3) }
        }
        return out
    }
}

struct ATCSheet: View {
    let tog: String?
    let vogn: VognInfo?
    @State private var tab = ATCTabell.last()

    var body: some View {
        NavigationStack {
            List {
                if tab == nil {
                    Section {
                        Label("ATC-tabellen er ikke lagt inn", systemImage: "tablecells")
                            .font(.headline)
                        Text("Tallene står ikke i appen. Lim dem inn én gang under **Innstillinger → Interne adresser → ATC-tabell**.")
                    }
                }
                if let vogn, tab != nil {
                    let a = ATCTabell.beregn(vogn, tab)
                    Section {
                        Grid(horizontalSpacing: 12, verticalSpacing: 4) {
                            GridRow { ForEach(Array(["Sth", "Lengde", "T", "R"].enumerated()), id: \.offset) { Text($0.element).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.5) } } // kutt-ok: korte tall og ord, krymper i stedet for å brytes
                            GridRow { ForEach(Array([a.sth, a.lengde, a.t, a.r].enumerated()), id: \.offset) { Text($0.element ?? "–").font(.system(.title, design: .rounded).weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.4) } } // kutt-ok: korte tall og ord, krymper i stedet for å brytes
                        }
                        .frame(maxWidth: .infinity)
                        Text("\(vogn.lengde.map { "\($0) m" } ?? "–") · \(vogn.vekt.map { "\($0) t" } ?? "–") · brems \(vogn.bremseprosent.map { "\($0) %" } ?? "–") \(vogn.bremsegruppe ?? "") · sth \(vogn.sth.map(String.init) ?? "–")")
                            .font(.footnote).foregroundStyle(.secondary)
                    } header: { Text(tog.map { "Utregnet for \($0) – kontroller mot PDF-en" } ?? "Utregnet") }
                }
                if let tab {
                Section("Tilsetningstid (T)") {
                    row(["Meter", "P-R", "G"], header: true)
                    ForEach(Array(tab.t.enumerated()), id: \.offset) { i, x in
                        row(["\(i == 0 ? 1 : tab.t[i - 1].0 + 1)–\(x.0)", ATCTabell.pad(x.1, 2), ATCTabell.pad(x.2, 2)])
                    }
                }
                Section("Retardasjon (R)") {
                    row(["Brems-%", "P-R", "G"], header: true)
                    ForEach(Array(tab.r.enumerated()), id: \.offset) { _, x in
                        row([x.0 == x.1 ? "\(x.0)" : "\(x.0)–\(x.1)", ATCTabell.pad(x.2, 3), x.3.map { ATCTabell.pad($0, 3) } ?? ""])
                    }
                }
                Section("Løslokomotiv") {
                    row(["Type", "Brutto", "Dyn.", "G", "P", "R", "%P", "%R"], header: true)
                    ForEach(Array(tab.los.enumerated()), id: \.offset) { _, x in
                        row([x.0, "\(x.1)", "\(x.2)", "\(x.3)", "\(x.4)", x.5.map(String.init) ?? "", "\(x.6)", x.7.map(String.init) ?? ""])
                    }
                }
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("**Lengde:** still inn hundremeter (1–100 m = 1, 801–900 m = 9)")
                        Text("**Største hastighet:** km/t ÷ 10 (10 = 01, 120 = 12)")
                        if !tab.kilde.isEmpty { Text(tab.kilde).foregroundStyle(.secondary) }
                    }
                    .font(.footnote)
                }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("ATC-tabell")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func row(_ cells: [String], header: Bool = false) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(cells.enumerated()), id: \.offset) { i, c in
                Text(c)
                    .font(header ? .caption.weight(.semibold) : .body.monospacedDigit())
                    .foregroundStyle(header ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: i == 0 ? .leading : .trailing)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
        }
    }
}
