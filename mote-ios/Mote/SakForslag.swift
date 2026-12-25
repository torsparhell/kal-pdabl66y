import SwiftUI

// Forslagene i en sak og det som er nytt i saken (Tor 10.12.2026, skisse «A+B»):
// én liste, gruppert på tema, med farge for innstillingen (grønn vedtas, rød avvises, oransje åpent).
// Hver rad sier hvem og hva, og folder seg ut der den står med begrunnelse, ny tekst og originalen.
// Brukes både i SakView (iPhone og klassisk Mac) og i saken på Magasin-siden (Mac).

/// Hvem mener hva i saken – laget av Claude (timekjøringen) fra sakspapirene og e-post.
struct OversiktTema: Codable, Hashable, Identifiable {
    var tema: String
    var forslag: [OversiktForslag]
    var id: String { tema }
}

struct OversiktForslag: Codable, Hashable, Identifiable {
    var nr: String?
    var hvem: String?
    var tittel: String
    var innstilling: String?   // vedtas | avvises | apent
    var begrunnelse: String?
    var ny_tekst: String?
    var side: Int?
    var id: String { (nr ?? "") + tittel }

    enum Innstilling { case vedtas, avvises, apent }
    var art: Innstilling {
        switch (innstilling ?? "").lowercased() {
        case "vedtas": .vedtas
        case "avvises": .avvises
        default: .apent
        }
    }
    var farge: Color {
        switch art { case .vedtas: .green; case .avvises: .gray; case .apent: .orange }
    }
    var innstillingTekst: String {
        switch art { case .vedtas: "Innstilt: vedtas"; case .avvises: "Innstilt: avvises"; case .apent: "Ingen innstilling" }
    }
}

/// Tellingen øverst: «17 vedtas · 17 avvises · 1 åpent» i farger.
struct ForslagTelling: View {
    let oversikt: [OversiktTema]
    var body: some View {
        let alle = oversikt.flatMap(\.forslag)
        let v = alle.filter { $0.art == .vedtas }.count
        let a = alle.filter { $0.art == .avvises }.count
        let o = alle.filter { $0.art == .apent }.count
        // Med stor skrift står brikkene under hverandre i stedet for å klemmes til høye bobler
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { brikker(v, a, o) }.fixedSize()
            VStack(alignment: .leading, spacing: 8) { brikker(v, a, o) }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func brikker(_ v: Int, _ a: Int, _ o: Int) -> some View {
        if v > 0 { Brikke(tekst: "\(v) vedtas", farge: .green) }
        if a > 0 { Brikke(tekst: "\(a) avvises", farge: .gray) }
        if o > 0 { Brikke(tekst: "\(o) åpent", farge: .orange) }
    }

    private struct Brikke: View {
        let tekst: String
        let farge: Color
        var body: some View {
            Text(tekst).font(.subheadline.weight(.semibold)).foregroundStyle(farge)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(farge.opacity(0.15), in: .capsule)
        }
    }
}

/// Ett forslag: farget prikk, kort tittel og hvem. Folder seg ut med begrunnelse, ny tekst og originalen.
struct ForslagRad: View {
    let forslag: OversiktForslag
    /// Dokumentet forslagene står i (sakspapirene), åpnes fra «Vis i originalen»
    let original: Dokument?
    @State private var apen = false

    var body: some View {
        DisclosureGroup(isExpanded: $apen) {
            VStack(alignment: .leading, spacing: 10) {
                if let b = forslag.begrunnelse, !b.isEmpty {
                    Text(forslag.art == .apent ? b : "\(forslag.innstillingTekst). \(b)")
                        .font(.subheadline)
                        .foregroundStyle(forslag.farge)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(forslag.farge.opacity(0.12), in: .rect(cornerRadius: 10))
                } else {
                    Text(forslag.innstillingTekst).font(.subheadline).foregroundStyle(forslag.farge)
                }
                if let t = forslag.ny_tekst, !t.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Ny tekst").font(.caption).foregroundStyle(.secondary)
                        Text("«\(t)»").textSelection(.enabled)
                    }
                }
                if let original {
                    DokumentApner(dok: original) {
                        Label(forslag.side.map { "Vis i originalen, side \($0)" } ?? "Vis i originalen", systemImage: "doc.text")
                    }
                }
            }
            .padding(.vertical, 4)
        } label: {
            HStack(spacing: 12) {
                Circle().fill(forslag.farge).frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(forslag.tittel)
                    Text([forslag.hvem, forslag.nr].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(forslag.innstillingTekst)
        }
    }
}

/// Én ting som er nytt i saken: hva det er og hvem som sendte det. Folder seg ut med sammendraget og originalen.
struct EndringRad: View {
    let endring: Endring
    let dok: Dokument?
    @State private var apen = false

    private var hvem: String? {
        dok?.avsender.map { $0.components(separatedBy: " <").first ?? $0 }.map { $0.trimmingCharacters(in: .whitespaces) }
    }
    private var dato: String {
        if let d = dok.flatMap({ Dato.les($0.mottatt) }) {
            return d.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Locale(identifier: "nb_NO")))
        }
        // Uten dokument har endringen bare datoen fra serveren («2026-12-25») – vis den på norsk
        let raa = endring.dato ?? ""
        guard let d = Dato.les(raa) ?? Dato.lesDag(raa) else { return raa }
        return d.formatted(.dateTime.day().month(.abbreviated).locale(Locale(identifier: "nb_NO")))
    }

    var body: some View {
        DisclosureGroup(isExpanded: $apen) {
            VStack(alignment: .leading, spacing: 10) {
                if let s = dok?.sammendrag, !s.isEmpty {
                    OppdeltTekst(tekst: s)
                }
                if let dok {
                    DokumentApner(dok: dok) {
                        Label("Vis originalen: \(dok.filnavn)", systemImage: dok.symbol)
                    }
                } else {
                    Text("Originalen er ikke lagt inn i Møter.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
                VStack(alignment: .leading, spacing: 2) {
                    Text(endring.hva ?? "Endret")
                    Text([hvem, dato].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
        }
    }
}

extension Store {
    /// Dokumentet en endring peker på, også fra et annet møte (utsatte saker).
    func dokument(_ id: String?) -> Dokument? {
        guard let id else { return nil }
        for liste in dokumenter.values { if let d = liste.first(where: { $0.id == id }) { return d } }
        return nil
    }

    /// Sakspapiret forslagene står i: det største PDF-/tekstvedlegget til saken.
    func originalForForslag(_ sak: Sak) -> Dokument? {
        let egne = (dokumenter[sak.mote_id] ?? []).filter { $0.sak_id == sak.id }
        return egne.first { $0.symbol == "doc.richtext" } ?? egne.first
    }
}
