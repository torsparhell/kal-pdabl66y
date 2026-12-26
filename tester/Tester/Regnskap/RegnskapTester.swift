import XCTest
@testable import RegnskapKjerne

// Alle leverandører, personer, kontonumre og beløp er oppdiktede.
private func linje(_ id: Int, _ dato: String, _ belop: Double, _ tekst: String = "", tittel: String = "", mottaker: String? = nil) -> Banklinje {
    var d: [String: Any] = ["id": id, "tittel": tittel, "tekst": tekst, "dato": dato, "besteBelop": belop]
    if let mottaker { d["motpartInfo"] = ["tekst": mottaker] }
    return Banklinje(J(d))
}
private func krav(_ id: Int, _ navn: String, _ dato: String, _ belop: Double, konto: String? = nil, gruppe: String? = nil, annen: String? = nil, markert: String? = nil) -> Utlegg {
    Utlegg(id: id, person: navn, mottaker: navn, konto: konto, dato: dato, belop: belop, beskrivelse: "", type: "utlegg", belop_fra: "", epost_trad: nil,
           gruppe: gruppe, merknad: nil, betalt_dato: nil, betalt_belop: nil, markert_betalt: markert, annen_konto: annen)
}

final class RegnskapBelopTester: XCTestCase {
    func testMaaterAaSkriveBelop() {
        let par: [(String, Double?)] = [("1 234,50", 1234.5), ("1234.5", 1234.5), ("kr 300", 300), ("1.234,56", 1234.56), ("1.500", 1500), ("-12.000", -12000),
                                        ("1.234.567", 1_234_567), ("\u{2212}12.000", -12000), ("0,29", 0.29), ("12.50", 12.5), ("", nil), ("x", nil)]
        for (s, v) in par { XCTAssertEqual(tolkBelop(s), v, s) }
    }
    func testDetFeltetVisesSomKanLesesTilbake() {
        for v in [0, 0.05, 19.9, 1234.5, -100, -1_234_567.89] { XCTAssertEqual(tolkBelop(belopTekst(v)), v, belopTekst(v)) }
    }
    /// Kursdag uten år: inntil to måneder fram fra bilaget, ellers bakover (feiljakt 2026-12-22-ko4-regnskap-5)
    func testAaretTilEnKursdag() {
        let par = [(1, 12, 2027), (12, 10, 2026), (12, 12, 2026), (11, 12, 2026), (12, 1, 2025), (3, 12, 2026)]
        for (kurs, bilag, aar) in par { XCTAssertEqual(KursAar.aar(maaned: kurs, mottattAar: 2026, mottattMaaned: bilag), aar, "måned \(kurs), bilag fra måned \(bilag)") }
    }
    /// Bare Fikens eget kall for akkurat dette kjøpet er «lagt til utbetaling»
    @MainActor func testLagtTilUtbetaling() {
        let u = "https://fiken.no/data/foretak/\(FikenWeb.foretak)/handel/77/sendbetaling"
        func t(_ a: String, _ m: String = "POST", _ s: Int = 200, _ id: Int? = 77) -> Bool { FikenBetalingsside.lagtTilUtbetaling(metode: m, adresse: a, status: s, kjopId: id) }
        XCTAssertEqual([t(u), t(u, "GET"), t(u, "POST", 0), t(u, "POST", 200, 78), t(u.replacingOccurrences(of: "fiken.no", with: "eksempel.no"))], [true, false, false, false, false])
    }
    /// «1 dag», ikke «1 dager» (feiljakt 2026-12-25-skjerm-regnskap-entall)
    func testEntallOgFlertall() {
        XCTAssertEqual([-1, -2, 0, 1, 14].map { forfallTekst($0, nil) },
                       ["1 dag over forfall", "2 dager over forfall", "Forfaller i dag", "Forfaller om 1 dag", "Forfaller om 14 dager"])
    }
    /// Returtasten er «Ferdig» i felt som brytes over flere linjer; limt inn tekst mister bare linjeskiftet
    func testLinjeskiftIBrytendeFelt() {
        func t(_ g: String, _ n: String) -> String { BrytendeFelt.utenLinjeskift(g, n).map { "\($0.tekst)|\($0.retur)" } ?? "nil" }
        XCTAssertEqual([t("Fest", "Festen"), t("Fest", "Fest\n"), t("Vårfest", "Vår\nfest"), t("", "Fest\nmars")], ["nil", "Fest|true", "Vårfest|true", "Fest mars|false"])
    }
    func testDatoer() {
        XCTAssertEqual([sisteDag("2026-12"), sisteDag("2027-02"), sisteDag("2028-02"), sisteDag("2026-10")], ["2026-12-31", "2027-02-28", "2028-02-29", "2026-10-31"])
        let aar = Calendar.current.component(.year, from: Date())
        XCTAssertEqual(["\(aar)-01-01", "\(aar - 1)-01-01", "\(aar - 2)-12-31", nil, "tull"].map { iLukketRegnskapsar($0) }, [false, false, true, false, false])
        XCTAssertEqual(tallDato("\(aar)-03-09"), "9.3"); XCTAssertEqual(tallDato("2019-03-09", nuller: true), "09.03.19")
    }
}

