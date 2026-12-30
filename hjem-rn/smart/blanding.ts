// Fordeler høyden i Smartflisa på flere kort (Tor 28.12.2026: «blande flere forskjellige fliser, evt at den har dynamisk høyde»).
// Rent regnestykke, uten tegning. Det øverste kortet får det det trenger, resten av ramma går til de neste.

/** Hvor høyt et kort må være, hvor høyt det helst er, og hvor høyt det kan strekkes før det ser tomt ut */
export type Maal = { min: number; ideell: number; maks: number };
export type Bit<K> = { kort: K; hoyde: number };
export const LUFT = 10, FLEST = 4, /** Streken mellom delene i den samlede flisa */ STREK = 1;

export function fordel<K>(kort: K[], plass: number, maal: (k: K) => Maal, fast: boolean, luft = LUFT, flest = FLEST): Bit<K>[] {
  if (!kort.length || plass <= 0) return [];
  const m0 = maal(kort[0]), ut: (Bit<K> & { m: Maal })[] = [{ kort: kort[0], hoyde: Math.min(plass, m0.ideell), m: m0 }];
  let igjen = plass - ut[0].hoyde;
  for (const k of kort.slice(1)) {
    if (ut.length >= flest) break;
    const m = maal(k);
    if (m.min + luft > igjen) continue;
    ut.push({ kort: k, hoyde: m.min, m }); igjen -= m.min + luft;
  }
  // Først det de trenger, i rekkefølge. Så litt luft, likt på dem som tåler det.
  for (const b of ut) { const v = Math.max(0, Math.min(igjen, b.m.ideell - b.hoyde)); b.hoyde += v; igjen -= v; }
  for (let i = 0; i < 6 && igjen > 0.5; i++) {
    const kan = ut.filter((b) => b.m.maks > b.hoyde + 0.5), del = igjen / kan.length;
    if (!kan.length) break;
    for (const b of kan) { const v = Math.min(del, b.m.maks - b.hoyde); b.hoyde += v; igjen -= v; }
  }
  // Fast størrelse: ramma fylles alltid helt, så strekkes de etter hvor store de er
  if (fast && igjen > 0.5) { const sum = ut.reduce((a, b) => a + b.hoyde, 0); for (const b of ut) b.hoyde += (igjen * b.hoyde) / sum; }
  return ut.map(({ kort: k, hoyde }) => ({ kort: k, hoyde: Math.floor(hoyde) }));
}

/** Kortene som får være med, ett fra hver flis. De som alt står der, blir stående til det er lov å bytte (`holdt`). */
export function utvalg<V extends { kort: { id: string; flis: string; svak?: boolean; heleFlisa?: boolean; gjelder?: string[] } }>(forst: V, alle: V[], sto: string[], holdt: boolean): V[] {
  const om = (v: V) => v.kort.gjelder ?? [], ut = [forst], ta = (v?: V) => { if (v && !ut.some((x) => x.kort.flis === v.kort.flis || om(x).some((g) => om(v).includes(g)))) ut.push(v); };
  if (holdt) for (const id of sto) ta(alle.find((v) => v.kort.id === id));
  for (const v of alle) if (!v.kort.svak) ta(v);
  // Bedre at det gode får større plass, enn at det fylles på med noe svakt
  if (ut.length < 2) for (const v of alle) ta(v);
  return ut;
}
