// Bare i grenen skjermbilder/mat: prøver for etterkontrollen. Oppdiktede data.
import Foundation
func v(_ n: String, _ g: Double, _ p: [Porsjon] = []) -> Vare { Vare(navn: n, gram: g, mengde: "\(Int(g)) g", per100: ["kcal": 700], kilde: "anslag", porsjoner: p) }
func vis(_ x: [Vare]) -> String { x.map { "\($0.navn) \(Int($0.gram))" }.joined(separator: ", ") }

// 1. Svaret på spørsmålet (smør) og så mer tekst i Skriv: tolket kjenner ikke til smøret
let claude = [v("Brød", 80)]
let naa = [v("Brød", 80), v("Smør", 10)]
print("behold etter svar:", vis(Regler.behold(forrige: claude, naa: naa, ny: [v("Brød", 80), v("Kaffe", 200)])))
// 2. Ett trykk på minus på små porsjoner
for g in [1.0, 3, 5, 6, 8, 12, 16, 150] {
    let x = v("x", g, [Porsjon(navn: "porsjon", gram: g)])
    print("porsjon \(Int(g)) g: minus gir \(Int(Regler.endret(x, gram: Regler.ned(x)).gram)) g, pluss igjen \(Int(Regler.opp(Regler.endret(x, gram: Regler.ned(x))))) g")
}
