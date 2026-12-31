import { feir, Hake } from '../kryss';
import { Rulleliste } from '../fliser/rulleliste';
import { useRull } from '../meny/rull';
import * as Haptics from 'expo-haptics';
import { Image } from 'expo-image';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { type Bilde, type Kilde, utfor, useKilde } from '../fliser/data';
import { Ikon } from '../felles';
import { useNa } from '../nyeFliser';
import { Knp, Ramme, Rund, TITTEL, Tx, useToner } from './deler';
import { type Alt, celleTekst, dagstart, type Gang, hentRader, kurve, LOGG_TAK, medGang, minnet, naarTekst, regn, soyler, type Svar, tallTekst, ukestart, utseendet, vises } from './regn';
import { type Beskrivelse, erNaer, FARGENAVN, type Handling, KATALOG, kildene, type Kloss, SYMBOLER, type Verdi } from './skjema/skjema';

// Tegner en egen flis fra beskrivelsen. Høyden på hver kloss regnes ut på forhånd: det som ikke får plass, tas ikke med,
// så ingenting står halvt. Er flisa større enn 1×1, fylles den på med klossene fra den store visningen.

export type NaarLaast = 'skjul' | 'litt' | 'alltid';
type Boks = { b: number; h: number };
type Ting = { /** Telleren er aldri brukt: da er knappen det viktigste, og den fyller flisa */ tom?: boolean; a: Alt; bs: Beskrivelse; stor: boolean; gjor: (k: Extract<Kloss, { kloss: 'knapp' }>, n: string) => void; angrer: string | null; angre: () => void; kryss: (id: string) => void; taBort: (id: string) => void; leggInn: (teller: string, dager: number) => void };

/** Én kilde per ledd, så flisa kan bruke så mange beskrivelsen har uten å bryte reglene for hooks */
export function MedKilder({ navn, har = {}, children }: { navn: string[]; har?: Record<string, Kilde<unknown>>; children: (d: Record<string, Kilde<unknown>>) => ReactNode }) {
  return navn.length ? <EnKilde key={navn[0]} navn={navn} har={har}>{children}</EnKilde> : <>{children(har)}</>;
}
function EnKilde({ navn, har, children }: { navn: string[]; har: Record<string, Kilde<unknown>>; children: (d: Record<string, Kilde<unknown>>) => ReactNode }) {
  const k = useKilde(navn[0]) as Kilde<unknown>;
  return <MedKilder navn={navn.slice(1)} har={{ ...har, [navn[0]]: k }}>{children}</MedKilder>;
}

const ANGRE_TID = 6000;
/** Vises når flisa har noe av post, penger eller møter, og veggen er låst eller har besøk */
export function skjermet(b: Beskrivelse, naarLaast: unknown, skjerm?: { naer: boolean; besok: boolean }): false | 'skjul' | 'litt' {
  if (skjerm?.naer && !skjerm.besok) return false;
  if (naarLaast === 'alltid') return false;
  if (naarLaast === 'skjul' || naarLaast === 'litt') return naarLaast;
  return erNaer(b) ? 'skjul' : false;
}

export function Tegner({ bs, bredde, hoyde, stor, livlig, valg, settValg, visTittel, av, hoyre, prove }: {
  bs: Beskrivelse; bredde: number; hoyde: number; stor: boolean; livlig: boolean; valg: Record<string, unknown>; settValg: (e: Record<string, unknown>) => void;
  visTittel: boolean; av?: string; hoyre?: ReactNode; /** Forhåndsvisning: vises alltid, og knappene rører bare forhåndsvisningen */ prove?: boolean;
}) {
  const naa = useNa(60000);
  // Skrives to trykk rett etter hverandre, bygger det andre på det første også før veggen har tegnet på nytt
  const siste = useRef(valg);
  siste.current = valg;
  const sett = (e: Record<string, unknown>) => { siste.current = { ...siste.current, ...e }; settValg(e); };
  const [angre, settAngre] = useState<{ knapp: string; gjor: () => void } | null>(null);
  const [feil, settFeil] = useState<string | null>(null);
  useEffect(() => { if (!angre && !feil) return; const u = setTimeout(() => { settAngre(null); settFeil(null); }, ANGRE_TID); return () => clearTimeout(u); }, [angre, feil]);
  const tell = (t: string, n: number, tid: number) => {
    const g: Gang = { id: tid.toString(36) + Math.random().toString(36).slice(2, 6), t, n, tid, ...(av ? { av } : {}) };
    sett(medGang(minnet(siste.current), g));
    return () => { sett({ logg: minnet(siste.current).logg.filter((x) => x.id !== g.id) }); };
  };
  const gjor: Ting['gjor'] = async (k, n) => {
    const h: Handling = k.handling;
    Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light).catch(() => {});
    if (h.gjor === 'tell') { settAngre({ knapp: n, gjor: tell(h.teller, h.antall, Date.now()) }); return; }
    if (prove) { settFeil('Virker når flisa er på veggen'); return; }
    const [navn, data] = h.gjor === 'aapne' ? ['app.aapne', { app: h.app }] : h.gjor === 'musikk' ? [h.hva === 'neste' ? 'musikk.neste' : 'musikk.spillpause', {}]
      : [{ gjoremal: 'gjoremal.ny', vare: 'handleliste.ny', huske: 'huskeliste.ny' }[h.gjor], { tekst: h.tekst }];
    const s = await utfor(navn as string, data as Record<string, unknown>);
    if (!s.ok) settFeil(s.feil ?? 'Det gikk ikke');
    else if (s.angre) settAngre({ knapp: n, gjor: s.angre });
  };
  return (
    <MedKilder navn={kildene(bs)}>{(data) => {
      const a: Alt = { naa: Math.max(naa, Date.now()), minne: minnet(valg), data };
      if (!stor && !prove && !vises(bs, a)) return null;
      const u = utseendet(bs, a), farge = FARGENAVN[u.farge];
      const t: Ting = {
        a, bs, stor, gjor, angrer: angre?.knapp ?? null, angre: () => { angre?.gjor(); settAngre(null); },
        kryss: (id) => { Haptics.selectionAsync().catch(() => {}); const k = { ...minnet(siste.current).kryss }; if (erKrysset(k[id], bs, id, a.naa)) k[id] = 0; else k[id] = Date.now(); sett({ kryss: k }); },
        taBort: (id) => { const g = minnet(siste.current).logg.find((x) => x.id === id); if (!g) return; sett({ logg: minnet(siste.current).logg.filter((x) => x.id !== id) }); settAngre({ knapp: 'historikk', gjor: () => sett(medGang(minnet(siste.current), g)) }); },
        leggInn: (teller, dager) => settAngre({ knapp: 'historikk', gjor: tell(teller, 1, dager ? dagstart(Date.now(), -dager) + 12 * 3600000 : Date.now()) }),
      };
      const tittel = feil ?? (visTittel ? u.tekst ?? bs.navn : u.tekst);
      const topp = hoyre ? 50 : tittel ? TITTEL * Math.ceil((tittel.length * 11.5) / (bredde - 90)) : 0;
      return (
        <Ramme farge={farge} livlig={livlig} ikon={SYMBOLER[u.symbol]} tittel={tittel ?? undefined} hoyre={hoyre}>
          <Flaten t={t} b={bredde - 32} h={hoyde - 32 - topp} />
        </Ramme>
      );
    }}</MedKilder>
  );
}

