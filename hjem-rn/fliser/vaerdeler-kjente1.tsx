import { useEffect, useMemo } from 'react';
import { Animated, Easing, StyleSheet, View } from 'react-native';
import Svg, { Circle, Ellipse, G, Line, Path, Rect } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { dagerMellom, midnatt, Sym, TIME, to } from './deler-kjente1';
import type { Vaersted, Vaertime } from './data';

// Regnestykkene og tegningene til værflisa. Symbolene er kodene fra MET («lightrain», «partlycloudy_night»), som i Vaer.swift.

const grunn = (k: string) => k.replace(/_(day|night|polartwilight)$/, '');
export const erNatt = (k: string) => k.endsWith('_night');
export function sfSymbol(kode: string) {
  const n = erNatt(kode), b = grunn(kode);
  if (b.includes('thunder')) return 'cloud.bolt.rain.fill';
  switch (b) {
    case 'clearsky': return n ? 'moon.stars.fill' : 'sun.max.fill';
    case 'fair': case 'partlycloudy': return n ? 'cloud.moon.fill' : 'cloud.sun.fill';
    case 'fog': return 'cloud.fog.fill';
    case 'lightrain': return 'cloud.drizzle.fill';
    case 'rain': return 'cloud.rain.fill';
    case 'heavyrain': return 'cloud.heavyrain.fill';
    case 'lightrainshowers': case 'rainshowers': case 'heavyrainshowers': return n ? 'cloud.moon.rain.fill' : 'cloud.sun.rain.fill';
    default: return b.includes('sleet') ? 'cloud.sleet.fill' : b.includes('snow') ? 'cloud.snow.fill' : 'cloud.fill';
  }
}
const NAVN: Record<string, string> = {
  clearsky: 'Klarvær', fair: 'Lettskyet', partlycloudy: 'Delvis skyet', cloudy: 'Skyet', fog: 'Tåke', lightrain: 'Lett regn', rain: 'Regn', heavyrain: 'Kraftig regn',
  lightrainshowers: 'Lette regnbyger', rainshowers: 'Regnbyger', heavyrainshowers: 'Kraftige regnbyger', lightsleet: 'Lett sludd', sleet: 'Sludd', heavysleet: 'Kraftig sludd',
  lightsleetshowers: 'Lette sluddbyger', sleetshowers: 'Sluddbyger', heavysleetshowers: 'Kraftige sluddbyger', lightsnow: 'Lett snø', snow: 'Snø', heavysnow: 'Kraftig snø',
  lightsnowshowers: 'Lette snøbyger', snowshowers: 'Snøbyger', heavysnowshowers: 'Kraftige snøbyger',
};
export const vaernavn = (kode: string) => { const b = grunn(kode), t = b.endsWith('andthunder'); return (NAVN[b.replace('andthunder', '')] ?? '') + (t ? ' og torden' : ''); };
export const Vaersymbol = ({ kode, str }: { kode: string; str: number }) => <Sym navn={sfSymbol(kode)} str={str} flere />;
export const grad = (t: number) => `${Math.round(t) === 0 ? 0 : Math.round(t)}°`.replace('-', '−');

