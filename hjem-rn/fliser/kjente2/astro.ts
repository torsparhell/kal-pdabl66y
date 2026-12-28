// Sol, måne, planeter og stjerner, regnet ut på skjermen. Godt nok til å finne igjen det du ser på himmelen
// (sola og månen innenfor en halv grad, planetene innenfor et par grader).

const R = Math.PI / 180, sin = (g: number) => Math.sin(g * R), cos = (g: number) => Math.cos(g * R), tan = (g: number) => Math.tan(g * R), om = (g: number) => ((g % 360) + 360) % 360;
const atan2 = (y: number, x: number) => Math.atan2(y, x) / R, asin = (x: number) => Math.asin(Math.min(1, Math.max(-1, x))) / R;
const dager = (t: number) => t / 86400000 - 10957.5; // fra 1. januar 2000 kl. 12
export type Sted = { lat: number; lon: number };
export type Punkt = { ra: number; dek: number };
/** Sør-Norge. Brukes til appen har gitt stedet, og flisa sier det. */
export const STANDARDSTED: Sted = { lat: 60, lon: 11 };

const ekv = (lon: number, lat: number): Punkt => { const e = 23.439; return { ra: om(atan2(sin(lon) * cos(e) - tan(lat) * sin(e), cos(lon))), dek: asin(sin(lat) * cos(e) + cos(lat) * sin(e) * sin(lon)) }; };
const solLon = (t: number) => { const d = dager(t), g = 357.529 + 0.98560028 * d; return om(280.459 + 0.98564736 * d + 1.915 * sin(g) + 0.02 * sin(2 * g)); };
export const sol = (t: number) => ekv(solLon(t), 0);
function maneEkl(t: number) {
  const d = dager(t), L = 218.316 + 13.176396 * d, M = 134.963 + 13.064993 * d, F = 93.272 + 13.22935 * d, D = 297.85 + 12.190749 * d, S = 357.529 + 0.98560028 * d;
  return { lon: L + 6.289 * sin(M) + 1.274 * sin(2 * D - M) + 0.658 * sin(2 * D) + 0.214 * sin(2 * M) - 0.186 * sin(S) - 0.114 * sin(2 * F), lat: 5.128 * sin(F) + 0.281 * sin(M + F) + 0.278 * sin(M - F) + 0.173 * sin(2 * D - F) };
}
export const mane = (t: number) => { const m = maneEkl(t); return ekv(m.lon, m.lat); };
/** 0 = nymåne, 0,25 = første halvmåne, 0,5 = fullmåne, 0,75 = siste halvmåne */
export const manefase = (t: number) => om(maneEkl(t).lon - solLon(t)) / 360;
export const manelys = (f: number) => (1 - Math.cos(f * 2 * Math.PI)) / 2;
export const manenavn = (f: number) => (f < 0.03 || f > 0.97 ? 'Nymåne' : f < 0.22 ? 'Voksende månesigd' : f < 0.28 ? 'Halvmåne, voksende' : f < 0.47 ? 'Voksende måne' : f < 0.53 ? 'Fullmåne' : f < 0.72 ? 'Minkende måne' : f < 0.78 ? 'Halvmåne, minkende' : 'Minkende månesigd');
export function nesteFullmane(t: number) { let a = t; for (let i = 0; i < 40; i++, a += 86400000) { if (manefase(a) < 0.5 && manefase(a + 86400000) >= 0.5 && manefase(a + 86400000) < 0.6) { let b = a + 86400000; for (let k = 0; k < 12; k++) { const m = (a + b) / 2; if (manefase(m) < 0.5) a = m; else b = m; } return a; } } return null; }

/** Høyde over horisonten og retning (0 = nord, 90 = øst) */
export function plass(p: Punkt, t: number, s: Sted) {
  const H = om(280.46062 + 360.98564737 * dager(t) + s.lon - p.ra), h = asin(sin(s.lat) * sin(p.dek) + cos(s.lat) * cos(p.dek) * cos(H));
  return { hoyde: h, asimut: om(atan2(-cos(p.dek) * sin(H), sin(p.dek) * cos(s.lat) - cos(p.dek) * cos(H) * sin(s.lat))) };
}
export const retning = (a: number) => ['nord', 'nordøst', 'øst', 'sørøst', 'sør', 'sørvest', 'vest', 'nordvest'][Math.round(a / 45) % 8];

/** Når noe går opp og ned i løpet av døgnet som begynner på `fra` */
export function oppNed(f: (t: number) => Punkt, fra: number, s: Sted, grense: number) {
  let opp: number | undefined, ned: number | undefined;
  const h = (t: number) => plass(f(t), t, s).hoyde - grense;
  for (let t = fra, a = h(t); t < fra + 86400000; t += 600000) { const b = h(t + 600000); if (a < 0 && b >= 0 && !opp) opp = t + (600000 * -a) / (b - a); if (a >= 0 && b < 0 && !ned) ned = t + (600000 * a) / (a - b); a = b; }
  return { opp, ned };
}
export const solOppNed = (t: number, s: Sted) => oppNed(sol, new Date(t).setHours(0, 0, 0, 0), s, -0.83);

