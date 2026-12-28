import { useEffect } from 'react';
import { be, type Flis, lagreInnhold, les, nyId, slettInnhold } from '../bro';
import { boble, bobleB, gjortB } from '../meny/butikk';
import { hent, lagButikk, P, skriv } from '../meny/lager';
import { tegnesHer } from '../meny/katalog';
import { type Bort, profil, tattBort } from '../meny/vegg';
import { endre, endringer, gjenopprett, hentKladd, kladder, maal, nyFlisId, slettStille, urort, valgrad, verdier, verdierPaa, veggrader } from './kladd';
import { husk, husket, settHusket } from './husket';
import { lesRaa, skrivRaa, useRaa } from './raa';
import { angreLegg, type Kladd, legg, type Opp } from './tilvegg';

// Sending til iPaden. Veggen hentes på nytt rett før, kladden legges oppå, og «Ligger på iPaden» vises først når iPaden selv har svart.

type Sendt = { id: string; tid: number; av?: string; /** iPaden svarer når alle disse flisene står i radene */ venter?: Record<string, string[]>; borte?: Record<string, string[]> };
type Mottatt = { id: string; tid: number };
/** Venter iPaden på denne veggen fortsatt på noe? Leses fra radene, så det stemmer også etter at appen har vært lukket. */
export function venterPaa(vegg: string): Sendt | null { const s = lesRaa<Sendt>('sendt.' + vegg); return s && lesRaa<Mottatt>('mottatt.' + vegg)?.id !== s.id ? s : null; }

type Lag = { vegg: string; opp: Opp; for_: Flis[]; min: string };
type Status = { sid: string; fase: 'nett' | 'sender' | 'venter' | 'ligger' | 'full'; vegger: string[]; fulle: string[]; start: number; boblenr?: number };
export const statusB = lagButikk<Status | null>(null);
let angreNaa: (() => void) | null = null;

export const TEKST: Record<Exclude<Status['fase'], 'full'>, string> = { nett: 'Sendes når telefonen er på nett', sender: 'Sender til iPaden', venter: 'Venter på iPaden', ligger: 'Ligger på iPaden' };
const flere: typeof TEKST = { ...TEKST, sender: 'Sender til iPadene', venter: 'Venter på iPadene', ligger: 'Ligger på iPadene' };
/** Den samme bobla skifter tekst underveis. Er den borte når svaret kommer, kommer den fram igjen. */
function vis(s: Status, fase: Status['fase']) {
  const tekst = fase === 'full' ? 'Fant ikke plass til flisa' : (s.vegger.length > 1 ? flere : TEKST)[fase], b = bobleB.les();
  if (fase !== 'ligger' && b && b.nr === s.boblenr) bobleB.sett({ ...b, tekst });
  else { gjortB.sett(gjortB.les().filter((x) => x.nr !== s.boblenr)); boble(tekst, () => angreNaa?.()); s = { ...s, boblenr: bobleB.les()?.nr }; }
  statusB.sett({ ...s, fase });
}

/** Radene rett fra serveren. Kan ikke appen det, brukes de den har, som holdes ferske i sanntid. Kaster når telefonen er uten nett. */
async function ferske(rader: string[]): Promise<Record<string, Flis[]>> {
  if (!((les() as { kan?: string[] }).kan ?? []).includes('ferske')) return {};
  const r = await Promise.race([be('ferske', { rader: rader.map((x) => P + x) }), new Promise<never>((_, nei) => setTimeout(() => nei(new Error('Ikke på nett')), 8000))]) as Record<string, unknown>;
  return Object.fromEntries(Object.entries(r ?? {}).filter(([, v]) => Array.isArray(v)).map(([k, v]) => [k.slice(P.length), v as Flis[]]));
}

/** Sender kladden. Svarer med veggene som er fulle; da er ingenting sendt dit. */
export async function send(k: Kladd, vegger: string[]): Promise<string[]> {
  const sid = nyId(), mine: Lag[] = [], v = verdier(k), rett = !!k.fav && urort(k);
  endre(k.id, { sender: { vegger, sid } });
  let status: Status = { sid, fase: 'sender', vegger, fulle: [], start: Date.now() };
  angreNaa = () => { if (rett) slettStille(k.id); else endre(k.id, { sender: undefined }); statusB.sett(null); };
  vis(status, 'sender'); status = statusB.les()!;
  return lever(k, v, vegger, status, mine);
}