export const framover = (s: Vaersted, na: number, timer = 24) => s.timer.filter((t) => t.tid > na - TIME && t.tid < na + timer * TIME);
export function spenn(s: Vaersted, na: number) {
  const t = s.timer.filter((x) => x.tid > na - TIME && midnatt(x.tid) === midnatt(na)).map((x) => Math.round(x.temp));
  if (!t.length || Math.min(...t) === Math.max(...t)) return '';
  return `${grad(Math.min(...t))} til ${grad(Math.max(...t))}`;
}
/** Første nedbør det neste døgnet, samme tekst som på iPaden før. Paraply bare for regn. */
export function varsel(s: Vaersted, na: number): { tekst: string; ikon: string; regn: boolean } | null {
  const f = framover(s, na).find((t) => t.nedbor >= 0.3);
  if (!f) return null;
  const hva = f.symbol.includes('snow') ? 'Snø' : f.symbol.includes('sleet') ? 'Sludd' : 'Regn', p = hva === 'Regn' ? '. Ta med paraply' : '';
  return { regn: hva === 'Regn', ikon: hva === 'Regn' ? 'umbrella.fill' : hva === 'Snø' ? 'snowflake' : 'cloud.sleet.fill', tekst: f.tid <= na ? `${hva} nå${p}` : `${hva} fra kl. ${to(new Date(f.tid).getHours())}${dagerMellom(na, f.tid) ? ' i morgen' : ''}${p}` };
}
/** Vått og rundt null, eller vått før det fryser */
export function glatt(s: Vaersted, na: number, timer = 18): Vaertime | null {
  const t = framover(s, na, timer);
  return t.find((x, i) => x.temp <= 0.8 && t.slice(Math.max(0, i - 6), i + 1).some((y) => y.nedbor >= 0.1 && y.temp > -4)) ?? null;
}
/** Lengste tørre stykke i dagslys de neste to dagene, for arbeid ute */
export function tort(s: Vaersted, na: number) {
  let best: { fra: number; til: number } | null = null, fra = 0;
  for (const t of framover(s, na, 48)) {
    const h = new Date(t.tid).getHours();
    if (t.nedbor < 0.1 && t.temp >= 3 && h >= 7 && h < 20) { fra ||= t.tid; if (!best || t.tid + TIME - fra > best.til - best.fra) best = { fra, til: t.tid + TIME }; } else fra = 0;
  }
  return best && best.til - best.fra >= 3 * TIME ? best : null;
}

export type Klaer = { lue: boolean; skjerf: boolean; votter: boolean; jakke: 'ingen' | 'genser' | 'lett' | 'varm'; regn: boolean; snosko: boolean; solbriller: boolean; kort: boolean; liste: string[] };
export function klaer(t: Vaertime[]): Klaer {
  const kald = Math.min(...t.map((x) => x.temp - Math.max(0, (x.vind ?? 0) - 3) * 0.6)), vatt = t.some((x) => x.nedbor >= 0.2 && x.temp > 0.5 && !x.symbol.includes('snow')), sno = t.some((x) => x.symbol.includes('snow') || (x.nedbor >= 0.2 && x.temp <= 0.5));
  const sol = t.some((x) => /^(clearsky|fair)_day/.test(x.symbol) && x.temp > 8), jakke = kald < 4 ? 'varm' : kald < 12 ? 'lett' : kald < 17 ? 'genser' : 'ingen';
  const k = { lue: kald < 2, skjerf: kald < -2, votter: kald < 0, jakke, regn: vatt, snosko: sno, solbriller: sol, kort: kald >= 18 } as const;
  const liste = [{ varm: 'Varm jakke', lett: 'Lett jakke', genser: 'Genser', ingen: 'T-skjorte' }[jakke], k.lue && (k.votter ? 'Lue og votter' : 'Lue'), k.skjerf && 'Skjerf', k.regn && 'Paraply', k.snosko && 'Vintersko', k.solbriller && 'Solbriller', k.kort && 'Shorts'].filter((x): x is string => !!x);
  return { ...k, liste };
}