// ---- Plassen ----

const BOKSTAV = 0.56;
const linjer = (tekst: string, fs: number, b: number) => Math.max(1, Math.ceil((tekst.length * fs * BOKSTAV) / Math.max(40, b)));
const TEKSTSTR = { liten: 16, vanlig: 20, stor: 34 };
const LUFT = 10, RAD = 34, KRYSS = 44;

type Knapper = { kloss: 'knapper'; liste: Extract<Kloss, { kloss: 'knapp' }>[] };
type Listekloss = Extract<Kloss, { kloss: 'liste' }> & { over?: string };
type Del = Exclude<Kloss, { kloss: 'knapp' | 'liste' }> | Listekloss | Knapper;
/** Knappene som står etter hverandre, blir én rad. En liten tekst rett over en liste er overskriften dens og følger med den. */
function deler(k: Kloss[]): Del[] {
  const ut: Del[] = [];
  for (const x of k) {
    const s = ut[ut.length - 1];
    if (x.kloss === 'liste' && s?.kloss === 'tekst' && s.str === 'liten' && !s.verdi) { ut.pop(); ut.push({ ...x, over: s.tekst }); continue; }
    if (x.kloss !== 'knapp') { ut.push(x); continue; }
    if (s?.kloss === 'knapper') s.liste.push(x); else ut.push({ kloss: 'knapper', liste: [x] });
  }
  return ut;
}
const HELT = new Set(['tall', 'ring', 'symbol', 'bilde']);
/** Samme sak som en kloss flisa alt viser: samme slag, og samme teller, kilde eller knapp */
const merke = (d: Del) => (d.kloss === 'knapper' ? 'knapper' + d.liste.map((k) => JSON.stringify(k.handling)).join() : d.kloss === 'graf' ? 'graf' + (d.teller ?? d.kilde) + (d.per ?? '') : d.kloss === 'liste' ? 'liste' + d.kilde : JSON.stringify(d));

