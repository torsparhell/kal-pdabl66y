import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// Tilbakebetaling (Tor 7.12.2026: en leverandør satte inn beløpet igjen uten kreditnota eller e-post – det var pengene
// tilbake for T-skjortene som ble betalt to ganger. «Lag en god løsning for dette»).
//
// En innbetaling fra en leverandør som foreningen har betalt samme beløp til, er nesten alltid pengene tilbake.
// RPC-en regnskap_tilbakebetaling finner kjøpet i Fiken (og om det var betalt to ganger). Under banklinja vises
// sammenhengen, og «Før som tilbakebetaling» gjør alt på én gang:
//  1. Lager et internt bilag (PDF på telefonen) som forklarer hva pengene er, og velger det som bilag.
//     Leverandører sender sjelden kreditnota når de bare setter pengene tilbake.
//  2. Inntekten føres på 3900 (samme vei som Vipps – den Fiken godtar for innbetalinger), og flyttes rett etter
//     med en fri postering til kontoen kjøpet ble ført på. Da står kostnaden riktig, og banklinja er kvittert ut.

struct Tilbakebetalingstreff: Codable, Hashable {
    var purchase_id: Int
    var nummer: String?
    var dato: String?
    var leverandor: String
    var fakturanr: String?
    var konto: String?
    var tekst: String?
    var betalt_dato: String?
    var betalt_belop: Double?
    var dobbel: Bool?
    var annet_kjop_id: Int?
    var annet_nummer: String?
    var annet_fakturanr: String?
    var annet_konto: String?
    var annet_betalt_dato: String?
    var utlegg_merknad: String?
    /// Tor 11.12.2026: innbetalingen hører til en utbetaling med samme beløp (koblet med interne bilag, f.eks. et
    /// privat kjøp på foreningens kort som ble betalt tilbake). Bilaget finnes alt – det skal ikke lages et nytt.
    var har_bilag: Bool?

    var erDobbel: Bool { dobbel == true }
    var erPar: Bool { har_bilag == true }
    /// Første linje av kjøpsteksten (EHF-tekstene er lange)
    var kortTekst: String? {
        tekst?.split(whereSeparator: \.isNewline).first
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " :.")) }
            .flatMap { $0.isEmpty ? nil : $0 }
    }
    var fakturaTekst: String { fakturanr.map { "faktura \($0)" } ?? "kjøpet \(datoTekst(dato))" }

    /// Beskrivelsen som føres i Fiken
    var beskrivelse: String {
        erDobbel ? "Tilbakebetaling fra \(leverandor) – \(fakturaTekst) betalt to ganger"
                 : "Tilbakebetaling fra \(leverandor) – \(fakturaTekst)"
    }
}

enum Tilbakebetaling {
    /// Kontoen innbetalingen føres på før den flyttes til kjøpets konto (samme vei som Vipps → Arrangementer)
    static let mellomkonto = "3900"

    /// Kjøpet pengene kom tilbake for – bare for innbetalinger, og bare når navnet og beløpet stemmer
    static func hent(_ linje: Banklinje, navn: [String?]) async -> Tilbakebetalingstreff? {
        guard linje.belop > 0 else { return nil }
        let alle = (navn + [linje.mottaker, BanklinjeTopp.navnIBankteksten(linje.tekst), linje.tittel])
            .compactMap { $0?.trimmingCharacters(in: .whitespaces) }
            .filter { $0.count >= 3 && $0.lowercased() != "ukjent" }
        guard !alle.isEmpty,
              let d = try? await API.rpc("regnskap_tilbakebetaling",
                                         ["p_belop": linje.belop, "p_dato": String(linje.dato.prefix(10)), "p_navn": Array(Set(alle))]),
              let liste = try? JSONDecoder().decode([Tilbakebetalingstreff].self, from: d) else { return nil }
        // Betalt to ganger: det er den siste betalingen som var for mye. Ellers det nyeste kjøpet med samme beløp.
        return liste.first
    }