/** Figuren som viser hva han tar på seg */
export function Figur({ k, h }: { k: Klaer; h: number }) {
  const jakke = { varm: '#E0672B', lett: '#2FA37C', genser: '#D9A520', ingen: '#F2F2F0' }[k.jakke], hud = '#F1C9A5', bukse = '#26305A';
  return (
    <Svg width={h * 0.62} height={h} viewBox="0 0 124 200" accessibilityLabel={k.liste.join(', ')}>
      {k.regn ? <G><Line x1={104} y1={36} x2={104} y2={116} stroke="#fff" strokeWidth={3} /><Path d="M62 40a42 30 0 0 1 60 0q-7 -6 -15 0q-7 -6 -15 0q-7 -6 -15 0q-7 -6 -15 0z" fill="#FFD23F" /></G> : null}
      <Rect x={38} y={128} width={17} height={k.kort ? 26 : 54} rx={7} fill={bukse} /><Rect x={59} y={128} width={17} height={k.kort ? 26 : 54} rx={7} fill={bukse} />
      {k.kort ? <G><Rect x={41} y={152} width={11} height={32} rx={5} fill={hud} /><Rect x={62} y={152} width={11} height={32} rx={5} fill={hud} /></G> : null}
      <Path d={k.snosko ? 'M35 170h21v20h-26q-2 -10 5 -12z M58 170h21q0 6 5 8q7 2 5 12h-31z' : 'M33 180h22v10h-28q-1 -8 6 -10z M59 180h21q9 2 8 10h-29z'} fill={k.snosko ? '#6B4226' : '#fff'} />
      <Path d="M36 74q-14 6 -18 44q0 8 7 8q6 0 7 -6l7 -24z" fill={jakke} />
      <Path d={k.regn ? 'M78 74q16 8 28 26q3 7 -3 10q-6 3 -10 -2l-18 -14z' : 'M78 74q14 6 18 44q0 8 -7 8q-6 0 -7 -6l-7 -24z'} fill={jakke} />
      <Circle cx={k.regn ? 103 : 89} cy={k.regn ? 106 : 124} r={7} fill={k.votter ? '#7A3FA0' : hud} /><Circle cx={25} cy={124} r={7} fill={k.votter ? '#7A3FA0' : hud} />
      <Rect x={34} y={68} width={46} height={68} rx={16} fill={jakke} />
      {k.jakke === 'varm' || k.jakke === 'lett' ? <Line x1={57} y1={74} x2={57} y2={134} stroke="rgba(0,0,0,.28)" strokeWidth={2} /> : null}
      {k.jakke === 'varm' ? <G stroke="rgba(0,0,0,.18)" strokeWidth={2}><Line x1={35} y1={92} x2={79} y2={92} /><Line x1={35} y1={112} x2={79} y2={112} /></G> : null}
      <Circle cx={57} cy={44} r={22} fill={hud} />
      <Circle cx={49} cy={45} r={2.4} fill="#222" /><Circle cx={65} cy={45} r={2.4} fill="#222" /><Path d="M50 53q7 6 14 0" stroke="#222" strokeWidth={2.2} fill="none" strokeLinecap="round" />
      {k.solbriller ? <G><Rect x={40} y={40} width={15} height={9} rx={4} fill="#111" /><Rect x={59} y={40} width={15} height={9} rx={4} fill="#111" /><Line x1={54} y1={43} x2={60} y2={43} stroke="#111" strokeWidth={2} /></G> : null}
      {k.lue ? <G><Path d="M34 38q2 -24 23 -24t23 24z" fill="#C93B6A" /><Rect x={32} y={33} width={50} height={9} rx={4} fill="#F3E3EA" /><Circle cx={57} cy={12} r={7} fill="#F3E3EA" /></G> : <Path d="M36 38q4 -20 21 -19q17 -1 21 19q-20 -12 -42 0z" fill="#5A3B22" />}
      {k.skjerf ? <G><Rect x={36} y={61} width={42} height={12} rx={6} fill="#FFD23F" /><Rect x={64} y={66} width={11} height={30} rx={4} fill="#FFD23F" /></G> : null}
    </Svg>
  );
}

const HIMMEL: Record<string, [string, string]> = { dag: ['#2C86E8', '#7CC0F5'], skyet: ['#55718C', '#8FA6B8'], regn: ['#34506B', '#5E7F99'], sno: ['#5E7C9B', '#A3B9CC'], natt: ['#0B1238', '#2E3A78'], skumring: ['#2B2F6B', '#D9804F'] };
export function himmel(s: Vaersted, na: number): [string, string] {
  const k = s.naa.symbol, ned = s.ned ?? 0, opp = s.opp ?? 0;
  if (Math.abs(na - ned) < 45 * 60000 || Math.abs(na - opp) < 45 * 60000) return HIMMEL.skumring;
  if (erNatt(k)) return HIMMEL.natt;
  return /snow|sleet/.test(k) ? HIMMEL.sno : /rain|thunder/.test(k) ? HIMMEL.regn : /^(cloudy|fog)/.test(k) ? HIMMEL.skyet : HIMMEL.dag;
}