function tekstAv(d: Extract<Kloss, { kloss: 'tekst' }>, a: Alt): string {
  const v = d.verdi ? verdiTekst(regn(d.verdi, a), d.verdi, a) : null;
  return [d.tekst, v].filter(Boolean).join(' ');
}
/** Minste høyde, hvor mye den gjerne vil vokse, og det meste den kan bruke */
function krav(d: Del, b: number, t: Ting): { min: number; vekt: number; maks: number } {
  switch (d.kloss) {
    case 'tall': return { min: 84 + (d.under ? 20 : 0), vekt: 3, maks: t.tom ? (t.stor ? 240 : 170) : t.stor ? 380 : 330 };
    case 'ring': return { min: 100, vekt: 3, maks: t.stor ? 420 : 340 };
    case 'framdrift': return { min: 58, vekt: 0, maks: 58 };
    case 'symbol': return { min: 48, vekt: 1, maks: 150 };
    case 'bilde': return { min: 90, vekt: 4, maks: 9999 };
    case 'tekst': { const fs = TEKSTSTR[d.str ?? 'vanlig'], h = linjer(tekstAv(d, t.a) || 'Ingen', fs, b) * fs * 1.28; return { min: h, vekt: 0, maks: h }; }
    case 'knapper': { const r = t.stor || t.tom ? Math.ceil(d.liste.length / storKol(d.liste, b)) : knapperader(d.liste, b); if (t.tom) return { min: r * 44 + (r - 1) * 12, vekt: 2, maks: r * tomknapp(t) + (r - 1) * 12 }; return t.stor ? { min: r * STORKNAPP + (r - 1) * 12, vekt: 2, maks: r * 116 + (r - 1) * 12 } : { min: r * 44 + (r - 1) * 8, vekt: d.liste.length > 1 ? 1 : 0, maks: r * 64 + (r - 1) * 8 }; }
    case 'liste': { const m = listemaal(d, b, t, 1), o = d.over ? 24 : 0; return m.length ? { min: m[0].h + o, vekt: 3, maks: t.stor ? 9999 : Math.max(...STR.map((z) => (z > 1.9 ? 0 : sum(listemaal(d, b, t, z)))).filter((x) => x < 9999)) + o + 2 } : { min: RAD + o, vekt: 0, maks: RAD + o }; }
    case 'avkryssing': return { min: Math.min(2, d.punkter.length) * KRYSS, vekt: 3, maks: t.stor ? 9999 : d.punkter.length * KRYSS * 1.9 };
    case 'graf': return { min: 60, vekt: 2, maks: t.stor ? 330 : 230 };
    case 'historikk': { const n = t.a.minne.logg.filter((g) => g.t === d.teller).length; return t.stor ? (n ? { min: 170, vekt: 3, maks: 70 + n * 56 } : { min: 60, vekt: 0, maks: 60 }) : { min: RAD, vekt: 2, maks: Math.max(1, n) * RAD + 4 }; }
  }
}
const sum = (m: { h: number }[]) => m.reduce((s, x) => s + x.h, 0);
/** Det største av disse som gir plass til alt. Ellers 1, og da vises færre hele rader. */
const STR = [3, 2.7, 2.4, 2.1, 1.9, 1.7, 1.5, 1.35, 1.2, 1.1, 1];
function listemaal(d: Listekloss, b: number, t: Ting, z: number) {
  const { rader } = hentRader(d.kilde, d.hvor, t.a), k = KATALOG[d.kilde], smal = b < 260;
  return rader.slice(0, d.maks ?? 50).map((r) => {
    const x = celleTekst(d.kilde, k.tittel, r, t.a.naa), u = d.under ? celleTekst(d.kilde, d.under, r, t.a.naa) : '';
    const n = (y: number) => linjer(x, 19 * y, b - 20 - (u && !smal ? u.length * 16 * y * BOKSTAV + 14 : 0));
    // Større skrift skal ikke gi flere linjer, for da brytes ordene
    return { r, x, u, smal, h: z > 1 && n(z) > n(1) ? 9999 : n(z) * 24 * z + (u && smal ? 20 * z : 0) + 10 };
  });
}
function knapperader(k: { tekst: string }[], b: number) { let r = 1, x = 0; for (const e of k) { const w = Math.min(b, knappB(e.tekst)); if (x && x + 8 + w > b) { r++; x = w; } else x += (x ? 8 : 0) + w; } return r; }
/** Høyeste knapp på en teller som aldri er brukt: som på den store flisa ellers, og lavere på de små */
const tomknapp = (t: Ting) => (t.stor ? 116 : 72);
const STORKNAPP = 76, storKol = (k: { tekst: string; symbol?: string }[], b: number) => Math.min(k.length, Math.max(1, Math.floor((b + 12) / (Math.max(...k.map((x) => x.tekst.length * 16 + (x.symbol ? 34 : 0))) + 48))));
const knappB = (tekst: string) => tekst.length * 10 + 58;

/** Tar med så mye som får plass, i den rekkefølgen de står, og deler ut resten av høyden */
function fordel(d: Del[], b: number, h: number, t: Ting): { d: Del; h: number }[] {
  const med: { d: Del; k: ReturnType<typeof krav> }[] = [];
  let brukt = 0;
  for (const x of d) {
    const k = krav(x, b, t), nytt = brukt + (med.length ? LUFT : 0) + k.min;
    if (nytt > h && med.length) continue;
    med.push({ d: x, k }); brukt = nytt;
  }
  const ut = med.map((m) => ({ d: m.d, h: Math.min(m.k.min, h) }));
  for (let rest = h - brukt, runde = 0; rest > 1 && runde < 6; runde++) {
    const kan = med.map((m, i) => (ut[i].h < m.k.maks ? m.k.vekt : 0)), sum = kan.reduce((s, v) => s + v, 0);
    if (!sum) break;
    let gitt = 0;
    med.forEach((m, i) => { const g = Math.min(m.k.maks - ut[i].h, (rest * kan[i]) / sum); ut[i].h += g; gitt += g; });
    rest -= gitt;
  }
  return ut;
}

