import { type Kort, type Situasjon, viktig } from './kort';
import { utvalg } from './blanding';
import { mellom, type Regi, type Sendekort } from './regi/regi';

// Velger kortet. Rene regler: virker uten nett og uten KI. Regissøren kan bare flytte på rekkefølgen, aldri vise noe reglene ikke har.

/** Det han har lært den. Per kort-id. Ligger i raden «smart.laert», og kan nullstilles. */
export type Laert = Record<string, { trykk: number; sist: number; sjeldnere?: number }>;
/** Det flisa husker på denne skjermen: hva som står, siden når, og hvor lenge hvert kort har stått det siste døgnet */
export type Minne = { viser?: string; siden: number; stod: Record<string, { min: number; sist: number }>; /** Kortene som står under det øverste, og siden når */ ogsaa?: string[]; ogsaaSiden?: number };
export const TOMT: Minne = { siden: 0, stod: {} };
export const BYTTETID = 20 * 60000, /** Vises bare når det ikke er noe annet, og viker straks noe annet kommer */ FYLL = 20, STILLE = 30000, HASTER = 90;
const DOGN = 24 * 3600000, UKE = 7 * DOGN;

export type Valgt = { kort: Kort; poeng: number; grunn: string; av: 'regel' | 'regi' | 'fest' };
export type Inn = { kort: Kort[]; s: Situasjon; laert: Laert; minne: Minne; regi: Regi | null; aapen: boolean; fest?: string | null };

/** Trykk teller mest når de er ferske: halvparten så mye etter to uker */
export function laertPoeng(l: Laert[string] | undefined, naa: number): number {
  if (!l) return 0;
  const liker = Math.min(16, 6 * Math.log2(1 + l.trykk)) * 0.5 ** (Math.max(0, naa - l.sist) / (2 * UKE));
  return liker - Math.min(66, (l.sjeldnere ?? 0) * 33);
}
/** Det som har stått lenge, slipper noe annet fram. Glemmes gradvis gjennom et døgn. */
export function lei(m: Minne, id: string, naa: number): number {
  const v = m.stod[id];
  return v ? Math.min(48, v.min * 0.4) * Math.max(0, 1 - (naa - v.sist) / DOGN) : 0;
}

export function rekkefolge(i: Inn): Valgt[] {
  const { s } = i, d = new Date(s.naa), min = d.getHours() * 60 + d.getMinutes(), plan = i.regi?.plan.kort ?? [];
  const synlig = i.kort.filter((k) => (i.aapen || !k.naer) && (!k.passer || k.passer.includes(s.del) || k.id === i.fest)), bra = synlig.some((k) => !k.svak && k.vekt > FYLL);
  const ut = synlig.map((k): Valgt => {
    if (k.id === i.fest) return { kort: k, poeng: 1000, grunn: 'Du har festet dette kortet.', av: 'fest' };
    const n = plan.findIndex((p) => p.id === k.id && mellom(p.fra, p.til, min));
    // Regissøren gir mest til den første. Det som haster, står foran.
    const regi = n >= 0 && k.vekt < HASTER ? 36 - (n / Math.max(1, plan.length)) * 22 : 0;
    return { kort: k, poeng: k.vekt - (k.svak && bra ? 100 : 0) + laertPoeng(i.laert[k.id], s.naa) + (k.vekt >= HASTER ? 100 : regi - lei(i.minne, k.id, s.naa)), grunn: regi ? plan[n].grunn : k.grunn, av: regi ? 'regi' : 'regel' };
  });
  // Likt: navnet avgjør, så to vegger viser det samme
  return ut.sort((a, b) => b.poeng - a.poeng || a.kort.id.localeCompare(b.kort.id, 'nb'));
}

/** Tiden kortet har stått, legges til i minnet */
export function tell(m: Minne, naa: number): Minne {
  if (!m.viser) return { ...m, siden: naa };
  const f = m.stod[m.viser], igjen = f ? f.min * Math.max(0, 1 - (naa - f.sist) / DOGN) : 0;
  const stod = Object.fromEntries(Object.entries({ ...m.stod, [m.viser]: { min: Math.round((igjen + Math.min(DOGN, naa - m.siden) / 60000) * 10) / 10, sist: naa } }).filter(([, v]) => naa - v.sist < DOGN));
  return { ...m, stod };
}

export type Steg = { minne: Minne; valgt: Valgt | null; byttet: boolean };
/**
 * Ett blikk på klokka. Bytter høyst hvert 20. minutt, aldri mens noen rører skjermen eller flisa er stor.
 * Unntaket er det som ikke lenger skal synes: låst vegg, eller et kort uten innhold.
 */
