import SwiftUI

// Lesbar EHF (1.35, funksjonsgjennomgangen 12.12.2026): EHF-fakturaer er XML (UBL), og Hurtigvisning viser dem som
// rå tekst. Er bilaget en EHF-faktura eller -kreditnota, vises det som en enkel fakturaside i stedet, med «Vis rå fil»
// nederst. ALLE bilagsvisningene bruker `BilagFilVisning` – lag aldri en egen visning av en bilagsfil.
// Leseren bruker bare Foundation og kan flyttes til felles/ når Brev eller Mac-appene trenger den.
// Den leser bare for visning: ingenting her brukes til føring, kobling eller sending til Fiken.

/// Det som vises fra en EHF-faktura. Felt som mangler i fila, er nil og vises ikke.
struct EHFFaktura: Sendable {
    struct Linje: Sendable {
        var navn: String?
        var beskrivelse: String?
        /// Linjebeløpet (LineExtensionAmount) – uten mva
        var belop: Double?
        var antall: Double?
        var pris: Double?
    }
    var kreditnota = false
    var leverandor: String?
    var orgnr: String?
    var nummer: String?
    var dato: String?
    var forfall: String?
    var kid: String?
    var valuta: String?
    var linjer: [Linje] = []
    var utenMva: Double?
    var mva: Double?
    /// PayableAmount – det som skal betales
    var sum: Double?
}