function Flaten({ t, b, h }: { t: Ting; b: number; h: number }) {
  const liten = deler(t.bs.liten), alle = deler(t.bs.stor);
  let d = t.stor ? alle : liten;
  // Middels størrelse: fyll på med det den store viser og den lille ikke har
  if (!t.stor && (b > 400 || h > 220)) { const har = new Set(liten.map(merke)); d = [...liten, ...alle.filter((x) => !har.has(merke(x)) && !(HELT.has(x.kloss) && x.kloss !== 'bilde' && liten.some((y) => HELT.has(y.kloss))))]; }
  // En graf uten en eneste gang er bare en tom flate
  d = d.filter((x) => (x.kloss !== 'graf' && (x.kloss !== 'historikk' || t.stor)) || !x.teller || t.a.minne.logg.some((g) => g.t === x.teller));
  // Mangler alt den lille visningen bygger på, sies det én gang
  const borte = t.bs.liten.map((x) => ('kilde' in x && x.kilde ? x.kilde : 'verdi' in x && x.verdi?.slag === 'kilde' ? x.verdi.kilde : null)).map((k) => (k ? { k, s: hentRader(k, undefined, t.a).tilstand } : null));
  const foerste = borte[0];
  if (foerste && borte.every((x) => x && x.s !== 'klar')) return <View style={{ width: b, height: h }}><Mangler tilstand={foerste.s} navn={stedsnavn(foerste.k)} str={t.stor ? 44 : h > 220 ? 26 : 20} /></View>;
  const helt = d.find((x) => HELT.has(x.kloss) && x.kloss !== 'bilde') ?? d.find((x) => HELT.has(x.kloss)), andre = d.filter((x) => x !== helt);
  const hv = helt && 'verdi' in helt && helt.verdi ? regn(helt.verdi, t.a) : null, tom = hv?.tilstand === 'klar' && hv.v === null && hv.slag === 'dager';
  if (tom && !t.tom) return <Flaten t={{ ...t, tom }} b={b} h={h} />;
  const bred = b / Math.max(1, h) > 1.3;
  const kol = (x: Del[], bb: number, hh: number, midt: boolean) => {
    const f = fordel(x, bb, hh, t);
    return <View style={{ width: bb, height: hh, gap: LUFT, justifyContent: midt ? 'center' : 'flex-start' }}>{f.map((e, i) => <View key={i} style={{ height: e.h, width: bb }}><Tegn d={e.d} b={bb} h={e.h} t={t} midt={x.some((y) => y.kloss === 'ring')} /></View>)}</View>;
  };
  // Teksten får hele bredden når det er høyde til knappen under
  if (t.tom && helt && h > 200) return kol([helt, ...andre], b, h, true);
  if (!bred || !andre.length) return kol(helt ? [helt, ...andre] : d, b, h, !helt || !andre.length);
  if (helt) {
    const lav = h < 200, gap = b > 500 ? 28 : 14;
    // Er det ikke noe å vise til høyre ennå, står knappen der, stor
    const innhold = andre.some((x) => x.kloss !== 'knapper' && x.kloss !== 'tekst' && !(x.kloss === 'historikk' && !t.a.minne.logg.some((g) => g.t === x.teller)));
    const venstre = lav || ((t.stor || t.tom) && !innhold) ? [helt] : [helt, ...andre.filter((x) => x.kloss === 'knapper' || x.kloss === 'tekst')], hoyre = andre.filter((x) => !venstre.includes(x));
    if (!hoyre.length) return kol([helt, ...andre], b, h, true);
    const vb = Math.round((b - gap) * (b > 500 ? (innhold ? 0.38 : 0.46) : 0.44));
    return <View style={{ flexDirection: 'row', gap }}>{kol(venstre, vb, h, true)}{kol(hoyre, b - gap - vb, h, true)}</View>;
  }
  // Uten et stort tall: to like spalter. Knappene hører til den første, med mindre de er alt den har.
  const kn = andre.filter((x) => x.kloss === 'knapper'), ikke = andre.filter((x) => x.kloss !== 'knapper');
  if (b > 500 && ikke.length > (kn.length && andre[0].kloss === 'knapper' ? 0 : 1)) {
    const n = Math.ceil(ikke.length / 2), bb = (b - 28) / 2, [v, y] = ikke.length > 1 ? [[...ikke.slice(0, n), ...kn], ikke.slice(n)] : [kn, ikke];
    return <View style={{ flexDirection: 'row', gap: 28 }}>{kol(v, bb, h, true)}{kol(y, bb, h, true)}</View>;
  }
  return kol(d, b, h, true);
}

// ---- Klossene ----

function verdiTekst(s: Svar, v: Verdi, a: Alt): string {
  if (s.tilstand !== 'klar') return '';
  if (s.v === null) return 'Ingen';
  if (s.slag === 'tid') return naarTekst(Number(s.v), a.naa);
  return typeof s.v === 'number' ? tallTekst(s.v) : s.v;
}
const stedsnavn = (k: string) => (KATALOG[k].fra === 'vaer' ? 'været' : KATALOG[k].navn);
const kortnavn = (v?: Verdi) => (v?.slag === 'kilde' ? stedsnavn(v.kilde) : '');

function Mangler({ tilstand, navn, str = 17 }: { tilstand: Svar['tilstand']; navn: string; str?: number }) {
  const t = useToner();
  const [ikon, tekst] = tilstand === 'henter' ? ['arrow.clockwise', `Henter ${navn}`] : tilstand === 'laast' ? ['lock.fill', 'Vises når veggen er åpen'] : tilstand === 'feil' ? ['wifi.exclamationmark', `Fikk ikke hentet ${navn}`] : ['link', `Koble til ${navn}`];
  return <View style={st.mangler}><Ikon navn={ikon} str={str * 1.2} farge={t.svak} /><Tx svak style={{ fontSize: str, flexShrink: 1 }}>{tekst}</Tx></View>;
}

