import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Vedtak som bilag (0.21, Tor 5.–6.12.2026: «sånt må du få med deg og foreslå»).
// Foreningen er ikke regnskapspliktig, men en utbetaling gjort på et styre- eller FU-vedtak skal ha utdraget
// fra protokollen som bilag (f.eks. reiseregninger, kjøregodtgjørelse, hotell for delegater).
// Under en banklinje (penger ut) leter appen i møtesakene (mote_saker, RPC regnskap_vedtak_sok) etter vedtak
// med samme beløp eller med navnet i banken / i Fiken. Mottakerkontoen kan tilhøre en annen enn den saken gjelder,
// så både «OPPGAVE Til: …» og Fikens motpart brukes. «Legg ved protokollutdraget» lager en PDF på telefonen
// (møte, sak, forslag og vedtak) og legger den ved linja – sammen med kvitteringene, om de finnes.

struct Vedtakstreff: Codable, Identifiable, Hashable {
    var id: String
    var nr: String?
    var tittel: String?
    var sammendrag: String?
    var forslag: String?
    var vedtak: String?
    var tekst_md: String?
    var mote: String?
    var organ: String?
    var nummer: String?
    var mote_dato: String?
    var kilde: String?
    var belop_treff: Bool?
    var navn_treff: String?
    var poeng: Int?

    var overskrift: String { [mote, nr.map { "sak \($0)" }].compactMap { $0 }.joined(separator: " · ") }

    /// Hvorfor appen tror saken hører til linja
    var hvorfor: String {
        let navn = (navn_treff ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).capitalized }
        switch (belop_treff == true, navn.isEmpty) {
        case (true, false): return "Samme beløp og navnet \(navn.joined(separator: " "))"
        case (true, true): return "Samme beløp"
        case (false, false): return "Nevner \(navn.joined(separator: " ")) – beløpet står ikke i saken"
        default: return ""
        }
    }
}

struct VedtakSeksjon: View {
    /// Hentet av banklinja med `hent` (seksjonen vises bare når noe er funnet)
    let treff: [Vedtakstreff]
    /// Kalles med filnavnet når utdraget er lagt i Fiken-innboksen
    let leggVed: (String) async -> Void

    @EnvironmentObject var store: Store
    @State private var jobber: Set<String> = []
    @State private var ferdig: Set<String> = []

    var body: some View {
            Section {
                ForEach(treff) { t in
                    NavigationLink { VedtakVisning(t: t) } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.overskrift).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                            Text(t.tittel ?? "Sak")
                            if let s = t.sammendrag ?? t.vedtak { Text(s).font(.subheadline).foregroundStyle(.secondary).lineLimit(3) }
                            Text(t.hvorfor).font(.caption.weight(.semibold))
                                .foregroundStyle(t.belop_treff == true ? .green : .orange)
                        }
                    }
                    if jobber.contains(t.id) {
                        HStack { ProgressView(); Text("Lager utdraget").foregroundStyle(.secondary) }
                    } else if ferdig.contains(t.id) {
                        Label("Protokollutdraget er lagt ved", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("Legg ved protokollutdraget", systemImage: "doc.badge.plus") { Task { await leggVedUtdrag(t) } }
                    }
                }
            } header: {
                Text("Vedtak i protokollen")
            } footer: {
                Text("Utbetalinger på et vedtak skal ha utdraget fra protokollen som bilag. Utdraget lages på telefonen og legges ved i tillegg til kvitteringene.")
            }
    }

    /// Vedtak som peker tydelig på linja: samme beløp, eller etternavnet i saken (navn fra Fiken og fra nettbanken)
    static func hent(_ linje: Banklinje, mottaker: String?) async -> [Vedtakstreff]? {
        guard linje.belop < 0 else { return [] }
        let navn = [mottaker, BanklinjeTopp.navnIBankteksten(linje.tekst)].compactMap { $0 }
        guard let d = try? await API.rpc("regnskap_vedtak_sok", ["p_belop": abs(linje.kroner), "p_dato": String(linje.dato.prefix(10)), "p_navn": navn]),
              let alle = try? JSONDecoder().decode([Vedtakstreff].self, from: d) else { return nil }
        return Array(alle.filter { $0.belop_treff == true || ($0.poeng ?? 0) >= 4 }.prefix(3))
    }

    private func leggVedUtdrag(_ t: Vedtakstreff) async {
        jobber.insert(t.id)
        defer { jobber.remove(t.id) }
        do {
            let navn = "Protokollutdrag \(t.overskrift).pdf".replacingOccurrences(of: "/", with: "-").fikenTrygg
            let pdf = VedtakPDF.lag(t)
            try await API.funksjon("last_opp", ["navn": navn, "base64": pdf.base64EncodedString(), "type": "application/pdf",
                                                "beskrivelse": ("Protokollutdrag – \(t.overskrift) – \(t.tittel ?? "")").fikenTrygg])
            await leggVed(navn)
            ferdig.insert(t.id)
        } catch {
            // Banneret øverst, som resten av føringssiden (gk-regnskap-3-02). Prøv igjen laster bare på nytt – en ny
            // opplasting etter tidsavbrudd kunne gitt utdraget to ganger i innboksen.
            store.feil = "Fiken (last_opp) tok ikke imot protokollutdraget: \(norskFeil(error))"
        }
    }
}

