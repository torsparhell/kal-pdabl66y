import { useKilde, type Vaersted } from './data';
import { type Gjor, isoDag, pluss, useLager } from './nye-felles';

// Når dere begge har fri. Delt av «Oss to» og «Date Night-forslag», så de alltid er enige.
// Tors tid kommer fra vaktene. Elisabeths tid brukes bare hvis hun deler den, eller når hun selv har trykket på dagen.
const TIME = 3600000;
export type Ide = { id: string; tekst: string; timer: number; ute?: boolean; ikon?: string; av?: string };
export type Oss = { ledig: Record<string, 'begge' | 'Tor' | 'Elisabeth' | 'nei'>; avsatt: { id: string; iso: string; tekst: string }[]; ideer: Ide[]; sist: string | null };
export type Luke = { iso: string; fra: number; til: number; hvem: 'begge' | 'Tor' | 'Elisabeth' | 'ingen' | 'ukjent'; dag: boolean };

const kl = (iso: string, t: number) => { const [a, m, d] = iso.split('-').map(Number); return new Date(a, m - 1, d, t).getTime(); };

export function useOss(na: number, g: Gjor, dager = 28) {
  const l = useLager<Oss>('oss', { ledig: {}, avsatt: [], ideer: [], sist: null }, g);
  const vakter = useKilde('vakter').data, hennes = useKilde('elisabethLedig').data as { fra: number; til: number }[] | undefined, kalender = useKilde('kalender').data, vaer = useKilde('vaer').data as Vaersted[] | undefined;
  const siste = vakter?.length ? Math.max(...vakter.map((v) => v.start)) : 0, idag = isoDag(na);
  const luker: Luke[] = Array.from({ length: dager }, (_, i) => pluss(idag, i)).map((iso) => {
    const helg = [0, 6].includes(new Date(kl(iso, 12)).getDay()), til = kl(iso, 23);
    const opptatt = (a: number, b: number) => !!vakter?.some((v) => v.start - TIME < b && v.slutt + TIME > a) || !!kalender?.some((h) => !h.heldag && h.start < b && h.slutt > a);
    const kveld = !opptatt(kl(iso, 17), til), dag = helg && kveld && !opptatt(kl(iso, 11), til), fra = Math.max(na, kl(iso, dag ? 11 : 17));
    // Tidlig opp dagen etter: kvelden slutter før
    const tidlig = vakter?.some((v) => v.start > til && v.start < kl(iso, 24) + 7 * TIME), slutt = tidlig ? kl(iso, 20) : til;
    const m = l.v.ledig[iso], torVet = !!vakter && kl(iso, 12) <= siste;
    const tor = m === 'nei' ? false : m === 'begge' || m === 'Tor' ? true : torVet ? kveld : undefined;
    const elisabeth = m === 'nei' ? false : m === 'begge' || m === 'Elisabeth' ? true : hennes ? hennes.some((x) => x.fra <= Math.max(fra, kl(iso, 18)) && x.til >= Math.min(slutt, kl(iso, 21))) : undefined;
    const hvem: Luke['hvem'] = slutt - fra < 1.5 * TIME ? 'ingen' : tor && elisabeth ? 'begge' : tor && elisabeth === undefined ? 'Tor' : elisabeth && tor === undefined ? 'Elisabeth' : tor === undefined && elisabeth === undefined ? 'ukjent' : 'ingen';
    return { iso, fra, til: slutt, hvem, dag };
  });
  const regn = (iso: string) => { const d = vaer?.[0]?.dager.find((x) => x.dato === iso); return d ? { vaatt: d.nedbor > 1, maks: d.maks } : undefined; };
  const avsatt = l.v.avsatt.filter((x) => x.iso >= idag).sort((a, b) => a.iso.localeCompare(b.iso));
  /** Neste ledige: begge er best, så dager der bare den ene er kjent */
  const ledige = [...luker.filter((x) => x.hvem === 'begge'), ...luker.filter((x) => x.hvem === 'Tor' || x.hvem === 'Elisabeth')].filter((x) => !avsatt.some((a) => a.iso === x.iso));
  /** Siste gang de satte av en kveld som nå er over */
  const sist = [...l.v.avsatt.filter((x) => x.iso < idag).map((x) => x.iso), ...(l.v.sist ? [l.v.sist] : [])].sort().pop();
  return { l, luker, ledige, avsatt, sist, regn, kjenner: !!vakter || !!hennes };
}

/** Forslag som virker fra første dag. De kan legge til sine egne. */
export const IDEER: Ide[] = [
  { id: 'a', tekst: 'Kino og noe godt etterpå', timer: 4, ikon: 'film.fill' }, { id: 'b', tekst: 'Prøve en restaurant dere ikke har vært på', timer: 3, ikon: 'fork.knife' }, { id: 'c', tekst: 'Kveldstur med kakao på termos', timer: 2, ute: true, ikon: 'cup.and.saucer.fill' },
  { id: 'd', tekst: 'Lage pizza sammen fra bunnen', timer: 3, ikon: 'flame.fill' }, { id: 'e', tekst: 'Brettspill og ostefat', timer: 2, ikon: 'dice.fill' }, { id: 'f', tekst: 'Badstue eller spa', timer: 3, ikon: 'drop.fill' },
  { id: 'g', tekst: 'Konsert eller stand-up', timer: 4, ikon: 'music.mic' }, { id: 'h', tekst: 'Bål i skogen', timer: 3, ute: true, ikon: 'flame.fill' }, { id: 'i', tekst: 'Museum og lunsj i byen', timer: 5, ikon: 'building.columns.fill' },
  { id: 'j', tekst: 'Dagstur til et sted dere ikke har sett', timer: 7, ute: true, ikon: 'map.fill' }, { id: 'k', tekst: 'Filmkveld hjemme, telefonene i en skuff', timer: 2, ikon: 'popcorn.fill' }, { id: 'l', tekst: 'Bowling eller minigolf', timer: 2, ikon: 'figure.bowling' },
  { id: 'm', tekst: 'Vinsmaking hjemme med tre små flasker', timer: 2, ikon: 'wineglass.fill' }, { id: 'n', tekst: 'Piknik med teppe', timer: 3, ute: true, ikon: 'basket.fill' },
];