function Tegn({ d, b, h, t, midt }: { d: Del; t: Ting; midt?: boolean } & Boks) {
  switch (d.kloss) {
    case 'tall': return <Tall d={d} b={b} h={h} t={t} />;
    case 'ring': return <Ring d={d} b={b} h={h} t={t} />;
    case 'framdrift': return <Framdrift d={d} t={t} />;
    case 'tekst': return <TekstKloss d={d} t={t} />;
    case 'symbol': return <Symbol navn={d.symbol} b={b} h={h} />;
    case 'liste': return <Liste d={d} b={b} h={h} t={t} />;
    case 'avkryssing': return <Kryss d={d} b={b} h={h} t={t} />;
    case 'graf': return d.teller ? <Soyler d={d} b={b} h={h} t={t} /> : <Linje d={d} b={b} h={h} t={t} />;
    case 'bilde': return <Bildet d={d} t={t} />;
    case 'historikk': return <Historikk teller={d.teller} b={b} h={h} t={t} />;
    case 'knapper': return (
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: t.stor ? 12 : 8, justifyContent: midt ? 'center' : 'flex-start' }}>
        {d.liste.map((k, i) => {
          const sk = storKol(d.liste, b), sr = Math.ceil(d.liste.length / sk);
          const hh = (h - (sr - 1) * 12) / sr;
          const mal = t.stor || t.tom ? { width: Math.min(t.tom ? 460 : 9999, (b - (sk - 1) * 12) / sk), minHeight: Math.min(t.tom ? tomknapp(t) : 116, hh), borderRadius: Math.min(40, hh / 2) } : { minWidth: Math.min(b, 96), maxWidth: b, minHeight: Math.max(44, Math.min(64, (h + 8) / knapperader(d.liste, b) - 8)), borderRadius: 32 };
          const n = JSON.stringify(k.handling) + i, angrer = t.angrer === n;
          return <Knp key={n} liten={b < knappB(k.tekst)} sterk={!angrer} tekst={angrer ? 'Angre' : k.tekst} ikon={angrer ? 'arrow.uturn.backward' : k.symbol ? SYMBOLER[k.symbol] : undefined} trykk={(e) => { if (!angrer && k.handling.gjor === 'tell' && !(k.symbol && SYMBOLER[k.symbol] === 'checkmark')) feir(e); if (angrer) t.angre(); else t.gjor(k, n); }} stil={mal} str={t.tom ? Math.max(17, Math.min(t.stor ? 34 : 24, hh * 0.36, (b / sk - 70) / (k.tekst.length * 0.62))) : t.stor ? 27 : 17} />;
        })}
      </View>
    );
  }
}

/** En setning i stedet for et tall: like stor skrift i hele, så stor som det er plass til */
function Setning({ tekst, b, h, stor }: { tekst: string; stor: boolean } & Boks) {
  const lengst = Math.max(...tekst.split(' ').map((o) => o.length));
  const fs = [120, 100, 84, 68, 56, 46, 38, 32, 28, 24, 21].find((x) => (stor || x < 60) && lengst * x * 0.62 <= b && linjer(tekst, x, b) * x * 1.15 <= h) ?? 19;
  return <View style={{ flex: 1, justifyContent: 'center' }}><Tx style={{ fontSize: fs, lineHeight: fs * 1.15, fontWeight: '800' }}>{tekst}</Tx></View>;
}

function Tall({ d, b, h, t }: { d: Extract<Kloss, { kloss: 'tall' }>; t: Ting } & Boks) {
  const s = regn(d.verdi, t.a);
  if (s.tilstand !== 'klar') return <Mangler tilstand={s.tilstand} navn={kortnavn(d.verdi)} />;
  let tekst = verdiTekst(s, d.verdi, t.a), enhet = d.enhet ?? '';
  if (s.slag === 'dager') {
    const til = d.verdi.slag === 'dato' && d.verdi.hva === 'til', n = Number(s.v);
    if (s.v === null) return <Setning tekst="Ikke gjort ennå" b={b} h={h} stor={t.stor} />; else if (n === 0) { tekst = 'I dag'; enhet = ''; } else { tekst = tallTekst(Math.abs(n)); enhet = `${Math.abs(n) === 1 ? 'dag' : 'dager'} ${til === n > 0 ? 'igjen' : 'siden'}`; }
  }
  // Enheten følger tallet, så den kan leses på samme avstand
  const es = Math.max(20, Math.min(44, h * 0.13)), rest = (enhet ? es * 1.3 : 0) + (d.under ? es * 1.05 : 0);
  const fs = Math.max(26, Math.min((h - rest) / 1.02, b / (tekst.length * 0.6), t.stor ? 300 : 220));
  return (
    <View style={{ flex: 1, justifyContent: 'center' }} accessible accessibilityLabel={[tekst, enhet, d.under].filter(Boolean).join(' ')}>
      <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.02, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{tekst}</Tx>
      {enhet ? <Tx style={{ fontSize: es, lineHeight: es * 1.3, fontWeight: '600' }}>{enhet}</Tx> : null}
      {d.under ? <Tx svak style={{ fontSize: es * 0.8, lineHeight: es * 1.05 }}>{d.under}</Tx> : null}
    </View>
  );
}

function Ring({ d, b, h, t }: { d: Extract<Kloss, { kloss: 'ring' }>; t: Ting } & Boks) {
  const f = useToner(), s = regn(d.verdi, t.a);
  if (s.tilstand !== 'klar') return <Mangler tilstand={s.tilstand} navn={kortnavn(d.verdi)} />;
  if (s.v === null && s.slag === 'dager') return <Setning tekst="Ikke gjort ennå" b={b} h={h} stor={t.stor} />;
  const n = typeof s.v === 'number' ? s.v : 0, str = Math.min(b, h), tykk = Math.max(9, str * 0.1), r = (str - tykk) / 2, omkrets = 2 * Math.PI * r;
  const inni = `${tallTekst(n)}`, fs = Math.min(str * 0.34, (str * 0.62) / (inni.length * 0.6));
  return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }} accessible accessibilityLabel={`${inni} av ${tallTekst(d.mal)} ${d.enhet ?? ''}`}>
      <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
        <Svg width={str} height={str} style={StyleSheet.absoluteFill}>
          <Circle cx={str / 2} cy={str / 2} r={r} stroke={f.bunn} strokeWidth={tykk} fill="none" />
          {n > 0 ? <Circle cx={str / 2} cy={str / 2} r={r} stroke={f.sterk} strokeWidth={tykk} fill="none" strokeLinecap="round" strokeDasharray={`${omkrets} ${omkrets}`} strokeDashoffset={omkrets * (1 - Math.min(1, n / d.mal))} transform={`rotate(-90 ${str / 2} ${str / 2})`} /> : null}
        </Svg>
        <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.1, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{inni}</Tx>
        <Tx svak maxFontSizeMultiplier={1} style={{ fontSize: Math.max(12, str * 0.105), lineHeight: Math.max(15, str * 0.13) }}>{str < 130 ? `av ${tallTekst(d.mal)}` : `av ${tallTekst(d.mal)} ${d.enhet ?? ''}`.trim()}</Tx>
      </View>
    </View>
  );
}

