#!/usr/bin/env python3
"""Kobler telefonsidene og «Elisabeths fliser» til resten (KOBLE.md). Kjøres én gang i hjem-rn/, etter flettingen: python3 telefon/koble.py
Stopper uten å skrive noe hvis en linje ikke finnes. Slett fila etterpå."""
import sys
ut = {}
def les(p): return ut.get(p) or open(p).read()
def bytt(p, *par):
    t = les(p)
    for a, b in par:
        if t.count(a) != 1: sys.exit(f'{p}: fant {t.count(a)} ganger: {a[:90]}')
        t = t.replace(a, b)
    ut[p] = t
def mellom(p, a, slutt, b):
    t = les(p)
    if t.count(a) != 1: sys.exit(f'{p}: fant {t.count(a)} ganger: {a[:90]}')
    i = t.index(a); j = t.index(slutt, i); ut[p] = t[:i] + b + t[j:]

# Forhåndsvisninger kan ha egne kilder (tydelige eksempler), og stå stille i lista
bytt('fliser/data.ts',
  ("import { useSyncExternalStore } from 'react';\n", "import { useContext, useSyncExternalStore } from 'react';\nimport { kobling, ProvCtx } from '../telefon/prov';\n"),
  ("K extends keyof Kilder ? Kilder[K] : any> {\n  return useSyncExternalStore((l) => {\n    lyttere.add(l);\n", "K extends keyof Kilder ? Kilder[K] : any> {\n  const prov = useContext(ProvCtx)?.[navn];\n  return useSyncExternalStore((l) => {\n    if (prov) return () => {};\n    lyttere.add(l);\n"),
  ("}, () => kilder[navn] ?? MANGLER) as any;", "}, () => prov ?? kilder[navn] ?? MANGLER) as any;"),
  ("let kilder: Record<string, Kilde<unknown>> = {};\n", "kobling.kilder = true;\nlet kilder: Record<string, Kilde<unknown>> = {};\n"))
bytt('bevegelse.tsx',
  ("import { type ReactNode, useEffect,", "import { type ReactNode, useContext, useEffect,"),
  ("import { AccessibilityInfo, Animated, Easing } from 'react-native';\n", "import { AccessibilityInfo, Animated, Easing } from 'react-native';\nimport { StilleCtx } from './telefon/prov';\n"),
  ("  const [rolig, sett] = useState(true);\n", "  const [rolig, sett] = useState(true), stille = useContext(StilleCtx);\n"),
  ("  return rolig;\n", "  return rolig || stille;\n"))

# Elisabeths profil: bryterne til Tor bestemmer, og det som er av, blir liggende i raden
V = 'meny/vegg.ts'
bytt(V, ("import { kl } from './tid';\n", "import { kl } from './tid';\nimport { medSkjulte, utenKrasj } from '../telefon/skjulte';\nimport { styrbare, tillattFor } from '../telefon/tilgang';\n"))
mellom(V, "/** Flistypene en profil kan bygge med", "/** Flisene denne profilen kan velge mellom", """/** Flistypene en profil kan bygge med: «Elisabeths fliser» (telefon/tilgang.ts), som Tor setter fra telefonen. null: alle. */
export const tillatte = (p: Profil = profil()): string[] | null => (p === 'Elisabeth' ? styrbare().filter((t) => tillattFor(t.type, p)).map((t) => t.type) : null);
export const erTillatt = (type: string, p: Profil = profil()) => tillattFor(type, p);
""")
bytt(V,
  ("  if (h === 'alle') return true;\n", "  // Bryteren til Tor gjelder foran «bare Tor», men ikke foran det som er valgt på flisa\n  if (p === 'Elisabeth' && T) { if (!tillattFor(type, p)) return false; if (h === 'Tor' && valg.hvem !== 'Tor') return true; }\n  if (h === 'alle') return true;\n"),
  ("export function fliser(naer = les().naer): Flis[] { const v = visning()?.fliser; return lov(v && naer === les().naer ? v : fliserUten(naer)); }", "export function fliser(naer = les().naer): Flis[] { const v = visning()?.fliser; return utenKrasj(lov(v && naer === les().naer ? v : fliserUten(naer))); }"),
  ("  if (v?.fliser && her) { settVisning({ ...v, fliser: f }); return; }\n", "  if (v?.fliser && her) { settVisning({ ...v, fliser: f }); return; }\n  // Fliser denne profilen ikke ser nå, skal ikke forsvinne fra raden\n  if (her) f = medSkjulte(fliserUten(naer), f, (x) => forHvem(x.type, valgFor(x)));\n"))