async function lever(k: Kladd, v: Record<string, unknown>, vegger: string[], status: Status, mine: Lag[]): Promise<string[]> {
  let nye: Record<string, Flis[]>;
  try { nye = await ferske(vegger.flatMap((w) => maal(w, k.type).map((m) => veggrader(w, m.opp)))); } catch { if (hentKladd(k.id)?.sender) vis(statusB.les() ?? status, 'nett'); return []; }
  // Han angret mens den hentet
  if (hentKladd(k.id)?.sender?.sid !== status.sid) return [];
  // Rett fra favorittene: angre skal ikke etterlate en kladd
  const rett = !!k.fav && urort({ ...k, sender: undefined }), fulle: string[] = [], gamleValg: [string, Record<string, unknown>][] = [], laget: string[] = [], byttet = new Map<string, { f: Flis; vegg: string }>();
  let kladdId: string | null = null;
  for (const vegg of vegger) {
    const hjem = k.fra?.vegg === vegg, id: string = hjem ? k.fra!.id : kladdId ? nyFlisId(k.type) : nyFlisId(k.type) === k.type ? k.type : k.id;
    const alle = maal(vegg, k.type).map((m) => ({ opp: m.opp, for_: nye[veggrader(vegg, m.opp)] ?? m.fliser })), der = hjem && alle.some((x) => x.for_.some((f) => f.id === id));
    // En hentet flis legges bare tilbake i oppsettene den sto i. Er den tatt bort på iPaden imens, legges den til på nytt.
    const lagt = alle.filter((x) => !der || x.for_.some((f) => f.id === id)).map((x) => ({ ...x, r: legg(x.for_, k, vegg, x.opp, id) }));
    const gode = lagt.filter((x) => x.r);
    if (!gode.length) { fulle.push(vegg); continue; }
    // Valgene: en flis som er hentet, får bare det han endret. En ny beholder raden til kladden, og hver kopi får sin egen.
    const forst = gode[0].for_.find((f) => f.id === id);
    if (hjem && forst) { const e = endringer(k), for_ = verdierPaa(forst, vegg), rad = valgrad(forst, vegg); if (Object.keys(e).length) { gamleValg.push([rad, { type: k.type, ...Object.fromEntries(Object.keys(e).map((x) => [x, for_[x] ?? null])) }]); lagreInnhold(rad, { type: k.type, ...e } as never); } }
    else if (id !== k.id) { const rad = valgrad({ id, type: k.type, x: 0, y: 0, b: 1, h: 1 }, vegg); lagreInnhold(rad, { ...v, type: k.type } as never); laget.push(rad); }
    else kladdId = id;
    const venter: Record<string, string[]> = {};
    for (const x of gode) {
      for (const f of x.for_) if (k.bytt?.[`${vegg}.${x.opp}`]?.includes(f.id)) byttet.set(f.id, { f, vegg });
      const rad = veggrader(vegg, x.opp);
      skriv(rad, x.r!.fliser); mine.push({ vegg, opp: x.opp, for_: x.for_, min: x.r!.min }); venter[P + rad] = [x.r!.min];
    }
    skrivRaa('sendt.' + vegg, { id: status.sid, tid: Date.now(), av: profil(), venter } satisfies Sendt);
  }
  const sendt = vegger.filter((w) => !fulle.includes(w));
  if (!sendt.length) { endre(k.id, { sender: undefined }); vis(status, 'full'); return fulle; }
  // Flisene som ble byttet ut: valgene huskes til neste gang, og flisa ligger i «Tatt bort før» på iPaden
  const p = profil(), borteFor = tattBort(), brukt = Object.keys(husket(p, k.type)).length && !k.fra && !k.fav ? [k.type] : [], huskFor = new Map([...brukt, ...[...byttet.values()].map((x) => x.f.type)].map((t) => [t, husket(p, t)]));
  for (const t of brukt) settHusket(p, t, {});
  for (const { f, vegg } of byttet.values()) husk(p, f.type, verdierPaa(f, vegg));
  const nyeBorte = [...byttet.values()].filter((x) => tegnesHer(x.f.type)).map(({ f }): Bort => ({ id: f.id, type: f.type, b: f.b, h: f.h, tid: Date.now() }));
  if (nyeBorte.length) skriv('tattbort', [...nyeBorte, ...borteFor.filter((x) => !byttet.has(x.id))].slice(0, 40));
  // Kladden er ferdig. Valgene blir stående når flisa på veggen bruker den samme raden.
  if (kladdId) skriv('kladd.' + k.id, null); else slettStille(k.id);
  angreNaa = () => {
    for (const w of sendt) {
      const venter: Record<string, string[]> = {}, borte: Record<string, string[]> = {};
      for (const m of mine.filter((x) => x.vegg === w)) {
        const rad = veggrader(m.vegg, m.opp), naa = hent<Flis[]>(rad, m.for_), ut = angreLegg(naa, m.for_, k, m.vegg, m.opp, m.min);
        skriv(rad, ut); if (ut.some((f) => f.id === m.min)) venter[P + rad] = [m.min]; else borte[P + rad] = [m.min];
      }
      skrivRaa('sendt.' + w, { id: nyId(), tid: Date.now(), av: profil(), venter, borte } satisfies Sendt);
    }
    for (const [rad, g] of gamleValg) lagreInnhold(rad, g as never);
    for (const rad of laget) slettInnhold(rad);
    for (const [t, h] of huskFor) settHusket(p, t, h);
    if (nyeBorte.length) skriv('tattbort', tattBort().filter((x) => !byttet.has(x.id)));
    if (rett) slettStille(k.id); else gjenopprett({ ...k, sender: undefined }, v);
    statusB.sett(null);
  };
  statusB.sett({ ...status, vegger: sendt, fulle });
  return fulle;
}