function Framdrift({ d, t }: { d: Extract<Kloss, { kloss: 'framdrift' }>; t: Ting }) {
  const f = useToner(), s = regn(d.verdi, t.a);
  if (s.tilstand !== 'klar') return <Mangler tilstand={s.tilstand} navn={kortnavn(d.verdi)} />;
  const n = typeof s.v === 'number' ? s.v : 0;
  return (
    <View style={{ gap: 8 }} accessible accessibilityLabel={`${tallTekst(n)} av ${tallTekst(d.mal)} ${d.enhet ?? ''}`}>
      <Tx style={{ fontSize: 22, lineHeight: 28, fontWeight: '800' }}>{`${tallTekst(n)} av ${tallTekst(d.mal)} ${d.enhet ?? ''}`.trim()}</Tx>
      <View style={{ height: 16, borderRadius: 8, backgroundColor: f.bunn, overflow: 'hidden' }}><View style={{ width: `${Math.max(0, Math.min(100, (n / d.mal) * 100))}%`, height: 16, borderRadius: 8, backgroundColor: f.sterk }} /></View>
    </View>
  );
}

function TekstKloss({ d, t }: { d: Extract<Kloss, { kloss: 'tekst' }>; t: Ting }) {
  const s = d.verdi ? regn(d.verdi, t.a) : null, fs = TEKSTSTR[d.str ?? 'vanlig'];
  if (s && s.tilstand !== 'klar') return <Mangler tilstand={s.tilstand} navn={kortnavn(d.verdi)} />;
  return <Tx svak={d.str === 'liten'} style={{ fontSize: fs, lineHeight: fs * 1.28, fontWeight: d.str === 'stor' ? '800' : d.str === 'liten' ? '500' : '600' }}>{tekstAv(d, t.a)}</Tx>;
}

function Symbol({ navn, b, h }: { navn: string } & Boks) { const f = useToner(); return <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={SYMBOLER[navn]} str={Math.min(b, h) * 0.86} farge={f.sterk} /></View>; }

function Liste({ d, b, h: hele, t }: { d: Listekloss; t: Ting } & Boks) {
  const rull = useRull(), f = useToner(), { tilstand } = hentRader(d.kilde, d.hvor, t.a), h = hele - (d.over ? 24 : 0);
  const over = d.over ? <Tx svak style={{ fontSize: 16, lineHeight: 24, fontWeight: '600' }}>{d.over}</Tx> : null;
  if (tilstand !== 'klar') return <Mangler tilstand={tilstand} navn={stedsnavn(d.kilde)} />;
  const z = STR.find((x) => (t.stor || x <= 1.9) && sum(listemaal(d, b, t, x)) <= h + 2), maal = listemaal(d, b, t, z ?? 1), s = z ?? 1;
  if (!maal.length) return <View style={{ flex: 1 }}>{over}<View style={st.mangler}><Ikon navn="checkmark.circle.fill" str={20} farge={f.svak} /><Tx svak style={{ fontSize: 18 }}>Ingenting nå</Tx></View></View>;
  // I den store deles plassen som er til overs, mellom radene
  const luft = t.stor && z ? Math.min((h - sum(maal)) / maal.length, 34) : 0;
  const rad = (m: (typeof maal)[number], i: number) => (
    <View key={m.r.id + i} style={{ height: m.h + luft, flexDirection: 'row', alignItems: 'center', gap: 10 }}>
      <View style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: f.sterk, opacity: 0.85 }} />
      <View style={{ flex: 1 }}>
        <Tx style={{ fontSize: 19 * s, lineHeight: 24 * s, fontWeight: '600' }}>{m.x}</Tx>
        {m.u && m.smal ? <Tx svak style={{ fontSize: 15 * s, lineHeight: 20 * s }}>{m.u}</Tx> : null}
      </View>
      {m.u && !m.smal ? <Tx svak style={{ fontSize: 16 * s }}>{m.u}</Tx> : null}
    </View>
  );
  if (t.stor && !z) return <View style={{ flex: 1 }}>{over}<ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}>{maal.map(rad)}</ScrollView></View>;
  if (rull && !z) return <View style={{ flex: 1 }}>{over}<Rulleliste rull rader={maal.map((m, i) => ({ id: m.r.id + i, rad: rad(m, i) }))} /></View>;
  let n = maal.length;
  // Så mange hele rader som får plass, og ikke noe mer (Tor vil ikke ha «og N til»). Trykk på flisa viser resten.
  if (!z) { n = 0; for (let brukt = 0; n < maal.length && brukt + maal[n].h <= h + 1; n++) brukt += maal[n].h; }
  return <View style={{ flex: 1, justifyContent: 'center' }}>{over}{maal.slice(0, n).map(rad)}</View>;
}