# En flis som byttes ut, husker valgene til neste gang samme type legges til
bytt(V,
  ("import { medSkjulte,", "import { brukHusket, husk as huskValg } from '../telefon/husket';\nimport { medSkjulte,"),
  ("  if (tegnesHer(type) && !o.id) skrivValg(id, type, { ...nyeValg(type), ...valg });\n", "  if (tegnesHer(type) && !o.id) skrivValg(id, type, { ...nyeValg(type), ...(Object.keys(valg).length ? valg : brukHusket(p, type)) });\n"),
  ("  if (tegnesHer(type)) skrivValg(id, type, { ...nyeValg(type), forrige: { id: f.id, type: f.type } });\n", "  if (tegnesHer(type)) skrivValg(id, type, { ...nyeValg(type), ...brukHusket(p, type), forrige: { id: f.id, type: f.type } });\n  huskValg(p, f.type, valgFor(f));\n"))
# Favorittene øverst i «Legg til», den samme raden som på telefonen
L = 'meny/LeggTil.tsx'
bytt(L,
  ("import { boble } from './butikk';\n", "import { leggFavoritt } from '../telefon/favoritt';\nimport { Favorittrad } from '../telefon/Favorittrad';\nimport { boble } from './butikk';\n"),
  ("        {!s && !kat && lagEgen && erTillatt('egen') ? (\n", "        {!s && !kat && !velg ? <Favorittrad b={200} velg={leggFavoritt} /> : null}\n        {!s && !kat && lagEgen && erTillatt('egen') ? (\n"))
bytt('meny/laast.tsx', ("return t.profil === 'Tor' && (t.aapen ?? t.naer)", "return (t.profil === 'Tor' || t.profil === 'Elisabeth') && (t.aapen ?? t.naer)"))

# Smartflisa viser bare det profilen har tilgang til
bytt('smart/Smart.tsx',
  ("import { katalogFor, profil } from '../meny/vegg';", "import { erTillatt, katalogFor, profil } from '../meny/vegg';"),
  (".filter((t) => t && !erElisabeths(t) &&", ".filter((t) => t && erTillatt(t) && !erElisabeths(t) &&"))
# Valgene bak ikonet på telefonen: uten det som bare gjelder en flis som står på en vegg
bytt('meny/Endre.tsx',
  ("export function Flisvalg({ f, t, lukk, lagEgen }: {", "export function Flisvalg({ f, t, lukk, lagEgen, kladd }: { /** En kladd på telefonen, ikke på en vegg ennå */ kladd?: boolean;"),
  ("          <Steder f={f} t={t} lukk={lukk} />\n", "          {kladd ? null : <Steder f={f} t={t} lukk={lukk} />}\n"))
bytt('telefon/Tilpass.tsx', ("{...{ kladd: true }} />", "kladd />"))
# Søkefeltet på telefonen kommer fram når han trykker på lupa, og er klart med en gang
bytt('meny/deler.tsx',
  ("export function Sokefelt({ verdi, sett, hint = 'Søk' }: { ", "export function Sokefelt({ verdi, sett, hint = 'Søk', fokus }: { fokus?: boolean; "),
  ('returnKeyType="search" accessibilityLabel={hint}', 'returnKeyType="search" autoFocus={fokus} accessibilityLabel={hint}'))
bytt('telefon/Velg.tsx', ("{...{ fokus: true }} />", "fokus />"))
I = 'meny/Innstillinger.tsx'
bytt(I,
  ("import { boble } from './butikk';\n", "import { kanStyre } from '../telefon/tilgang';\nimport { Tilgangsside } from '../telefon/Tilgangsside';\nimport { boble } from './butikk';\n"),
  ("    { id: 'lyd', navn: 'Lyd og stille tider',", "    ...(kanStyre() ? [{ id: 'elisabeth', navn: 'Elisabeths fliser', ikon: 'person.crop.square.fill', farge: '#7A2B5C', ord: 'tilgang apper brev budsjett jobb', el: <Tilgangsside /> }] : []),\n    { id: 'lyd', navn: 'Lyd og stille tider',"))
bytt('App.tsx',
  ("export default function App() {\n", "/** Telefonen åpner sider for seg med `side`: «fliser» og «tilgang» */\nexport default function App({ side }: { side?: string }) {\n  const lukk = () => si({ type: 'lukkSide' });\n  return side === 'fliser' ? <Telefon lukk={lukk} /> : side === 'tilgang' ? <TilgangTelefon lukk={lukk} /> : <Veggside />;\n}\nfunction Veggside() {\n"))
t = les('App.tsx'); i = t.index("import "); ut['App.tsx'] = t[:i] + "import { Telefon } from './telefon/Telefon';\nimport { TilgangTelefon } from './telefon/Tilgangsside';\n" + t[i:]
for p, t in ut.items(): open(p, 'w').write(t)
print('Koblet:', ', '.join(ut))
