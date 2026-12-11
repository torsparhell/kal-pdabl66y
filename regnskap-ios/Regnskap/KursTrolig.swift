import SwiftUI

// MARK: - Trolige banklinjer og kjøp for det som mangler på et kurs (Tor 11.12.2026, skisse v2)
//
// Tor: «hvis det oftest går ut 2000 kr til Peppes den samme kvelden og det ligger en banklinje på 2856,54 hos Olivia
// den kvelden, så henger de trolig sammen». Matchingen går derfor på sted og dag, ikke på beløpet.
// Forslaget står rett under den oransje raden («Middag er ikke kommet inn») og viser fire statuser: om linja er
// ført i Fiken, om den har vedlegg, om den er merket for viderefakturering og om den er fakturert/betalt.

/// Et ført kjøp som ikke er en kurskostnad (ikke på 6864) – kan være lunsj/middag/hotell ført et annet sted
struct KandidatKjop: Codable, Hashable, Identifiable {
    let handel: Int
    let dato: String
    let leverandor: String?
    let tekst: String?
    let konto: String?
    let belop: Double
    let vedlegg: Int
    let fra: String?
    var id: Int { handel }
    var navn: String { leverandor == "cash_purchase" || leverandor == nil ? (tekst ?? "Kjøp") : leverandor! }
}

/// Viderefakturering for et kjøp, med fakturaen hvis den er laget
struct KandidatVf: Codable, Hashable {
    let kunde: String
    let fakturert: Bool
    let utkast: Bool
    let faktura: Int?
}

struct Trolig: Identifiable, Hashable {
    enum Kilde: Hashable { case linje(Banklinje), kjop(KandidatKjop) }
    let kilde: Kilde
    let kategori: Kurs.Kategori
    let sted: String
    let dato: Date
    let belop: Double
    let grunn: String
    var id: String {
        switch kilde {
        case .linje(let l): "l\(l.id)"
        case .kjop(let k): "k\(k.handel)"
        }
    }
}

enum TroligFinner {
    /// Ord som viser at et kjøp gjelder noe annet enn et kurs (Tor 11.12.2026: «19.11 var internt møte»)
    static let annet = ["møte", "streik", "årsfest", "årsmøte", "pensjonist", "curling", "gave", "kontingent", "frikjøp",
                        "leie", "lisens", "kino", "julebord", "quiz", "konferanse", "jubileum", "blomster", "premie"]
    /// Kortkjøp som aldri er mat eller hotell
    static let ikkeMat = ["power", "jernia", "clas ohl", "google", "arahoster", "temu", "wp-", "elkjop", "elkjøp",
                          "apple", "microsoft", "adobe", "ikea", "biltema", "europris", "fardal", "posten", "vinmonopol"]

    static func erAnnet(_ t: String) -> Bool {
        let l = t.lowercased()
        return !l.contains("kurs") && annet.contains { l.contains($0) }
    }