/// Forslaget når Tor åpner et bilag
final class TolkerTester: XCTestCase {
    var data: RegnskapData {
        var d = RegnskapData.tom
        d.monstre = [Leverandormonster(leverandor: "Testkafeen AS", kontakt_id: 1, orgnr: "999888777", antall: 5, konto: "6860", mva: "NONE", min_belop: 100, max_belop: 200),
                     Leverandormonster(leverandor: "Klubb SJ", kontakt_id: 2, antall: 3, konto: "7140")]
        return d
    }
    func testFaktura() {
        let f = Tolker.forslag(tekst: "Regning\nOrg.nr 999 888 777\nFakturanr: 4711\nFakturadato 30.12.2026\nForfallsdato: 13.01.2027\nKID: 1234 5674 13.01.2027\nHerav mva 25,00\nÅ betale 1 125,00\nmva-beløp 250,00", data: data)
        XCTAssertEqual([f.kontaktId.map(String.init), f.konto, f.fakturanr], ["1", "6860", "4711"])
        XCTAssertEqual(f.belop, 1125)
        XCTAssertEqual([f.dato, f.forfall].map { $0.map(isoTekst) }, ["2026-12-30", "2027-01-13"])
        XCTAssertEqual(f.kid, "12345674")
        XCTAssertNotNil(f.avvik, "uvanlig beløp for leverandøren")
    }
    /// Kontonummeret på fakturaen mot det leverandøren har i Fiken (2026-12-22-fe-regnskap-12). Numrene er oppdiktede.
    func testKontonummerPaaFakturaen() {
        let a = "12345678903", b = "99998877667", ugyldig = "12345678901"
        for t in ["Bankkonto: 1234.56.78903", "Kontonummer 1234 56 78903", "Til konto 12345678903", "IBAN NO93 1234 5678 903", "Betal til 1234 56 78903 innen",
                  "<cac:PayeeFinancialAccount>\n <cbc:ID schemeID=\"X\">12345678903</cbc:ID>"] {
            XCTAssertEqual(Tolker.kontonumre(t).map(\.nr), [a], t)
        }
        XCTAssertTrue(Tolker.kontonumre("Org.nr 999 888 777 MVA, tlf 22 33 44 55, KID 123456789012345").isEmpty)
        XCTAssertEqual([a, b, ugyldig].map(Tolker.gyldigKonto), [true, true, false])
        let paa = Tolker.kontonumre("Konto: 1234.56.78903")
        XCTAssertNil(Tolker.kontonummerAdvarsel(paa, iFiken: a), "samme nummer")
        XCTAssertNil(Tolker.kontonummerAdvarsel(paa, iFiken: nil), "Fiken har ikke noe nummer å sammenligne med")
        XCTAssertNil(Tolker.kontonummerAdvarsel(paa, iFiken: b, egne: [a]), "foreningens egen konto")
        XCTAssertNil(Tolker.kontonummerAdvarsel([], iFiken: b))
        XCTAssertNil(Tolker.kontonummerAdvarsel(Tolker.kontonumre("Konto 1234.56.78903 eller konto 9999.88.77667"), iFiken: b), "ett av numrene er det rette")
        XCTAssertEqual(Tolker.kontonummerAdvarsel(paa, iFiken: "9999.88.77667")?.contains("1234 56 78903"), true)
        XCTAssertEqual(Tolker.kontonummerAdvarsel(Tolker.kontonumre("Konto: 1234.56.78901"), iFiken: nil)?.contains("ikke gyldig"), true)
    }
    func testEHF() {
        let f = Tolker.forslag(tekst: "<Invoice xmlns=\"x\"><cbc:ID>77</cbc:ID><cbc:IssueDate>2026-12-31</cbc:IssueDate><cbc:DueDate>2027-01-14</cbc:DueDate><cbc:PayableAmount currencyID=\"NOK\">1234.50</cbc:PayableAmount>", data: data)
        XCTAssertEqual(f.belop, 1234.5); XCTAssertEqual(f.fakturanr, "77"); XCTAssertEqual(f.forfall.map(isoTekst), "2027-01-14")
    }
    /// Feiljakt 25.12.2026: valuta, engelsk skrivemåte, fakturanummer, kreditnota og utenlandsk konto
    func testUtenlandskValuta() {
        func v(_ t: String) -> String? { Tolker.forslag(tekst: t, data: data).valuta }
        XCTAssertEqual(v("<Invoice xmlns=\"x\"><cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode><cbc:PayableAmount currencyID=\"EUR\">1000.00</cbc:PayableAmount>"), "EUR")
        XCTAssertEqual(v("<cbc:PayableAmount currencyID='SEK'>1000.00</cbc:PayableAmount>"), "SEK")
        XCTAssertNil(v("<cbc:DocumentCurrencyCode>NOK</cbc:DocumentCurrencyCode><cbc:PayableAmount currencyID=\"NOK\">1.00</cbc:PayableAmount>"))
        XCTAssertEqual(["Att betala 1 250,00 SEK", "Totalt 900,00 kr\nDKK 900,00", "Total CHF 20.00", "Å betale 100,00 kr", "Total 5,00 NOK (SEK 5)"].map(v), ["SEK", "DKK", "CHF", nil, nil])
        XCTAssertEqual(["Att betala: 1 250,00 kr\nValuta SEK", "Totalt 900,00 kr\nValutakode:\nDKK", "Att betala 100,00 kr", "Forfaldsdato 1.2.2027\nI alt 900,00 kr",
                        "Å betale 100,00 kr\nValuta: NOK", "Beløp 100,00 kr. Vi tar ikke imot valuta."].map(v), ["SEK", "DKK", "SEK", "DKK", nil, nil])
    }
    func testEngelskSkrivemaate() {
        let par: [(String, Double)] = [("Amount due NOK 1,250.00", 1250), ("Amount due 12,500.00", 12500), ("Total 1,250,000.00", 1_250_000), ("Å betale 1.250,00", 1250),
                                       ("Å betale 1 250,00", 1250), ("Å betale 125.50", 125.5), ("Sum 1,250.00 her", 1250),
                                       ("Total 1 250.00", 1250), ("1 250.00", 1250), ("Total 12 500.00 kr", 12500)]
        for (t, b) in par { XCTAssertEqual(Tolker.finnBelop(t, typisk: nil), b, t) }
        XCTAssertEqual(["1,250.00", "12,500.00", "1,250,000", "1.250,00", "0,29", "-1,250.00"].map { tolkBelop($0) }, [1250, 12500, 1_250_000, 1250, 0.29, -1250])
    }
    /// Tallet alene på linja er ett beløp: halen «250.00» i «1 250.00» skal ikke telle som et gjentatt beløp (25.12.2026)
    func testHalenAvEtTusentallErIkkeEtGjentattBelop() {
        for t in ["1 250.00\nMva 250.00", "1 250,00\nMva 250,00"] { XCTAssertEqual(Tolker.finnBelop(t, typisk: nil), 1250, t) }
    }
    func testFakturanummerErEtNummer() {
        func n(_ t: String) -> String? { Tolker.forslag(tekst: t, data: data).fakturanr }
        XCTAssertNil(n("Fakturanummer Kundenummer Fakturadato\n30.12.2026"))
        XCTAssertNil(n("Fakturanr 30.12.2026"))
        XCTAssertEqual(["Oppgi fakturanummeret ved betaling. Fakturanr: 998", "Fakturanummer: INV-2026-7", "Faktura nr. 4711", "Fakturanummer\n12345"].map(n), ["998", "INV-2026-7", "4711", "12345"])
    }
    func testKreditnota() {
        for t in ["<CreditNote xmlns=\"x\"><cbc:ID>1</cbc:ID>", "<Invoice><cbc:InvoiceTypeCode>381</cbc:InvoiceTypeCode>", "Firma AS\nKREDITNOTA\n1 250,00", "Emne: VS: Kreditnota 12", "Kreditnotanr: 7", "Credit note 7"] {
            XCTAssertTrue(Tolker.forslag(tekst: t, data: data).kreditnota, t)
        }
        for t in ["Faktura 12\nÅ betale 100,00", "Ved feil sender vi kreditnota innen 14 dager", "<Invoice><cbc:InvoiceTypeCode>380</cbc:InvoiceTypeCode>"] {
            XCTAssertFalse(Tolker.forslag(tekst: t, data: data).kreditnota, t)
        }
    }
    /// Kontroll 26.12.2026 (2026-12-25-gj-felles-kredittnota-to-t): «kredittnota» med to t-er er like vanlig
    func testKredittnotaMedToTer() {
        for t in ["Firma AS\nKREDITTNOTA\n1 250,00", "Emne: SV: Kredittnota 12", "Kredittnotanr: 7", "Vår kredittnota-nr 5", "Kredittfaktura 9", "  Kredittnota\nTil gode 400,00"] {
            XCTAssertTrue(Tolker.forslag(tekst: t, data: data).kreditnota, t)
        }
        for t in ["Ved feil sender vi kredittnota innen 14 dager", "Faktura 12\nKredittid 14 dager\nÅ betale 100,00", "Kredittkort belastet 100,00"] {
            XCTAssertFalse(Tolker.forslag(tekst: t, data: data).kreditnota, t)
        }
    }
    /// Kontroll 26.12.2026 (2026-12-25-gj-felles-forfallsdato-som-belop): dag og måned i en dato er ikke et beløp.
    /// «Å betale innen 12.12.2026: 1 250,00» ga 12,12 kr.
    func testDatoErIkkeEtBelop() {
        let par: [(String, Double)] = [("Å betale innen 12.12.2026: 1 250,00", 1250), ("Å betale innen 12.12.26 1250,00", 1250), ("Til betaling 05/01/2027 kr 980,00", 980),
                                       ("Forfall 31.12.2026\nÅ betale 31.12.2026 kr 1 250,00", 1250), ("Å betale innen 1.2.2027: 99,00", 99),
                                       ("Fakturadato 12.12.2026\nLevert 12.12.2026\nVare 4300,00", 4300), ("Fakturadato 12.12.26\nLevert 12.12.26\nVare 4300,00", 4300),
                                       ("Dato 12.12.2026\n750,00", 750), ("Kr.250,00", 250), ("Beløp 99,50.\n2 stk", 99.5), ("Å betale\n1 250,00", 1250)]
        for (t, b) in par { XCTAssertEqual(Tolker.finnBelop(t, typisk: nil), b, t) }
    }
    /// Kontroll 26.12.2026 (2026-12-25-gj-regnskap-klare-bilag-kreditnota): en kreditnota er aldri «klar» på en utbetaling
    func testKreditnotaErIkkeKlarPaaEnUtbetaling() {
        let nota = Tolker.forslag(tekst: "Firma AS\nKREDITNOTA\n640,00", data: data)
        let regning = Tolker.forslag(tekst: "Firma AS\nFaktura 12\nÅ betale 640,00", data: data)
        XCTAssertTrue(KlareBilagModell.kreditnotaPaUtbetaling(nota, linje(1, "2026-12-21", -640)))
        XCTAssertFalse(KlareBilagModell.kreditnotaPaUtbetaling(nota, linje(2, "2026-12-21", 640)), "pengene tilbake skal virke som før")
        XCTAssertFalse(KlareBilagModell.kreditnotaPaUtbetaling(regning, linje(1, "2026-12-21", -640)))
    }
    /// IBAN-ene er de offentlige eksemplene fra standarden
    func testUtenlandskKonto() {
        XCTAssertEqual(Tolker.utenlandskIBAN("IBAN: DE89 3704 0044 0532 0130 00 BIC COBADEFF"), "DE89370400440532013000")
        XCTAssertEqual(Tolker.utenlandskIBAN("<cbc:ID>GB29NWBK60161331926819</cbc:ID>"), "GB29NWBK60161331926819")
        XCTAssertNil(Tolker.utenlandskIBAN("DE88 3704 0044 0532 0130 00"), "feil kontrollsiffer")
        XCTAssertNil(Tolker.utenlandskIBAN("NO93 1234 5678 903"))
        let i = "DE89370400440532013000"
        XCTAssertEqual(Tolker.kontonummerAdvarsel([], iFiken: "12345678903", iban: i)?.contains("utenlandsk"), true)
        XCTAssertNil(Tolker.kontonummerAdvarsel([], iFiken: nil, iban: i), "ikke norsk konto i Fiken")
        XCTAssertNil(Tolker.kontonummerAdvarsel(Tolker.kontonumre("Konto 1234.56.78903"), iFiken: "12345678903", iban: i), "den norske står der også")
    }
    func testKolonnerLimesIkkeSammen() {
        let f = Tolker.forslag(tekst: "Antall 36 122,40 1,70\nTotal 124,10 €", data: data)
        XCTAssertEqual(f.valuta, "EUR"); XCTAssertEqual(f.belop, 124.1)
        XCTAssertEqual(Tolker.finnBelop("Vare 36 122,40\nannet 122,40", typisk: nil), 122.4)
    }
    func testNavnetMaaStemmeHelt() {
        XCTAssertNil(Tolker.forslag(tekst: "Videresendt av leder klubb vy", data: data).leverandor)
        XCTAssertEqual(Tolker.forslag(tekst: "Faktura fra klubb i SJ", data: data).kontaktId, 2)
        XCTAssertNil(Tolker.forslag(tekst: "fiken-bilag-2026-12-17-1797.jpg", data: data).leverandor)
    }
    func testKID() {
        XCTAssertEqual(["12345674", "2345676", "12345675", "", "12a"].map(Tolker.kidKontroll), [true, true, false, false, false])
        XCTAssertNil(Tolker.gyldigKid("1111 2222"))
    }
    func testBilagsnavn() {
        XCTAssertEqual(Bilagsnavn.tittel(id: 1, beskrivelse: "Epost-emne: Kvitteringer", navn: "kvittering.pdf", kjent: nil), "kvittering")
        XCTAssertEqual(Bilagsnavn.tittel(id: 1, beskrivelse: "Middag", navn: "x.pdf"), "Middag")
        XCTAssertEqual(Bilagsnavn.utenEndelse("Kjøp 1 kr 19.09.2026.png"), "Kjøp 1 kr 19.09.2026")
    }
}

