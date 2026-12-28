import { useEffect, useMemo, useRef } from 'react';
import { type Flis, husk, les, si, useTilstand } from '../bro';
import { type Gjoremal, type Hendelse, type Penger, type Punkt, settKilde, useKilde, utfor, type Vakt, fristen } from '../fliser/data';
import { kobleDraLagring, draValgFraRad } from '../dra/innstilling';
import { minnet, vises } from '../egne/regn';
import { husTom } from '../fliser/hus-krok';
import { lesBeskrivelse } from '../egne/skjema/skjema';
import { MedKilder } from '../egne/tegner';
import { boble, feilet } from './butikk';
import { APPER, FAVORITT } from './Endre';
import { feir } from './feir';
import { finnType } from './katalog';
import { hent, lagButikk, skriv, tommeB, useLager } from './lager';
export { tommeB };
import { settSover, spill, innenfor } from './lyd';
import { rort, useRegler } from './regler';
import { Kildevakt, noeNytt } from './RNFlis';
import { fraMal, profil, ryddEtter, settVisning, useEgenProfil, valgFor, velgProfil, veggId, vis, visning, visStil, type Visning } from './vegg';
import { veggvalg } from './veggvalg';
import { FEIRER } from './VeggSider';
import { Hilsen } from './Veggdeler';

// Det som følger med i bakgrunnen: sluttider, regler, Besøk, hvem som er nær, feiringer og «noe nytt». Alt som endrer veggen selv, er av til Tor slår det på.

type Utvidet = ReturnType<typeof les> & { aapen?: boolean; besok?: boolean; enhet?: string };
/** Id-ene til flisene som har noe nytt */
export const nyttB = lagButikk<Set<string>>(new Set());
const merker: Record<string, string> = {}, sette: Record<string, string> = {};

/** Han har sett på flisa: gløden er over */
export function settPaa(id: string) { rort(); if (merker[id] !== undefined) sette[id] = merker[id]; if (nyttB.les().has(id)) { const n = new Set(nyttB.les()); n.delete(id); nyttB.sett(n); } }

/** Husflisene er tomme når alt er i orden, ikke når kilden er tom */
const HUSTOM = new Set(['batterier', 'hermannstell']);
kobleDraLagring((v) => skriv('valg.dra', v));
const settTom = (id: string, tom: boolean) => { if (tom === tommeB.les().has(id)) return; const n = new Set(tommeB.les()); if (tom) n.add(id); else n.delete(id); tommeB.sett(n); };
/** «Vis bare når …» i en egen flis */
function EgenVakt({ f, naa }: { f: Flis; naa: number }) {
  const valg = valgFor(f), r = useMemo(() => (valg.beskrivelse ? lesBeskrivelse(valg.beskrivelse) : null), [valg.beskrivelse]), b = r?.ok ? r.b : null;
  if (!b?.vis.length) return null;
  const navn = [...new Set(b.vis.flatMap((v) => ('verdi' in v && v.verdi.slag === 'kilde' ? [v.verdi.kilde as string] : [])))];
  return <MedKilder navn={navn}>{(data) => <Meld id={f.id} tom={!vises(b, { naa, minne: minnet(valg), data })} />}</MedKilder>;
}
function Meld({ id, tom }: { id: string; tom: boolean }) { useEffect(() => { settTom(id, tom); }, [id, tom]); return null; }

/** Følger kildene bare for flisene som har et valg som trenger det */
export function Flisvakter({ fliser, naa, maksimer }: { fliser: Flis[]; naa: number; maksimer: (id: string) => void }) {
  useLager();
  const hus = useKilde(fliser.some((f) => HUSTOM.has(f.type) && valgFor(f).tom) ? 'hus' : '§').data as Parameters<typeof husTom>[1] | undefined;
  useEffect(() => { for (const f of fliser) if (HUSTOM.has(f.type)) { const x = valgFor(f); settTom(f.id, !!hus && !!x.tom && husTom(f.type, hus, { ...x, tom: 'skjul' })); } });
  const v = veggvalg(), tast = useKilde(v.tast1 || v.tast2 ? 'tast' : '§').data as { nr: string; tid: number } | undefined;
  useEffect(() => { const type = tast?.nr === '1' ? v.tast1 : tast?.nr === '2' ? v.tast2 : '', f = type && fliser.find((x) => x.type === type); if (f && Date.now() - tast!.tid < 3000) maksimer(f.id); }, [tast?.tid]);
  const l = fliser.filter((f) => { const x = valgFor(f), t = finnType(f.type); return t?.kilder.length && !HUSTOM.has(f.type) && (x.tom || (x.sier ?? v.sier) !== 'ingen'); });
  return <>{fliser.filter((f) => f.type === 'egen').map((f) => <EgenVakt key={'e' + f.id} f={f} naa={naa} />)}{l.map((f) => <Kildevakt key={f.id} t={finnType(f.type)!} meld={({ tom, merke }) => {
    settTom(f.id, tom);
    merker[f.id] = merke;
    // Det som sto der da veggen startet, er ikke nytt
    if (sette[f.id] === undefined) { sette[f.id] = merke; return; }
    const x = valgFor(f), hva = (x.sier as string) || veggvalg().sier, t = new Date(naa).getHours();
    if (!noeNytt(sette[f.id], merke) || hva === 'ingen' || (typeof x.sierFra === 'number' && !innenfor(t, x.sierFra, (x.sierTil as number) ?? 22))) return;
    if (!nyttB.les().has(f.id)) { nyttB.sett(new Set([...nyttB.les(), f.id])); if (hva === 'lyd') spill('beskjed'); if (hva === 'stor') maksimer(f.id); }
  }} />)}</>;
}