/** Følger kvitteringene, og sender det som venter på nett. Kjøres så lenge siden er åpen. */
export function useSending() {
  useRaa();
  const s = statusB.bruk(), igjen = s?.vegger.filter((w) => venterPaa(w)?.id === s.sid).length ?? 0, svart = !!s && (s.fase === 'sender' || s.fase === 'venter') && s.vegger.every((w) => lesRaa<Mottatt>('mottatt.' + w)?.id === s.sid);
  useEffect(() => { if (svart) vis(s!, 'ligger'); }, [svart, s?.sid]);
  useEffect(() => { if (s?.fase !== 'sender' || !igjen) return; const u = setTimeout(() => { const n = statusB.les(); if (n?.sid === s.sid && n.fase === 'sender') vis(n, 'venter'); }, 2500); return () => clearTimeout(u); }, [s?.sid, s?.fase, igjen]);
  useEffect(() => {
    let jobber = false;
    const prov = async () => {
      if (jobber || statusB.les()?.fase === 'sender') return;
      const k = kladder().find((x) => x.sender); if (!k) return;
      jobber = true;
      try {
        const n = statusB.les(), st: Status = n?.sid === k.sender!.sid ? n : { sid: k.sender!.sid, fase: 'nett', vegger: k.sender!.vegger, fulle: [], start: Date.now() };
        if (!angreNaa || n?.sid !== st.sid) angreNaa = () => { endre(k.id, { sender: undefined }); statusB.sett(null); };
        const for_ = statusB.les()?.fase;
        await lever(k, verdier(k), k.sender!.vegger, st, []);
        const etter = statusB.les();
        if (etter?.sid === st.sid && etter.fase === 'nett' && !hentKladd(k.id)) vis(etter, 'sender'); else if (for_ === undefined && !etter) statusB.sett(null);
      } finally { jobber = false; }
    };
    const u = setInterval(prov, 6000), forst = setTimeout(prov, 1500);
    return () => { clearInterval(u); clearTimeout(forst); };
  }, []);
}
/** Én rolig linje øverst: noe er på vei til denne iPaden */
export function linje(vegg: string): string | null { return kladder().some((k) => k.sender?.vegger.includes(vegg) && statusB.les()?.fase !== 'sender') ? TEKST.nett : venterPaa(vegg) ? TEKST.venter : null; }
