import Foundation

nonisolated(unsafe) var feil = 0
nonisolated(unsafe) var antall = 0
func lik<T: Equatable>(_ a: T, _ b: T, _ hva: String, linje: Int = #line) {
    antall += 1
    if a != b { feil += 1; print("FEIL linje \(linje): \(hva): fikk \(a), ventet \(b)") }
}
var kal = Calendar(identifier: .gregorian)
kal.timeZone = TimeZone(identifier: "Europe/Oslo")!
func d(_ s: String) -> Date { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = kal.timeZone; f.dateFormat = "yyyy-MM-dd HH:mm"; return f.date(from: s)! }
func sett(_ kg: Double, _ reps: Int, _ tid: Date? = nil) -> Sett { Sett(kg: kg, reps: reps, ferdig: true, tid: tid) }
func ov(_ navn: String, _ s: [Sett]) -> Ovelse { Ovelse(navn: navn, muskler: ["bryst"], mal: Mal(sett: 3, reps: 8, kg: 50, hvileSek: 90), sett: s) }
func okt(_ start: Date, _ o: [Ovelse] = []) -> Okt { Okt(start: start, navn: "Push", ovelser: o) }

// Talen, med tegnsetting fra gjenkjenningen
lik(Tolk.lokal("80 kilo 8"), .sett(kg: 80, reps: 8), "uten tegn")
lik(Tolk.lokal("80 kilo, 8."), .sett(kg: 80, reps: 8), "komma etter kilo")
lik(Tolk.lokal("22,5 kilo, 8 reps."), .sett(kg: 22.5, reps: 8), "desimal")
lik(Tolk.lokal("Åtte på 60."), .sett(kg: 60, reps: 8), "tallord")
lik(Tolk.lokal("8 til."), .sett(kg: nil, reps: 8), "bare reps")
lik(Tolk.lokal("10 kilo 10"), .sett(kg: 10, reps: 10), "like tall")
lik(Tolk.lokal("En, to, tre, fire."), .ingenting, "teller høyt")
lik(Tolk.lokal("6 7 8"), .ingenting, "teller høyt med tall")
lik(Tolk.lokal("0"), .prat, "null reps er ikke et sett")
lik(Tolk.lokal("Neste."), .neste, "neste")
lik(Tolk.lokal("Neste sang."), .musikk("neste"), "neste sang")
lik(Tolk.lokal("Jeg er ferdig med økta."), .ferdig, "ferdig")
lik(Tolk.lokal("Coach, stille."), .stille, "komma i «coach stille»")
lik(Tolk.lokal("..."), .ingenting, "bare tegn")

// Rekorden som loves, er den som gis
for (kg, reps) in [(100.0, 5), (62.5, 8), (80, 1), (20, 15)] {
    let b = Regn.e1rm(sett(kg, reps))
    for ny in stride(from: 10.0, through: 140, by: 2.5) {
        let n = Regn.rekordReps(kg: ny, beste: b)!
        lik(Regn.e1rm(sett(ny, n)) > b, true, "\(ny) x \(n) slår \(kg) x \(reps)")
        if n > 1 { lik(Regn.e1rm(sett(ny, n - 1)) > b, false, "\(ny) x \(n - 1) slår ikke") }
    }
}
lik(Regn.rekordReps(kg: 0, beste: 50), nil, "kroppsvekt")

// Når økta sluttet: glemt over nyttår
let s1 = d("2026-12-31 22:10")
var glemt = okt(d("2026-12-31 21:30"), [ov("Benkpress", [sett(80, 8, s1)])])
lik(Regn.slutt(glemt, naa: d("2027-01-01 10:00")), s1.addingTimeInterval(120), "glemt til neste år")
lik(Regn.slutt(glemt, naa: d("2026-12-31 22:15")), d("2026-12-31 22:15"), "vanlig")
lik(Regn.slutt(okt(s1), naa: d("2027-01-01 10:00")), d("2027-01-01 10:00"), "ingen sett")

// Neste trening
lik(Regn.nesteTrening(etter: d("2026-12-30 20:00"), naa: d("2026-12-30 20:01"), kalender: kal), d("2027-01-01 20:00"), "årsskifte")
lik(Regn.nesteTrening(etter: d("2026-12-20 20:00"), naa: d("2026-12-28 09:00"), kalender: kal), d("2026-12-28 09:00"), "sendt sent")

// Siste natt
lik(Regn.nattFra(d("2026-12-22 07:00"), kalender: kal), d("2026-12-21 18:00"), "morgen")
lik(Regn.nattFra(d("2026-12-22 21:00"), kalender: kal), d("2026-12-21 18:00"), "kveld: hele natta med")
lik(Regn.nattFra(d("2027-01-01 00:30"), kalender: kal), d("2026-12-30 18:00"), "etter midnatt på nyttårsaften")

