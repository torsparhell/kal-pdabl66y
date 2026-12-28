import { useState } from 'react';
import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { Bygger, type Ferdig, Ingen, Linje, look, maling, medHelse, Oppsett, Valgene } from './helse-felles';
import { foer, MOT, mot, nb, siste, sisteDager, snitt, vanlig } from './helse-regn';
import { FLATE, Kolonne, Kolonner, Rad, Symbolet, Tx, utseende } from './nye-felles';
import type { FlisType } from './typer';

const U = { farge: '#5A2A6E', til: '#80418F', ikon: 'heart.fill', tittel: 'Hvilepuls' }, F = '#F3C4EC';
const kl = (iso: string) => new Date(iso + 'T12:00:00').getTime();

/** Hvor dagens tall ligger på din egen skala: buen er det du pleier å variere mellom, prikken er i dag. */
function Skala({ v, u, str }: { v: number; u?: { fra: number; til: number; midt: number }; str: number }) {
  const r = str * 0.42, c = str / 2, a = (x: number) => Math.PI * (1 + Math.max(0, Math.min(1, 0.5 + (u ? (x - u.midt) / ((u.til - u.midt) * 5) : 0)))), pk = (x: number) => [c + r * Math.cos(a(x)), str * 0.56 + r * Math.sin(a(x))], bue = (f: number, t: number) => { const [x1, y1] = pk(f), [x2, y2] = pk(t); return `M${x1} ${y1} A${r} ${r} 0 0 1 ${x2} ${y2}`; }, b = u ? (u.til - u.midt) * 2.5 : 1, [px, py] = pk(v);
  return <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>{u ? <Svg width={str} height={str} style={{ position: 'absolute' }}><Path d={bue(u.midt - b, u.midt + b)} stroke="#fff" strokeOpacity={0.22} strokeWidth={str * 0.09} strokeLinecap="round" fill="none" /><Path d={bue(u.fra, u.til)} stroke={F} strokeOpacity={0.65} strokeWidth={str * 0.09} strokeLinecap="round" fill="none" /><Path d={`M${px} ${py} l0.01 0`} stroke="#fff" strokeWidth={str * 0.17} strokeLinecap="round" /></Svg> : null}<View style={{ marginTop: str * 0.12 }}><Symbolet navn="heart.fill" str={str * (u ? 0.34 : 0.5)} farge={F} /></View></View>;
}

function Innhold({ p, h, na, l }: Ferdig) {
  const m = maling('hvilepuls', h, l, na, false), x = siste(h.dag.hvilepuls, na), [n, sett] = useState<'30' | '90'>('30');
  if (!m || !x) return <Ingen p={p} ikon={U.ikon} hva="Ingen hvilepuls å vise ennå" />;
  const u = vanlig(foer(h.dag.hvilepuls, x.dato), 2), s = mot(x.v, u), linja = (nokkel: 'hvilepuls' | 'hrv', dager: number) => sisteDager(na, dager).flatMap((d) => { const v = h.dag[nokkel]?.[d]; return v === undefined ? [] : [{ t: kl(d), v }]; });
  const hv = siste(h.dag.hrv, na), hu = hv && vanlig(foer(h.dag.hrv, hv.dato), 5), hs = hv && mot(hv.v, hu), sier = s === undefined ? 'Ditt vanlige nivå kommer etter en uke' : MOT[s];
  if (!p.stor) return <Oppsett p={p} look={look(p, 'graf')} bilde={(b) => <Skala v={x.v} u={u} str={b} />} over={m.naar === 'I dag' ? undefined : m.naar} stort={m.verdi} under={s === undefined ? 'Vanlig nivå kommer snart' : MOT[s]} mer={hv ? `Pulsvariasjon ${nb(hv.v)} ms` : undefined} graf={<Linje punkter={linja('hvilepuls', 30)} farge={F} band={u} />} />;
  const felt = (navn: string, verdi: string, under: string, nokkel: 'hvilepuls' | 'hrv', band: typeof u, hva: string) => { const pk = linja(nokkel, Number(n)); return (
    <Rad stil={{ flex: 1, gap: 24, alignItems: 'stretch', backgroundColor: FLATE, borderRadius: 24, padding: 18 }}>
      <View style={{ width: 270, justifyContent: 'center', gap: 4 }}><Tx str={19} vekt="700" svak>{navn}</Tx><Tx str={46} vekt="800">{verdi}</Tx><Tx str={19} vekt="600">{under}</Tx>{band ? <Tx str={17} svak>{`Vanlig for deg: ${nb(band.fra)}–${nb(band.til)}`}</Tx> : null}<Tx str={17} svak>{pk.length ? `Snitt i perioden: ${nb(snitt(pk.map((q) => q.v)))}` : ''}</Tx><Tx str={15} svak style={{ marginTop: 4 }}>{hva}</Tx></View>
      <Linje key={n} punkter={pk} farge={F} band={band} stor />
    </Rad>); };
  return (
    <Kolonner><Kolonne fast>
      <Valgene mulige={[['30', '30 dager'], ['90', '90 dager']]} naa={n} velg={sett} />
      {felt(`Hvilepuls${m.naar === 'I dag' ? '' : `, ${m.naar.toLowerCase()}`}`, m.verdi, sier, 'hvilepuls', u, m.bygger)}
      {hv ? felt('Pulsvariasjon', `${nb(hv.v)} ms`, hs === undefined ? 'Ditt vanlige nivå kommer etter en uke' : MOT[hs], 'hrv', hu, 'Hvor mye tiden mellom hjerteslagene varierer (SDNN). Svinger mye fra dag til dag.') : null}
      <Bygger tekst="Det lyse båndet er ditt eget vanlige nivå, regnet av de siste fire ukene. Tallene er til egen nytte og sier ikke noe om sykdom." />
    </Kolonne></Kolonner>
  );
}
export const hvilepuls: FlisType = {
  type: 'helse-hvilepuls', navn: 'Hvilepuls', ikon: U.ikon, farge: U.farge, under: 'Hvilepuls og pulsvariasjon mot det vanlige for deg', kategori: 'Hjemme', b: 1, h: 1, populær: 74, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['graf', 'Tall og kurve'], ['merke', 'Din egen skala'])], Flis: medHelse(U, 'Hvilepulsen din', Innhold),
};