/// Leser UBL Invoice/CreditNote (EHF 2 og 3, Peppol BIS). Tåler alle prefiks (cbc:, cac:, ingen), fordi den ser på
/// navnerommet og det lokale elementnavnet. Gir nil for alt som ikke er en slik faktura.
final class EHFLeser: NSObject, XMLParserDelegate {
    /// Begynner fila med «<» (etter BOM og blanke)? Billig sjekk, så PDF-er og bilder aldri sendes til XML-leseren.
    static func serUtSomXML(_ url: URL) -> Bool {
        guard let h = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? h.close() }
        guard let d = try? h.read(upToCount: 64) else { return false }
        var b = [UInt8](d)
        if b.starts(with: [0xEF, 0xBB, 0xBF]) { b.removeFirst(3) }
        guard let forste = b.first(where: { $0 != 0x20 && $0 != 0x09 && $0 != 0x0A && $0 != 0x0D }) else { return false }
        return forste == 0x3C
    }

    static func les(_ url: URL) -> EHFFaktura? {
        guard let data = try? Data(contentsOf: url), data.count < 20_000_000 else { return nil }
        return les(data)
    }

    static func les(_ data: Data) -> EHFFaktura? {
        let leser = EHFLeser()
        let p = XMLParser(data: data)
        p.shouldProcessNamespaces = true
        p.delegate = leser
        p.parse()   // En fil som er kuttet eller har feil, gir det som ble lest før feilen
        guard leser.funnet else { return nil }
        let f = leser.f
        // Uten noe av dette er det ikke en faktura vi kan vise bedre enn den rå fila
        guard f.leverandor != nil || f.nummer != nil || f.sum != nil else { return nil }
        return f
    }

    private var f = EHFFaktura()
    private var funnet = false
    private var ferdig = false
    /// Elementene fra og med Invoice/CreditNote (lokale navn)
    private var sti: [String] = []
    private var tekst = ""
    private var samler = true
    private var attributter: [String: String] = [:]
    private var linje: EHFFaktura.Linje?
    private var juridiskNavn: String?
    private var forfallBetaling: String?

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        if sti.isEmpty {
            // Selve fakturaen: rota, eller pakket inn i en konvolutt (StandardBusinessDocument)
            guard !ferdig, elementName == "Invoice" || elementName == "CreditNote",
                  (namespaceURI ?? "").hasPrefix("urn:oasis:names:specification:ubl:schema:xsd:") else { return }
            funnet = true
            f.kreditnota = elementName == "CreditNote"
            sti = [elementName]
            return
        }
        sti.append(elementName)
        tekst = ""
        attributter = attributeDict
        // PDF-en som ligger inni fila (base64) kan være flere MB – den leses ikke
        samler = elementName != "EmbeddedDocumentBinaryObject"
        if sti.count == 2, elementName == "InvoiceLine" || elementName == "CreditNoteLine" { linje = EHFFaktura.Linje() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if !sti.isEmpty, samler { tekst += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        guard !sti.isEmpty else { return }
        let n = sti.count
        let verdi = tekst.trimmingCharacters(in: .whitespacesAndNewlines)
        let tall = Double(verdi)
        let gren = n >= 2 ? sti[1] : ""
        let forelder = n >= 2 ? sti[n - 2] : ""
        if n == 2, !verdi.isEmpty {
            switch elementName {
            case "ID": f.nummer = verdi
            case "IssueDate": f.dato = verdi
            case "DueDate": f.forfall = verdi
            case "DocumentCurrencyCode": f.valuta = verdi
            default: break
            }
        } else if gren == "AccountingSupplierParty", !verdi.isEmpty {
            if forelder == "PartyName", elementName == "Name" { f.leverandor = verdi }
            else if forelder == "PartyLegalEntity", elementName == "RegistrationName" { juridiskNavn = verdi }
            else if forelder == "PartyLegalEntity", elementName == "CompanyID" { f.orgnr = verdi }
        } else if gren == "PaymentMeans", n == 3, !verdi.isEmpty {
            if elementName == "PaymentID", f.kid == nil { f.kid = verdi }
            else if elementName == "PaymentDueDate", forfallBetaling == nil { forfallBetaling = verdi }
        } else if gren == "LegalMonetaryTotal", n == 3 {
            if elementName == "PayableAmount" {
                f.sum = tall
                if f.valuta == nil, let v = attributter["currencyID"], !v.isEmpty { f.valuta = v }
            } else if elementName == "TaxExclusiveAmount" { f.utenMva = tall }
        } else if gren == "TaxTotal", n == 3, elementName == "TaxAmount" {
            if f.mva == nil { f.mva = tall }
        } else if gren == "InvoiceLine" || gren == "CreditNoteLine" {
            if n == 2 {
                if let l = linje, l.navn != nil || l.beskrivelse != nil || l.belop != nil { f.linjer.append(l) }
                linje = nil
            } else if n == 3 {
                if elementName == "LineExtensionAmount" { linje?.belop = tall }
                else if elementName == "InvoicedQuantity" || elementName == "CreditedQuantity" { linje?.antall = tall }
            } else if n == 4, forelder == "Item", !verdi.isEmpty {
                if elementName == "Name" { linje?.navn = verdi }
                else if elementName == "Description" { linje?.beskrivelse = verdi }
            } else if n == 4, forelder == "Price", elementName == "PriceAmount" {
                linje?.pris = tall
            }
        }
        sti.removeLast()
        tekst = ""
        samler = true
        if sti.isEmpty {
            ferdig = true
            if f.leverandor == nil { f.leverandor = juridiskNavn }
            if f.forfall == nil { f.forfall = forfallBetaling }
        }
    }
}

// MARK: - Visning

/// Bilagsfila slik den vises overalt i appen: EHF som lesbar faktura, alt annet i Hurtigvisning som før.
struct BilagFilVisning: View {
    let url: URL
    private let kanVaereEHF: Bool
    @State private var ehf: EHFFaktura?
    @State private var lest = false

    init(url: URL) {
        self.url = url
        kanVaereEHF = EHFLeser.serUtSomXML(url)
    }

    var body: some View {
        Group {
            if let ehf {
                EHFFakturaListe(f: ehf, url: url)
            } else if !kanVaereEHF || lest {
                Hurtigvisning(url: url).ignoresSafeArea(edges: .bottom)
            } else {
                ProgressView("Leser fakturaen")
            }
        }
        // Skisse 6 (Tor 12.12.2026): «Del» på alle bilagsvisningene – systemets delingsark med fila som alt ligger i tmp
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: url) { Label("Del", systemImage: "square.and.arrow.up") }
            }
        }
        .task(id: url) {
            guard kanVaereEHF else { return }
            let u = url
            let f = await Task.detached(priority: .userInitiated) { EHFLeser.les(u) }.value
            ehf = f
            lest = true
        }
    }
}