/** Været inne i flisa: snø og regn som faller, sol, måne, stjerner og skyer */
export function Himmel({ kode, b, h }: { kode: string; b: number; h: number }) {
  const rolig = useRolig(), sno = /snow|sleet/.test(kode), regn = /rain|sleet|thunder/.test(kode), sky = !/^clearsky/.test(kode), natt = erNatt(kode), klar = /^(clearsky|fair|partlycloudy|.*showers)/.test(kode);
  const mye = kode.startsWith('heavy') ? 34 : kode.startsWith('light') ? 14 : 22;
  const biter = useMemo(() => (sno || regn ? Array.from({ length: mye }, (_, i) => ({ x: ((i * 0.618) % 1) * b, r: 0.6 + ((i * 7) % 10) / 14, sno: sno && (!regn || i % 2 === 0), a: new Animated.Value(((i * 0.37) % 1)), start: (i * 0.37) % 1 })) : []), [kode, b]);
  useEffect(() => {
    if (rolig || !biter.length) return;
    const a = biter.map((x) => {
      const tid = (x.sno ? 7000 : 1100) / x.r;
      return Animated.sequence([Animated.timing(x.a, { toValue: 1, duration: tid * (1 - x.start), easing: Easing.linear, useNativeDriver: true }), Animated.loop(Animated.sequence([Animated.timing(x.a, { toValue: 0, duration: 0, useNativeDriver: true }), Animated.timing(x.a, { toValue: 1, duration: tid, easing: Easing.linear, useNativeDriver: true })]))]);
    });
    a.forEach((x) => x.start());
    return () => a.forEach((x) => x.stop());
  }, [rolig, biter]);
  const s = Math.min(b, h) * 0.8;
  return (
    <View style={StyleSheet.absoluteFill} pointerEvents="none">
      <Svg width={b} height={h} style={StyleSheet.absoluteFill}>
        {natt && klar ? Array.from({ length: 26 }, (_, i) => <Circle key={i} cx={((i * 0.618) % 1) * b} cy={((i * 0.417) % 1) * h * 0.75} r={0.8 + (i % 3) * 0.6} fill="rgba(255,255,255,.75)" />) : null}
        {klar ? (natt ? <Path d={`M${b - s * 0.18} ${s * 0.12}a${s * 0.17} ${s * 0.17} 0 1 0 ${s * 0.1} ${s * 0.27}a${s * 0.14} ${s * 0.14} 0 0 1 ${-s * 0.1} ${-s * 0.27}z`} fill="#FFF2C8" />
          : <G><Circle cx={b - s * 0.22} cy={s * 0.24} r={s * 0.3} fill="rgba(255,226,120,.22)" /><Circle cx={b - s * 0.22} cy={s * 0.24} r={s * 0.17} fill="#FFD84D" /></G>) : null}
        {sky ? <G fill={sno || regn ? 'rgba(255,255,255,.22)' : 'rgba(255,255,255,.3)'}><Ellipse cx={b * 0.86} cy={s * 0.42} rx={s * 0.3} ry={s * 0.11} /><Ellipse cx={b * 0.8} cy={s * 0.34} rx={s * 0.16} ry={s * 0.12} /><Ellipse cx={b * 0.92} cy={s * 0.32} rx={s * 0.13} ry={s * 0.1} /></G> : null}
      </Svg>
      {biter.map((x, i) => (
        <Animated.View key={i} style={{ position: 'absolute', left: x.x, top: -16, width: x.sno ? 4 + x.r * 5 : 2, height: x.sno ? 4 + x.r * 5 : 10 + x.r * 10, borderRadius: 6, opacity: x.sno ? 0.55 : 0.45, backgroundColor: '#fff',
          transform: [{ translateY: x.a.interpolate({ inputRange: [0, 1], outputRange: [0, h + 24] }) }, { translateX: x.a.interpolate({ inputRange: [0, 0.5, 1], outputRange: x.sno ? [0, 14, 0] : [0, -4, -8] }) }] }} />
      ))}
    </View>
  );
}