/** Minutter en stor flis står. null: til han lukker den. */
export function storTid(f?: Flis): number | null { const x = f && valgFor(f).storTid, m = typeof x === 'number' ? x : veggvalg().storTid; return m ? m * 60000 : null; }
/** Hva den som er framme, får gjøre */
export function kanEndre(): 'alt' | 'kryss' | 'ingen' { const p = profil(), v = veggvalg(); return (p === 'Elisabeth' ? v.elisabethKan : p === 'Gjest' || (les() as Utvidet).besok ? v.gjestKan : 'alt') as 'alt'; }

/** Trykk og hold gjør det han har valgt bak blyanten */
export function trykkPaa(f: Flis, hva: 'trykk' | 'hold', gjor: { stor: () => void; rediger: () => void }) {
  settPaa(f.id);
  const v = valgFor(f)[hva];
  if (v === 'ingen') return;
  if (v === 'app' && APPER[f.type]) { si({ type: 'aapneApp', nr: -1, app: APPER[f.type] }); return; }
  if (v === 'favoritt') { favoritt(f); return; }
  if (hva === 'trykk' || v === 'stor') gjor.stor(); else if (kanEndre() === 'alt') gjor.rediger();
}
export async function favoritt(f: Flis) { const x = FAVORITT[f.type]; settPaa(f.id); if (!x) return false; const k = await utfor(x.handling, x.data); if (k.ok) boble(x.navn, k.angre, { handling: x.handling, data: x.data, ...fristen(k) }); else feilet(k); return true; }

/** Settes én gang, øverst på veggen. `ekte`: veggskjermen selv, ikke speilet på telefonen. */
export function useVeggvakt(naa: number, ekte: boolean) {
  useLager(); useEgenProfil();
  const t = useTilstand() as Utvidet, v = veggvalg(), aapen = t.aapen ?? t.naer, besok = !!t.besok;
  // Delen rulleliste.tsx leser bryteren som en kilde
  useEffect(() => settKilde('lister', { status: 'klar', data: { rull: v.rull } }), [v.rull]);
  const dra = hent<unknown>('valg.dra', null);
  useEffect(() => draValgFraRad(dra), [dra]);
  useRegler(naa, ekte && t.klar);

  // Sover noen? Flisa «Stille i huset» eller kilden «sover»
  const sover = useKilde('lager.sover').data as { fra?: number; til?: number } | undefined;
  settSover(!!sover?.til && (sover.fra ?? 0) <= naa && sover.til > naa);

  // Sluttider: raden regnes ut på nytt hver gang, her ryddes bare skjermen og Besøk
  const raa = hent<Visning | null>(`vis.${veggId()}`, null), forrige = useRef<Visning | null>(null), na = visning(naa);
  useEffect(() => { const f = forrige.current; if (ekte && f?.til && f.til <= naa && f.fra !== na?.fra) ryddEtter(f); forrige.current = na; }, [na?.fra, na?.til, naa]);
  // Appen var av da den gikk ut
  useEffect(() => { if (ekte && raa?.til && raa.til <= Date.now()) { ryddEtter(raa); skriv(`vis.${veggId()}`, na); } }, [t.klar]);
  const kalender = useKilde(na?.hendelse || visStil().feirer?.bursdag ? 'kalender' : '§').data as Hendelse[] | undefined, h = na?.hendelse ? kalender?.find((x) => x.id === na.hendelse) : undefined;
  useEffect(() => { if (ekte && h && na && h.slutt !== na.til) settVisning({ ...na, til: h.slutt }); }, [h?.slutt]);

  // Besøk
  const besokFor = useRef(besok);
  useEffect(() => {
    if (!t.klar || besokFor.current === besok) return;
    besokFor.current = besok;
    if (!ekte) return;
    if (besok) {
      skriv('besok.start', Date.now());
      if ((v.besokVegg === 'gjester' || v.besokNett) && !visning()) { const f = v.besokNett && v.besokVegg !== 'gjester' ? [{ id: 'mal-gjester-gjestenett', type: 'gjestenett', x: 0, y: 0, b: 3, h: 4 }] : fraMal('gjester'); if (f.length) vis({ navn: 'Besøk', ikon: 'person.2.fill', fliser: f, fra: 'besok' }, 'Gjesteveggen'); }
      if (v.besokMusikk) utfor('musikk.spill', { volum: 25 });
      if (v.besokLys) utfor('hus.lysnivaa', { prosent: 70, varmt: true });
    } else if (visning()?.fra === 'besok') settVisning(visning()?.for_ ?? null);
  }, [besok, t.klar]);
  useEffect(() => {
    if (!ekte || !besok || v.besokAv === 'aldri') return;
    const s = new Date(hent<number>('besok.start', naa)), slutt = new Date(s.getFullYear(), s.getMonth(), s.getDate() + 1, v.besokAv === 'kveld' ? 0 : 7).getTime();
    if (naa >= slutt) si({ type: 'besok', paa: false });
  }, [naa, besok, v.besokAv]);

  // Noen kommer og går. Bare det han har slått på.
  const aapenFor = useRef(aapen);
  useEffect(() => {
    if (!t.klar || !ekte || aapenFor.current === aapen) return;
    aapenFor.current = aapen;
    if (aapen && v.naerLys) si({ type: 'lysstyrke', v: 1 });
    if (!aapen && v.borteLys) si({ type: 'lysstyrke', v: 0.25 });
  }, [aapen, t.klar]);

  // Den som kommer, får sin profil. Bare når ingen bruker skjermen, og det åpner aldri noe: låsen er den samme som ellers.
  const hvem = t.hvem ?? '';
  useEffect(() => { if (ekte && v.naerProfil && (hvem === 'Tor' || hvem === 'Elisabeth') && hvem !== profil() && !t.rediger && !besok && !visning() && Date.now() - les().sistRort > 30000) velgProfil(hvem); }, [hvem, v.naerProfil]);

  // Tilbake til fast profil
  const sist = useKilde('skjerm').data?.sistRort ?? 0, p = profil();
  useEffect(() => { if (v.fastProfil && v.tilbakeProfil && p !== v.fastProfil && sist && naa - sist > v.tilbakeProfil * 60000) velgProfil(v.fastProfil as 'Tor'); }, [naa, sist]);
  // Rediger slår seg av
  const redigert = useRef(0);
  useEffect(() => { redigert.current = t.rediger ? Date.now() : 0; }, [t.rediger, t.rader]);
  useEffect(() => { if (t.rediger && v.redigerAv && redigert.current && Date.now() - redigert.current > v.redigerAv * 60000) si({ type: 'rediger', paa: false }); }, [naa]);
  useFeiringer(naa, ekte && t.klar);
}

