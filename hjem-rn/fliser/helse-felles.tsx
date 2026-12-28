import { type ReactNode, useMemo, useState } from 'react';
import { type LayoutChangeEvent, View } from 'react-native';
import Svg, { Circle, Line, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Kilde, useKilde } from './data';
import type { DagNokkel, Helse, Natt, Vektpunkt } from './helse-regn';
import { dagAv, foer, netter, nb, perUke, perUkeTekst, siste, sovnpoeng, tt, vanlig, vekttrend } from './helse-regn';
import { bryter, Delt, FLATE, form, type Gjor, Ikon, Kn, Knapper, KobleTil, MND, naar, Rad, Ramme, Stor, SVAK, Tx, UKEDAG, useGjor, useSkjerm, valgt } from './nye-felles';
import type { FlisProps } from './typer';

// Felles for helseflisene: hvem som får se dem, hva de viser før Helse er slått på, og grafene.
// Tallene er bare i minnet. Skriv dem aldri til lager.sett, valgene til flisa, logger eller feilmeldinger.

export type Utseende = { farge: string; til: string; ikon: string; tittel: string };
export type Ferdig = { p: FlisProps; h: Helse; na: number; l: Natt[]; g: Gjor };

/** Bare Tor, aldri med Besøk, og låst bare hvis han selv har valgt «Vis alltid». Er den skjult, hentes heller ingen tall. */
export function medHelse(u: Utseende, hva: string, Innhold: (x: Ferdig) => ReactNode) {
  return function Helseflis(p: FlisProps) {
    const s = useSkjerm(), synlig = s.profil === 'Tor' && !s.besok && (s.naer || valgt(p, 'naarLaast', 'skjul') === 'alltid');
    return synlig ? <Aapen p={p} u={u} hva={hva} Innhold={Innhold} /> : <Ramme p={{ ...p, visTittel: false }} farge={u.farge} til={u.til} ikon={u.ikon} tittel=""><Rolig ikon={u.ikon} tekst={u.tittel} p={p} /></Ramme>;
  };
}
function Rolig({ ikon, tekst, p }: { ikon: string; tekst: string; p: FlisProps }) {
  return <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 8 }}><Ikon navn={ikon} str={p.h === 1 ? 44 : 64} farge="rgba(255,255,255,.55)" /><Tx str={22} vekt="700" svak>{tekst}</Tx></View>;
}
function Aapen({ p, u, hva, Innhold }: { p: FlisProps; u: Utseende; hva: string; Innhold: (x: Ferdig) => ReactNode }) {
  const k = useKilde('helse') as Kilde<Helse>, na = useNa(600000), g = useGjor(), h = k.data, l = useMemo(() => netter(h?.sovn), [h?.sovn]);
  return (
    <Ramme p={p} farge={u.farge} til={u.til} ikon={u.ikon} tittel={u.tittel} g={g}>
      {k.status === 'laast' ? <KobleTil p={p} ikon="lock.fill" hva="Lås opp iPaden" hvordan="Apple Helse kan bare leses når iPaden er låst opp." />
        : h?.tilstand === 'finnesIkke' ? <KobleTil p={p} ikon={u.ikon} hva={hva} hvordan="Apple Helse finnes ikke på denne skjermen." />
        : h?.tilstand === 'av' ? <SlaaPaa p={p} u={u} hva={hva} g={g} />
        : !h ? <KobleTil p={p} ikon={u.ikon} hva={hva} hvordan={k.status === 'henter' ? 'Henter fra Apple Helse' : k.status === 'feil' ? 'Fikk ikke lest Apple Helse. Prøver igjen av seg selv.' : 'Tallene kommer fra Apple Helse på iPaden.'} />
        : <Innhold p={p} h={h} na={na} l={l} g={g} />}
    </Ramme>
  );
}
function SlaaPaa({ p, u, hva, g }: { p: FlisProps; u: Utseende; hva: string; g: Gjor }) {
  const knapp = <Kn ikon="heart.text.square.fill" sterk tekst="Slå på Helse" trykk={() => { g.kjor('Helse er slått på', 'helse.slaaPaa'); }} />, liten = p.h === 1;
  return (
    <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: liten ? 8 : 14 }}>
      {liten ? null : <View style={{ width: 88, height: 88, borderRadius: 44, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={u.ikon} str={44} /></View>}
      <Tx str={liten ? 17 : p.stor ? 28 : 21} vekt="700" midt>{hva}</Tx>
      {knapp}
      {liten ? null : <View style={{ maxWidth: 440 }}><Tx str={16} svak midt>Tallene leses på denne iPaden og blir her.</Tx></View>}
    </View>
  );
}

