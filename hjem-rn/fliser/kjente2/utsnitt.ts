import type { Motiv } from '../data';

// Samme regel som Bildeutsnitt.swift i hjem-ios: hvor bildet skal ligge så det viktigste synes i akkurat denne flisa.
type Strekk = { fra: number; til: number; vekt: number };
const S = 0.0001;

/** Hvor det synlige begynner (0 til 1 − vindu). Får ikke alt plass, velges det som gir mest helt innenfor. */
export function start(alle: Strekk[], vindu: number, anker: number, toppForst: boolean) {
  const siste = Math.max(0, 1 - vindu), klem = (x: number) => Math.min(siste, Math.max(0, x));
  if (siste <= S) return 0;
  if (!alle.length) return siste / 2;
  let best: Strekk | undefined;
  for (const s of alle) {
    const fra = Math.min(s.fra, siste), med = alle.filter((x) => x.fra >= fra - S && x.til <= fra + vindu + S);
    if (!med.length) continue;
    const vekt = med.reduce((a, x) => a + x.vekt, 0);
    if (!best || vekt > best.vekt + S * S) best = { vekt, fra: Math.min(...med.map((x) => x.fra)), til: Math.max(...med.map((x) => x.til)) };
  }
  if (!best) {
    // Selv det største er større enn flisa: ansiktet beholder toppen av hodet, ellers midten
    const s = alle.reduce((a, x) => (x.vekt > a.vekt ? x : a));
    return klem(toppForst ? s.fra : (s.fra + s.til - vindu) / 2);
  }
  return klem(Math.min(best.fra, Math.max(best.til - vindu, (best.fra + best.til) / 2 - vindu * anker)));
}

/** Plassen i prosent (som contentPosition), og om alle hodene og dyrene synes */
export function utsnitt(m: Motiv, bilde: { b: number; h: number }, b: number, h: number) {
  const s = Math.max(b / bilde.b, h / bilde.h), vb = Math.min(1, b / (bilde.b * s)), vh = Math.min(1, h / (bilde.h * s));
  const vekt = (r: Motiv['ruter'][number]) => Math.max(r[2] * r[3], S);
  const x = start(m.ruter.map((r) => ({ fra: r[0], til: r[0] + r[2], vekt: vekt(r) })), vb, 0.5, false);
  const y = start(m.ruter.map((r) => ({ fra: r[1], til: r[1] + r[3], vekt: vekt(r) })), vh, m.ansikter ? 0.42 : 0.5, !!m.ansikter);
  const del = (fra: number, lengde: number, v0: number, v: number) => (lengde > 0 ? Math.max(0, Math.min(fra + lengde, v0 + v) - Math.max(fra, v0)) / lengde : 1);
  // Litt av håret kan falle utenfor uten at det regnes som kuttet
  const alle = !m.viktig || m.ruter.every((r) => del(r[0], r[2], x, vb) * del(r[1], r[3], y, vh) >= 0.85);
  const pst = (fra: number, vindu: number) => (1 - vindu < S ? 50 : Math.round((fra / (1 - vindu)) * 1000) / 10);
  return { x, y, vb, vh, left: pst(x, vb), top: pst(y, vh), alle };
}