/// Er utlegget betalt? Feil svar her gir dobbel eller manglende utbetaling.
final class UtleggTester: XCTestCase {
    func sjekk(_ k: [Utlegg], _ l: [Banklinje]) -> [UtleggTreff.Tilstand?] { let s = UtleggSjekk.sjekk(krav: k, linjer: l); return k.map { s[$0.id]?.tilstand } }

    func testBetaltOverNyttaar() {
        let k = krav(1, "Ola Test", "2026-12-30", 450)
        XCTAssertEqual(sjekk([k], [linje(1, "2027-01-04", -450, "Til: Ola M. Test")]), [.betalt])
        XCTAssertEqual(sjekk([k], [linje(1, "2027-01-04", -450.5, "Til: Ola Test")]), [.ikkeBetalt])
        XCTAssertEqual(sjekk([k], [linje(1, "2027-01-04", 450, "Fra: Ola Test")]), [.ikkeBetalt], "innbetaling er ikke utbetaling")
        XCTAssertEqual(sjekk([k], [linje(1, "2026-12-01", -450, "Til: Ola Test")]), [.ikkeBetalt], "betalt lenge før kravet kom")
        XCTAssertEqual(sjekk([k], [linje(1, "2026-12-21", -450, "Til: Ola Test")]), [.betalt], "kvitteringen kom etterpå")
        XCTAssertEqual(sjekk([k], [linje(1, "2027-01-04", -450, "Til: Kari Test")]), [.ikkeBetalt])
    }
    func testKontonummer() {
        XCTAssertEqual(sjekk([krav(1, "Ola Test", "2026-12-01", 10, konto: "1234.56.78901")], [linje(1, "2026-12-05", -10, "12345678901")]), [.betalt])
        XCTAssertEqual(sjekk([krav(1, "Ola Test", "2026-12-01", 10, konto: "123")], [linje(1, "2026-12-05", -10, "12345678901")]), [.ikkeBetalt])
    }
    func testEnBetalingDekkerBareEttKrav() {
        XCTAssertEqual(sjekk([krav(1, "Ola Test", "2026-12-01", 100), krav(2, "Ola Test", "2026-12-02", 100)], [linje(1, "2026-12-05", -100, "Ola Test")]), [.betalt, .ikkeBetalt])
    }
    func testBetaltSamlet() {
        let s = UtleggSjekk.sjekk(krav: [krav(1, "Ola Test", "2026-12-01", 100), krav(2, "Ola Test", "2026-12-02", 50.5)], linjer: [linje(1, "2026-12-05", -150.5, "Ola Test")])
        XCTAssertEqual(s[1]?.samlet, 150.5); XCTAssertEqual(s[2]?.tilstand, .betalt)
    }
    func testBetaltToGangerOgPengeneTilbake() {
        let k = [krav(1, "Ola Test", "2026-12-01", 100)]
        let to = [linje(1, "2026-12-05", -100, "Ola Test"), linje(2, "2026-12-20", -100, "Ola Test")]
        XCTAssertEqual(sjekk(k, to), [.betaltToGanger])
        XCTAssertEqual(sjekk(k, to + [linje(3, "2027-01-10", 100, "Fra Ola Test")]), [.tilbakebetalt])
        XCTAssertEqual(sjekk(k, to + [linje(3, "2026-12-10", 100, "Fra Ola Test")]), [.betaltToGanger], "tilbakebetalt før den andre betalingen")
    }
    func testAnnenKontoOgMarkert() {
        XCTAssertEqual(sjekk([krav(1, "A B", "2026-12-01", 1, annen: "Klubb"), krav(2, "A B", "2026-12-01", 1, markert: "x")], []), [.annenKonto, .markertBetalt])
    }
}