// Styrkescore: samme svar uansett rekkefølge når flere øvelser er gjort like mange ganger
let naa = d("2026-12-22 12:00")
let sju = (1...7).map { ov("Øvelse \($0)", [sett(Double($0) * 10, 1)]) }
let a = Regn.styrkescore([okt(naa, sju)], per: naa)
lik(a, 70 + 60 + 50 + 40 + 30, "de fem tyngste")
for _ in 0..<20 { lik(Regn.styrkescore([okt(naa, sju.shuffled())], per: naa), a, "lik ved ny rekkefølge") }
lik(Regn.styrkescore([okt(naa.addingTimeInterval(-31 * 86400), sju)], per: naa), 0, "eldre enn 30 dager")

// Fletting med skyen
let x = okt(d("2026-12-01 10:00")), y = okt(d("2026-12-02 10:00")), z = okt(d("2026-12-03 10:00"))
var f = Regn.flett(lokale: [x, y], sky: [y, z], venter: [], slettes: [], kjent: [x.id, y.id], grense: .distantPast)
lik(f.okter.map(\.id), [z.id, y.id], "slettet på en annen enhet kommer ikke igjen"); lik(f.lastOpp, [], "ingenting lastes opp")
f = Regn.flett(lokale: [x, y], sky: [y], venter: [], slettes: [], kjent: [y.id], grense: .distantPast)
lik(f.okter.count, 2, "ny lokal økt beholdes"); lik(f.lastOpp.map(\.id), [x.id], "og lastes opp")
f = Regn.flett(lokale: [x], sky: [], venter: [], slettes: [], kjent: [x.id], grense: .distantPast)
lik(f.okter.map(\.id), [x.id], "tomt svar sletter ingenting")
var y2 = y; y2.navn = "Rettet"
f = Regn.flett(lokale: [y2], sky: [y], venter: [y.id], slettes: [], kjent: [y.id], grense: .distantPast)
lik(f.okter.first?.navn, "Rettet", "rettet uten nett"); lik(f.lastOpp.count, 1, "sendes")
f = Regn.flett(lokale: [], sky: [y, z], venter: [], slettes: [z.id], kjent: [], grense: .distantPast)
lik(f.okter.map(\.id), [y.id], "slettet her, ikke nådd skyen")
f = Regn.flett(lokale: [x], sky: [y, z], venter: [], slettes: [], kjent: [], grense: d("2026-12-02 10:00"))
lik(f.okter.count, 3, "eldre enn det skyen sendte beholdes"); lik(f.lastOpp, [], "uten ny opplasting")

// Banneret viser norsk, aldri råteksten; entall skrives som entall (kodegjennomgang 25.12.2026)
// Banneret ved henting: uten dekning på senteret er ikke en feil når appen henter av seg selv (synk2-1)
lik(Regn.visHentefeil(automatisk: true, urlKode: -1009), false, "tatt fram uten nett: ikke banner")
lik(Regn.visHentefeil(automatisk: true, urlKode: -1001), false, "tatt fram, tidsavbrudd: ikke banner")
lik(Regn.visHentefeil(automatisk: true, urlKode: -1005), false, "tatt fram, mistet forbindelsen: ikke banner")
lik(Regn.visHentefeil(automatisk: false, urlKode: -1009), true, "dro for å oppdatere uten nett: banner")
lik(Regn.visHentefeil(automatisk: true, urlKode: nil), true, "serveren svarte med feil: banner")
lik(Regn.visHentefeil(automatisk: true, urlKode: -1202), true, "sertifikatfeil er en ekte feil: banner")
lik(Regn.visHentefeil(automatisk: false, urlKode: nil), true, "feil ved noe han trykket på: banner")

lik(Regn.bannertekst(kode: 500), "Tjenesten har en feil akkurat nå. Prøv igjen om litt.", "serverfeil")
lik(Regn.bannertekst(kode: 401), "Innloggingen virket ikke. Logg inn på nytt.", "innlogging")
lik(Regn.bannertekst(kode: nil), "Det gikk ikke. Prøv igjen om litt.", "ukjent feil")
lik(Format.antall(1, "rekord", "rekorder"), "1 rekord", "entall")
lik(Format.antall(0, "øvelse", "øvelser"), "0 øvelser", "flertall")

print(feil == 0 ? "Alle \(antall) prøver gikk" : "\(feil) av \(antall) feilet")
exit(feil == 0 ? 0 : 1)