/** Ingen tall: et nei, tomt og ikke synkronisert ser likt ut for appen, så flisa sier det rolig og viser veien. */
export function Ingen({ p, ikon, hva }: { p: FlisProps; ikon: string; hva: string }) {
  const steg: [string, string][] = [['icloud.fill', 'Innstillinger på iPaden, navnet ditt, iCloud, Se alle, Helse. Slå på synkroniseringen.'], ['heart.text.square.fill', 'Helse-appen på iPaden, profilbildet ditt, Apper, Hjemme. Se at målingen er slått på.'], ['applewatch', 'Bruk samme Apple-konto på iPaden, telefonen og klokka.']];
  if (!p.stor) return <KobleTil p={p} ikon={ikon} hva={hva} hvordan={p.h === 1 && p.b === 1 ? 'Slå på Helse i iCloud på iPaden.' : 'Slå på Helse i iCloud på iPaden. Gjør flisa stor for å se hvordan.'} />;
  return (
    <View style={{ flex: 1, justifyContent: 'center', alignItems: 'center', gap: 26 }}>
      <Ikon navn={ikon} str={84} /><Tx str={36} vekt="800" midt>{hva}</Tx>
      <View style={{ gap: 14, width: '100%', maxWidth: 820 }}>{steg.map(([i, t]) => <Rad key={i} stil={{ gap: 18, backgroundColor: FLATE, borderRadius: 22, padding: 18 }}><Ikon navn={i} str={34} /><Tx str={21} style={{ flex: 1 }}>{t}</Tx></Rad>)}</View>
      <Tx str={18} svak midt>Det kan ta litt tid før tallene er her første gang.</Tx>
    </View>
  );
}

// ---------- Samme tall overalt ----------
export type Maling = { id: string; navn: string; ikon: string; farge: string; verdi: string; naar: string; under: string; serie: (number | undefined)[]; slag: 'soyle' | 'linje'; bygger: string; band?: { fra: number; til: number } };
export const MALINGER: { v: string; navn: string; ikon: string; farge: string }[] = [
  { v: 'skritt', navn: 'Skritt', ikon: 'figure.walk', farge: '#8FE3B0' }, { v: 'sovn', navn: 'Søvnpoeng', ikon: 'bed.double.fill', farge: '#C3CEFF' }, { v: 'hvilepuls', navn: 'Hvilepuls', ikon: 'heart.fill', farge: '#F3C4EC' },
  { v: 'vekt', navn: 'Vekt', ikon: 'scalemass.fill', farge: '#FFDC9A' }, { v: 'hrv', navn: 'Pulsvariasjon', ikon: 'waveform.path.ecg', farge: '#F3C4EC' }, { v: 'sovntid', navn: 'Søvntid', ikon: 'moon.zzz.fill', farge: '#C3CEFF' },
  { v: 'trening', navn: 'Trening', ikon: 'figure.run', farge: '#8FE3B0' }, { v: 'distanse', navn: 'Gått og løpt', ikon: 'map.fill', farge: '#8FE3B0' }, { v: 'kondisjon', navn: 'Kondisjon', ikon: 'lungs.fill', farge: '#A9E5F2' },
];
const DES: Partial<Record<DagNokkel, [string, number, number]>> = { hvilepuls: ['slag/min', 0, 2], hrv: ['ms', 0, 5], trening: ['min', 0, 0], distanse: ['km', 1, 0], kondisjon: ['', 1, 1] };
const dagene = (na: number, n: number) => Array.from({ length: n }, (_, i) => { const d = new Date(na); d.setDate(d.getDate() - (n - 1 - i)); return dagAv(d.getTime()); });
export const nattNaar = (n: Natt, na: number) => { const start = new Date(n.fra).getHours(); return n.dato !== dagAv(na) ? Stor(naar(n.dato, na)) : start >= 18 || start < 5 ? 'I natt' : 'I dag'; };

