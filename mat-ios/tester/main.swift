import Foundation

// Prøver regnereglene i Mat uten Xcode, skjerm eller nett (oppdiktede måltider): mat-ios/tester/kjor.sh
var feil = 0
func lik<T: Equatable>(_ a: T, _ b: T, _ hva: String) { if a == b { print("✓ \(hva)") } else { feil += 1; print("✗ \(hva): fikk \(a), ventet \(b)") } }
var k = Calendar(identifier: .gregorian); k.timeZone = TimeZone(identifier: "Europe/Oslo")!
func t(_ d: Int, _ h: Int, _ m: Int = 0) -> Date { k.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: m))! }
func vare(_ navn: String, _ g: Double, _ p: [String: Double] = ["kcal": 100, "protein": 10], _ po: [Porsjon] = []) -> Vare { Vare(navn: navn, gram: g, mengde: "", per100: p, kilde: "matvaretabellen", porsjoner: po) }
func mal(_ tittel: String, _ tid: Date, _ v: [Vare]) -> Maltid { var m = Maltid(); m.tittel = tittel; m.tid = tid; m.varer = v; return m }

let brod = vare("Grovbrød", 80, ["kcal": 239, "protein": 9.3, "fiber": 6], [Porsjon(navn: "skive", gram: 40)])
lik((brod.verdi(.kcal) * 10).rounded() / 10, 191.2, "to skiver grovbrød")
lik(brod.verdi(.salt), 0, "næring som mangler, teller som 0")
lik(Regler.ned(brod), 40, "− tar en hel skive fra to")
lik(Regler.opp(brod), 120, "+ legger til en hel skive")
lik(Regler.endret(brod, gram: 120).mengde, "3 × skive", "mengde i porsjoner")
lik(Regler.endret(brod, gram: 90).mengde, "90 g", "mengde i gram")
lik(Regler.endret(brod, gram: -10).gram, 1, "aldri under 1 g")
lik(Regler.ned(vare("Laks", 150)), 140, "steg uten porsjon")
let laks = vare("Laks", 150, ["kcal": 200], [Porsjon(navn: "porsjon", gram: 150)])
lik(Regler.ned(laks), 140, "− på én porsjon gir litt mindre, aldri 1 g")
lik(Regler.opp(Regler.endret(laks, gram: Regler.ned(laks))), 150, "+ går tilbake til hel porsjon")
lik(Regler.opp(laks), 300, "+ på en hel porsjon gir to")
lik(Regler.porsjonstekst(1, "pr brødskive", gange: false), "Til 1 brødskive", "porsjon for pålegg")
lik(Regler.porsjonstekst(2, "pr brødskive"), "Til 2 brødskiver", "porsjon for pålegg, to")
lik(Regler.ryddMengde("1 pr brødskive"), "Til 1 brødskive", "mengde fra serveren")
lik(Regler.ryddMengde("2 × skive"), "2 × skive", "vanlig mengde røres ikke")

let claude = [vare("Brød", 80), vare("Kaffe", 200), vare("Ost", 20)]
let rettet = [vare("Brød", 40), vare("Kaffe", 200)]   // halvert brødet og fjernet osten
let nytt = [vare("Brød", 80), vare("Kaffe", 300), vare("Ost", 20), vare("Egg", 60)]
lik(Regler.behold(forrige: claude, naa: rettet, ny: nytt).map { "\($0.navn) \(Int($0.gram))" }, ["Brød 40", "Kaffe 300", "Egg 60"], "rettet for hånd beholdes når teksten tolkes på nytt")
lik(Regler.behold(forrige: [vare("Brød", 80)], naa: [vare("Brød", 80), vare("Smør", 10)], ny: [vare("Brød", 80), vare("Kaffe", 200)]).map(\.navn), ["Brød", "Kaffe", "Smør"], "svaret og Legg til blir stående når teksten tolkes på nytt")
lik(Regler.behold(forrige: [vare("Brød", 80)], naa: [vare("Brød", 80), vare("Smør", 10)], ny: [vare("Brød", 80), vare("Smør", 20)]).map { Int($0.gram) }, [80, 20], "nevnt i teksten: ikke to ganger")
let spm = Sporsmal(tekst: "Smør?", valg: [.init(tekst: "Ja", varer: [vare("Smør", 10)]), .init(tekst: "Nei", varer: [])])
let beholdt = Regler.etterTolking(sporsmal: spm, svar: "Ja", forSvar: ["Brød": 1], tolket: [vare("Brød", 80), vare("Kaffe", 200)], varer: [vare("Brød", 80), vare("Kaffe", 200), vare("Smør", 10)], nytt: nil)
lik(beholdt.svar, "Ja", "svaret står etter ny tolking")
lik(Regler.utenSvar([vare("Brød", 80), vare("Kaffe", 200), vare("Smør", 10)], lagtTil: spm.valg[0].varer, for_: beholdt.forSvar).count, 2, "og kan tas bort igjen")
lik(Regler.etterTolking(sporsmal: spm, svar: "Ja", forSvar: ["Brød": 1], tolket: [vare("Brød", 80), vare("Smør", 10)], varer: [], nytt: nil).svar, nil, "smøret står i teksten: svaret slippes")
for g in [3.0, 5, 6] {
    let liten = vare("Pålegg", g, ["kcal": 1], [Porsjon(navn: "porsjon", gram: g)])
    let minus = Regler.endret(liten, gram: Regler.ned(liten))
    lik(minus.gram > 1, true, "− på \(Int(g)) g gir ikke 1 g")
    lik(Regler.opp(minus), g, "+ går tilbake til \(Int(g)) g")
}
lik(Regler.utenSvar([vare("Smør", 5), vare("Brød", 80), vare("Smør", 10)], lagtTil: [vare("Smør", 10)], for_: ["Smør": 1, "Brød": 1]).map { Int($0.gram) }, [5, 80], "bytte svar tar bare det svaret la til")
lik(Regler.utenSvar([vare("Smør", 5)], lagtTil: [vare("Smør", 10)], for_: ["Smør": 1]).count, 1, "svarets vare alt fjernet: den gamle står")
let uten = mal("", t(21, 9), [vare("Brød", 80), vare("Ost", 20)])
lik(uten.visTittel, "Brød, Ost", "uten tittel: navnene på varene")
lik(Regler.unike([uten]).count, 1, "måltid uten tittel er med i Som før")

