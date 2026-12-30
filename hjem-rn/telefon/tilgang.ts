import { les } from '../bro';
import type { FlisType } from '../fliser/typer';
import { boble } from '../meny/butikk';
import { bareProfil, katalog } from '../meny/katalog';
import { lesRaa, skrivRaa } from './raa';

// Hva Elisabeths profil kan bygge med (Tor 28.12.2026 kl. 12.42). Én bryter per app og én per flis. Tor styrer det fra telefonen sin.
// Hennes egne apper er hennes: de står aldri her, og følger ingen bryter.

export type App = { id: string; navn: string; ikon: string; farge: string; /** Av til Tor slår den på */ av?: boolean };
export const APPER: App[] = [
  { id: 'gjoreliste', navn: 'Gjøreliste', ikon: 'checklist', farge: '#1F7A4D' }, { id: 'almanakk', navn: 'Almanakk', ikon: 'calendar', farge: '#C2410C' },
  { id: 'gjory', navn: 'Gjøry', ikon: 'house.fill', farge: '#96477A' }, { id: 'lister', navn: 'Handle og lister', ikon: 'cart.fill', farge: '#2F8F4E' },
  { id: 'musikk', navn: 'Musikk', ikon: 'music.note', farge: '#8E2F63' }, { id: 'bilder', navn: 'Bilder', ikon: 'photo.fill', farge: '#7A2B8C' },
  { id: 'vaer', navn: 'Været', ikon: 'cloud.sun.fill', farge: '#2F6FA8' }, { id: 'oss', navn: 'Oss to', ikon: 'heart.fill', farge: '#AE3D57' },
  { id: 'vegg', navn: 'Veggen', ikon: 'square.grid.2x2.fill', farge: '#5E5040' }, { id: 'egen', navn: 'Lag din egen', ikon: 'wand.and.stars', farge: '#5E3AA8' },
  { id: 'brev', navn: 'Brev', ikon: 'envelope.fill', farge: '#1F87D1', av: true }, { id: 'budsjett', navn: 'Budsjett og sparing', ikon: 'creditcard.fill', farge: '#7554CC', av: true },
  { id: 'jobb', navn: 'Jobb', ikon: 'tram.fill', farge: '#8A4AAD', av: true }, { id: 'forening', navn: 'Møter og foreningen', ikon: 'person.3.fill', farge: '#3D4C9E', av: true },
  { id: 'hjemmet', navn: 'Hjemmet', ikon: 'lightbulb.fill', farge: '#B06A00', av: true }, { id: 'bilen', navn: 'Bilen', ikon: 'car.fill', farge: '#3A3A3C', av: true },
  { id: 'loft', navn: 'Treningen din', ikon: 'dumbbell.fill', farge: '#8A2F3E', av: true },
];
/** Fliser der kildene ikke sier hvor de hører til */
const FLIS: Record<string, string> = {
  egen: 'egen', epost: 'brev', kasserer: 'forening', frikjop: 'forening', mote: 'forening', formue: 'budsjett', sparemal: 'budsjett', hvorertor: 'jobb', vaktdogn: 'jobb', strekning: 'jobb', nestetog: 'jobb', bursdager: 'almanakk', billetter: 'almanakk', maskinene: 'hjemmet', ukasomgikk: 'gjoreliste', strompris: 'hjemmet', sesongen: 'gjoreliste',
  prikkalender: 'almanakk', husarbeid: 'gjoreliste', ukaslag: 'gjoreliste', toppliste: 'gjoreliste', liste: 'lister', notat: 'lister', huske: 'lister', middag: 'lister', timer: 'lister', lysshow: 'musikk', lytte: 'musikk',
  dennedagen: 'bilder', trening: 'loft', loftet: 'loft', himmel: 'vaer', moduser: 'vegg', smart: 'vegg', utdora: 'vegg', klokke: 'vegg', sover: 'vegg', nedtelling: 'vegg', printer: 'hjemmet', bilen: 'bilen', monster: 'oss', ossto: 'oss', datenight: 'oss', hvaskalvise: 'oss', hvorer: 'hjemmet',
};
/** Appen som eier en kilde. Slike data sendes bare når minst én flis fra appen er på. */
const KILDE: [RegExp, string][] = [
  [/^(post|epost)/, 'brev'], [/^(penge|penger|formue)/, 'budsjett'], [/^(bilag|moter|frikjop)/, 'forening'], [/^(vakter|dagsverk|avvik|seogse|posisjoner|hjemsted)/, 'jobb'],
  [/^bil(\.|en|er$|$)/, 'bilen'], [/^(hus(\.|$)|romstasjon|stovsuger|lager\.romkart|printer|lager\.printer)/, 'hjemmet'], [/^(loft|okter)/, 'loft'], [/^gjory/, 'gjory'],
  [/^(gjoremal|poeng|kjeder|plakat|toppliste)/, 'gjoreliste'], [/^kalender/, 'almanakk'], [/^(handleliste|huskeliste|lager\.middag)/, 'lister'], [/^(musikk|spillelister|lydbok)/, 'musikk'],
  [/^(bilder|album|dennedagen)/, 'bilder'], [/^(vaer|nedbor|nordlys)/, 'vaer'], [/^(lager\.oss|beskjeder)/, 'oss'],
];
const KATEGORI: Partial<Record<FlisType['kategori'], string>> = { Oss: 'oss', 'Penger og post': 'budsjett', 'Musikk og bilder': 'musikk', 'Mat og lister': 'lister', 'Tid og vær': 'vegg' };
const kildeapp = (k: string) => KILDE.find(([r]) => r.test(k))?.[1];
export const hennes = (t?: FlisType) => bareProfil(t) === 'Elisabeth';
/** Helsetallene til Tor blir på hans egen profil. De kan ikke slås på for henne, og står derfor ikke på siden. */
const bareTor = (t: FlisType) => t.kilder.some((k) => /^helse/.test(k));
/** Nye fliser finner appen sin selv. En app som er av fra start, går foran, så ingenting nytt slipper gjennom ved en glipp. */
export function appFor(t: FlisType): string {
  if (FLIS[t.type]) return FLIS[t.type];
  const k = t.kilder.map(kildeapp).filter((x): x is string => !!x);
  return k.find((x) => APPER.find((a) => a.id === x)?.av) ?? k[0] ?? KATEGORI[t.kategori] ?? 'vegg';
}