/** Én måling klar til å vises. Alle flisene bruker denne, så tallet er likt overalt. */
export function maling(id: string, h: Helse, l: Natt[], na: number, vakter: boolean): Maling | undefined {
  const m = MALINGER.find((x) => x.v === id), i = dagAv(na); if (!m) return undefined;
  const grunn = { id, navn: m.navn, ikon: m.ikon, farge: m.farge }, dager = dagene(na, 14), rad = (r?: Record<string, number>) => dager.map((d) => r?.[d]);
  if (id === 'sovn' || id === 'sovntid') {
    const n = l[l.length - 1]; if (!n || na - n.til > 4 * 86400000) return undefined;
    const alle = new Map(l.map((x) => [x.dato, x] as const)), po = (x: Natt) => sovnpoeng(l, x, vakter, h.dag.applePoeng)?.sum, v = po(n);
    if (id === 'sovntid') return { ...grunn, verdi: tt(n.sover), naar: nattNaar(n, na), under: nattNaar(n, na), serie: dager.map((d) => alle.get(d)?.sover), slag: 'soyle', bygger: 'Tiden klokka mener at du sov.' };
    return { ...grunn, verdi: v === undefined ? tt(n.sover) : String(v), navn: v === undefined ? 'Søvntid' : m.navn, naar: nattNaar(n, na), under: v === undefined ? nattNaar(n, na) : `${tt(n.sover)} søvn`, serie: dager.map((d) => { const x = alle.get(d); return x && (v === undefined ? x.sover : po(x)); }), slag: 'soyle', bygger: v === undefined ? 'Poenget kommer når klokka har målt noen netter til.' : h.dag.applePoeng?.[n.dato] !== undefined ? 'Fra Apple Helse.' : 'Regnet ut her. Kan avvike litt fra tallet i Helse.' };
  }
  if (id === 'vekt') {
    const v = vekttrend(h.vekt), s = v[v.length - 1]; if (!s) return undefined;
    const p14 = dager.map((d) => v.find((x) => dagAv(x.t) === d)?.trend);
    return { ...grunn, navn: 'Vekttrend', verdi: `${nb(s.trend, 1)}\u00a0kg`, naar: 'Trend', under: `Sist målt ${nb(s.ekte, 1)} kg`, serie: p14.filter((x) => x !== undefined).length > 1 ? p14 : v.slice(-14).map((x) => x.trend), slag: 'linje', bygger: `Utjevnet trend. ${perUkeTekst(perUke(v)) || 'Endringen kommer etter to uker med målinger'}.` };
  }
  if (id === 'skritt') {
    const x = siste(h.dag.skritt, na, 3); if (!x) return undefined;
    return { ...grunn, verdi: nb(x.v), naar: Stor(naar(x.dato, na)), under: Stor(naar(x.dato, na)), serie: rad(h.dag.skritt), slag: 'soyle', bygger: 'Telefonen og klokka til sammen. Apple teller ikke samme skritt to ganger.' };
  }
  const k = id as DagNokkel, [enhet, des, minst] = DES[k] ?? ['', 0, 0], x = siste(h.dag[k], na, k === 'kondisjon' ? 120 : 3); if (!x) return undefined;
  const u = minst ? vanlig(foer(h.dag[k], x.dato, k === 'kondisjon' ? 180 : 28), minst) : undefined, dagen = x.dato === i ? 'I dag' : Stor(naar(x.dato, na));
  const serie = k === 'kondisjon' ? Object.keys(h.dag[k] ?? {}).sort().slice(-14).map((d) => h.dag[k]![d]) : rad(h.dag[k]);
  return { ...grunn, verdi: `${nb(x.v, des)}${enhet ? '\u00a0' + enhet : ''}`, naar: dagen, under: u ? `Vanlig: ${nb(u.fra, des)}–${nb(u.til, des)}` : dagen, serie, slag: minst ? 'linje' : 'soyle', band: u,
    bygger: { hvilepuls: 'Pulsen når du er i ro, regnet ut av klokka.', hrv: 'Variasjonen mellom hjerteslagene (SDNN). Snitt for dagen.', trening: 'Minutter klokka regner som trening.', distanse: 'Gått og løpt.', kondisjon: 'Klokkas anslag på oksygenopptaket, fra turer og løp ute.' }[k as string] ?? '' };
}