    /// Det interne bilaget: hva pengene er, og hvilke betalinger de hører til
    static func pdf(_ t: Tilbakebetalingstreff, linje: Banklinje) -> Data {
        let tekst = NSMutableAttributedString()
        func legg(_ s: String, _ font: UIFont, _ farge: UIColor = .black) {
            tekst.append(NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: farge]))
        }
        let vanlig = UIFont.systemFont(ofSize: 11), fet = UIFont.boldSystemFont(ofSize: 11)
        legg("Internt bilag – tilbakebetaling\n", .boldSystemFont(ofSize: 16))
        legg("Lokomotivpersonalets Forening Oslo\n\n", .systemFont(ofSize: 10), .darkGray)
        legg("Innbetaling\n", fet)
        legg("\(kr(linje.kroner)) fra \(t.leverandor), \(datoTekst(linje.dato)).\n", vanlig)
        if !linje.tekst.isEmpty { legg("Teksten i nettbanken: \(linje.tekst)\n", vanlig) }
        legg("\n", vanlig)
        legg("Hva pengene er\n", fet)
        if t.erDobbel {
            legg("Foreningen betalte samme regning to ganger til \(t.leverandor):\n", vanlig)
            legg("• \(datoTekst(t.annet_betalt_dato)): \(t.annet_fakturanr.map { "faktura \($0)" } ?? "første betaling"), ført på konto \(t.annet_konto ?? "?")\n", vanlig)
            legg("• \(datoTekst(t.betalt_dato)): \(t.fakturaTekst), \(kr(t.betalt_belop)), ført på konto \(t.konto ?? "?")\n", vanlig)
            legg("\(t.leverandor) har betalt tilbake det som var betalt for mye. Det kom ingen kreditnota.\n", vanlig)
        } else {
            legg("Tilbakebetaling av \(t.fakturaTekst) fra \(t.leverandor), betalt \(datoTekst(t.betalt_dato)) (\(kr(t.betalt_belop))).\n", vanlig)
            legg("Det kom ingen kreditnota.\n", vanlig)
        }
        if let k = t.kortTekst { legg("Kjøpet gjaldt: \(k)\n", vanlig) }
        legg("\n", vanlig)
        legg("Føring\n", fet)
        legg("Innbetalingen føres tilbake på konto \(t.konto ?? "?"), samme konto som betalingen den gjelder.\n", vanlig)
        legg("Fiken-kjøp: \(t.nummer ?? String(t.purchase_id))\(t.annet_kjop_id.map { " og \(t.annet_nummer ?? String($0))" } ?? "")\n\n", vanlig)
        legg("Laget i Regnskap \(Date().formatted(date: .numeric, time: .omitted)) av kassereren.\n", .systemFont(ofSize: 9), .darkGray)
        return VedtakPDF.tegn(tekst)
    }

    static func filnavn(_ t: Tilbakebetalingstreff, linje: Banklinje) -> String {
        "Internt bilag tilbakebetaling \(t.leverandor) \(String(linje.dato.prefix(10))).pdf".fikenTrygg
    }
}

/// Under en innbetaling: hva pengene trolig er, og én knapp som fører dem
struct TilbakebetalingSeksjon: View {
    let t: Tilbakebetalingstreff
    let linje: Banklinje
    /// Satt når Tor har valgt å føre linja som tilbakebetaling
    let valgt: Bool
    let bruk: () async -> Void
    let angre: () -> Void

    @State private var jobber = false

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 6) {
                Label(t.erPar ? "Hører sammen med utbetalingen \(kortDato(t.betalt_dato))"
                      : t.erDobbel ? "Pengene tilbake for en dobbel betaling" : "Pengene tilbake fra \(t.leverandor)",
                      systemImage: "arrow.uturn.backward.circle.fill")
                    .font(.subheadline.weight(.semibold)).foregroundStyle(.green)
                if t.erPar {
                    Text("Samme beløp ut \(kortDato(t.betalt_dato)) (\(t.leverandor)) og inn her. Føres tilbake på samme konto, så de to går i null i resultatregnskapet.")
                } else if t.erDobbel {
                    Text("\(t.leverandor) ble betalt to ganger for det samme: \(kortDato(t.annet_betalt_dato)) og \(kortDato(t.betalt_dato)) (\(t.fakturaTekst)). Denne innbetalingen har samme beløp som den siste betalingen.")
                } else {
                    Text("Samme beløp som \(t.fakturaTekst), betalt \(kortDato(t.betalt_dato)).")
                }
                if !t.erPar, let k = t.kortTekst { Text(k).font(.footnote).foregroundStyle(.secondary) }
            }
            .padding(.vertical, 2)
            LabeledContent("Føres tilbake på") { KontoMerke(kode: t.konto ?? "?") }
            if valgt {
                Label(t.erPar ? "Føres tilbake på \(t.konto ?? "utbetalingens konto")" : "Internt bilag laget og valgt",
                      systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                Button(t.erPar ? "Ikke før den tilbake på \(t.konto ?? "samme konto")" : "Ikke tilbakebetaling likevel",
                       systemImage: "xmark.circle", action: angre)
                    .foregroundStyle(.secondary)
            } else if jobber {
                HStack { ProgressView(); Text("Lager det interne bilaget …").foregroundStyle(.secondary) }
            } else {
                Button {
                    Task { jobber = true; await bruk(); jobber = false }
                } label: {
                    HStack(spacing: 6) { Image(systemName: "arrow.uturn.backward"); Text(t.erPar ? "Før tilbake på \(t.konto ?? "samme konto")" : "Før som tilbakebetaling").multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
        } header: {
            Text("Tilbakebetaling")
        } footer: {
            Text(valgt
                 ? "Inntekten føres på \(Tilbakebetaling.mellomkonto) og flyttes rett etter til \(t.konto ?? "kjøpets konto") med en fri postering, samme vei som Vipps. Da blir kostnaden riktig."
                 : t.erPar ? "Bilaget er alt valgt. Ingenting føres før du trykker ✓."
                 : "Leverandører sender sjelden kreditnota når de bare setter pengene tilbake. Knappen lager et internt bilag som forklarer hva pengene er, og velger det. Ingenting føres før du trykker ✓.")
        }
    }
}
