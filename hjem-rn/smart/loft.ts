import { fraPasser, meldInn, type PasserKort, type Situasjon } from './kort';

// Kortene fra Løft er laget av Løft-flisene (fliser/loft-kort.tsx: LOFTKORT). Her meldes de bare inn til motoren.
// I registerfila til Løft-flisene: meldLoft(LOFTKORT).

/** Det regissøren får vite: hva og hvordan det går, aldri kilo, reps eller datoer */
const STATUS: Record<string, string> = { framgang: 'tydelig framgang', rekord: 'nær en rekord', stille: 'har ligget jevnt en stund', forslag: 'klar for en ny økt', mangler: 'uthvilt, ikke trent på en stund' };
const DAGTID = ['morgen', 'dag', 'kveld'] as const;

export function loftkort(l: unknown, kort: PasserKort[], s: Situasjon) {
  const ut = fraPasser('loft', l, kort, s.naa, (id, d) => ({ emne: id === 'forslag' ? 'Forslag til økt' : String(d?.navn ?? d?.muskel ?? id), status: STATUS[id] ?? '', passer: [...DAGTID] }));
  // Ikke mas om trening på jobb, rett før vakt, eller kvelden før en tidlig vakt
  const senere = s.paaVakt || s.tilVakt < 4 || (s.del === 'kveld' && s.tilVakt < 14);
  return ut.map((k) => (senere && /:(forslag|rekord|mangler)/.test(k.id) ? { ...k, vekt: k.vekt - 30 } : k));
}
export function meldLoft(kort: PasserKort[]) { meldInn({ flis: 'loft', navn: 'Løft', farge: '#8A2F3E', ikon: 'dumbbell.fill', kilder: ['loft'], smart: true, kunTor: true, kort: (d, s) => loftkort(d.loft, kort, s) }); }