/// Kurs: hvilke kjøp hører til, og hva står på fakturaen
final class KursTester: XCTestCase {
    func kurs(navn t: String = "Listekurs", _ fra: String, _ til: String) -> Kurs { Kurs(id: "k", tittel: t, start: tid(fra), slutt: tid(til), fraKalender: true) }

    func testKortdatoOverAarsskiftet() {
        XCTAssertEqual(Kurs.kortdato(linje(1, "2027-01-04", -50, "VISA VARE *0443 30.12 KR 50")).map(isoTekst), "2026-12-30")
        XCTAssertEqual(Kurs.kortdato(linje(1, "2026-10-05", -50, "VARER 02.10 BUTIKK")).map(isoTekst), "2026-10-02")
        XCTAssertNil(Kurs.kortdato(linje(1, "2026-10-05", -50, "Overføring 02.10")))
        XCTAssertEqual(Kurs.kjopsdato(linje(1, "2026-10-05", -50, "Overføring")).map(isoTekst), "2026-10-05")
    }
    func testKursvinduet() {
        let k = kurs("2026-10-07 09:00", "2026-10-08 16:00")
        func inn(_ d: String, _ kat: Kurs.Kategori, kort: Bool = true) -> Bool { k.iKursvinduet(linje(1, d, -1, kort ? "VARER \(d.suffix(2)).\(d.dropFirst(5).prefix(2)) X" : "Faktura"), kategori: kat) }
        XCTAssertEqual(["2026-10-05", "2026-10-06", "2026-10-08", "2026-10-09"].map { inn($0, .snacks) }, [false, true, true, false])
        XCTAssertEqual(["2026-10-06", "2026-10-07", "2026-10-09", "2026-10-10"].map { inn($0, .lunsj) }, [false, true, true, false])
        XCTAssertEqual(["2026-11-12", "2026-11-13"].map { inn($0, .hotell, kort: false) }, [true, false], "faktura inntil 35 dager etter")
        XCTAssertTrue(kurs("2026-12-30", "2026-12-31").iKursvinduet(linje(1, "2027-01-20", -1, "Faktura"), kategori: .hotell))
    }
    func testListekursErToDager() {
        XCTAssertEqual(kurs("2026-10-14", "2026-10-14").dager, 2)
        XCTAssertEqual(isoTekst(kurs("2026-12-31", "2026-12-31").sisteDag), "2027-01-01")
        XCTAssertEqual(kurs(navn: "Lønnskurs", "2026-10-14", "2026-10-14").dager, 1)
        XCTAssertEqual(Kurs.dagerKort(tid("2026-12-31"), tid("2027-01-01")), "31.12.–1.1.2027")
        XCTAssertEqual(Kurs.dagerKort(tid("2026-10-07"), tid("2026-10-08")), "7.–8.10.2026")
    }
    func testBilagetsDagerMaaPasse() {
        var k = Kurskostnad(handel: 1, dato: "2026-11-23", leverandor: nil, tekst: "Stay", konto: nil, belop: 1)
        XCTAssertNil(kurs("2026-11-12", "2026-11-12").passer(k))
        k.gjelder_fra = "2026-11-11"; k.gjelder_til = "2026-11-12"
        XCTAssertEqual(kurs("2026-11-12", "2026-11-12").passer(k), true)
        XCTAssertEqual(kurs("2026-10-14", "2026-10-15").passer(k), false)
    }
    func testKategoriOgType() {
        XCTAssertEqual([("Stay og Fees", ""), ("Rema 1000", ""), ("Kursdekking med bil pga streik", ""), ("Lunsj", "cash_purchase"), ("Noe", "")].map { Kurs.kategori(tekst: $0.0, leverandor: $0.1) }, [.hotell, .snacks, .annet, .lunsj, .annet])
        XCTAssertEqual(["Listekurs okt", "Krisehåndtering", "Møte"].map(Kurs.type), ["listekurs", "samhandlingskurs", nil])
    }
    @MainActor func testAlleredeFakturertForHaand() {
        var d = RegnskapData.tom
        let l = Fakturalinje(tekst: "Kurs", netto: 500)
        d.salg = [Faktura(id: 1, kunde: "Kunde", utstedt: "2027-01-02", linjer: [l]), Faktura(id: 2, kunde: "Kunde", utstedt: "2026-01-01", linjer: [l])]
        let k = Kurskostnad(handel: 1, dato: "2026-12-30", leverandor: nil, tekst: nil, konto: nil, belop: 500)
        var brukt = Set<String>()
        XCTAssertEqual(KursModell.manueltFakturert(k, data: d, brukt: &brukt)?.id, 1)
        XCTAssertNil(KursModell.manueltFakturert(k, data: d, brukt: &brukt), "samme fakturalinje forklarer bare én kostnad")
    }
    func testLikeKostnaderFaarUlikId() {
        let k = Kurskostnad(handel: 1, dato: "2026-12-30", leverandor: nil, tekst: "Rom", konto: nil, belop: 500)
        XCTAssertEqual(Set(Kurskostnad.medUnikeIder([k, k, k]).map(\.id)).count, 3)
        XCTAssertEqual(Kurskostnad.medUnikeIder([k, k])[0].id, k.id)
    }
}

