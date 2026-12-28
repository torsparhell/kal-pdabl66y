import { useState } from 'react';
import { Pressable, View } from 'react-native';
import Svg, { Circle, Line, Path, Rect } from 'react-native-svg';
import { useKilde } from './data';
import { dato, Fast, isoDag, Kn, KobleTil, Midt, statusTekst, Symbolet, Tx } from './nye-felles';
import type { Loft, LoftGang } from './loft-regn';
import type { FlisProps } from './typer';

// Felles for Løft-flisene: kilden, kurven og kroppen. Tallene kommer ferdig regnet fra loft-regn.ts.
export const LOFT = { farge: '#123F3B', til: '#1F6A5A', kurve: '#7DE3C3', rekord: '#FFB27A', svak: 'rgba(255,255,255,.22)' };
export const useLoft = () => { const k = useKilde('loft'); return { k, l: k.data as Loft | undefined }; };
export const kg = (n: number) => (Math.round(n * 10) / 10).toString().replace('.', ',');
export const tusen = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0');
export const endringTekst = (n: number | null) => (n === null ? '' : n > 0 ? `${n} kg opp siste måned` : n < 0 ? `${-n} kg ned siste måned` : 'Likt som måneden før');

/** Før kilden finnes, og før den første økta er logget */
export function LoftTom({ p, ikon, hva, aapne }: { p: FlisProps; ikon: string; hva: string; aapne: () => void }) {
  const { k, l } = useLoft();
  if (!l) return <KobleTil p={p} ikon={ikon} hva={hva} hvordan={statusTekst(k, 'Tallene kommer fra Løft.')} />;
  if (p.h === 1 && !p.stor) return <KobleTil p={p} ikon={ikon} hva={hva} hvordan="Kommer etter den første økta i Løft." />;
  return <Midt bilde={<Symbolet navn={ikon} str={p.stor ? 150 : 92} farge={LOFT.kurve} />} hode={hva} under="Kommer etter den første økta i Løft."><Kn ikon="arrow.up.forward.app.fill" tekst="Åpne Løft" trykk={aapne} /></Midt>;
}