// ---------- Grafer ----------
export function Maal({ children, stil }: { children: (b: number, h: number) => ReactNode; stil?: object }) {
  const [m, sett] = useState({ b: 0, h: 0 });
  return <View style={[{ flex: 1, minHeight: 0, minWidth: 0 }, stil]} onLayout={(e: LayoutChangeEvent) => sett({ b: Math.floor(e.nativeEvent.layout.width), h: Math.floor(e.nativeEvent.layout.height) })}><View style={{ position: 'absolute', left: 0, top: 0 }}>{m.b > 20 && m.h > 14 ? children(m.b, m.h) : null}</View></View>;
}
export const kortDag = (iso: string) => { const [a, m, d] = iso.split('-').map(Number); return UKEDAG[new Date(a, m - 1, d, 12).getDay()].slice(0, 2); };
const dagtall = (iso: string) => `${Number(iso.slice(8))}.`;

/** Søyler dag for dag. Dagen i dag er lysest. `maal` er en stiplet linje, aldri en dom. */
export function Soyler({ dager, verdier, farge, maal, tekst, stor }: { dager: string[]; verdier: (number | undefined)[]; farge: string; maal?: number; tekst?: (v: number) => string; stor?: boolean }) {
  return (
    <Maal>{(b, h) => {
      const n = dager.length, bunn = h > 50 ? (stor ? 26 : 20) : 0, plass = b / n, over = tekst && plass > (stor ? 46 : 44) && h > 110 ? (stor ? 26 : 22) : 0, topp = Math.max(maal ?? 0, ...verdier.map((v) => v ?? 0), 1), hh = h - bunn - over - 2, bb = Math.min(plass - 4, stor ? 58 : 30), y = (v: number) => over + hh - (v / topp) * hh, hver = Math.ceil((stor ? 26 : 22) / plass);
      return (
        <View style={{ width: b, height: h }}>
          <Svg width={b} height={h} style={{ position: 'absolute' }}>
            {verdier.map((v, i) => { const x = i * plass + (plass - bb) / 2; return v ? <Rect key={i} x={x} y={Math.min(y(v), over + hh - 4)} width={bb} height={Math.max(4, hh + over - y(v))} rx={Math.min(8, bb / 3)} fill={farge} opacity={i === n - 1 ? 1 : 0.55} /> : <Rect key={i} x={x} y={over + hh - 3} width={bb} height={3} rx={1.5} fill="#fff" opacity={0.22} />; })}
            {maal ? <Line x1={0} x2={b} y1={y(maal)} y2={y(maal)} stroke="#fff" strokeOpacity={0.6} strokeWidth={2} strokeDasharray="5 6" /> : null}
          </Svg>
          {verdier.map((v, i) => over && v ? <View key={i} style={{ position: 'absolute', left: i * plass - 6, width: plass + 12, top: (maal && Math.abs(y(v) - 11 - y(maal)) < 13 ? Math.min(y(v), y(maal)) : y(v)) - (stor ? 24 : 20) }}><Tx str={stor ? 17 : 14} vekt="700" midt>{tekst!(v)}</Tx></View> : null)}
          {bunn ? dager.map((d, i) => (n - 1 - i) % hver ? null : <View key={d} style={{ position: 'absolute', left: i * plass - 8, width: plass + 16, bottom: 0 }}><Tx str={stor ? 16 : 14} svak midt>{n > 8 ? dagtall(d) : kortDag(d)}</Tx></View>) : null}
        </View>
      );
    }}</Maal>
  );
}

