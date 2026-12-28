import { lagButikk } from './lager';
import { veggvalg } from './veggvalg';

// Angre-bobla og «Nylig gjort» (Tor 28.12.2026 kl. 13.44: heller synlig og lett å angre enn sperrer). Ett sted for hele veggen, alle flisene og arkene.
// Viktige ting står i 20 sekunder, i en større boble. En vanlig boble som kommer imens, legger seg under og tar aldri plassen til den viktige.

export type Slag = {
  /** Handlingen som ble gjort. Avgjør om den er viktig. */ handling?: string; data?: Record<string, unknown>; viktig?: boolean;
  /** Det gikk ikke. Knappen prøver igjen, og ingenting føres. */ knapp?: string;
  /** Vises, men føres aldri i «Nylig gjort»: Elisabeths egne apper */ privat?: boolean;
  /** Er gjort, men kan ikke angres. Føres uten knapp. */ gjort?: boolean;
  /** Føres uten boble: flisa viser Angre selv */ stille?: boolean;
  /** Angre virker bare så lenge (ms) */ frist?: number;
  /** Svarer nei når noe nyere er lagt oppå, så Angre ikke tar med seg det */ gyldig?: () => boolean;
};
export type Boble = { nr: number; tekst: string; angre?: () => void; viktig?: boolean; knapp?: string };
export type Gjort = { nr: number; tid: number; tekst: string; angre?: () => void; gyldig?: () => boolean };
let nr = 0;
export const bobleB = lagButikk<Boble | null>(null), viktigB = lagButikk<Boble | null>(null);
export const gjortB = lagButikk<Gjort[]>([]);
const ur: Record<string, ReturnType<typeof setTimeout> | undefined> = {};

/** Bilen åpnet, alle lys av, støvsugeren i gang, noe slettet, flyttet eller sendt */
const VIKTIG = /^(bil\.(laas|laasOpp|bagasjerom|frunk|ladeport)|hus\.(lysAv|stovsug|stovsuger|scene)|kalender\.(slett|flytt\w*)|beskjeder?\.(ny|fjern)|gjestebok\.\w*slett\w*)$/;
function erViktig(o: Slag): boolean {
  if (o.viktig !== undefined) return o.viktig;
  if (!o.handling) return false;
  const l = o.data?.lys;
  return VIKTIG.test(o.handling) || (o.handling === 'hus.flereLys' && Array.isArray(l) && l.length > 1 && l.every((x) => (x as { paa?: boolean }).paa === false));
}
export function boble(tekst: string, angre?: () => void, o: Slag = {}): number {
  const viktig = !o.knapp && erViktig(o), b: Boble = { nr: ++nr, tekst, angre, viktig, knapp: o.knapp }, B = viktig ? viktigB : bobleB, navn = viktig ? 'viktig' : 'vanlig', s = veggvalg().angreTid;
  if (!o.knapp && !o.privat && (angre || o.gjort)) gjortB.sett([{ nr: b.nr, tekst, angre, gyldig: o.gyldig, tid: Date.now() }, ...gjortB.les()].slice(0, 50));
  if (o.frist) setTimeout(() => { gjortB.sett(gjortB.les().map((x) => (x.nr === b.nr ? { ...x, angre: undefined } : x))); }, o.frist);
  if (o.stille) return b.nr;
  B.sett(b);
  clearTimeout(ur[navn]);
  const lenge = Math.min(o.frist ?? Infinity, o.knapp ? 12000 : viktig ? Math.max(20, s) * 1000 : s * 1000);
  ur[navn] = setTimeout(() => { if (B.les()?.nr === b.nr) B.sett(null); }, lenge);
  return b.nr;
}
/** Kan ikke angres lenger. Raden blir stående uten knapp. */
export function gjortUt(n: number) { skjulBoble(n); gjortB.sett(gjortB.les().map((x) => (x.nr === n ? { ...x, angre: undefined } : x))); }
export function skjulBoble(n: number) { for (const B of [bobleB, viktigB]) if (B.les()?.nr === n) B.sett(null); }
export const kanAngres = (g: Gjort) => !!g.angre && (!g.gyldig || g.gyldig());
export function angre(n: number) {
  const g = gjortB.les().find((x) => x.nr === n), b = [bobleB, viktigB].map((B) => B.les()).find((x) => x?.nr === n);
  skjulBoble(n);
  if (g && !kanAngres(g)) { boble('Det er endret siden, så dette kan ikke angres lenger'); return; }
  gjortB.sett(gjortB.les().filter((x) => x.nr !== n));
  (g ?? b)?.angre?.();
}
/** Det gikk ikke. Vet vi ikke om det gikk, sies bare det: et nytt forsøk kunne gjort det to ganger. */
export function feilet(k: { feil?: string; ukjent?: boolean }, igjen?: () => void, o: Slag = {}) {
  if (k.ukjent) boble(k.feil ?? 'Vet ikke om det gikk', undefined, o); else boble(`Det gikk ikke: ${k.feil ?? 'ukjent feil'}`, igjen, { ...o, ...(igjen ? { knapp: 'Prøv igjen' } : {}) });
}
/** Et Angre som ikke gikk, skal synes */
export const angreSviktet = (feil?: string) => { boble(feil === 'Kan ikke angres lenger' || !feil ? 'Det kan ikke angres lenger' : `Fikk ikke angret: ${feil}`, undefined, { viktig: true }); };
/** Der boblene står nå, så resten av bunnen kan trykkes på */
export { bobleramme, meldBobleramme } from './bobleramme';
/** Den neste på veggen skal ikke se eller angre det den forrige gjorde */
export function glemGjort() { gjortB.sett([]); bobleB.sett(null); viktigB.sett(null); }