/** Kurven over tid. Rekorder er oransje og større. Trykk på kurven i stor visning viser gangen nærmest fingeren. */
export function Kurve({ ganger, verdi, b, h, stor }: { ganger: LoftGang[]; verdi: (g: LoftGang) => number; b: number; h: number; stor?: boolean }) {
  const [valgt, velg] = useState<number | null>(null);
  if (b < 20 || h < 16 || !ganger.length) return null;
  const v = ganger.map(verdi), lav = Math.min(...v), hoy = Math.max(...v), spenn = Math.max(1, hoy - lav), venstre = stor ? 46 : 6, bunn = stor ? 26 : 6, topp = stor ? 34 : 8, fra = ganger[0].dato, tid = Math.max(1, ganger[ganger.length - 1].dato - fra);
  const x = (g: LoftGang) => (ganger.length === 1 ? b / 2 : venstre + 6 + ((g.dato - fra) / tid) * (b - venstre - 18)), y = (n: number) => topp + (1 - (n - lav) / spenn) * (h - topp - bunn - 6), base = h - bunn;
  const sisteRekord = ganger.map((o) => o.rekord).lastIndexOf(true);
  const linje = ganger.map((g, i) => `${i ? 'L' : 'M'}${x(g).toFixed(1)} ${y(v[i]).toFixed(1)}`).join(''), i = valgt !== null && valgt < ganger.length ? valgt : null, g = i === null ? null : ganger[i];
  return (
    <Fast>
      <Pressable disabled={!stor} onPress={(e) => { const px = e.nativeEvent.locationX; velg(ganger.reduce((n, o, m) => (Math.abs(x(o) - px) < Math.abs(x(ganger[n]) - px) ? m : n), 0)); }} accessibilityLabel={`Kurve fra ${kg(v[0])} til ${kg(v[v.length - 1])} kilo, best ${kg(hoy)}`} style={{ width: b, height: h }}>
        <View pointerEvents="none" style={{ width: b, height: h }}>
          <Svg width={b} height={h} style={{ position: 'absolute' }}>
            {stor ? [hoy, lav].map((n) => <Line key={n} x1={venstre} x2={b} y1={y(n)} y2={y(n)} stroke="rgba(255,255,255,.18)" strokeWidth={1} />) : null}
            {ganger.length > 1 ? <><Path d={`${linje}L${x(ganger[ganger.length - 1])} ${base}L${x(ganger[0])} ${base}Z`} fill={LOFT.kurve} opacity={0.16} /><Path d={linje} stroke={LOFT.kurve} strokeWidth={stor ? 3 : 2.5} fill="none" strokeLinejoin="round" strokeLinecap="round" /></> : null}
            {g ? <Line x1={x(g)} x2={x(g)} y1={topp} y2={base} stroke="#fff" strokeOpacity={0.5} strokeWidth={1.5} /> : null}
            {ganger.map((o, n) => ((stor ? o.rekord : n === sisteRekord) || n === ganger.length - 1 || (stor && ganger.length < 30) ? <Circle key={n} cx={x(o)} cy={y(v[n])} r={o.rekord ? (stor ? 7 : 5) : stor ? 4 : 4.5} fill={o.rekord && (stor || n === sisteRekord) ? LOFT.rekord : LOFT.kurve} stroke={LOFT.farge} strokeWidth={2} /> : null))}
          </Svg>
          {stor ? <>{(hoy - lav < 1 ? [hoy] : [hoy, lav]).map((n) => <View key={n} style={{ position: 'absolute', left: 0, width: venstre - 6, top: y(n) - 9 }}><Tx str={14} svak style={{ textAlign: 'right' }}>{Math.round(n)}</Tx></View>)}
            <View style={{ position: 'absolute', left: venstre, bottom: 0 }}><Tx str={14} svak>{dato(isoDag(fra))}</Tx></View>{ganger.length > 1 ? <View style={{ position: 'absolute', right: 0, bottom: 0 }}><Tx str={14} svak>{dato(isoDag(ganger[ganger.length - 1].dato))}</Tx></View> : null}</> : null}
          {g ? <View style={{ position: 'absolute', top: 0, left: Math.max(0, Math.min(b - 230, x(g) - 115)), width: 230, alignItems: 'center' }}><View style={{ backgroundColor: '#fff', borderRadius: 12, paddingHorizontal: 10, paddingVertical: 4 }}><Tx str={15} vekt="700" style={{ color: '#1C1C1E' }}>{`${dato(isoDag(g.dato))}: ${kg(g.kg)} kg × ${g.reps}${g.rekord ? ', rekord' : ''}`}</Tx></View></View> : null}
        </View>
      </Pressable>
    </Fast>
  );
}

// Samme figur som Kroppskart.swift: (muskel, x, y, bredde, høyde) i et rutenett på 118 × 128
const RUTER: [string, number, number, number, number][] = [
  ['skuldre', 14, 22, 10, 10], ['skuldre', 36, 22, 10, 10], ['bryst', 18, 24, 24, 18], ['mage', 20, 44, 20, 20], ['biceps', 8, 32, 8, 26], ['biceps', 44, 32, 8, 26], ['lår', 19, 66, 10, 30], ['lår', 31, 66, 10, 30], ['legger', 20, 98, 8, 22], ['legger', 32, 98, 8, 22],
  ['skuldre', 72, 22, 10, 10], ['skuldre', 94, 22, 10, 10], ['rygg', 76, 24, 24, 34], ['triceps', 66, 32, 8, 26], ['triceps', 102, 32, 8, 26], ['sete', 77, 58, 22, 12], ['hamstrings', 77, 72, 10, 26], ['hamstrings', 89, 72, 10, 26], ['legger', 78, 100, 8, 20], ['legger', 90, 100, 8, 20],
];
/** Fire trinn av samme farge: ingen, litt, godt og mye. Ti sett i uka er full farge. */
export const trinn = (sett: number) => (sett <= 0 ? LOFT.svak : sett < 5 ? '#3E8F7B' : sett < 10 ? '#5DBB9F' : '#9CF5D8');
export function Kropp({ str, farge }: { str: number; farge: (muskel: string) => string }) {
  return (
    <Svg width={str} height={str * (128 / 118)} viewBox="0 0 118 128" accessibilityLabel="Kroppen forfra og bakfra">
      {[30, 88].map((c) => <Circle key={c} cx={c} cy={12} r={8} fill={LOFT.svak} />)}
      {RUTER.map(([m, x, y, b, h], i) => <Rect key={i} x={x} y={y} width={b} height={h} rx={4} fill={farge(m)} />)}
    </Svg>
  );
}