export function steg(i: Inn, o: { roligSiden: number; stor?: boolean; straks?: boolean; /** Viktigst vinner, uansett hvor lenge det har stått */ utenLei?: boolean }): Steg {
  const naa = i.s.naa, l = rekkefolge(i), viser = l.find((v) => v.kort.id === i.minne.viser);
  const borte = !!i.minne.viser && !viser && !i.kort.some((k) => k.id === i.minne.viser && (i.aapen || !k.naer));
  const bareFyll = !o.stor && !!viser && viser.av !== 'fest' && viser.kort.vekt <= FYLL && l.some((v) => v.kort.vekt > FYLL) && naa - o.roligSiden >= STILLE;
  const holdt = !borte && !bareFyll && !!i.minne.viser && !o.straks && (o.stor || naa - o.roligSiden < STILLE || naa - i.minne.siden < BYTTETID);
  // Passer det ikke lenger (kvelden er over), står det likevel til det er lov å bytte
  if (holdt) { const k = viser ?? gammelt(i); if (k) return { minne: i.minne, valgt: k, byttet: false }; }
  const m = tell(i.minne, naa), ny = rekkefolge(o.utenLei ? i : { ...i, minne: m })[0] ?? null;
  if (ny && ny.kort.id === i.minne.viser) return { minne: i.minne, valgt: ny, byttet: false };
  return { minne: { ...m, viser: ny?.kort.id, siden: naa }, valgt: ny, byttet: ny?.kort.id !== i.minne.viser };
}
const gammelt = (i: Inn): Valgt | null => { const k = i.kort.find((x) => x.id === i.minne.viser && (i.aapen || !x.naer)); return k ? { kort: k, poeng: 0, grunn: k.grunn, av: 'regel' } : null; };

/**
 * Flere kort i samme flis. Det øverste er alltid det viktigste nå, uansett hvor lenge det har stått. De under bytter også høyst hvert
 * 20. minutt, og det som har stått lenge, slipper noe annet fram. `plass` svarer med dem det ble plass til, det øverste først.
 */
export function stegFlere(i: Inn, o: { roligSiden: number; stor?: boolean; straks?: boolean; /** Flisene som alt står på veggen: de er sist i køen */ paaVeggen?: Set<string>; plass: (l: Valgt[]) => string[] }): Steg & { rekke: Valgt[] } {
  const naa = i.s.naa, sto = i.minne.ogsaa ?? [], r = steg({ ...i, minne: { ...i.minne, stod: {} } }, { ...o, utenLei: true });
  if (!r.valgt) return { minne: { ...r.minne, stod: i.minne.stod, ogsaa: [] }, valgt: null, byttet: r.byttet, rekke: [] };
  const ny = r.byttet || !!o.straks || !i.minne.ogsaa || (!o.stor && naa - o.roligSiden >= STILLE && naa - (i.minne.ogsaaSiden ?? 0) >= BYTTETID);
  let stod = i.minne.stod;
  if (ny) for (const id of sto) stod = tell({ viser: id, siden: i.minne.ogsaaSiden ?? naa, stod }, naa).stod;
  const dobbelt = (v: Valgt) => !!o.paaVeggen?.has(v.kort.flis);
  const alle = rekkefolge({ ...i, minne: { ...i.minne, stod } }).filter((v) => !(dobbelt(v) && v.kort.heleFlisa)).sort((a, b) => Number(dobbelt(a)) - Number(dobbelt(b)));
  const rekke = utvalg(r.valgt, alle, [...alle.filter((v) => v.kort.vekt >= HASTER).map((v) => v.kort.id), ...sto], !ny), vist = o.plass(rekke);
  return { minne: { viser: r.minne.viser, siden: r.minne.siden, stod, ogsaa: vist.slice(1), ogsaaSiden: ny ? naa : i.minne.ogsaaSiden }, valgt: r.valgt, byttet: r.byttet, rekke };
}

export const trykket = (l: Laert, id: string, naa: number): Laert => ({ ...l, [id]: { ...l[id], trykk: Math.min(200, (l[id]?.trykk ?? 0) + 1), sist: naa } });
export const sjeldnere = (l: Laert, id: string, naa: number): Laert => ({ ...l, [id]: { trykk: 0, sist: naa, sjeldnere: Math.min(2, (l[id]?.sjeldnere ?? 0) + 1) } });
export function lesLaert(raa: unknown): Laert {
  const ut: Laert = {};
  if (raa && typeof raa === 'object' && !Array.isArray(raa)) for (const [k, v] of Object.entries(raa as Laert)) if (v && Number.isFinite(v.trykk) && Number.isFinite(v.sist)) ut[k] = { trykk: v.trykk, sist: v.sist, ...(v.sjeldnere ? { sjeldnere: v.sjeldnere } : {}) };
  // Bare de ferskeste, så raden ikke vokser
  return Object.fromEntries(Object.entries(ut).sort((a, b) => b[1].sist - a[1].sist).slice(0, 200));
}

/** Lista til regissøren. Bare kort som selv sier hva som kan sendes; vask() i regi.ts tar resten. */
export const tilRegi = (kort: Kort[], l: Laert, naa: number): Sendekort[] => [...kort].filter((k) => k.send && !k.naer).sort((a, b) => b.vekt - a.vekt).map((k) => {
  const p = laertPoeng(l[k.id], naa);
  return { id: k.id, flis: k.flis, emne: k.send!.emne, status: k.send!.status, viktig: viktig(k.vekt), passer: k.passer ?? [], ...(p > 6 ? { likt: 'ofte' as const } : p < 0 ? { likt: 'sjelden' as const } : {}) };
});