export type Linjepunkt = { t: number; v: number; ekte?: number };
const mnd = (t: number) => { const d = new Date(t); return `${d.getDate()}. ${MND[d.getMonth()].slice(0, 3)}`; };
/** Linje over tid, med eget vanlig nivå som et lyst bånd. Er det lenge mellom to målinger, er linja prikkete der. */
export function Linje({ punkter, farge, band, maal, stor, linje = true, ekte, des = 0, prikker, myk }: { punkter: Linjepunkt[]; farge: string; band?: { fra: number; til: number }; maal?: number; stor?: boolean; linje?: boolean; ekte?: boolean; des?: number; prikker?: boolean; myk?: boolean }) {
  return (
    <Maal>{(b, h) => {
      if (!punkter.length) return null;
      const merker = stor && h > 140, v = merker ? 58 : 0, bunn = merker ? 30 : 0, alle = [...punkter.flatMap((x) => [...(linje ? [x.v] : []), ...(ekte && x.ekte !== undefined ? [x.ekte] : [])]), ...(band ? [band.fra, band.til] : []), ...(maal ? [maal] : [])];
      // Minst litt høyde, så små endringer ikke ser dramatiske ut
      let lo = Math.min(...alle), hi = Math.max(...alle); const minst = (des ? 1.6 : 9) * (h > 220 && !stor ? 0.7 : 1); if (hi - lo < minst) { const m = (hi + lo) / 2; lo = m - minst / 2; hi = m + minst / 2; } const luft = (hi - lo) * 0.08; lo -= luft; hi += luft;
      const t0 = punkter[0].t, t1 = punkter[punkter.length - 1].t, x = (t: number) => v + 12 + (t1 > t0 ? (t - t0) / (t1 - t0) : 0.5) * (b - v - 24), y = (k: number) => 10 + (1 - (k - lo) / (hi - lo)) * (h - bunn - 20);
      const streker: { d: string; hull: boolean }[] = []; for (let i = 1; i < punkter.length; i++) { const a = punkter[i - 1], c = punkter[i], hull = c.t - a.t > 12 * 86400000, s = streker[streker.length - 1], mx = ((x(a.t) + x(c.t)) / 2).toFixed(1), til = !myk ? ` L${x(c.t).toFixed(1)} ${y(c.v).toFixed(1)}` : ` C${mx} ${y(a.v).toFixed(1)} ${mx} ${y(c.v).toFixed(1)} ${x(c.t).toFixed(1)} ${y(c.v).toFixed(1)}`; if (s && s.hull === hull && !hull) s.d += til; else streker.push({ d: `M${x(a.t).toFixed(1)} ${y(a.v).toFixed(1)}${til}`, hull }); }
      const sis = punkter[punkter.length - 1], str = stor ? 5 : 3.5, r = Math.min(stor ? 5 : 3.5, Math.max(1.6, (b / punkter.length) * 0.3)), steg = [0.5, 1, 2, 5, 10, 20, 50].find((s) => (hi - lo) / s <= 5) ?? 100, y0 = Math.ceil(lo / steg) * steg;
      const gitter = merker ? Array.from({ length: 7 }, (_, i) => y0 + i * steg).filter((k) => k <= hi) : [], datoer = merker && t1 > t0 ? [0, 1 / 3, 2 / 3, 1].map((a) => t0 + a * (t1 - t0)) : [];
      return (
        <View style={{ width: b, height: h }}>
          <Svg width={b} height={h} style={{ position: 'absolute' }}>
            {gitter.map((k) => <Line key={k} x1={v} x2={b} y1={y(k)} y2={y(k)} stroke="#fff" strokeOpacity={0.14} strokeWidth={1} />)}
            {band ? <Rect x={v} y={y(band.til)} width={b - v} height={Math.max(4, y(band.fra) - y(band.til))} rx={8} fill="#fff" opacity={0.15} /> : null}
            {maal ? <Line x1={v} x2={b} y1={y(maal)} y2={y(maal)} stroke="#fff" strokeOpacity={0.75} strokeWidth={2} strokeDasharray="4 7" /> : null}
            {ekte ? <Path d={punkter.filter((q) => q.ekte !== undefined).map((q, i) => `${i ? 'L' : 'M'}${x(q.t).toFixed(1)} ${y(q.ekte!).toFixed(1)}`).join(' ')} stroke="#fff" strokeOpacity={linje ? 0.3 : 0.75} strokeWidth={linje ? 1.5 : 2.5} fill="none" strokeLinejoin="round" /> : null}
            {ekte ? punkter.map((q) => q.ekte === undefined ? null : <Circle key={q.t} cx={x(q.t)} cy={y(q.ekte)} r={r} fill="#fff" opacity={linje ? 0.6 : 1} />) : null}
            {linje ? streker.map((s, i) => <Path key={i} d={s.d} stroke={farge} strokeWidth={str} fill="none" strokeLinecap="round" strokeLinejoin="round" strokeDasharray={s.hull ? '1 11' : undefined} />) : null}
            {linje && prikker ? punkter.map((q) => <Circle key={q.t} cx={x(q.t)} cy={y(q.v)} r={r} fill={farge} />) : null}
            {linje ? <Circle cx={x(sis.t)} cy={y(sis.v)} r={stor ? 9 : 6} fill={farge} stroke="#fff" strokeWidth={2} /> : null}
          </Svg>
          {gitter.map((k) => <View key={k} style={{ position: 'absolute', left: 0, width: v - 8, top: y(k) - 10 }}><Tx str={16} svak style={{ textAlign: 'right' }}>{nb(k, steg < 1 ? 1 : 0)}</Tx></View>)}
          {datoer.map((t, i) => <View key={i} style={{ position: 'absolute', bottom: 0, width: 80, left: Math.max(v, Math.min(b - 80, x(t) - 40)) }}><Tx str={16} svak style={{ textAlign: i === 0 ? 'left' : i === 3 ? 'right' : 'center' }}>{mnd(t)}</Tx></View>)}
        </View>
      );
    }}</Maal>
  );
}
/** Liten graf uten merker, til samleflisa */
export function Mini({ m }: { m: Maling }) {
  const n = m.serie.length, d = dagene(Date.now(), n);
  return m.slag === 'soyle' ? <Maal>{(b, h) => { const topp = Math.max(...m.serie.map((v) => v ?? 0), 1), pl = b / n; return <Svg width={b} height={h}>{m.serie.map((v, i) => <Rect key={i} x={i * pl + 1.5} width={Math.max(2, pl - 3)} y={h - Math.max(3, ((v ?? 0) / topp) * h)} height={Math.max(3, ((v ?? 0) / topp) * h)} rx={3} fill={v ? m.farge : '#fff'} opacity={v ? (i === n - 1 ? 1 : 0.55) : 0.2} />)}</Svg>; }}</Maal>
    : <Linje punkter={m.serie.flatMap((v, i) => (v === undefined ? [] : [{ t: new Date(d[i] + 'T12:00').getTime(), v }]))} farge={m.farge} band={m.band} myk={m.id === 'vekt'} des={m.id === 'vekt' || m.id === 'kondisjon' ? 1 : 0} />;
}
export const vektpunkter = (l: Vektpunkt[], dager: number) => { const s = l[l.length - 1]; return !s ? [] : l.filter((x) => x.t >= Date.now() - dager * 86400000).map((x) => ({ t: x.t, v: x.trend, ekte: x.ekte })); };