/// Hele saken slik den står i protokollen
struct VedtakVisning: View {
    let t: Vedtakstreff
    var body: some View {
        List {
            Section {
                if let m = t.mote { LabeledContent("Møte", value: m) }
                if let d = t.mote_dato { LabeledContent("Dato", value: datoTekst(d)) }
                if let nr = t.nr { LabeledContent("Sak", value: nr) }
            }
            if let x = t.tekst_md, !x.isEmpty { Section("Saken") { Text(x).textSelection(.enabled) } }
            if let x = t.forslag, !x.isEmpty { Section("Forslag") { Text(x).textSelection(.enabled) } }
            if let x = t.vedtak, !x.isEmpty { Section("Vedtak") { Text(x).textSelection(.enabled) } }
            if let k = t.kilde, let url = URL(string: k), url.scheme?.hasPrefix("http") == true {
                Section { Link("Åpne protokollen", destination: url) }
            }
        }
        .navigationTitle(t.tittel ?? "Vedtak")
        .tittelInline()
    }
}

/// Protokollutdraget som PDF (A4, systemskrift), laget på telefonen – ingen KI-kreditter
enum VedtakPDF {
    static func lag(_ t: Vedtakstreff) -> Data {
        let tekst = NSMutableAttributedString()
        func legg(_ s: String, _ font: UIFont, _ farge: UIColor = .black) {
            tekst.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: farge]))
        }
        legg("Utdrag fra protokoll\n", .boldSystemFont(ofSize: 16))
        legg("Lokomotivpersonalets Forening Oslo\n\n", .systemFont(ofSize: 10), .darkGray)
        legg("Møte: \(t.mote ?? "")\n", .systemFont(ofSize: 11))
        if let d = t.mote_dato { legg("Dato: \(datoTekst(d))\n", .systemFont(ofSize: 11)) }
        legg("Sak \(t.nr ?? ""): \(t.tittel ?? "")\n\n", .boldSystemFont(ofSize: 12))
        if let x = t.tekst_md, !x.isEmpty { legg(x + "\n\n", .systemFont(ofSize: 11)) }
        if let x = t.forslag, !x.isEmpty { legg("Forslag til vedtak\n", .boldSystemFont(ofSize: 11)); legg(x + "\n\n", .systemFont(ofSize: 11)) }
        if let x = t.vedtak, !x.isEmpty { legg("Vedtak\n", .boldSystemFont(ofSize: 11)); legg(x + "\n\n", .systemFont(ofSize: 11)) }
        if let k = t.kilde, !k.isEmpty { legg("Protokollen: \(k)\n", .systemFont(ofSize: 9), .darkGray) }
        return tegn(tekst)
    }

    /// Tekst som A4-PDF (flere sider ved behov). Brukes også av det interne bilaget for tilbakebetalinger.
    static func tegn(_ tekst: NSAttributedString) -> Data {
        let side = CGRect(x: 0, y: 0, width: 595, height: 842)
        let ramme = side.insetBy(dx: 50, dy: 50)
        return UIGraphicsPDFRenderer(bounds: side).pdfData { ctx in
            let lager = NSTextStorage(attributedString: tekst)
            let layout = NSLayoutManager()
            lager.addLayoutManager(layout)
            var ferdig = false
            while !ferdig {
                let boks = NSTextContainer(size: ramme.size)
                layout.addTextContainer(boks)
                let omrade = layout.glyphRange(for: boks)
                ctx.beginPage()
                layout.drawBackground(forGlyphRange: omrade, at: ramme.origin)
                layout.drawGlyphs(forGlyphRange: omrade, at: ramme.origin)
                ferdig = NSMaxRange(omrade) >= layout.numberOfGlyphs || omrade.length == 0
            }
        }
    }
}