    /// Kjøpsdatoen i bankteksten («VISA VARE *3668 11.11 …», «VARER 14.10 …»), ellers bokføringsdatoen
    static func kjopsdag(_ l: Banklinje) -> Date? {
        guard let bokfort = dag(l.dato) else { return nil }
        guard let r = l.tekst.range(of: #"\b(\d{2})\.(\d{2})\b"#, options: .regularExpression) else { return bokfort }
        let deler = l.tekst[r].split(separator: ".").compactMap { Int($0) }
        guard deler.count == 2, (1...31).contains(deler[0]), (1...12).contains(deler[1]) else { return bokfort }
        var c = Calendar.current.dateComponents([.year], from: bokfort)
        c.day = deler[0]; c.month = deler[1]
        guard var d = Calendar.current.date(from: c) else { return bokfort }
        if d > bokfort.addingTimeInterval(86400 * 2) { d = Calendar.current.date(byAdding: .year, value: -1, to: d) ?? d }
        return d
    }

    /// Kursdagene. Listekurs er to dager selv om kalenderen bare har én – da kan den andre dagen være dagen før eller etter.
    static func dager(_ k: Kurs) -> [Date] {
        let cal = Calendar.current
        let s = cal.startOfDay(for: k.start)
        var ut = (0..<k.dager).compactMap { cal.date(byAdding: .day, value: $0, to: s) }
        if k.type == "listekurs" && cal.isDate(k.start, inSameDayAs: k.slutt), let f = cal.date(byAdding: .day, value: -1, to: s) {
            ut.insert(f, at: 0)
        }
        return ut
    }

    /// Passer en kostnad på denne dagen inn som kategorien som mangler?
    static func passer(_ kat: Kurs.Kategori, funnet: Kurs.Kategori, tekst: String, dato: Date, kurs: Kurs, kort: Bool) -> String? {
        let cal = Calendar.current
        switch kat {
        case .hotell:
            guard funnet == .hotell else { return nil }
            let fra = cal.date(byAdding: .day, value: -10, to: kurs.start)!
            let til = cal.date(byAdding: .day, value: 45, to: kurs.slutt)!
            guard dato >= fra && dato <= til else { return nil }
            return "hotell rundt kurset"
        case .lunsj, .middag:
            guard dager(kurs).contains(where: { cal.isDate($0, inSameDayAs: dato) }) else { return nil }
            let l = tekst.lowercased()
            if funnet == kat { return kat == .middag ? "samme kveld som kurset" : "på en kursdag" }
            // Ukjent sted kjøpt med kort samme dag: trolig mat (Tor: Olivia i stedet for Peppes)
            if funnet == .annet && kort && !ikkeMat.contains(where: { l.contains($0) }) {
                return kat == .middag ? "samme kveld som kurset" : "på en kursdag"
            }
            return nil
        default:
            return nil
        }
    }

    /// Kategoriene som mangler: det som pleier å komme, minus det som er ført
    static func mangler(_ k: Kurs) -> [Kurs.Kategori] {
        k.forventet.filter { $0.0 != .snacks }.compactMap { kat, antall in
            k.kostnader.filter { $0.kategori == kat }.count < antall ? kat : nil
        }
    }

    /// Førte kjøp som trolig hører til det som mangler på kurset
    static func kjop(_ alle: [KandidatKjop], kurs: Kurs, brukt: Set<Int>) -> [Kurs.Kategori: [Trolig]] {
        var ut: [Kurs.Kategori: [Trolig]] = [:]
        let mangel = mangler(kurs)
        guard !mangel.isEmpty else { return ut }
        for k in alle where !brukt.contains(k.handel) {
            guard let d = dag(k.dato) else { continue }
            let tekst = (k.tekst ?? "") + " " + (k.leverandor ?? "")
            guard !erAnnet(tekst) else { continue }
            let funnet = Kurs.kategori(tekst: k.tekst ?? "", leverandor: k.leverandor == "cash_purchase" ? "" : (k.leverandor ?? ""))
            for kat in mangel {
                if let g = passer(kat, funnet: funnet, tekst: tekst, dato: d, kurs: kurs, kort: false) {
                    ut[kat, default: []].append(Trolig(kilde: .kjop(k), kategori: kat, sted: k.navn, dato: d, belop: k.belop, grunn: g))
                    break
                }
            }
        }
        return ut
    }

    /// Banklinjer som ikke er ført, og som trolig hører til det som mangler på kurset
    static func linjer(_ alle: [Banklinje], kurs: Kurs) -> [Kurs.Kategori: [Trolig]] {
        var ut: [Kurs.Kategori: [Trolig]] = [:]
        let mangel = mangler(kurs)
        guard !mangel.isEmpty else { return ut }
        for l in alle where !l.ignorert && l.belop < 0 {
            guard let d = kjopsdag(l) else { continue }
            let tekst = l.tekst + " " + l.tittel + " " + (l.mottaker ?? "")
            let u = l.tekst.uppercased()
            let kort = u.contains("VISA VARE") || u.hasPrefix("VARER")
            let funnet = Kurs.kategori(tekst: l.tekst + " " + l.tittel, leverandor: l.mottaker ?? "")
            // Middag før lunsj: et ukjent sted samme dag er oftest middagen
            for kat in mangel.filter({ $0 == .middag }) + mangel.filter({ $0 != .middag }) {
                if let g = passer(kat, funnet: funnet, tekst: tekst, dato: d, kurs: kurs, kort: kort) {
                    let sted = (l.mottaker?.isEmpty == false ? l.mottaker! : kortnavn(l.tekst))
                    ut[kat, default: []].append(Trolig(kilde: .linje(l), kategori: kat, sted: sted, dato: d, belop: abs(l.belop), grunn: g))
                    break
                }
            }
        }
        return ut
    }

    /// «VISA VARE *3668 11.11 NOK 2868.00 BANH MI XO Kurs: 1.0000» → «BANH MI XO»
    static func kortnavn(_ t: String) -> String {
        var s = t
        if let r = s.range(of: #"NOK [\d.]+ "#, options: .regularExpression) { s = String(s[r.upperBound...]) }
        else if let r = s.range(of: #"^VARER \d{2}\.\d{2} "#, options: .regularExpression) { s = String(s[r.upperBound...]) }
        if let r = s.range(of: " Kurs:") { s = String(s[..<r.lowerBound]) }
        return s.trimmingCharacters(in: .whitespaces)
    }
}

// MARK: - Visning

/// Én statuslinje i forslagskortet
private struct TroligStatus: View {
    let navn: String
    let verdi: String
    let symbol: String?
    let farge: Color
    var body: some View {
        HStack {
            Text(navn).foregroundStyle(.secondary)
            Spacer(minLength: 8)
            if let symbol { Image(systemName: symbol).foregroundStyle(farge).accessibilityHidden(true) }
            Text(verdi).foregroundStyle(farge).multilineTextAlignment(.trailing)
        }
        .font(.footnote)
        .padding(.vertical, 3)
        .overlay(alignment: .top) { Divider() }
        .accessibilityElement(children: .combine)
    }
}

/// Blågrønt kort under en oransje mangel-rad: «Trolig denne», med status og knappen som gjør det som gjenstår
struct TroligKort<Knapp: View>: View {
    let t: Trolig
    let statuser: [(String, String, String?, Color)]
    @ViewBuilder let knapp: () -> Knapp

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Trolig denne · \(t.grunn)").font(.caption.weight(.semibold)).foregroundStyle(.teal)
            HStack(alignment: .firstTextBaseline) {
                Text("\(t.sted) · \(t.dato.formatted(.dateTime.day().month(.twoDigits)))")
                    .font(.subheadline.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(kr(t.belop)).font(.subheadline.weight(.semibold)).monospacedDigit().fixedSize()
            }
            .padding(.bottom, 4)
            ForEach(statuser.indices, id: \.self) { i in
                TroligStatus(navn: statuser[i].0, verdi: statuser[i].1, symbol: statuser[i].2, farge: statuser[i].3)
            }
            knapp()
                .font(.subheadline.weight(.semibold))
                .padding(.top, 6)
        }
        .padding(12)
        .background(Color.teal.opacity(0.12), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.teal.opacity(0.5), lineWidth: 0.5))
        .padding(.leading, 42)
        .listRowBackground(Color.orange.opacity(0.10))
    }
}