// Baneelementer fra JPL (år 2000, endring per hundreår): a, e, helning, middellengde, perihel, knute
const BANER: Record<string, [number, number, number, number, number, number, number, number]> = {
  Jorda: [1.00000261, 0.01671123, 0, 100.46457166, 35999.37244981, 102.93768193, 0, 0], Venus: [0.72333566, 0.00677672, 3.39467605, 181.9790995, 58517.81538729, 131.60246718, 76.67984255, 0], Mars: [1.52371034, 0.0933941, 1.84969142, -4.55343205, 19140.30268499, -23.94362959, 49.55953891, 0],
  Jupiter: [5.202887, 0.04838624, 1.30439695, 34.39644051, 3034.74612775, 14.72847983, 100.47390909, 0], Saturn: [9.53667594, 0.05386179, 2.48599187, 49.95424423, 1222.49362201, 92.59887831, 113.66242448, 0],
};
function bane(n: string, T: number) {
  const [a, e, i, L0, dL, w, O] = BANER[n], M = om(L0 + dL * T - w); let E = M + (e / R) * sin(M);
  for (let k = 0; k < 6; k++) E -= (E - (e / R) * sin(E) - M) / (1 - e * cos(E));
  const x = a * (cos(E) - e), y = a * Math.sqrt(1 - e * e) * sin(E), W = w - O;
  return [(cos(W) * cos(O) - sin(W) * sin(O) * cos(i)) * x + (-sin(W) * cos(O) - cos(W) * sin(O) * cos(i)) * y, (cos(W) * sin(O) + sin(W) * cos(O) * cos(i)) * x + (-sin(W) * sin(O) + cos(W) * cos(O) * cos(i)) * y, sin(W) * sin(i) * x + cos(W) * sin(i) * y];
}
export const PLANETER = [{ navn: 'Venus', farge: '#FFF3C9' }, { navn: 'Jupiter', farge: '#FFDFB0' }, { navn: 'Mars', farge: '#FFA07A' }, { navn: 'Saturn', farge: '#F2DFA0' }];
export function planet(n: string, t: number): Punkt { const T = dager(t) / 36525, p = bane(n, T), j = bane('Jorda', T), v = p.map((x, i) => x - j[i]); return ekv(atan2(v[1], v[0]), atan2(v[2], Math.hypot(v[0], v[1]))); }