final class FakturakontrollTester: XCTestCase {
    typealias L = (tekst: String, kjopDato: String?, filer: [String], gjelder: (fra: String, til: String, kilde: String)?)
    func problemer(_ t: String, _ l: L...) -> Int { FakturaKontroll.problemer(tekst: t, linjer: l).count }

    func testDatoerITekst() {
        XCTAssertEqual(FakturaKontroll.datoer("Listekurs 14.–15. oktober 2026"), [1014, 1015])
        XCTAssertEqual(FakturaKontroll.datoer("Bompenger 7-8 okt"), [1007, 1008])
        XCTAssertEqual(FakturaKontroll.datoer("2026-10-15 Kvittering, 2026-45-12"), [1015])
        XCTAssertEqual(FakturaKontroll.datoer("Marsipan 5, 3 desserter"), [])
    }
    func testKjopFraEtAnnetKursStoppes() {
        let t = "Listekurs 7.–8. oktober 2026"
        XCTAssertEqual(problemer(t, ("Lunsj", "2026-10-07", ["fiken-bilag-2026-12-17-1.jpg"], nil)), 0, "opplastingsdatoen sier ingenting")
        XCTAssertEqual(problemer(t, ("Lunsj", "2026-10-21", [], nil)), 1)
        XCTAssertEqual(problemer(t, ("Lunsj 21. okt", "2026-10-07", [], nil)), 1)
        XCTAssertEqual(problemer(t, ("Lunsj", "2026-10-07", ["Bompenger 21 okt.pdf"], nil)), 1)
        XCTAssertEqual(problemer(t, ("Hotell", "2026-11-23", [], nil)), 0, "hotellet faktureres etterpå")
        XCTAssertEqual(problemer(t, ("Hotell", "2026-11-23", [], ("2026-10-21", "2026-10-22", "hotellet"))), 1)
    }
    func testUtenKursdatoer() {
        XCTAssertEqual(problemer("Kurs", ("Lunsj", "2026-10-07", [], nil), ("Snacks", "2026-10-21", [], nil)), 1)
        XCTAssertEqual(problemer("Kurs", ("Lunsj", "2026-10-07", [], nil), ("Snacks", "2026-10-06", [], nil)), 0)
    }
    func testKursdager() {
        let d = FakturaKontroll.kursdager(ref: "Pensjonskurs høst 2026", fakturatekst: "Pensjonskurs 12. november 2026")
        XCTAssertEqual(d?.fra, "2026-11-12")
        XCTAssertNil(FakturaKontroll.kursdager(ref: "Pensjonskurs vår 2026", fakturatekst: "Pensjonskurs 12. november 2026"))
        XCTAssertNil(FakturaKontroll.kursdager(ref: "Pensjonskurs høst 2025", fakturatekst: "Pensjonskurs 12. november 2026"))
    }
}