/** Én gang om dagen for hver ting, og bare når det skjer mens veggen er på */
function useFeiringer(naa: number, paa: boolean) {
  const f = visStil().feirer ?? {}, k = (id: string, kilde: string) => (paa && f[id] ? kilde : '§');
  const gj = useKilde(k('gjoremal', 'gjoremal')) as { status: string; data?: Gjoremal[] }, ha = useKilde(k('handle', 'handleliste')) as { status: string; data?: Punkt[] }, pe = useKilde(k('sparemal', 'penger')) as { status: string; data?: Penger[] }, ka = useKilde(k('bursdag', 'kalender')) as { status: string; data?: Hendelse[] }, va = useKilde(k('fridag', 'vakter')) as { status: string; data?: Vakt[] };
  const idag = new Date(naa).toDateString(), igaar = new Date(naa - 86400000).toDateString();
  const naaPaa = useMemo((): Record<string, boolean | undefined> => ({
    gjoremal: gj.data && gj.data.filter((x) => !x.gjort).length === 0, handle: ha.data && ha.data.filter((x) => !x.ferdig).length === 0, sparemal: pe.data && pe.data.some((x) => x.slag === 'sparemal' && !!x.mal && x.naa >= x.mal),
    bursdag: ka.data && ka.data.some((x) => x.heldag && /bursdag|fødselsdag/i.test(x.tittel) && new Date(x.start).toDateString() === idag),
    fridag: va.data && va.data.some((x) => new Date(x.start).toDateString() === igaar) && !va.data.some((x) => new Date(x.start).toDateString() === idag),
  }), [gj.data, ha.data, pe.data, ka.data, va.data, idag]);
  const for_ = useRef<Record<string, boolean | undefined>>({});
  useEffect(() => {
    for (const x of FEIRER) {
      const n = naaPaa[x.id], var_ = for_.current[x.id];
      for_.current[x.id] = n;
      // Lister må gå fra noe til tomt mens vi ser på. Dagene feires første gang de sees.
      if (!paa || !f[x.id] || !n || (['gjoremal', 'handle', 'sparemal'].includes(x.id) && var_ !== false) || les().husk['feirt.' + x.id] === idag) continue;
      husk('feirt.' + x.id, idag);
      feir(x.tekst);
      break;
    }
  }, [naaPaa, paa]);
}

/** Hilsenen, bare når han har slått den på */
export function HilsenVedBytte() { useLager(); return veggvalg().naerHilsen ? <Hilsen /> : null; }