// [navn, rektascensjon i timer, deklinasjon i grader, lysstyrke]
export const STJERNER: [string, number, number, number][] = [
  ['Polaris', 2.53, 89.26, 2], ['Kochab', 14.85, 74.16, 2.1], ['Pherkad', 15.35, 71.83, 3], ['Dubhe', 11.06, 61.75, 1.8], ['Merak', 11.03, 56.38, 2.4], ['Phecda', 11.9, 53.69, 2.4], ['Megrez', 12.26, 57.03, 3.3], ['Alioth', 12.9, 55.96, 1.8], ['Mizar', 13.4, 54.93, 2.2], ['Alkaid', 13.79, 49.31, 1.9],
  ['Schedar', 0.68, 56.54, 2.2], ['Caph', 0.15, 59.15, 2.3], ['GCas', 0.95, 60.72, 2.4], ['Ruchbah', 1.43, 60.24, 2.7], ['Segin', 1.91, 63.67, 3.4], ['Capella', 5.28, 46, 0.1], ['Menkalinan', 5.99, 44.95, 1.9], ['Elnath', 5.44, 28.61, 1.7], ['Hassaleh', 4.95, 33.17, 2.7],
  ['Betelgeuse', 5.92, 7.41, 0.5], ['Rigel', 5.24, -8.2, 0.1], ['Bellatrix', 5.42, 6.35, 1.6], ['Saiph', 5.8, -9.67, 2.1], ['Alnitak', 5.68, -1.94, 1.8], ['Alnilam', 5.6, -1.2, 1.7], ['Mintaka', 5.53, -0.3, 2.2], ['Aldebaran', 4.6, 16.51, 0.9], ['Alcyone', 3.79, 24.11, 2.9], ['Sirius', 6.75, -16.72, -1.4], ['Procyon', 7.66, 5.22, 0.4], ['Castor', 7.58, 31.89, 1.6], ['Pollux', 7.76, 28.03, 1.1], ['Alhena', 6.63, 16.4, 1.9],
  ['Regulus', 10.14, 11.97, 1.4], ['Algieba', 10.33, 19.84, 2.2], ['Denebola', 11.82, 14.57, 2.1], ['Zosma', 11.24, 20.52, 2.6], ['Arcturus', 14.26, 19.18, 0], ['Izar', 14.75, 27.07, 2.4], ['Spica', 13.42, -11.16, 1], ['Alphecca', 15.58, 26.71, 2.2],
  ['Vega', 18.62, 38.78, 0], ['Sheliak', 18.83, 33.36, 3.5], ['Sulafat', 18.98, 32.69, 3.3], ['Deneb', 20.69, 45.28, 1.3], ['Sadr', 20.37, 40.26, 2.2], ['Gienah', 20.77, 33.97, 2.5], ['Fawaris', 19.75, 45.13, 2.9], ['Albireo', 19.51, 27.96, 3.1], ['Altair', 19.85, 8.87, 0.8], ['Tarazed', 19.77, 10.61, 2.7],
  ['Alpheratz', 0.14, 29.09, 2.1], ['Mirach', 1.16, 35.62, 2.1], ['Almach', 2.06, 42.33, 2.1], ['Scheat', 23.06, 28.08, 2.4], ['Markab', 23.08, 15.21, 2.5], ['Algenib', 0.22, 15.18, 2.8], ['Enif', 21.74, 9.88, 2.4], ['Mirfak', 3.41, 49.86, 1.8], ['Algol', 3.14, 40.96, 2.1], ['Hamal', 2.12, 23.46, 2], ['Rasalhague', 17.58, 12.56, 2.1], ['Eltanin', 17.94, 51.49, 2.2], ['Rastaban', 17.51, 52.3, 2.8], ['Kornephoros', 16.5, 21.49, 2.8], ['ZHer', 16.69, 31.6, 2.8],
];
export const BILDER: { navn: string; linjer: string[][] }[] = [
  { navn: 'Karlsvogna', linjer: [['Alkaid', 'Mizar', 'Alioth', 'Megrez', 'Dubhe', 'Merak', 'Phecda', 'Megrez']] }, { navn: 'Kassiopeia', linjer: [['Caph', 'Schedar', 'GCas', 'Ruchbah', 'Segin']] },
  { navn: 'Orion', linjer: [['Betelgeuse', 'Bellatrix', 'Mintaka', 'Alnilam', 'Alnitak', 'Betelgeuse'], ['Mintaka', 'Rigel', 'Saiph', 'Alnitak']] }, { navn: 'Svanen', linjer: [['Deneb', 'Sadr', 'Albireo'], ['Fawaris', 'Sadr', 'Gienah']] },
  { navn: 'Løven', linjer: [['Regulus', 'Algieba', 'Zosma', 'Denebola']] }, { navn: 'Tvillingene', linjer: [['Castor', 'Pollux', 'Alhena']] }, { navn: 'Pegasus', linjer: [['Alpheratz', 'Scheat', 'Markab', 'Algenib', 'Alpheratz'], ['Markab', 'Enif']] },
  { navn: 'Lyren', linjer: [['Vega', 'Sheliak', 'Sulafat', 'Vega']] }, { navn: 'Kusken', linjer: [['Capella', 'Menkalinan', 'Elnath', 'Hassaleh', 'Capella']] }, { navn: 'Andromeda', linjer: [['Alpheratz', 'Mirach', 'Almach']] },
];
/** Navn som er verdt å vise på kartet */
export const KJENTE = new Set(['Polaris', 'Capella', 'Betelgeuse', 'Rigel', 'Aldebaran', 'Sirius', 'Procyon', 'Regulus', 'Arcturus', 'Spica', 'Vega', 'Deneb', 'Altair', 'Pollux']);
export const NORSKE: Record<string, string> = { Polaris: 'Polarstjernen' };

// Stjerneskuddsvermene er like hvert år, på dagen nær. Antall er i timen under helt mørk himmel.
export const SVERMER: { navn: string; md: string; fra: string; til: string; antall: number }[] = [
  { navn: 'Kvadrantidene', md: '01-04', fra: '01-01', til: '01-06', antall: 100 }, { navn: 'Lyridene', md: '04-22', fra: '04-19', til: '04-25', antall: 18 }, { navn: 'Eta-Akvaridene', md: '05-06', fra: '05-02', til: '05-09', antall: 40 }, { navn: 'Perseidene', md: '08-12', fra: '08-05', til: '08-18', antall: 100 },
  { navn: 'Orionidene', md: '10-21', fra: '10-17', til: '10-25', antall: 20 }, { navn: 'Leonidene', md: '11-17', fra: '11-14', til: '11-20', antall: 15 }, { navn: 'Geminidene', md: '12-14', fra: '12-09', til: '12-17', antall: 120 }, { navn: 'Ursidene', md: '12-22', fra: '12-19', til: '12-25', antall: 10 },
];