final class KontingentOgVippsTester: XCTestCase {
    func testArketKontrolleres() {
        let csv = "Grunnbeløp,85\nKlubbnavn,x,Antall medlemmer,Utbetaling,Faktor\nKlubb A,,40,\"6 800,00\",2\nKlubb B,,100,\"8 500,00\",1\n,Total,140,\"15 300,00\",\n"
        let a = Kontingentark(csv: csv)
        XCTAssertEqual(a.rader.map(\.medlemmer), [40, 100]); XCTAssertEqual(a.grunnbelop, 85)
        XCTAssertEqual(a.avvik, [])
        XCTAssertEqual(Kontingentark(csv: csv.replacingOccurrences(of: "8 500,00", with: "8 501,00")).avvik.count, 2)
        XCTAssertEqual([49, 50, 89, 90, 124, 125].map(Kontingentark.forventetFaktor), [2, 1.25, 1.25, 1, 1, 0.75])
        XCTAssertEqual(Kontingentark.medlemmer(i: linje(1, "2026-05-01", 1, "Kontingent mai medlemmer 46")), 46)
    }
    func testVippsGaarOpp() throws {
        let v = try JSONDecoder().decode(VippsOppgjor.self, from: Data(#"{"utbetalingsnr":1,"vippsnr":2,"deler":[{"arrangement":"A","brutto":100,"gebyr":3,"netto":97,"brutto_foring":true},{"arrangement":"B","brutto":50,"gebyr":1,"netto":49,"brutto_foring":false}]}"#.utf8))
        XCTAssertEqual([v.sumOverfort, v.sumGebyr7770], [149, 3])
        let l = v.linjer(fra: "3908", til: "6861")
        XCTAssertEqual(l.map { $0["belop"] as? Double }, [100, 3, 49])
        XCTAssertEqual(l[1]["debet"] as? String, "7770"); XCTAssertEqual(l[1]["kredit"] as? String, "3908")
        // Det som er igjen på 3908 er utbetalingen: 97 + 49 inn, 100 + 49 ut og 3 tilbake
        XCTAssertEqual(97 + 49 - v.sumOverfort + v.sumGebyr7770, 0)
        XCTAssertEqual(v.arrangementer, "A og B")
    }
    /// Jobben står i lageret til serveren har svart, og hver banklinje og hvert arrangement har sin egen nøkkel, så et nytt
    /// forsøk aldri fører overføringen to ganger (feiljakt 2026-12-22-ko4-regnskap-2). Før ble den tatt ut før den ble sendt.
    func testVentendeOverforingStaarTilSvaretErKommet() {
        VippsOmforVenter.lagre([])
        let a = VippsOmforVenter(navn: "A", dato: "2026-12-31", linjer: [["belop": 1.5]], ider: [1, 2]), b = VippsOmforVenter(navn: "A", dato: "2027-01-01", linjer: [], ider: [3])
        VippsOmforVenter.lagre([a, b])
        XCTAssertEqual(VippsOmforVenter.alle().map(\.dato), ["2026-12-31", "2027-01-01"])
        XCTAssertEqual(VippsOmforVenter.alle().first?.ider, [1, 2]); XCTAssertEqual(VippsOmforVenter.alle().first?.linjer.first?["belop"] as? Double, 1.5)
        XCTAssertEqual(VippsOmforVenter.nokkel(linje: 1, arrangement: "A"), VippsOmforVenter.nokkel(linje: 1, arrangement: "A"))
        XCTAssertNotEqual(VippsOmforVenter.nokkel(linje: 1, arrangement: "A"), VippsOmforVenter.nokkel(linje: 1, arrangement: "B"))
        XCTAssertNotEqual(VippsOmforVenter.nokkel(linje: 1, arrangement: "A"), VippsOmforVenter.nokkel(linje: 2, arrangement: "A"))
        VippsOmforVenter.lagre([]); XCTAssertTrue(VippsOmforVenter.alle().isEmpty)
    }
}

/// Ett trykk skal bare tilbys når alt stemmer
final class LinjestatusTester: XCTestCase {
    func status(_ rest: Double, treff: String = "PERFEKT_LIKHET", motpart: String = "PERFEKT_LIKHET", bank: Double = -500) -> Linjestatus {
        Linjestatus.fra(J(["aktivtForslag": ["_t": "nyBetalingTilEksisterendeHandel", "handel": ["id": 7, "restbelopNok": rest] as [String: Any],
                                            "belopSammenligning": ["treff": treff], "motpartSammenligning": ["treff": motpart]] as [String: Any]]), linje: linje(1, "2026-12-31", bank))
    }
    func testBetaling() {
        XCTAssertTrue(status(500).erKlar)
        XCTAssertTrue(status(499.99).erBetaling); XCTAssertTrue(status(500, motpart: "ULIK").erBetaling); XCTAssertTrue(status(500, treff: "NESTEN").erBetaling)
        XCTAssertFalse(Linjestatus.fra(J([:]), linje: linje(1, "2026-12-31", 1)).erKlar)
    }
    func testKobling() {
        func k(_ sum: Double, _ dato: String) -> Bool {
            Linjestatus.fra(J(["aktivtForslag": ["_t": "forslagTilEksisterendePosteringslinje", "datoTreff": dato,
                                                "eksisterendePosteringslinjeForslag": ["bkbfPosteringLinjer": [["id": 3]], "sumLinjer": sum] as [String: Any]] as [String: Any]]), linje: linje(1, "2026-12-31", -500)).erKlar
        }
        XCTAssertEqual([k(-500, "PERFEKT_LIKHET"), k(500, "PERFEKT_LIKHET"), k(-500, "NESTEN")], [true, false, false])
    }
    func testValutabelop() {
        let l = Banklinje(J(["id": 1, "tekst": "VISA VARE *1 01.12 EUR 124.10 X", "besteBelop": -124.1, "linjeBelop": -1450.0, "dato": "2026-12-02"]))
        XCTAssertEqual(l.kroner, -1450); XCTAssertEqual(l.valutaBelop?.belop, 124.1)
    }
}

@MainActor
final class LaeringTester: XCTestCase {
    func testKontoenSomAlltidErBruktVinner() {
        FalsktNett.utenNett()
        let s = Store()
        s.data.laering = [.init(nokkel: "navn:butikken", konto: "6860", tekst: nil, antall: 1), .init(nokkel: "navn:butikken", konto: "7140", tekst: nil, antall: 1),
                          .init(nokkel: "ord:lunsj", konto: "6864", tekst: "Lunsj", antall: 6)]
        XCTAssertEqual(s.laertKonto(["navn:butikken", "ord:lunsj"])?.konto, "6864")
        XCTAssertNil(s.laertKonto(["ord:lunsj"], tillatt: { $0 != "6864" }))
        XCTAssertNil(s.laertKonto(["ord:ukjent"]))
        XCTAssertEqual(Store.laeringsnokler(orgnr: "999 888 777", navn: "Ukjent", tekster: ["Kvittering lunsj styret"]), ["org:999888777", "ord:lunsj", "ord:styret"])
        XCTAssertEqual(Store.reparerTekst("mÃ¸te"), "møte")
    }
    func testUvisstOmFikenGjordeDet() {
        XCTAssertTrue(FikenWeb.uklart(URLError(.timedOut)))
        XCTAssertTrue(FikenWeb.uklart(FikenWeb.Feil(errorDescription: "x", kode: 502)))
        XCTAssertFalse(FikenWeb.uklart(FikenWeb.Feil(errorDescription: "x", kode: 400)))
    }
    /// Kontroll 26.12.2026 (2026-12-25-gj-brev-betal-prov-igjen-uten-handling): er alt som feilet uvisst, finnes det ikke noe å
    /// prøve på nytt, og banneret i Brev skal ikke ha «Prøv igjen» (den tok bare bort beskjeden)
    func testUvisstHarIkkeNoeAaProveIgjen() {
        XCTAssertFalse(BrevEtterarbeid(melding: "Uvisst om PDF-en ble lagt ved kjøpet. Sjekk i Fiken.").kanProvesIgjen)
        XCTAssertTrue(BrevEtterarbeid(melding: "PDF-en ble ikke lagt ved kjøpet.", provIgjen: { (nil, nil) }).kanProvesIgjen)
    }
}

/// Den blå linja «Før med bilag» åpner ferdig utfylt, uten søk (Tor 22.12.2026)
@MainActor
final class BilagsvalgTester: XCTestCase {
    private let l = linje(41, "2026-12-21", -640, tittel: "Testhytta")
    private func dok(_ id: Int, belop: Double? = 640, navn: String = "Kvittering middag.pdf") -> J {
        var g: [String: Any] = [:]
        if let belop { g["belop"] = belop }
        return J(["id": id, "navn": navn, "fil": ["name": navn, "url": "/filer/x"], "faktura": false, "gjettetInfo": g] as [String: Any])
    }
    private func forslag(_ d: J, dato: String = "2026-11-30") -> J {
        J(["aktivtForslag": ["_t": "nyBetalingForNyHandel", "innboksDel": ["tittel": ["objektet": "kvitteringen"], "dokument": d.v!] as [String: Any],
                             "belopSammenligning": ["kortForklaring": "Samme beløp"],
                             "datoSammenligning": ["dato": dato, "kortForklaring": "21 dager før dato i kvittering"]] as [String: Any]])
    }
    private func treff(_ d: J, likt: Bool = true) -> J { J(["dokument": d.v!, "belopTreff": likt] as [String: Any]) }

    func testBlaaLinjeKjennerBilagetUtenNett() {
        FalsktNett.utenNett()
        let m = SuperforingModell()
        m.detaljer[41] = forslag(dok(7))
        XCTAssertTrue(m.status(l).harBilag)
        XCTAssertEqual(Bilagsvalg.kjent(forvalgt: nil, innboks: [], status: m.status(l), treff: [], linje: l, belop: 640)?["id"].i, 7)
        XCTAssertEqual(FalsktNett.kall.count, 0)
    }
    /// Samme regel begge steder: velger ikke siden bilaget, er linja heller ikke blå
    func testAnnetBelopErIkkeBlaa() {
        let m = SuperforingModell()
        m.detaljer[41] = forslag(dok(7, belop: 64))
        XCTAssertFalse(m.status(l).harBilag)
        XCTAssertNil(Bilagsvalg.kjent(forvalgt: nil, innboks: [], status: m.status(l), treff: [treff(dok(8, belop: 64))], linje: l, belop: 640))
    }
    func testRekkefolgen() {
        let s = Linjestatus.fra(forslag(dok(7)), linje: l)
        func id(_ forvalgt: Int?, _ s: Linjestatus, _ t: [J]) -> Int? { Bilagsvalg.kjent(forvalgt: forvalgt, innboks: [], status: s, treff: t, linje: l, belop: 640)?["id"].i }
        XCTAssertEqual([id(9, s, [treff(dok(9))]), id(nil, s, [treff(dok(9))]), id(nil, .trenger, [treff(dok(8), likt: false), treff(dok(9))]), id(nil, .trenger, [])], [9, 7, 9, nil])
    }
    /// Fiken skriver «21 dager før dato i kvittering» når kvitteringen er eldst
    func testDatoenHarRiktigRetning() {
        func t(_ dato: String, bilagsdato: String? = nil) -> String {
            guard case .bilag(_, let h) = Linjestatus.fra(forslag(dok(7), dato: dato), linje: l, bilagsdato: bilagsdato) else { return "" }
            return h
        }
        XCTAssertTrue(t("2026-11-30").hasSuffix("21 dager før banklinja"), t("2026-11-30"))
        XCTAssertTrue(t("2026-11-30", bilagsdato: "2026-12-01").hasSuffix("20 dager før banklinja"))
        XCTAssertTrue(t("2026-12-22").hasSuffix("1 dag etter banklinja"))
        XCTAssertEqual(t("2026-12-21"), "Samme beløp · samme dato")
    }
}

/// Et avbrudd (Tor gikk videre) er aldri en feil
@MainActor
final class AvbruddTester: XCTestCase {
    func testAvbruddKjennesIgjen() {
        for e in [CancellationError(), URLError(.cancelled), NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)] as [Error] {
            XCTAssertTrue(erAvbrutt(e)); XCTAssertEqual(norskFeil(e), avbruttTekst)
        }
        XCTAssertFalse(erAvbrutt(URLError(.timedOut))); XCTAssertNotEqual(norskFeil(URLError(.timedOut)), avbruttTekst)
    }
}

/// Kopien i Fiken-innboksen slettes bare når innholdet er det samme – ikke på filnavnet alene
final class BilagskopiTester: XCTestCase {
    func testBareLiktInnhold() {
        let a = Data("oppdiktet faktura 1".utf8), b = Data("oppdiktet faktura 2".utf8)
        XCTAssertEqual([Bilagskopi.erLik(a, a), Bilagskopi.erLik(a, b), Bilagskopi.erLik(a, a + b), Bilagskopi.erLik(Data(), Data())], [true, false, false, false])
    }
}

/// «Registrer likevel» vises bare når serveren sier hvilket kjøp det gjelder
final class RegistrerLikevelTester: XCTestCase {
    func testKjopetFraSvaret() {
        let med = Data(#"{"feil":"Regningen er allerede registrert","likevel_kjop":41}"#.utf8), uten = Data(#"{"feil":"Regningen er allerede registrert"}"#.utf8)
        XCTAssertEqual([API.likevelKjop(med, 409), API.likevelKjop(uten, 409), API.likevelKjop(med, 500), API.likevelKjop(Data(), 409)], [41, nil, nil, nil])
    }
}