/** `apper` og `enkelt` er valgene til Tor. `fliser`, `paa` og `av` er regnet ut til Swift. */
export type Tilgang = { apper?: Record<string, boolean>; enkelt?: Record<string, boolean>; fliser?: Record<string, boolean>; paa?: string[]; av?: string[] };
const RAD = 'elisabeth';
export const tilgang = (): Tilgang => lesRaa<Tilgang>(RAD) ?? {};
export const appPaa = (id: string, v = tilgang()) => v.apper?.[id] ?? !APPER.find((a) => a.id === id)?.av;
export function flisPaa(t: FlisType, v = tilgang()): boolean { if (bareTor(t)) return false; return hennes(t) || t.type === 'bunke' || (v.enkelt?.[t.type] ?? appPaa(appFor(t), v)); }
/** Spørres av menyene og Smartflisa: kan Elisabeths profil bruke denne typen? Ukjente typer (tegnes av appen) avgjør Swift. */
export function harTilgang(type: string) { const t = katalog().find((x) => x.type === type); return !t || flisPaa(t); }

/** For en hvilken som helst profil. Bare Elisabeths følger bryterne. */
export const tillattFor = (type: string, p: string = les().profil) => p !== 'Elisabeth' || harTilgang(type);

export const styrbare = () => katalog().filter((t) => !hennes(t) && !bareTor(t) && t.type !== 'bunke');
/** Kilder flisene bruker uten å melde dem i `kilder` */
const EKSTRA = ['postantall', 'pengeframdrift', 'formueretning', 'dagsverk', 'hjemsted', 'poeng', 'kjeder', 'plakat', 'gjoremaltall', 'kalendere', 'bil.styring', 'helse'];
/** Swift kjenner ikke flisene. Den får ferdige lister, og sender aldri data som ikke står der. */
export function utregnet(v: Tilgang): Tilgang {
  const l = styrbare(), paa = l.filter((t) => flisPaa(t, v)), apper = new Set(paa.map(appFor)), felles = new Set(['skjerm', 'kilder', 'broen']);
  const alle = [...new Set([...l.flatMap((t) => t.kilder), ...EKSTRA])].filter((k) => !felles.has(k)).sort(), brukt = new Set(paa.flatMap((t) => t.kilder));
  // En kilde med en app som er av, sendes ikke, selv om en felles flis (Ut døra) kunne brukt den
  const ok = (k: string) => { const a = kildeapp(k); return a ? apper.has(a) : brukt.has(k); };
  return { apper: v.apper ?? {}, enkelt: v.enkelt ?? {}, fliser: Object.fromEntries(l.map((t) => [t.type, flisPaa(t, v)] as const).sort(([a], [b]) => a.localeCompare(b))), paa: alle.filter(ok), av: alle.filter((k) => !ok(k)) };
}
const skriv = (v: Tilgang) => skrivRaa(RAD, utregnet(v));
/** Bare telefonen til Tor */
export const kanStyre = () => { const t = les() as { profil: string; enhet?: string }; return t.profil === 'Tor' && t.enhet === 'iphone'; };
export function settApp(a: App, paa: boolean) {
  const for_ = tilgang(), enkelt = { ...for_.enkelt };
  for (const t of styrbare()) if (appFor(t) === a.id) delete enkelt[t.type];
  skriv({ ...for_, apper: { ...for_.apper, [a.id]: paa }, enkelt }); boble(`${a.navn} er ${paa ? 'på' : 'av'}`, () => skriv(for_));
}
export function settFlis(t: FlisType, paa: boolean) {
  const for_ = tilgang(), enkelt = { ...for_.enkelt };
  if (appPaa(appFor(t), for_) === paa) delete enkelt[t.type]; else enkelt[t.type] = paa;
  skriv({ ...for_, enkelt }); boble(`${t.navn} er ${paa ? 'på' : 'av'}`, () => skriv(for_));
}
/** Nye fliser er kommet til over nett: regn ut listene på nytt. Kalles når appen starter på telefonen til Tor. */
export function oppdaterTilgang() {
  if (!kanStyre() || !styrbare().length) return;
  const v = tilgang(), ny = utregnet(v);
  const sml = (x: Tilgang) => JSON.stringify([Object.entries(x.fliser ?? {}).sort(([a], [b]) => a.localeCompare(b)), [...(x.paa ?? [])].sort(), [...(x.av ?? [])].sort()]);
  if (sml(v) !== sml(ny)) skrivRaa(RAD, ny);
}
