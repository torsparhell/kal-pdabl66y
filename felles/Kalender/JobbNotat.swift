// FELLES KALENDER (felles/Kalender) – se felles/README.md.
// Vaktene i jobbkalenderen (Tor 14.12.2026):
// - Månedsoversikten viser tittelen uten parentesen bak («Kveld (fuel)» → «Kveld»), for plassens skyld.
//   Hendelseskortet, dagslista og widgetene viser hele tittelen som før.
// - Notatene vises lesbart i hendelseskortet: turen delt på linjer, og «Fra Jobb»-delen (som JobbSynk
//   skriver) kort: det i parentesen som overskrift, strekningen og tognumrene. Oppgavelista ligger i Jobb.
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

    /// Det i parentesen bak tittelen, med stor forbokstav («Natt (hjelpelok)» → «Hjelpelok»)
    static func parentes(_ tittel: String?) -> String? {
        guard let tittel, tittel.hasSuffix(")"), let aapen = tittel.lastIndex(of: "("), aapen > tittel.startIndex else { return nil }
        let inni = tittel[tittel.index(after: aapen)..<tittel.index(before: tittel.endIndex)].trimmingCharacters(in: .whitespaces)
        guard let forste = inni.first else { return nil }
        return forste.uppercased() + inni.dropFirst()
    }

    /// «ALB → LOE → ALB» eller «tog 21572, 5070»
    static func erStrekningEllerTog(_ l: String) -> Bool {
        l.contains("→") || l.lowercased().hasPrefix("tog ")
    }

    /// «Tur 90 01:07–07:55» fra turnusen
    static func erTurLinje(_ l: String) -> Bool {
        l.range(of: "^Tur \\d", options: .regularExpression) != nil
    }

    /// Oppgaven er et tognummer («25073», «5073H») – står fram blant Utt, Klargjøring osv.
    static func erTog(_ t: String) -> Bool {
        t.range(of: "^\\d{3,5}[A-Za-z]?$", options: .regularExpression) != nil
    }

    static func erGangtid(_ tekst: String) -> Bool {
        tekst.range(of: "gangtid|\\bgang\\b", options: [.caseInsensitive, .regularExpression]) != nil
    }
}

/// Notatene til en vakt i jobbkalenderen, lesbart (iPhone og Mac)
struct JobbNotatVisning: View {
    let notater: String
    /// Tittelen på vakta: det i parentesen («Natt (hjelpelok)» → «Hjelpelok») blir overskrift (Tor 14.12.2026)
    var tittel: String? = nil

    private enum Rad: Hashable {
        case tom, overskrift(String), viktig(String), egen(String), varsel(String), avvik(String), dagsverk(String), info(String), oppgave(String)
    }

    /// Bare det som sier hva vakta er (Tor 14.12.2026: «Den listen er for lang»): det i parentesen, strekningen
    /// og tognumrene én gang. Ikke turnummer, tider, varighet eller oppgavelista – den ligger bak «Se i Jobb».
    /// Endringer i TPO som ikke er kvittert, vises fortsatt (oransje). Egne notater blir stående.
    private var rader: [Rad] {
        let (egne, jobb) = JobbNotat.del(notater)
        let egneL = JobbNotat.egneLinjer(egne).filter { !$0.isEmpty }
        var ut: [Rad] = JobbNotat.parentes(tittel).map { [Rad.overskrift($0)] } ?? []
        ut += egneL.filter(JobbNotat.erStrekningEllerTog).map { Rad.viktig($0) }
        // Mangler tog-linja fra turnusen: tognumrene fra Jobb, én gang
        if !egneL.contains(where: { $0.lowercased().hasPrefix("tog ") }) {
            var sett = Set<String>()
            let tog = jobb.filter { $0.hasPrefix("• ") }.map { String($0.dropFirst(2)) }
                .filter { JobbNotat.erTog($0) && sett.insert($0).inserted }
            if !tog.isEmpty { ut.append(.viktig("tog " + tog.joined(separator: ", "))) }
        }
        ut += egneL.filter { !JobbNotat.erStrekningEllerTog($0) && !JobbNotat.erTurLinje($0) }.map { Rad.egen($0) }
        var iAvvik = false
        for l in jobb {
            if l.isEmpty { iAvvik = false; continue }
            if l.hasPrefix("⚠️") {
                iAvvik = true
                ut.append(.tom)
                ut.append(.varsel(l.replacingOccurrences(of: "⚠️", with: "").trimmingCharacters(in: .whitespaces)))
            } else if iAvvik {
                ut.append(.avvik(l))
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
        case .overskrift(let t):
            Text(t).font(.headline)
                .fixedSize(horizontal: false, vertical: true)
        case .viktig(let t):
            Text(t).font(.subheadline.weight(.semibold).monospacedDigit())
                .fixedSize(horizontal: false, vertical: true)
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
                // Tognumrene står fram; Utt, Klargjøring o.l. vanlig; gangtid dempet (Tor 14.12.2026)
                Text(t)
                    .font(JobbNotat.erTog(t) ? .subheadline.weight(.semibold).monospacedDigit() : .subheadline)
                    .foregroundStyle(JobbNotat.erGangtid(t) ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, 2)
        }
    }
}