let logg = [mal("Kaffe", t(22, 7), [vare("Kaffe", 200)]), mal("Havregrøt", t(21, 7), [vare("Grøt", 300), vare("Bær", 50)]), mal("Havregrøt", t(20, 7, 30), [vare("Grøt", 250), vare("Bær", 50)]),
            mal("Kaffe", t(21, 7), [vare("Kaffe", 200)]), mal("Kaffe", t(20, 8), [vare("Kaffe", 200)]), mal("Taco", t(20, 18), [vare("Taco", 400)])]
lik(Regler.pleier(logg, naa: t(22, 7, 30), k).map(\.tittel), ["Kaffe", "Havregrøt", "Taco"], "det han pleier om morgenen")
lik(Regler.pleier(logg, naa: t(22, 7, 30), k)[1].varer[0].gram, 300, "siste utgave av måltidet brukes")
lik(Regler.pleier(logg + [mal("Havregrøt", t(22, 7, 10), [vare("Grøt", 300), vare("Bær", 50)])], naa: t(22, 7, 30), k).map(\.tittel), ["Kaffe", "Taco"], "alt spist i dag foreslås ikke")
lik(Regler.unike(logg, sok: "bær").map(\.tittel), ["Havregrøt"], "søk i varene, hvert måltid én gang")
lik(Regler.sum(Regler.paaDag(logg, t(21, 12), k), .kcal), 550, "summen for en dag")
lik(Regler.snitt(logg, .kcal, dager: [t(20, 12), t(21, 12), t(19, 12)], k), 725, "snittet hopper over dager uten logg")
lik(Regler.andel(200, Maal(naering: .protein, retning: .minst, verdi: 130)), 1, "streken stopper på full")

let a = mal("A", t(21, 9), [vare("a", 100)]), b = mal("B", t(21, 10), [vare("b", 100)]), c = mal("C", t(21, 11), [vare("c", 100)]), gammel = mal("G", t(1, 9), [vare("g", 100)])
var aSky = a; aSky.tittel = "A fra skyen"; var bSky = b; bSky.tittel = "B fra skyen"
let f = Regler.flett(lokale: [a, b, c, gammel], sky: [aSky, bSky], venter: [b.id], slettet: [], nylig: [], fra: t(10, 0))
lik(f.map(\.tittel), ["B", "A fra skyen", "G"], "skyen vinner, unntatt det som venter; slettet på en annen enhet forsvinner; gammelt står")
lik(Regler.flett(lokale: [c], sky: [], venter: [], slettet: [], nylig: [c.id], fra: t(10, 0)).count, 1, "sendt mens hentingen gikk, blir stående")
lik(Regler.flett(lokale: [], sky: [a], venter: [], slettet: [a.id], nylig: [], fra: t(10, 0)).count, 0, "slettet her kommer ikke tilbake")

var medSporsmal = a; medSporsmal.svar = "Smør"
var aNy = a; aNy.varer[0].id = UUID()
lik(Regler.flett(lokale: [medSporsmal], sky: [aNy], venter: [], slettet: [], nylig: [], fra: t(10, 0)).first?.svar, "Smør", "uendret i skyen: telefonens utgave beholdes")

var skrevetPaaNytt = a; skrevetPaaNytt.venter = "to skiver til"
lik(Regler.flett(lokale: [skrevetPaaNytt], sky: [aSky], venter: [], slettet: [], nylig: [], fra: t(10, 0)).first?.venter, "to skiver til", "tekst som ikke er tolket, går ikke tapt")

let tider = ["2026-12-22T07:20:00+00:00", "2026-12-22T07:20:00.5+00:00", "2026-12-22T07:20:00.500000+00:00", "2026-12-22T07:20:00.500Z", "2026-12-22T08:20:00.500000+01:00"].map { Regler.dato($0)?.timeIntervalSince1970 ?? -1 }
lik(Set(tider.dropFirst()).count == 1 && tider[1] - tider[0] == 0.5, true, "tidspunkt fra databasen, alle former")
lik(Regler.dato("tull") == nil, true, "ugyldig tidspunkt")

let json = #"{"tittel":"T","varer":[{"navn":"Ost","gram":20,"mengde":"2 skiver","per100":{"kcal":350},"kilde":"anslag","kilde_id":null,"kilde_navn":null}]}"#
struct Svar: Decodable { var tittel: String; var varer: [Vare] }
let s = try JSONDecoder().decode(Svar.self, from: Data(json.utf8))
lik(s.varer[0].verdi(.kcal), 70, "svaret fra serveren leses, også uten porsjoner")
lik(try JSONDecoder().decode(Vare.self, from: JSONEncoder().encode(brod)).porsjoner, brod.porsjoner, "vare lagres og leses likt")
exit(feil == 0 ? 0 : 1)