function erKrysset(tid: number | undefined, bs: Beskrivelse, id: string, naa: number): boolean {
  if (!tid) return false;
  const k = [...bs.liten, ...bs.stor].find((x) => x.kloss === 'avkryssing' && x.punkter.some((p) => p.id === id));
  const n = k?.kloss === 'avkryssing' ? k.nullstill : 'aldri';
  return n === 'aldri' || tid >= (n === 'dag' ? dagstart(naa) : ukestart(naa));
}
function Kryss({ d, b, h, t }: { d: Extract<Kloss, { kloss: 'avkryssing' }>; t: Ting } & Boks) {
  const f = useToner();
  const kol = b > 420 && d.punkter.length > 3 ? 2 : 1, bb = (b - (kol - 1) * 12) / kol;
  const radh = (x: number) => (x > 1 && d.punkter.some((p) => linjer(p.tekst, 19 * x, bb - 38) > linjer(p.tekst, 19, bb - 38)) ? 9999 : 0) || Math.max(KRYSS * x, ...d.punkter.map((p) => linjer(p.tekst, 19 * x, bb - 38) * 24 * x + 8)), rader_ = Math.ceil(d.punkter.length / kol);
  const z = STR.find((x) => (t.stor || x <= 1.9) && radh(x) * rader_ <= h + 1), s = z ?? 1, hr = radh(s), alt = !!z;
  const vis = t.stor || alt ? d.punkter : d.punkter.slice(0, Math.max(1, Math.floor((h + 1) / hr)) * kol);
  const rader = (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 12 }}>
      {vis.map((p) => {
        const paa = erKrysset(t.a.minne.kryss[p.id], t.bs, p.id, t.a.naa);
        return (
          <Pressable key={p.id} onPress={(e) => { if (!paa) feir(e); t.kryss(p.id); }} accessibilityRole="checkbox" accessibilityState={{ checked: paa }} accessibilityLabel={p.tekst} style={({ pressed }) => [{ width: bb, height: hr, flexDirection: 'row', alignItems: 'center', gap: 10 }, pressed && { opacity: 0.6 }]}>
            <Hake paa={paa}><Ikon navn={paa ? 'checkmark.circle.fill' : 'circle'} str={26 * Math.min(s, 1.4)} farge={paa ? f.svak : f.sterk} /></Hake>
            <Tx svak={paa} style={{ fontSize: 19 * s, lineHeight: 24 * s, flex: 1, fontWeight: '600', textDecorationLine: paa ? 'line-through' : 'none' }}>{p.tekst}</Tx>
          </Pressable>
        );
      })}
    </View>
  );
  if (t.stor && !alt) return <ScrollView showsVerticalScrollIndicator={false}>{rader}</ScrollView>;
  return <View style={{ flex: 1, justifyContent: 'center' }}>{rader}</View>;
}

function Soyler({ d, b, h, t }: { d: Extract<Kloss, { kloss: 'graf' }>; t: Ting } & Boks) {
  const f = useToner(), per = d.per ?? 'dag';
  const antall = Math.min(d.antall ?? (per === 'dag' ? 7 : 6), Math.floor(b / (per === 'uke' ? 34 : 26))), s = soyler(d.teller!, per, antall, t.a), maks = Math.max(1, ...s.map((x) => x.n));
  const flate = h - 18 - 18, bb = b / antall;
  return (
    <View style={{ flex: 1, flexDirection: 'row', alignItems: 'flex-end' }} accessible accessibilityLabel={`${t.bs.tellere.find((x) => x.id === d.teller)?.navn}: ${s.map((x) => `${x.navn} ${tallTekst(x.n)}`).join(', ')}`}>
      {s.map((x, i) => (
        <View key={i} style={{ width: bb, alignItems: 'center' }}>
          <Tx maxFontSizeMultiplier={1} style={{ fontSize: 13, lineHeight: 18, fontWeight: '700' }}>{x.n ? tallTekst(x.n) : ''}</Tx>
          <View style={{ width: Math.min(28, bb - 6), height: Math.max(3, (x.n / maks) * flate), borderRadius: 5, backgroundColor: x.n ? f.sterk : f.bunn, opacity: i === antall - 1 || !x.n ? 1 : 0.72 }} />
          <Tx svak maxFontSizeMultiplier={1} style={{ fontSize: 13, lineHeight: 18, fontWeight: i === antall - 1 ? '800' : '500' }}>{x.navn}</Tx>
        </View>
      ))}
    </View>
  );
}

