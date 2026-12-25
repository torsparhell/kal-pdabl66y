#if DEBUG
// Bare oppdiktede data (skjermbilderunden). Laget av et skript.
enum SkjermbildeData {
    static let json = #"""
{
"linjer": [
{
"id": 101,
"tittel": "Testmat Sentrum",
"tekst": "VISA VAREKJØP *1111 02.10 TESTMAT SENTRUM",
"besteDato": "2026-10-04",
"dato": "2026-10-04",
"besteBelop": -412.5,
"linjeBelop": -412.5,
"ignorert": false,
"motpartInfo": {
"tekst": "Testmat Sentrum AS"
},
"linjetype": "kort",
"_k": 12
},
{
"id": 102,
"tittel": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"tekst": "Overføring til: Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS KID 000111222333",
"besteDato": "2026-10-16",
"dato": "2026-10-16",
"besteBelop": -128450.75,
"linjeBelop": -128450.75,
"ignorert": false,
"motpartInfo": {
"tekst": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 103,
"tittel": "Prøveforlaget",
"tekst": "Betaling til Prøveforlaget AS",
"besteDato": "2026-10-20",
"dato": "2026-10-20",
"besteBelop": -1990,
"linjeBelop": -1990,
"ignorert": false,
"motpartInfo": {
"tekst": "Prøveforlaget AS"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 104,
"tittel": "Eksempel Kontorrekvisita",
"tekst": "VISA VAREKJØP *2222 EKSEMPEL KONTOR",
"besteDato": "2026-11-03",
"dato": "2026-11-03",
"besteBelop": -799,
"linjeBelop": -799,
"ignorert": false,
"motpartInfo": {
"tekst": "Eksempel Kontorrekvisita"
},
"linjetype": "kort",
"_k": 12
},
{
"id": 105,
"tittel": "Papirhuset Demo",
"tekst": "Overføring",
"besteDato": "2026-11-05",
"dato": "2026-11-05",
"besteBelop": -3250,
"linjeBelop": -3250,
"ignorert": false,
"motpartInfo": {
"tekst": "Papirhuset Demo AS"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 106,
"tittel": "Kari Testesen",
"tekst": "Overføring Kari Testesen utlegg",
"besteDato": "2026-11-10",
"dato": "2026-11-10",
"besteBelop": -640,
"linjeBelop": -640,
"ignorert": false,
"motpartInfo": {
"tekst": "Kari Testesen"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 107,
"tittel": "EUR DEMO CLOUD",
"tekst": "VISA VARE *1111 01.12 EUR 124.10 DEMO CLOUD Kurs: 11.0000",
"besteDato": "2026-12-02",
"dato": "2026-12-02",
"besteBelop": -124.1,
"linjeBelop": -1365.1,
"ignorert": false,
"motpartInfo": {
"tekst": "Demo Cloud"
},
"linjetype": "kort",
"_k": 12
},
{
"id": 108,
"tittel": "Prøvebyen Fagforening",
"tekst": "Innbetaling faktura 9001 Prøvebyen Fagforening",
"besteDato": "2026-11-20",
"dato": "2026-11-20",
"besteBelop": 24500,
"linjeBelop": 24500,
"ignorert": false,
"motpartInfo": {
"tekst": "Prøvebyen Fagforening"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 109,
"tittel": "Vippsnr 90001",
"tekst": "Vipps Utb. 501 Vippsnr 90001",
"besteDato": "2026-11-24",
"dato": "2026-11-24",
"besteBelop": 8420,
"linjeBelop": 8420,
"ignorert": false,
"motpartInfo": {
"tekst": "Vipps"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 110,
"tittel": "Vippsnr 90001",
"tekst": "Vipps Utb. 502 Vippsnr 90001",
"besteDato": "2026-11-27",
"dato": "2026-11-27",
"besteBelop": 1260,
"linjeBelop": 1260,
"ignorert": false,
"motpartInfo": {
"tekst": "Vipps"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 111,
"tittel": "Ukjent innbetaling",
"tekst": "Overføring fra Ola Testmann",
"besteDato": "2026-12-01",
"dato": "2026-12-01",
"besteBelop": 350,
"linjeBelop": 350,
"ignorert": false,
"motpartInfo": {
"tekst": "Ola Testmann"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 112,
"tittel": "Til: Klubb Vy",
"tekst": "Kontingent november Til: Klubb Vy",
"besteDato": "2026-12-03",
"dato": "2026-12-03",
"besteBelop": -4250,
"linjeBelop": -4250,
"ignorert": false,
"motpartInfo": {
"tekst": "Klubb Vy"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 113,
"tittel": "Til: Klubb SJ",
"tekst": "Kontingent november Til: Klubb SJ",
"besteDato": "2026-12-03",
"dato": "2026-12-03",
"besteBelop": -2550,
"linjeBelop": -2550,
"ignorert": false,
"motpartInfo": {
"tekst": "Klubb SJ"
},
"linjetype": "overforing",
"_k": 11
},
{
"id": 114,
"tittel": "Gebyr",
"tekst": "Bankgebyr",
"besteDato": "2026-12-04",
"dato": "2026-12-04",
"besteBelop": -12,
"linjeBelop": -12,
"ignorert": true,
"motpartInfo": null,
"linjetype": "overforing",
"_k": 11
},
{
"id": 115,
"tittel": "Demoreiser",
"tekst": "VISA VAREKJØP *1111 DEMOREISER",
"besteDato": "2026-12-08",
"dato": "2026-12-08",
"besteBelop": -2210,
"linjeBelop": -2210,
"ignorert": false,
"motpartInfo": {
"tekst": "Demoreiser AS"
},
"linjetype": "kort",
"_k": 12
}
],
"detaljer": {
"101": {
"motpartInfo": {
"tekst": "Testmat Sentrum AS"
},
"aktivtForslag": {
"_t": "nyBetalingForNyHandel",
"innboksDel": {
"tittel": {
"objektet": "kvitteringen"
},
"dokument": {
"id": 2001,
"navn": "Testmat Sentrum lunsj",
"beskrivelse": "Testmat Sentrum lunsj",
"gjettetInfo": {
"belop": 412.5
},
"faktura": false,
"fil": {
"name": "Testmat Sentrum lunsj.pdf",
"url": "/filer/2001"
}
}
},
"belopSammenligning": {
"kortForklaring": "samme beløp"
},
"datoSammenligning": {
"dato": "2026-10-02",
"kortForklaring": "2 dager"
}
}
},
"102": {
"motpartInfo": {
"tekst": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS"
},
"aktivtForslag": {
"_t": "forslagTilEksisterendePosteringslinje",
"datoTreff": "AVVIK",
"eksisterendePosteringslinjeForslag": {
"evtKontakt": {
"navn": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS"
},
"sumLinjer": -128450.75,
"bkbfPosteringLinjer": [
{
"id": 7001,
"dato": "2026-10-01",
"belop": -128450.75,
"posteringTekst": "Hotell og lokale til årsmøtet for alle deltakere, to netter med full pensjon"
}
]
},
"innboks": {
"fil": {
"name": "Faktura.pdf",
"url": "/filer/900"
}
}
}
},
"103": {
"motpartInfo": {
"tekst": "Prøveforlaget AS"
},
"aktivtForslag": {
"_t": "forslagTilEksisterendePosteringslinje",
"datoTreff": "PERFEKT_LIKHET",
"eksisterendePosteringslinjeForslag": {
"evtKontakt": {
"navn": "Prøveforlaget AS"
},
"sumLinjer": -1990,
"bkbfPosteringLinjer": [
{
"id": 7002,
"dato": "2026-10-20",
"belop": -1990,
"posteringTekst": "Årsabonnement fagblad"
}
]
},
"innboks": {
"fil": {
"name": "Faktura.pdf",
"url": "/filer/900"
}
}
}
},
"104": {
"motpartInfo": {
"tekst": "Eksempel Kontorrekvisita"
},
"aktivtForslag": null
},
"105": {
"motpartInfo": {
"tekst": "Papirhuset Demo AS"
},
"aktivtForslag": {
"_t": "nyBetalingTilEksisterendeHandel",
"handel": {
"id": 8001,
"restbelopNok": 3250,
"totalBruttoNok": 3250,
"dato": "2026-10-28",
"linjer": [
{
"beskrivelse": "Trykking av brosjyrer"
}
],
"ikkeAnnullerteBetalingerMotSammeKonto": []
},
"belopSammenligning": {
"treff": "PERFEKT_LIKHET",
"kortForklaring": "samme beløp"
},
"motpartSammenligning": {
"treff": "PERFEKT_LIKHET",
"kortForklaring": "samme mottaker",
"forslagMotpart": {
"tekst": "Papirhuset Demo AS"
}
},
"datoSammenligning": {
"dato": "2026-10-28"
}
}
},
"106": {
"motpartInfo": {
"tekst": "Kari Testesen"
},
"aktivtForslag": null
},
"107": {
"motpartInfo": {
"tekst": "Demo Cloud"
},
"aktivtForslag": {
"_t": "nyBetalingForNyHandel",
"innboksDel": {
"tittel": {
"objektet": "kvitteringen"
},
"dokument": {
"id": 2002,
"navn": "Demo Cloud november",
"beskrivelse": "Demo Cloud november",
"gjettetInfo": {
"belop": 124.1
},
"faktura": false,
"fil": {
"name": "Demo Cloud november.pdf",
"url": "/filer/2002"
}
}
},
"belopSammenligning": {
"kortForklaring": "samme beløp"
},
"datoSammenligning": {
"dato": "2026-10-02",
"kortForklaring": "2 dager"
}
}
},
"108": {
"motpartInfo": {
"tekst": "Prøvebyen Fagforening"
},
"aktivtForslag": null
},
"109": {
"motpartInfo": {
"tekst": "Vipps"
},
"aktivtForslag": null
},
"110": {
"motpartInfo": {
"tekst": "Vipps"
},
"aktivtForslag": null
},
"111": {
"motpartInfo": {
"tekst": "Ola Testmann"
},
"aktivtForslag": null
},
"112": {
"motpartInfo": {
"tekst": "Klubb Vy"
},
"aktivtForslag": null
},
"113": {
"motpartInfo": {
"tekst": "Klubb SJ"
},
"aktivtForslag": null
},
"114": {
"motpartInfo": null,
"aktivtForslag": null
},
"115": {
"motpartInfo": {
"tekst": "Demoreiser AS"
},
"aktivtForslag": null
}
},
"data": {
"hentet": "2026-12-25T00:30:00.000000+00:00",
"bank": [
{
"navn": "Driftskonto",
"kontokode": "1920:10001",
"kontonr": "00000000001",
"avstemt_saldo": 245310.25,
"avstemt_dato": "2026-09-30"
},
{
"navn": "Kortkonto",
"kontokode": "1920:10002",
"kontonr": "00000000002",
"avstemt_saldo": 8012,
"avstemt_dato": "2026-09-30"
}
],
"a_betale": [
{
"purchase_id": 8001,
"nummer": "K1",
"leverandor": "Papirhuset Demo AS",
"belop": 3250,
"dato": "2026-10-28",
"forfall": "2026-11-12",
"dager_til_forfall": -43,
"beskrivelse": "Trykking av brosjyrer",
"linjer": [
{
"tekst": "Trykking",
"konto": "6800",
"belop": 3250
}
],
"kid": "000111",
"type": "supplier",
"bilag": [
{
"navn": "Faktura.pdf",
"sti": "/filer/8001"
}
]
},
{
"purchase_id": 8002,
"nummer": "K2",
"leverandor": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"belop": 45999.9,
"dato": "2026-12-10",
"forfall": "2027-01-05",
"dager_til_forfall": 11,
"beskrivelse": "Lokaler til samling i januar",
"linjer": [],
"kid": null,
"type": "supplier",
"bilag": []
}
],
"utestaende": [
{
"invoice_id": 9101,
"fakturanr": 9001,
"kunde": "Prøvebyen Fagforening",
"belop": 24500,
"utstedt": "2026-10-20",
"forfall": "2026-11-03",
"dager_forfalt": 52,
"tekst": "Hotell for deltakere på listekurs",
"rest": 24500,
"kid": "000900100",
"sale_id": 8501,
"kunde_id": 2,
"epost": "kasse@example.com",
"sendt": [
"2026-10-20"
],
"linjer": [
"Hotell for deltakere på listekurs"
],
"bilag": [
{
"navn": "Faktura 9001.pdf",
"sti": "/filer/9001"
}
],
"tidligere": {
"antall": 6,
"betalt": 6,
"snitt_dager": 4.0
}
},
{
"invoice_id": 9105,
"fakturanr": 9005,
"kunde": "Foreningen for svært lange navn i Nordre Prøvedalen og omegn",
"belop": 1234567.89,
"utstedt": "2026-09-01",
"forfall": "2026-09-15",
"dager_forfalt": 101,
"tekst": "Deltakeravgift",
"rest": 1000000.5,
"kid": null,
"sale_id": 8505,
"kunde_id": 2,
"epost": "",
"sendt": [
"2026-09-01"
],
"linjer": [
"Deltakeravgift for hele gruppa på årskonferansen"
],
"bilag": [],
"tidligere": null
},
{
"invoice_id": 9102,
"fakturanr": 9002,
"kunde": "Norsk Testførerforbund",
"belop": 61234.5,
"utstedt": "2026-11-20",
"forfall": "2026-12-30",
"dager_forfalt": -5,
"tekst": "Lønnskurs",
"rest": 61234.5,
"kid": "1",
"sale_id": 8502,
"kunde_id": 1,
"epost": "post@example.com",
"sendt": [
"2026-11-20"
],
"linjer": [
"Lønnskurs"
],
"bilag": [],
"tidligere": {
"antall": 1,
"betalt": 1,
"snitt_dager": -2.0
}
}
],
"innboks": [
{
"document_id": 2001,
"navn": "Testmat Sentrum lunsj",
"beskrivelse": null,
"filnavn": "Testmat_Sentrum_lunsj.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"belop": 412.5,
"bank_linje": 101
},
{
"document_id": 2002,
"navn": "Demo Cloud november",
"beskrivelse": null,
"filnavn": "Demo_Cloud_november.pdf",
"opprettet": "2026-12-02",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"bank_linje": 107
},
{
"document_id": 2003,
"navn": "Faktura fra Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS for lokaler, middag og overnatting",
"beskrivelse": null,
"filnavn": "Faktura_fra_Nordre_Prøvedalen_Konferansehotell_og_Selskapslokaler_Avdeling_Sentrum_AS_for_lokaler,_middag_og_overnatting.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "WEB",
"opprettet": "2026-10-05T08:15:00Z",
"av": "Ola Testmann",
"fra_navn": null,
"emne": null,
"epost": null
},
"belop": 128450.75
},
{
"document_id": 2004,
"navn": "Lunsj listekurs",
"beskrivelse": null,
"filnavn": "Lunsj_listekurs.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"belop": 890,
"uten_betaling": {
"belop": 890,
"dato": "2026-10-14",
"person": "Kari Testesen",
"kontakt_id": 5,
"grunn": "utlegg",
"type": "utlegg"
},
"forklaring": "Lunsj på listekurset – ingen betaling funnet"
},
{
"document_id": 2005,
"navn": "Regning Papirhuset",
"beskrivelse": null,
"filnavn": "Regning_Papirhuset.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"belop": 2999,
"uten_betaling": {
"belop": 2999,
"dato": "2026-11-14",
"person": null,
"kontakt_id": 6,
"grunn": "regning",
"type": "regning"
}
},
{
"document_id": 2006,
"navn": "Reiseregning vedlegg 1",
"beskrivelse": null,
"filnavn": "Reiseregning_vedlegg_1.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"fest_kjop": {
"id": 8100,
"dato": "2026-09-12",
"tekst": "Reise til landsmøte",
"belop": 4120
},
"forklaring": "Ekstra vedlegg: Reiseregning Kari – hører til kjøpet"
},
{
"document_id": 2007,
"navn": "Reiseregning vedlegg 2",
"beskrivelse": null,
"filnavn": "Reiseregning_vedlegg_2.pdf",
"opprettet": "2026-10-05",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"fest_kjop": {
"id": 8100,
"dato": "2026-09-12",
"tekst": "Reise til landsmøte",
"belop": 4120
}
},
{
"document_id": 2008,
"navn": "Eksempel Kontorrekvisita kvittering",
"beskrivelse": null,
"filnavn": "Eksempel_Kontorrekvisita_kvittering.pdf",
"opprettet": "2026-11-04",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"belop": 799,
"bank_linje": 104
},
{
"document_id": 2009,
"navn": "Demoreiser kvittering",
"beskrivelse": null,
"filnavn": "Demoreiser_kvittering.pdf",
"opprettet": "2026-12-09",
"kilde_info": {
"hvordan": "EPOST",
"opprettet": "2026-10-05T08:15:00Z",
"av": null,
"fra_navn": "Ola Testmann",
"emne": "Kvittering",
"epost": {
"konto": "kasse@example.com",
"dato": "2026-10-04T07:00:00Z",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering"
}
},
"belop": 2210,
"bank_linje": 115
}
],
"monstre": [
{
"leverandor": "Testmat Sentrum AS",
"kontakt_id": 3,
"orgnr": "000000003",
"antall": 8,
"siste_dato": "2026-09-01",
"konto": "7710",
"mva": "NONE",
"siste_tekst": "Mat til styremøte",
"typisk_belop": 400,
"min_belop": 200,
"max_belop": 700
},
{
"leverandor": "Demoreiser AS",
"antall": 5,
"konto": "7140",
"mva": "NONE",
"siste_tekst": "Togbilletter",
"typisk_belop": 2000,
"min_belop": 500,
"max_belop": 4000
},
{
"leverandor": "Eksempel Kontorrekvisita",
"antall": 5,
"konto": "6800",
"mva": "NONE",
"siste_tekst": "Kontorrekvisita",
"typisk_belop": 700,
"min_belop": 100,
"max_belop": 2000
}
],
"kontoer": [
{
"kode": "6540",
"navn": "Inventar"
},
{
"kode": "6800",
"navn": "Kontorrekvisita"
},
{
"kode": "6840",
"navn": "Aviser, tidsskrifter og bøker"
},
{
"kode": "6860",
"navn": "Møter, kurs og oppdatering"
},
{
"kode": "6861",
"navn": "Arrangementer"
},
{
"kode": "6863",
"navn": "Prøvekonferansen"
},
{
"kode": "6864",
"navn": "Kurskostnader som viderefaktureres til forbundet"
},
{
"kode": "7100",
"navn": "Bilgodtgjørelse"
},
{
"kode": "7140",
"navn": "Reisekostnad, ikke oppgavepliktig"
},
{
"kode": "7710",
"navn": "Styremøter"
},
{
"kode": "7770",
"navn": "Bank- og kortgebyr"
},
{
"kode": "3900",
"navn": "Annen driftsrelatert inntekt"
},
{
"kode": "3908",
"navn": "Vipps-salg"
},
{
"kode": "3600",
"navn": "Kursinntekter"
}
],
"kontakter": [
{
"id": 1,
"navn": "Norsk Testførerforbund",
"orgnr": "000000001",
"epost": "post@example.com",
"kunde": true,
"leverandor": false,
"kontonr": null
},
{
"id": 2,
"navn": "Prøvebyen Fagforening",
"orgnr": "000000002",
"epost": "kasse@example.com",
"kunde": true,
"leverandor": false,
"kontonr": null
},
{
"id": 3,
"navn": "Testmat Sentrum AS",
"orgnr": "000000003",
"epost": null,
"kunde": false,
"leverandor": true,
"kontonr": "00000000003"
},
{
"id": 4,
"navn": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"orgnr": "000000004",
"epost": null,
"kunde": false,
"leverandor": true,
"kontonr": "00000000004"
},
{
"id": 5,
"navn": "Kari Testesen",
"orgnr": null,
"epost": "kari@example.com",
"kunde": false,
"leverandor": true,
"kontonr": "00000000005"
},
{
"id": 6,
"navn": "Papirhuset Demo AS",
"orgnr": "000000006",
"epost": null,
"kunde": false,
"leverandor": true,
"kontonr": "00000000006"
}
],
"salg": [
{
"id": 9101,
"nr": 9001,
"kunde": "Prøvebyen Fagforening",
"kunde_id": 2,
"kunde_epost": "post@example.com",
"utstedt": "2026-10-20",
"forfall": "2026-11-03",
"belop": 24500,
"netto": 24500,
"tekst": "Hotell for deltakere på listekurs",
"oppgjort": false,
"deres_ref": "Ola Testmann",
"sendt_via": "ehf",
"linjer": [
{
"tekst": "Enkeltrom med frokost for deltaker på listekurs 14.–15. oktober",
"antall": 5,
"enhetspris": 4900,
"netto": 24500,
"mva": "OUTSIDE",
"konto": "3600"
}
]
},
{
"id": 9102,
"nr": 9002,
"kunde": "Norsk Testførerforbund",
"kunde_id": 1,
"kunde_epost": "post@example.com",
"utstedt": "2026-11-20",
"forfall": "2026-12-30",
"belop": 61234.5,
"netto": 61234.5,
"tekst": "Lønnskurs 11. november 2026",
"oppgjort": false,
"deres_ref": "Ola Testmann",
"sendt_via": "ehf",
"linjer": [
{
"tekst": "Lunsj",
"antall": 1,
"enhetspris": 1234.5,
"netto": 1234.5,
"mva": "OUTSIDE",
"konto": "3600"
},
{
"tekst": "Middag",
"antall": 1,
"enhetspris": 10000,
"netto": 10000,
"mva": "OUTSIDE",
"konto": "3600"
},
{
"tekst": "Hotell",
"antall": 1,
"enhetspris": 50000,
"netto": 50000,
"mva": "OUTSIDE",
"konto": "3600"
}
]
},
{
"id": 9103,
"nr": 9003,
"kunde": "Norsk Testførerforbund",
"kunde_id": 1,
"kunde_epost": "post@example.com",
"utstedt": "2026-06-01",
"forfall": "2026-06-15",
"belop": 15000,
"netto": 15000,
"tekst": "Pensjonskurs 20. mai 2026",
"oppgjort": true,
"deres_ref": "Ola Testmann",
"sendt_via": "ehf",
"linjer": [
{
"tekst": "Lokale",
"antall": 1,
"enhetspris": 15000,
"netto": 15000,
"mva": "OUTSIDE",
"konto": "3600"
}
]
},
{
"id": 9104,
"nr": 8800,
"kunde": "Prøvebyen Fagforening",
"kunde_id": 2,
"kunde_epost": "post@example.com",
"utstedt": "2025-11-01",
"forfall": "2025-11-15",
"belop": 3200,
"netto": 3200,
"tekst": "Fagdag",
"oppgjort": true,
"deres_ref": "Ola Testmann",
"sendt_via": "ehf",
"linjer": [
{
"tekst": "Deltakeravgift",
"antall": 4,
"enhetspris": 800,
"netto": 3200,
"mva": "OUTSIDE",
"konto": "3600"
}
]
}
],
"epost": [
{
"id": "e1",
"dato": "2026-12-10",
"fra_navn": "Demoreiser AS",
"fra": "faktura@example.com",
"emne": "Reisebekreftelse",
"utdrag": "",
"vedlegg": [
{
"id": 3001,
"filnavn": "Reisebekreftelse.pdf",
"mime": "application/pdf",
"storrelse": 1000,
"tekst": "Demoreiser 2 210,00",
"vurdert": true
}
]
},
{
"id": "e2",
"dato": "2026-12-12",
"fra_navn": "Foreningen for svært lange navn i Nordre Prøvedalen",
"fra": "x@example.com",
"emne": "Vedlagt følger faktura for leie av lokaler",
"utdrag": "",
"vedlegg": [
{
"id": 3002,
"filnavn": "20261212_103355_scan_0001.pdf",
"mime": "application/pdf",
"storrelse": 1000,
"tekst": "",
"vurdert": false
}
]
}
],
"laering": [
{
"nokkel": "navn:demoreiser as",
"konto": "7140",
"tekst": "Togbilletter til møte",
"antall": 5
},
{
"nokkel": "navn:testmat sentrum as",
"konto": "7710",
"tekst": "Mat til styremøte",
"antall": 8
},
{
"nokkel": "ord:kontorrekvisita",
"konto": "6800",
"tekst": "Kontorrekvisita",
"antall": 6
}
]
},
"tomdata": {
"hentet": "2026-12-25T00:30:00.000000+00:00",
"bank": [],
"a_betale": [],
"utestaende": [],
"innboks": [],
"monstre": [],
"kontoer": [
{
"kode": "6540",
"navn": "Inventar"
},
{
"kode": "6800",
"navn": "Kontorrekvisita"
},
{
"kode": "6840",
"navn": "Aviser, tidsskrifter og bøker"
},
{
"kode": "6860",
"navn": "Møter, kurs og oppdatering"
},
{
"kode": "6861",
"navn": "Arrangementer"
},
{
"kode": "6863",
"navn": "Prøvekonferansen"
},
{
"kode": "6864",
"navn": "Kurskostnader som viderefaktureres til forbundet"
},
{
"kode": "7100",
"navn": "Bilgodtgjørelse"
},
{
"kode": "7140",
"navn": "Reisekostnad, ikke oppgavepliktig"
},
{
"kode": "7710",
"navn": "Styremøter"
},
{
"kode": "7770",
"navn": "Bank- og kortgebyr"
},
{
"kode": "3900",
"navn": "Annen driftsrelatert inntekt"
},
{
"kode": "3908",
"navn": "Vipps-salg"
},
{
"kode": "3600",
"navn": "Kursinntekter"
}
],
"kontakter": [],
"salg": [],
"epost": [],
"laering": []
},
"ai": [
{
"dokument": {
"id": 2003,
"navn": "Faktura fra Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"beskrivelse": "Faktura fra Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"gjettetInfo": {
"belop": 128450.75
},
"faktura": true,
"fil": {
"name": "Faktura fra Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS.pdf",
"url": "/filer/2003"
}
},
"belopTreff": false
},
{
"dokument": {
"id": 2008,
"navn": "Eksempel Kontorrekvisita kvittering",
"beskrivelse": "Eksempel Kontorrekvisita kvittering",
"gjettetInfo": {
"belop": 799
},
"faktura": false,
"fil": {
"name": "Eksempel Kontorrekvisita kvittering.pdf",
"url": "/filer/2008"
}
},
"belopTreff": false
},
{
"dokument": {
"id": 2009,
"navn": "Demoreiser kvittering",
"beskrivelse": "Demoreiser kvittering",
"gjettetInfo": {
"belop": 2210
},
"faktura": false,
"fil": {
"name": "Demoreiser kvittering.pdf",
"url": "/filer/2009"
}
},
"belopTreff": false
},
{
"dokument": {
"id": 2001,
"navn": "Testmat Sentrum lunsj",
"beskrivelse": "Testmat Sentrum lunsj",
"gjettetInfo": {
"belop": 412.5
},
"faktura": false,
"fil": {
"name": "Testmat Sentrum lunsj.pdf",
"url": "/filer/2001"
}
},
"belopTreff": false
}
],
"kontoer": [
{
"bankkontoId": 11,
"kontonavn": "Driftskonto",
"kontokode": "1920:10001",
"antallNyeLinjer": 9,
"bankkontoInfo": {
"navn": "Driftskonto",
"kontokode": "1920:10001",
"inaktiv": false
}
},
{
"bankkontoId": 12,
"kontonavn": "Kortkonto",
"kontokode": "1920:10002",
"antallNyeLinjer": 4,
"bankkontoInfo": {
"navn": "Kortkonto",
"kontokode": "1920:10002",
"inaktiv": false
}
}
],
"kurs": {
"kostnader": [
{
"handel": 8201,
"dato": "2026-10-14",
"leverandor": "Testmat Sentrum AS",
"tekst": "Lunsj listekurs 14.10",
"konto": "6864",
"belop": 1890
},
{
"handel": 8202,
"dato": "2026-10-15",
"leverandor": "Prøverestaurant Fjorden og Fjellet Middagsservering AS",
"tekst": "Middag listekurs 14.10",
"konto": "6864",
"belop": 12450.5,
"uten_bilag": true
},
{
"handel": 8203,
"dato": "2026-10-30",
"leverandor": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"tekst": "Hotell listekurs Kari Testesen, Ola Testmann, Per Prøve og Anne Eksempel",
"konto": "6864",
"belop": 48900,
"gjelder_fra": "2026-10-14",
"gjelder_til": "2026-10-15"
},
{
"handel": 8204,
"dato": "2026-10-13",
"leverandor": "cash_purchase",
"tekst": "Snacks listekurs",
"konto": "6864",
"belop": 349.9
},
{
"handel": 8205,
"dato": "2026-11-11",
"leverandor": "Testmat Sentrum AS",
"tekst": "Lunsj lønnskurs 11.11",
"konto": "6864",
"belop": 2100
},
{
"handel": 8206,
"dato": "2026-11-11",
"leverandor": "Prøverestaurant",
"tekst": "Middag lønnskurs",
"konto": "6864",
"belop": 9800
},
{
"handel": 8207,
"dato": "2026-11-12",
"leverandor": "Testmat Sentrum AS",
"tekst": "Lunsj pensjonskurs 12.11",
"konto": "6864",
"belop": 1650
},
{
"handel": 8208,
"dato": "2026-05-20",
"leverandor": "Testmat Sentrum AS",
"tekst": "Lunsj pensjonskurs 20.5",
"konto": "6864",
"belop": 15000
}
],
"epost": [
{
"id": "k1",
"dato": "2026-10-01",
"fra": "ola@example.com",
"emne": "Listekurs – hotell til fire deltakere",
"tekst": "Fire deltakere trenger hotell på listekurset"
}
],
"oslo": []
},
"vf": {
"utenUtkastPerKunde": {
"1": [
{
"dto": {
"id": 601,
"fakturautkast": null,
"kjop": 651
},
"handel": 8201,
"kunde": {
"id": 1,
"navn": "Norsk Testførerforbund"
},
"dato": "2026-10-14",
"beskrivelse": "Lunsj listekurs 14.10",
"netto": 1890
},
{
"dto": {
"id": 602,
"fakturautkast": null,
"kjop": 652
},
"handel": 8203,
"kunde": {
"id": 1,
"navn": "Norsk Testførerforbund"
},
"dato": "2026-10-30",
"beskrivelse": "Hotell listekurs Kari Testesen, Ola Testmann, Per Prøve og Anne Eksempel",
"netto": 48900
},
{
"dto": {
"id": 604,
"fakturautkast": null,
"kjop": 654
},
"handel": 8300,
"kunde": {
"id": 1,
"navn": "Norsk Testførerforbund"
},
"dato": "2026-11-25",
"beskrivelse": "Lisens til medlemsregister for klubbene",
"netto": 4999
}
]
},
"medUtkastPerUtkast": {
"701": [
{
"dto": {
"id": 603,
"fakturautkast": 701,
"kjop": 653
},
"handel": 8205,
"kunde": {
"id": 1,
"navn": "Norsk Testførerforbund"
},
"dato": "2026-11-11",
"beskrivelse": "Lunsj lønnskurs 11.11",
"netto": 2100
}
]
}
},
"futkast": [
{
"uuid": "u-701",
"type": "SALG",
"til": "Norsk Testførerforbund",
"bruttoNok": 2100
}
],
"futkast1": {
"id": 701,
"uuid": "u-701",
"kommentar": "Lønnskurs 11. november 2026"
},
"kalender": {
"items": [
{
"id": "c1",
"summary": "Listekurs",
"start": {
"date": "2026-10-14"
},
"end": {
"date": "2026-10-16"
}
},
{
"id": "c2",
"summary": "Lønnskurs",
"start": {
"date": "2026-11-11"
},
"end": {
"date": "2026-11-12"
}
},
{
"id": "c3",
"summary": "Pensjonskurs",
"start": {
"date": "2026-11-12"
},
"end": {
"date": "2026-11-13"
}
},
{
"id": "c4",
"summary": "Pensjonskurs",
"start": {
"date": "2026-05-20"
},
"end": {
"date": "2026-05-21"
}
},
{
"id": "c5",
"summary": "Høstfest",
"start": {
"date": "2026-11-21"
},
"end": {
"date": "2026-11-22"
}
}
]
},
"vf8208": [
{
"dto": {
"id": 650,
"faktura": 9103,
"netto": 15000
},
"beskrivelse": "Lunsj pensjonskurs 20.5",
"netto": 15000,
"kunde": {
"navn": "Norsk Testførerforbund"
}
}
],
"utbet": {
"11": [
{
"id": 1,
"statusKode": "VENTER_PÅ_GODKJENNING",
"evtBetaltTilNavn": "Kari Testesen",
"kontrollSum": 1240,
"forventetBetalingsDato": "2026-12-27"
},
{
"id": 2,
"statusKode": "VENTER_PÅ_GODKJENNING",
"evtBetaltTilNavn": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"kontrollSum": 128450.75,
"forventetBetalingsDato": "2026-12-28"
}
]
},
"handel": {
"id": 8001,
"dato": "2026-10-28",
"kontakt": {
"navn": "Papirhuset Demo AS"
},
"betalinger": [],
"linjer": [
{
"id": 1,
"beskrivelse": "Trykking av brosjyrer",
"netto": 3250,
"brutto": 3250,
"konto": {
"kontonummer": "6800",
"navn": "Kontorrekvisita"
}
}
],
"bilag": [
{
"name": "Faktura Papirhuset.pdf",
"url": "/filer/8001"
}
]
},
"handelhotell": {
"id": 8203,
"dato": "2026-10-30",
"kontakt": {
"navn": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS"
},
"betalinger": [
{
"dato": "2026-11-14"
}
],
"linjer": [
{
"id": 1,
"beskrivelse": "Hotell listekurs Kari Testesen, Ola Testmann, Per Prøve og Anne Eksempel",
"brutto": 48900,
"konto": {
"kontonummer": "6864",
"navn": "Kurskostnader som viderefaktureres til forbundet"
}
}
],
"bilag": [
{
"name": "Faktura_hotell_2026-11-11.pdf",
"url": "/filer/8203"
}
]
},
"vippsliste": [
{
"utbetalingsnr": 501,
"netto": 8420,
"utbetalt": "2026-11-24"
},
{
"utbetalingsnr": 502,
"netto": 1260,
"utbetalt": "2026-11-27"
}
],
"vippslinjer": {
"109": {
"utbetalingsnr": 501,
"vippsnr": 90001,
"deler": [
{
"arrangement": "Høstfest i Prøvedalen",
"brutto": 5100,
"gebyr": 48,
"netto": 5052,
"brutto_foring": true
},
{
"arrangement": "Medlemskveld med quiz og langt navn for å se hva som skjer",
"brutto": 3400,
"gebyr": 32,
"netto": 3368,
"brutto_foring": false
}
],
"salgsdager": [
{
"dato": "2026-11-21",
"belop": 8500,
"antall": 34
}
]
},
"110": {
"utbetalingsnr": 502,
"vippsnr": 90001,
"deler": [
{
"arrangement": "Høstfest i Prøvedalen",
"brutto": 1272,
"gebyr": 12,
"netto": 1260,
"brutto_foring": false
}
],
"salgsdager": [
{
"dato": "2026-11-21",
"belop": 8500,
"antall": 34
}
]
}
},
"soknader": [
{
"message_id": "m1",
"epost_id": "es1",
"emne": "Utgiftsdekning Prøvekonferansen",
"person": "Kari Testesen",
"filnavn": [
"Skjema.pdf",
"Taxi.pdf",
"IMG_1234.jpg"
],
"sendt_at": "2026-12-15",
"dato": "2026-12-14",
"belop": 1986
}
],
"soknad": {
"navn": "Kari Testesen",
"kontonr": "00000000009",
"kontakt": {
"id": 5,
"navn": "Kari Testesen",
"kontonr": "00000000005"
},
"konto": "6863",
"kontoer": [
{
"kode": "6863",
"navn": "Prøvekonferansen"
},
{
"kode": "7140",
"navn": "Reisekostnad, ikke oppgavepliktig"
}
],
"dato": "2026-12-14",
"skjema": {
"id": 4001,
"navn": "Skjema.pdf"
},
"linjer": [
{
"tekst": "Taxi fra stasjonen til konferansehotellet sent på kvelden",
"dato": "2026-12-10",
"belop": 48600,
"vedlegg_id": 4002,
"vedlegg_navn": "Taxi.pdf"
},
{
"tekst": "Togbillett",
"dato": "2026-12-10",
"belop": 150000,
"vedlegg_id": 4003,
"vedlegg_navn": "Togbillett-prøvebyen-tur-retur.pdf"
}
],
"total": 198600,
"advarsler": [
"Kvitteringen for taxi er uten dato."
],
"vedlegg": [
{
"id": 4001,
"navn": "Skjema.pdf"
},
{
"id": 4002,
"navn": "Taxi.pdf"
},
{
"id": 4003,
"navn": "Togbillett-prøvebyen-tur-retur.pdf"
}
],
"registrert": null
},
"saker": [
{
"id": 1,
"opprettet": "2026-12-01",
"faktura_id": 9102,
"fakturanr": "9002",
"kunde": "Norsk Testførerforbund",
"kunde_epost": "post@example.com",
"metode": "ehf",
"fakturert_dato": "2026-11-20",
"kjop_id": 8202,
"kjop_dato": "2026-10-15",
"leverandor": "Prøverestaurant Fjorden og Fjellet Middagsservering AS",
"linjetekst": "Middag listekurs 14.10",
"belop": 12450.5,
"kvittering_festet_tid": null,
"epost_sendt_tid": null,
"epost_til": null
}
],
"utlegg": [
{
"id": 1,
"person": "Kari Testesen",
"mottaker": "Kari Testesen",
"konto": "00000000005",
"dato": "2026-11-01",
"belop": 640,
"beskrivelse": "Utlegg til mat og reise på samling i Prøvedalen",
"type": "utlegg",
"belop_fra": "epost",
"epost_trad": null,
"gruppe": null,
"merknad": null,
"betalt_dato": "2026-11-10",
"betalt_belop": 640,
"markert_betalt": null,
"annen_konto": null
},
{
"id": 2,
"person": "Ola Testmann",
"mottaker": "Ola Testmann",
"konto": "00000000005",
"dato": "2026-11-15",
"belop": 1875.5,
"beskrivelse": "Utlegg til mat og reise på samling i Prøvedalen",
"type": "utlegg",
"belop_fra": "epost",
"epost_trad": null,
"gruppe": null,
"merknad": null,
"betalt_dato": null,
"betalt_belop": null,
"markert_betalt": null,
"annen_konto": null
},
{
"id": 3,
"person": "Ola Testmann",
"mottaker": "Ola Testmann",
"konto": "00000000005",
"dato": "2026-12-01",
"belop": 220,
"beskrivelse": "Utlegg til mat og reise på samling i Prøvedalen",
"type": "utlegg",
"belop_fra": "epost",
"epost_trad": null,
"gruppe": null,
"merknad": null,
"betalt_dato": null,
"betalt_belop": null,
"markert_betalt": null,
"annen_konto": null
},
{
"id": 4,
"person": "Per-Kristian Prøvenes-Eksempelstad",
"mottaker": "Per-Kristian Prøvenes-Eksempelstad",
"konto": "00000000005",
"dato": "2026-12-05",
"belop": 98765,
"beskrivelse": "Utlegg til mat og reise på samling i Prøvedalen",
"type": "utlegg",
"belop_fra": "epost",
"epost_trad": null,
"gruppe": null,
"merknad": "Mangler kvittering for hotellet",
"betalt_dato": null,
"betalt_belop": null,
"markert_betalt": null,
"annen_konto": null
}
],
"poeng": {
"poeng_i_dag": 35,
"linjer_i_dag": 4,
"alle_poeng_i_dag": 35,
"linjer_totalt": 812,
"beste_dag": 40,
"rekke": 3
},
"kjopforlinje": {
"purchase_id": 8003,
"dato": "2026-10-20",
"leverandor": "Prøveforlaget AS",
"beskrivelse": "Årsabonnement fagblad",
"konto": "6840",
"kontonavn": "Aviser, tidsskrifter og bøker",
"ganger": 3,
"filnavn": "Faktura Prøveforlaget.pdf",
"url": "/filer/8003"
},
"bilaginfo": [
{
"nokkel": "innboks:2001",
"dato": "2026-10-02",
"type": "kjopt",
"belop": 412.5,
"belop_sjekket": true,
"status": "Klar til å føres",
"status_art": "ok"
},
{
"nokkel": "innboks:2003",
"dato": "2026-10-01",
"type": "faktura",
"forfall": "2026-10-16",
"belop": 128450.75,
"status": "Annet beløp enn banklinja",
"status_art": "sjekk"
},
{
"nokkel": "innboks:2004",
"dato": "2026-10-14",
"type": "kjopt",
"belop": 890,
"status": "Ingen betaling fra foreningen",
"status_art": "sjekk"
},
{
"nokkel": "innboks:2005",
"dato": "2026-11-01",
"type": "faktura",
"forfall": "2026-11-14",
"belop": 2999,
"status": "Ikke betalt",
"status_art": "sjekk"
},
{
"nokkel": "innboks:2008",
"dato": "2026-11-02",
"type": "kjopt",
"belop": 799
},
{
"nokkel": "innboks:2009",
"dato": "2026-12-07",
"type": "kjopt",
"belop": 2210
}
],
"kistatus": {
"sist": 1798100000,
"jobber": false,
"oppsummering": "Så over 12 linjer",
"billig": 1798150000,
"dyr": 1798000000,
"live_sist": 1798155000,
"live_venter": 2,
"grundig_sist": 1797900000,
"grundig_oppsummering": "Fant bilag til 3 linjer og rettet 1 konto.",
"grundig_detaljer": [
{
"navn": "Eksempel Kontorrekvisita",
"utfall": "Bilag funnet i e-posten"
},
{
"navn": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"utfall": "Ingen kvittering funnet, spør hotellet om kopi av fakturaen"
}
],
"grundig_jobber": false,
"grundig_auto": 1798400000,
"venter": [
{
"navn": "Demoreiser AS",
"hvorfor": "Venter på svar"
}
],
"leser": 1
},
"kikonto": [
{
"linje_id": 104,
"konto": "6800",
"beskrivelse": "Kontorrekvisita til kontoret",
"hvorfor": "Butikken selger kontorutstyr",
"sikker": true
}
],
"epoststatus": {
"lest": 1200,
"igjen": 35,
"bilder": 20,
"bilder_lest": 12,
"les_selv": 2
},
"lesselv": [
{
"uid": 1,
"indeks": 0,
"filnavn": "IMG_0001.jpg",
"mime": "image/jpeg",
"fra": "ola@example.com",
"fra_navn": "Ola Testmann",
"emne": "Kvittering fra butikken",
"dato": "2026-11-02"
},
{
"uid": 2,
"indeks": 0,
"filnavn": "kvittering.pdf",
"mime": "application/pdf",
"fra": "x@example.com",
"fra_navn": "Foreningen for svært lange navn i Nordre Prøvedalen",
"emne": "Middag",
"dato": "2026-11-04"
}
],
"bilagsok": {
"epost": [],
"meldinger": [
{
"id": 1,
"kilde": "signal",
"chat": "Testgruppa",
"avsender": "Kari Testesen",
"dato": "2026-12-02",
"tekst": "Her er kvitteringen for innkjøpet i går",
"belop": 350,
"filnavn": "IMG_2.jpg",
"mime": "image/jpeg",
"har_fil": true
}
]
},
"utkastliste": {
"utkast": [
{
"id": 701,
"uuid": "u-701",
"kunde": "Norsk Testførerforbund",
"linjer": 2,
"sum": 2100,
"tekst": "Lønnskurs 11. november 2026",
"innhold": [
{
"tekst": "Lunsj",
"antall": 1
}
]
},
{
"id": 702,
"uuid": "u-702",
"kunde": "Prøvebyen Fagforening",
"linjer": 3,
"sum": 8450,
"tekst": "Profilprodukter fra Testforeningen",
"innhold": [
{
"tekst": "Genser med logo på brystet og navn på ryggen",
"antall": 12
},
{
"tekst": "Lue",
"antall": 30
},
{
"tekst": "Termokopp",
"antall": 5
}
]
}
]
},
"utkasthent": {
"id": 702,
"uuid": "u-702",
"avtrykk": "a",
"kunde_id": 2,
"dato": "2026-12-20",
"dager_forfall": 14,
"deres_ref": "Ola Testmann",
"var_ref": "Kari Testesen",
"tekst": "Profilprodukter fra Testforeningen",
"linjer": [
{
"tekst": "Genser med logo på brystet og navn på ryggen",
"antall": 12,
"enhetspris": 450,
"mva": "OUTSIDE",
"konto": "3900",
"nr": 0
},
{
"tekst": "Lue",
"antall": 30,
"enhetspris": 85,
"mva": "OUTSIDE",
"konto": "3900",
"nr": 1
},
{
"tekst": "Termokopp",
"antall": 5,
"enhetspris": 100,
"mva": "OUTSIDE",
"konto": "3900",
"nr": 2
}
],
"vedlegg": [
{
"navn": "Bestilling.pdf",
"url": "https://example.com/b.pdf"
}
]
},
"usendte": {
"fakturaer": [
{
"id": 9106,
"nr": 9006,
"dato": "2026-12-18",
"kunde": "Norsk Testførerforbund",
"brutto": 15890,
"tekst": "Listekurs 14.–15. oktober 2026",
"innhold": [
{
"tekst": "Lunsj",
"antall": 1
},
{
"tekst": "Hotell",
"antall": 4
}
]
}
]
},
"dokumentasjon": {
"faktura": {
"nr": 9006,
"brutto": 50790,
"tekst": "Listekurs 14.–15. oktober 2026",
"sendt": false
},
"kunde": {
"navn": "Norsk Testførerforbund",
"orgnr": "000000001",
"epost": "post@example.com",
"kontakter": [
{
"navn": "Per Prøve",
"epost": "per@example.com"
}
]
},
"tidligere": [
{
"nr": "9002",
"dato": "2026-11-20",
"metode": "ehf",
"status": "confirmed",
"betalt": false
},
{
"nr": "9003",
"dato": "2026-06-01",
"metode": "ehf",
"status": "confirmed",
"betalt": true
}
],
"linjer": [
{
"tekst": "Lunsj listekurs 14.10",
"belop": 1890,
"kjop": {
"id": 8201,
"leverandor": "Testmat Sentrum AS",
"dato": "2026-10-14"
},
"vedlegg": [
{
"url": "https://example.com/1.pdf",
"navn": "kvittering.pdf",
"lagt_ved": false,
"pent_navn": "Lunsj Testmat 14.10.pdf"
}
]
},
{
"tekst": "Hotell listekurs Kari Testesen, Ola Testmann, Per Prøve og Anne Eksempel",
"belop": 48900,
"kjop": {
"id": 8203,
"leverandor": "Nordre Prøvedalen Konferansehotell og Selskapslokaler Avdeling Sentrum AS",
"dato": "2026-10-30"
},
"vedlegg": [
{
"url": "https://example.com/2.pdf",
"navn": "Faktura_hotell_2026-11-11.pdf",
"lagt_ved": false
}
]
},
{
"tekst": "Middag listekurs",
"belop": 12450.5,
"kjop": null,
"vedlegg": []
}
]
},
"grunnlag": [
{
"id": "g1",
"navn": "Genser",
"linjetekst": "Genser med logo på brystet og navn på ryggen",
"bestilt": {
"antall": 12
},
"per_stk": 450,
"kjop": [],
"oppgitt": [
{
"pris": 420,
"dato": "2026-10-01",
"hvor": "E-post"
}
],
"merknad": "Prisen er endret etter bestillingen",
"merknad_varsel": true
}
],
"csv": "Grunnbeløp,85\n,\nKlubbnavn,,Antall medlemmer,Utbetaling,Faktor,Merknad\nKlubb Vy,,25,\"4250\",2,\nKlubb SJ,,15,\"2550\",2,\nTotal,,40,6800,,\n",
"filer": {
"files": [
{
"id": "ark1",
"name": "Kontingentutbetaling November 2026",
"createdTime": "2026-12-01T10:00:00.000Z"
}
]
},
"belop": {
"2001": "412,50",
"2002": "124,10",
"2003": "128 450,75",
"2004": "890,00",
"2005": "2 999,00",
"2008": "799,00",
"2009": "2 210,00",
"4001": "1 986,00",
"4002": "468,00",
"4003": "1 500,00",
"3001": "2 210,00",
"3002": "5 000,00"
}
}
"""#
}
#endif