// ---------- Oppsettet i de små størrelsene ----------
/** `merke`: tegningen først. `graf`: tallet og grafen. Samme tall i alle størrelser. */
export function Oppsett({ p, look, bilde, over, stort, under, mer, graf }: { p: FlisProps; look: 'merke' | 'graf'; bilde: (str: number) => ReactNode; over?: string; stort: string; under?: string; mer?: string; graf?: ReactNode }) {
  const f = form(p), str = (plass: number, maks: number) => Math.max(20, Math.min(maks, Math.floor(plass / (stort.length * 0.56)))), inn = p.bredde - 28;
  const tekst = (plass: number, maks: number, midt: boolean, liten?: boolean) => (
    <View style={{ gap: 1, alignItems: midt ? 'center' : 'flex-start' }}>
      {over ? <Tx str={liten ? 15 : 17} vekt="700" svak midt={midt}>{over}</Tx> : null}
      <Tx str={str(plass, maks)} vekt="800" midt={midt}>{stort}</Tx>
      {under ? <Tx str={liten ? 15 : 17} midt={midt}>{under}</Tx> : null}
      {mer && !liten ? <Tx str={16} svak midt={midt}>{mer}</Tx> : null}
    </View>
  );
  if (f === 'liten') return look === 'merke' ? <Rad stil={{ flex: 1, gap: 14 }}>{bilde(96)}<View style={{ flex: 1 }}>{tekst(inn - 112, 40, false, true)}</View></Rad>
    : <Rad stil={{ flex: 1, gap: 14, alignItems: 'stretch' }}><View style={{ justifyContent: 'center', width: graf ? 158 : inn }}>{tekst(158, 38, false, true)}</View>{graf}</Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}>{look === 'merke' ? <View style={{ justifyContent: 'center' }}>{bilde(108)}</View> : null}<View style={{ justifyContent: 'center', width: look === 'merke' ? 200 : 240 }}>{tekst(look === 'merke' ? 200 : 240, 50, false, true)}</View>{graf}</Rad>;
  if (f === 'midt') return look === 'merke' ? <Delt del={0.8} venstre={<View style={{ alignItems: 'center' }}>{bilde(Math.min(250, p.hoyde - 70))}</View>} hoyre={<View style={{ flex: 1, gap: 12 }}>{tekst(330, 66, false)}{graf}</View>} /> : <View style={{ flex: 1, gap: 12 }}>{tekst(560, 72, false)}{graf}</View>;
  return look === 'merke' ? <View style={{ flex: 1, gap: 10, justifyContent: 'center' }}><View style={{ alignItems: 'center' }}>{bilde(p.h > 2 ? 200 : 158)}</View>{tekst(inn, 48, true, p.h < 3)}{p.h > 2 ? graf : null}</View>
    : <View style={{ flex: 1, gap: 10 }}>{tekst(inn, 54, false)}{graf}</View>;
}
export const look = (p: FlisProps, std: 'merke' | 'graf') => (valgt(p, 'utseende', std) === 'graf' ? 'graf' : 'merke') as 'merke' | 'graf';
export const vakter = (p: FlisProps) => bryter(p, 'vakter', false);
/** Velg mellom få ting i den store flisa */
export function Valgene<V extends string>({ mulige, naa, velg }: { mulige: [V, string][]; naa: V; velg: (v: V) => void }) { return <Knapper>{mulige.map(([v, n]) => <Kn key={v} tekst={n} paa={v === naa} trykk={() => velg(v)} />)}</Knapper>; }
/** Hva tallet bygger på, nederst i den store flisa */
export const Bygger = ({ tekst }: { tekst: string }) => <Rad stil={{ gap: 10 }}><Ikon navn="info.circle.fill" str={20} farge={SVAK} /><Tx str={17} svak style={{ flex: 1 }}>{tekst}</Tx></Rad>;
export function Tallkort({ navn, verdi, under, farge }: { navn: string; verdi: string; under?: string; farge?: string }) {
  return <View style={{ flex: 1, minWidth: 0, backgroundColor: FLATE, borderRadius: 20, padding: 14, gap: 2 }}><Rad>{farge ? <View style={{ width: 12, height: 12, borderRadius: 6, backgroundColor: farge }} /> : null}<Tx str={16} vekt="700" svak style={{ flexShrink: 1 }}>{navn}</Tx></Rad><Tx str={25} vekt="800">{verdi}</Tx>{under ? <Tx str={16}>{under}</Tx> : null}</View>;
}
