// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Vaktene i jobbkalenderen (Tor 14.12.2026):
// - Månedsoversikten viser tittelen uten parentesen bak («Kveld (fuel)» → «Kveld»), for plassens skyld.
//   Hendelseskortet, dagslista og widgetene viser hele tittelen som før.
// - Notatene vises lesbart i hendelseskortet: turen delt på linjer, og «Fra Jobb»-delen (som JobbSynk
//   skriver) med dagsverket som overskrift og hver oppgave på sin egen linje – ikke en grå tekstvegg.
import SwiftUI

enum JobbNotat {
    static let startMerke = "––– Fra Jobb –––"
    static let sluttMerke = "––– slutt Jobb –––"

    /// Kalenderen er jobbkalenderen (samme regel som «Se i Jobb»)
    static func erJobb(_ kalendernavn: String?) -> Bool {
        (kalendernavn ?? "").range(of: "jobb", options: .caseInsensitive) != nil
    }

    /// Tittelen i månedsoversikten: vakter i jobbkalenderen uten parentesen bak.
    /// Titler som starter med parentes, eller bare er en parentes, røres ikke.
    static func kortTittel(_ tittel: String, kalendernavn: String?) -> String {
        guard erJobb(kalendernavn), tittel.hasSuffix(")"),
              let aapen = tittel.lastIndex(of: "("), aapen > tittel.startIndex else { return tittel }
        let kort = tittel[..<aapen].trimmingCharacters(in: .whitespaces)
        return kort.isEmpty ? tittel : kort
    }

    /// Notatene delt i egne notater og linjene i «Fra Jobb»-delen (uten merkelinjene)
    static func del(_ notater: String) -> (egne: String, jobb: [String]) {
        guard let s = notater.range(of: startMerke) else {
            return (notater.trimmingCharacters(in: .whitespacesAndNewlines), [])
        }
        let slutt = notater.range(of: sluttMerke, range: s.upperBound..<notater.endIndex)
        let blokk = notater[s.upperBound..<(slutt?.lowerBound ?? notater.endIndex)]
        var egne = notater
        egne.removeSubrange(s.lowerBound..<(slutt?.upperBound ?? notater.endIndex))
        let linjer = blokk.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        // Tomme linjer først og sist teller ikke
        let trimmet = Array(linjer.drop(while: \.isEmpty).reversed().drop(while: \.isEmpty).reversed())
        return (egne.trimmingCharacters(in: .whitespacesAndNewlines), trimmet)
    }

    /// Egne notater som linjer: «Tur 94 16:08–01:44 · ALB → LOE → ALB · tog 25073» blir tre linjer
    static func egneLinjer(_ egne: String) -> [String] {
        egne.components(separatedBy: "\n")
            .flatMap { $0.components(separatedBy: " · ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            // «Gjentas hver 6. uke» og turnusnavnet («R27 Turnus 12 L4») vises ikke på kortet (Tor 14.12.2026)
            .filter { l in
                !l.lowercased().hasPrefix("gjentas") && l.range(of: "turnus", options: .caseInsensitive) == nil
            }
    }

    static func erGangtid(_ tekst: String) -> Bool {
        tekst.range(of: "gangtid|\\bgang\\b", options: [.caseInsensitive, .regularExpression]) != nil
    }
}

/// Notatene til en vakt i jobbkalenderen, lesbart (iPhone og Mac)
struct JobbNotatVisning: View {
    let notater: String

    private enum Rad: Hashable {
        case tom, egen(String), varsel(String), avvik(String), dagsverk(String), info(String), oppgave(String)
    }

    private var rader: [Rad] {
        let (egne, jobb) = JobbNotat.del(notater)
        var ut: [Rad] = JobbNotat.egneLinjer(egne).map { $0.isEmpty ? .tom : .egen($0) }
        if !egne.isEmpty && !jobb.isEmpty { ut.append(.tom) }
        var iAvvik = false
        for l in jobb {
            if l.isEmpty { iAvvik = false; ut.append(.tom); continue }
            if l.hasPrefix("⚠️") {
                iAvvik = true
                ut.append(.varsel(l.replacingOccurrences(of: "⚠️", with: "").trimmingCharacters(in: .whitespaces)))
            } else if iAvvik {
                ut.append(.avvik(l))
            } else if l.hasPrefix("Dagsverk") {
                // Dagsverknummeret vises ikke – Tor trenger det ikke (14.12.2026)
                continue
            } else if l.hasPrefix("• ") {
                ut.append(.oppgave(String(l.dropFirst(2))))
            } else {
                ut.append(.info(l))
            }
        }
        return ut
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(Array(rader.enumerated()), id: \.offset) { _, rad in
                visning(rad)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func visning(_ rad: Rad) -> some View {
        switch rad {
        case .tom:
            Color.clear.frame(height: 4)
        case .egen(let t):
            Text(t).font(.footnote).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .varsel(let t):
            Label(t, systemImage: "exclamationmark.triangle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        case .avvik(let t):
            Text(t).font(.footnote).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        case .dagsverk(let t):
            Text(t).font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
        case .info(let t):
            Text(t).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        case .oppgave(let t):
            // Hver oppgave på sin egen linje; gangtid dempet så arbeidet står fram
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.tint)
                    .opacity(JobbNotat.erGangtid(t) ? 0.35 : 1)
                Text(t)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(JobbNotat.erGangtid(t) ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        }
    }
}