function Linje({ d, b, h, t }: { d: Extract<Kloss, { kloss: 'graf' }>; t: Ting } & Boks) {
  const f = useToner(), { tilstand, rader } = hentRader(d.kilde!, d.hvor, t.a);
  if (tilstand !== 'klar') return <Mangler tilstand={tilstand} navn={stedsnavn(d.kilde!)} />;
  const k = kurve(rader, d.felt!, d.antall ?? 24), v = k.v, r = k.rader;
  if (v.length < 2) return <Tx svak style={{ fontSize: 17 }}>For få tall til en graf</Tx>;
  const m = t.stor ? 22 : 15, topp = m * 1.4, bunn = h - 22 - topp, spenn = v[k.hoyest] - v[k.lavest] || 1;
  const p = v.map((y, i) => [8 + (i / (v.length - 1)) * (b - 16), topp + (1 - (y - v[k.lavest]) / spenn) * (bunn - topp)]);
  const strek = p.map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`).join(''), tidfelt = Object.entries(KATALOG[d.kilde!].felt).find(([, x]) => x.slag === 'tid')?.[0];
  const kl = (i: number) => (tidfelt && r[i][tidfelt] ? naarTekst(Number(r[i][tidfelt]), t.a.naa).replace(/^I (dag|morgen) (?=\d)/, '') : '');
  // Høyeste over kurven og laveste under, med samme fortegn og enhet som det store tallet
  const merker = v[k.hoyest] === v[k.lavest] ? [k.hoyest] : [k.hoyest, k.lavest];
  return (
    <View style={{ flex: 1 }} accessible accessibilityLabel={`Fra ${tallTekst(v[0])} til ${tallTekst(v[v.length - 1])}, høyest ${tallTekst(v[k.hoyest])}, lavest ${tallTekst(v[k.lavest])}`}>
      <Svg width={b} height={h - 20}><Path d={`${strek}L${b - 6} ${h - 20}L6 ${h - 20}Z`} fill={f.bunn} /><Path d={strek} stroke={f.sterk} strokeWidth={3} fill="none" strokeLinejoin="round" strokeLinecap="round" />{merker.map((i) => <Circle key={i} cx={p[i][0]} cy={p[i][1]} r={5} fill={f.sterk} />)}</Svg>
      {merker.map((i, n) => { const x = celleTekst(d.kilde!, d.felt!, r[i], t.a.naa), w = x.length * m * 0.62 + 4; return <Tx key={i} maxFontSizeMultiplier={1} style={{ position: 'absolute', width: w, textAlign: 'center', top: n ? p[i][1] + 5 : p[i][1] - m * 1.3 - 5, left: Math.min(b - w, Math.max(0, p[i][0] - w / 2)), fontSize: m, lineHeight: m * 1.3, fontWeight: '800' }}>{x}</Tx>; })}
      <View style={{ flexDirection: 'row', justifyContent: 'space-between' }}>{[0, v.length - 1].map((i) => <Tx key={i} svak maxFontSizeMultiplier={1} style={{ fontSize: 14, lineHeight: 20 }}>{kl(i)}</Tx>)}</View>
    </View>
  );
}

function Bildet({ d, t }: { d: Extract<Kloss, { kloss: 'bilde' }>; t: Ting }) {
  const k = t.a.data.bilder as Kilde<Bilde[]> | undefined, b = k?.data ?? [];
  if (!k || !k.data) return <Mangler tilstand={k?.status === 'klar' ? 'henter' : k?.status ?? 'mangler'} navn="Bilder" />;
  const valgt = d.hvilket === 'siste' ? [...b].sort((x, y) => (y.dato ?? '').localeCompare(x.dato ?? ''))[0] : b[Math.floor(dagstart(t.a.naa) / 86400000) % Math.max(1, b.length)];
  if (!valgt) return <Tx svak style={{ fontSize: 17 }}>Ingen bilder ennå</Tx>;
  return <Image source={{ uri: valgt.adresse }} contentFit="cover" contentPosition={valgt.midt ? { left: `${valgt.midt.x * 100}%`, top: `${valgt.midt.y * 100}%` } : 'center'} style={{ flex: 1, borderRadius: 18 }} accessibilityLabel="Bilde" />;
}

function Historikk({ teller, b, h, t }: { teller: string; t: Ting } & Boks) {
  const [dager, settDager] = useState(1);
  const mine = t.a.minne.logg.filter((g) => g.t === teller).reverse(), rh = t.stor ? 56 : RAD;
  const rad = (g: Gang) => (
    <View key={g.id} style={{ height: rh, flexDirection: 'row', alignItems: 'center', gap: 10 }}>
      <Tx style={{ fontSize: t.stor ? 23 : 18, fontWeight: '600', flex: 1 }}>{naarTekst(g.tid, t.a.naa)}{g.n !== 1 ? `  +${tallTekst(g.n)}` : ''}</Tx>
      {g.av && b > 220 ? <Tx svak style={{ fontSize: t.stor ? 20 : 16 }}>{g.av}</Tx> : null}
      {t.stor ? <Rund ikon="minus" navn={`Ta bort ${naarTekst(g.tid, t.a.naa)}`} trykk={() => t.taBort(g.id)} /> : null}
    </View>
  );
  if (!t.stor) return mine.length ? <View>{mine.slice(0, Math.max(1, Math.floor(h / rh))).map(rad)}</View> : null;
  return (
    <View style={{ flex: 1, gap: 6 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 44 }}>
        {t.angrer === 'historikk' ? <Knp tekst="Angre" ikon="arrow.uturn.backward" trykk={t.angre} /> : (
          <>
            <Rund ikon="minus" navn="En dag nærmere" trykk={() => settDager(Math.max(1, dager - 1))} />
            <Tx style={{ fontSize: 20, fontWeight: '600', minWidth: 150, textAlign: 'center' }}>{dager === 1 ? 'I går' : `${dager} dager siden`}</Tx>
            <Rund ikon="plus" navn="En dag før" trykk={() => settDager(Math.min(365, dager + 1))} />
            <Knp tekst="Legg til" trykk={() => { t.leggInn(teller, dager); settDager(1); }} />
          </>
        )}
      </View>
      {mine.length ? <ScrollView showsVerticalScrollIndicator={false}>{mine.slice(0, LOGG_TAK).map(rad)}</ScrollView> : null}
    </View>
  );
}

const st = StyleSheet.create({ mangler: { flex: 1, flexDirection: 'row', alignItems: 'center', gap: 8 } });
