// balanse-ok: parentesen står i et regulært uttrykk ([.)])
import SwiftUI

/// Enkel og trygg visning av det modellen skriver. Teksten kjøres aldri, og bare vanlige nettadresser kan åpnes.
struct Markdown: View, Equatable {
    let tekst: String
    /// Setningen som leses høyt nå
    var merk: String? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Blokk.del(tekst).enumerated()), id: \.offset) { _, b in b.vis(merk) }
        }
        .textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { u in ["https", "http"].contains(u.scheme ?? "") ? .systemAction : .discarded })
    }
}

enum Blokk: Equatable {
    case avsnitt(String), overskrift(Int, String), punkt(Int, String, String), kode(String), sitat(String), tabell([[String]]), strek

    static func del(_ t: String) -> [Blokk] {
        var ut: [Blokk] = [], avsnitt: [String] = []
        func tom() { if !avsnitt.isEmpty { ut.append(.avsnitt(avsnitt.joined(separator: "\n"))); avsnitt = [] } }
        let l = t.components(separatedBy: "\n")
        var i = 0
        while i < l.count {
            let r = l[i], s = r.trimmingCharacters(in: .whitespaces)
            if s.hasPrefix("```") {
                tom()
                var k: [String] = []; i += 1
                while i < l.count, !l[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") { k.append(l[i]); i += 1 }
                ut.append(.kode(k.joined(separator: "\n")))
            } else if s.isEmpty { tom() }
            else if s.hasPrefix("|"), i + 1 < l.count, l[i + 1].contains("-"), l[i + 1].allSatisfy({ "|-: ".contains($0) }) {
                tom()
                var rader = [celler(s)]; i += 2
                while i < l.count, l[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") { rader.append(celler(l[i])); i += 1 }
                let bredde = rader.map(\.count).max() ?? 0
                ut.append(.tabell(rader.map { $0 + Array(repeating: "", count: bredde - $0.count) }))
                continue
            } else if let m = s.firstMatch(of: #/^(#{1,6})\s+(.*)$/#) { tom(); ut.append(.overskrift(m.output.1.count, String(m.output.2))) }
            else if s.count >= 3, Set(s).count == 1, "-*_".contains(s.first!) { tom(); ut.append(.strek) }
            else if let m = r.firstMatch(of: #/^(\s*)([-*+]|\d{1,3}[.)])\s+(.*)$/#) {
                tom()
                let merke = String(m.output.2)
                ut.append(.punkt(min(4, m.output.1.count / 2), merke.first!.isNumber ? merke : "•", String(m.output.3)))
            } else if s.hasPrefix(">") { tom(); ut.append(.sitat(s.drop { $0 == ">" || $0 == " " }.description)) }
            else { avsnitt.append(s) }
            i += 1
        }
        tom()
        return ut
    }
    private static func celler(_ s: String) -> [String] {
        s.trimmingCharacters(in: CharacterSet(charactersIn: " |")).components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    static func inne(_ s: String) -> AttributedString {
        (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }

    private static func inne(_ s: String, _ merk: String?) -> AttributedString {
        var a = inne(s)
        if let merk, !merk.isEmpty, let o = a.range(of: merk) { a[o].backgroundColor = Color.accentColor.opacity(0.22) }
        return a
    }

    @ViewBuilder func vis(_ merk: String? = nil) -> some View {
        switch self {
        case .avsnitt(let t): Text(Self.inne(t, merk)).fixedSize(horizontal: false, vertical: true)
        case .overskrift(let n, let t): Text(Self.inne(t, merk)).font(n < 3 ? .title3.weight(.semibold) : .headline).fixedSize(horizontal: false, vertical: true)
        case .punkt(let n, let m, let t):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(m).foregroundStyle(.tint).monospacedDigit()
                Text(Self.inne(t, merk)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(n) * 16)
        case .kode(let t):
            VStack(alignment: .trailing, spacing: 0) {
                ScrollView(.horizontal) { Text(t).font(.system(.footnote, design: .monospaced)).padding(12) }
                Button { Utklipp.kopier(t) } label: { Image(systemName: "doc.on.doc").font(.footnote).frame(width: 40, height: 32) }.buttonStyle(.plain).foregroundStyle(.tint).accessibilityLabel("Kopier koden")
            }
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        case .sitat(let t):
            Text(Self.inne(t, merk)).padding(.leading, 12).overlay(alignment: .leading) { Capsule().fill(.tint).frame(width: 3) }
        case .tabell(let r):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    ForEach(r.indices, id: \.self) { i in
                        GridRow { ForEach(r[i].indices, id: \.self) { j in Text(Self.inne(r[i][j])).font(i == 0 ? .subheadline.weight(.semibold) : .subheadline) } }
                        if i == 0 { Divider() }
                    }
                }
            }
        case .strek: Divider()
        }
    }
}