/// Fiken-bilag og -vedlegg hentet med `FilHenter`, vist med `BilagFilVisning` (lesbar EHF og «Del»).
/// Brukes i Regnskap i stedet for `FilVisning` fra felles/Regnskap, som er delt med Brev og bare har Hurtigvisning:
/// bilagsletingen (vedlegg fra e-post), Send faktura og «Fest vedlegg» (designvalg punkt 22, Tor 12.12.2026).
struct HentetBilagVisning: View {
    var bilag: Int? = nil
    var vedlegg: Int? = nil
    let navn: String
    var fikenUrl: String? = nil
    @State private var url: URL?
    @State private var feil: String?

    var body: some View {
        Group {
            if let url { BilagFilVisning(url: url) }
            else if let feil { ContentUnavailableView("Kunne ikke åpne filen", systemImage: "doc.questionmark", description: Text(feil)) }
            else { ProgressView("Henter") }
        }
        .navigationTitle(navn)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            do { url = try await FilHenter.hent(bilag: bilag, vedlegg: vedlegg, navn: navn, fikenUrl: fikenUrl).url }
            catch { feil = norskFeil(error) }
        }
    }
}

/// EHF-fakturaen som gruppert liste. Viser bare det som står i fila.
struct EHFFakturaListe: View {
    let f: EHFFaktura
    let url: URL

    var body: some View {
        List {
            Section(f.kreditnota ? "Kreditnota (EHF)" : "Faktura (EHF)") {
                if let navn = f.leverandor {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Fra").font(.caption).foregroundStyle(.secondary)
                        Text(navn).font(.headline).textSelection(.enabled)
                        if let o = f.orgnr { Text("Org.nr. \(o)").font(.footnote).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                if let v = f.nummer { rad(f.kreditnota ? "Kreditnotanr." : "Fakturanr.", v) }
                if let v = f.dato { rad("Dato", datoTekst(v)) }
                if let v = f.forfall { rad("Forfall", datoTekst(v)) }
                if let v = f.kid { rad("KID", v) }
            }
            if !f.linjer.isEmpty {
                Section("Linjer – uten mva") {
                    ForEach(Array(f.linjer.enumerated()), id: \.offset) { i, l in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(l.navn ?? l.beskrivelse ?? "Linje \(i + 1)")
                                if let m = mengde(l) {
                                    Text(m).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            if let b = l.belop { Text(belop(b)).monospacedDigit().fixedSize() }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if f.sum != nil || f.utenMva != nil || f.mva != nil {
                Section {
                    if let v = f.utenMva { rad("Uten mva", belop(v)) }
                    if let v = f.mva { rad("Mva", belop(v)) }
                    if let v = f.sum {
                        LabeledContent {
                            Text(belop(v)).font(.headline).foregroundStyle(.primary).monospacedDigit()
                        } label: {
                            Text(f.kreditnota ? "Sum kreditert" : "Sum å betale").font(.headline)
                        }
                    }
                }
            }
            Section {
                NavigationLink {
                    Hurtigvisning(url: url).ignoresSafeArea(edges: .bottom)
                        .navigationTitle("Rå fil")
                        .navigationBarTitleDisplayMode(.inline)
                } label: {
                    Label("Vis rå fil", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            }
        }
    }

    private func rad(_ etikett: String, _ verdi: String) -> some View {
        LabeledContent(etikett) {
            Text(verdi).monospacedDigit().multilineTextAlignment(.trailing).textSelection(.enabled)
        }
    }

    /// «1 234,50 kr», eller «1 234,50 EUR» når fakturaen ikke er i kroner
    private func belop(_ v: Double) -> String {
        guard let valuta = f.valuta, valuta.uppercased() != "NOK" else { return kr(v) }
        return belopTekst(v) + " " + valuta
    }

    /// «3 × 150,00» når linja har flere enn én
    private func mengde(_ l: EHFFaktura.Linje) -> String? {
        guard let a = l.antall, let p = l.pris, a != 1 else { return nil }
        let antall = a == a.rounded() ? String(Int(a)) : belopTekst(a)
        return "\(antall) × \(belopTekst(p))"
    }
}
