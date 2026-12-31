import { Image } from 'expo-image';
import { boble } from '../meny/butikk';
import { LinearGradient } from 'expo-linear-gradient';
import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, StyleSheet, View } from 'react-native';
import Svg, { Circle, Defs, LinearGradient as SvgGradient, Path, RadialGradient, Rect, Stop } from 'react-native-svg';
import { type Enhet, useKilde, utfor } from './data';
import { useRolig } from './kjente2/verktoy';
import { erPaa, slikNa } from './kjente2/hjemmet/hus';

// Lysshowet: samme byggekloss på Spotify-flisa, på flisa «Lysshow» og som festmodus over hele veggen.
//
// Med mikrofon (kilden «lyd») følger bevegelsene tallene derfra. Uten mikrofon går en rolig animasjon som bare vet om
// musikken spiller. Den følger ikke takten, og flisa sier det.
// Trygt for dem som reagerer på blinking: store flater endrer lysstyrke høyst hvert 350. millisekund (under tre i
// sekundet) og aldri fra mørkt til fullt. «Reduser bevegelse» gir et stille bilde som bare puster svakt.

export type Lyd = { niva: number; band: number[]; slag?: boolean };
export type ShowStil = 'soyler' | 'bolger' | 'partikler' | 'sirkel' | 'ringer' | 'nordlys' | 'tog' | 'flyt';
export type Vilt = 'rolig' | 'vanlig' | 'fest';
export const STILER: { v: ShowStil; navn: string; ikon: string }[] = [{ v: 'nordlys', navn: 'Nordlys', ikon: 'sparkles' }, { v: 'soyler', navn: 'Søyler', ikon: 'waveform' }, { v: 'bolger', navn: 'Bølger', ikon: 'wind' }, { v: 'partikler', navn: 'Gnister', ikon: 'flame.fill' }, { v: 'sirkel', navn: 'Sirkel', ikon: 'record.circle' }, { v: 'ringer', navn: 'Ringer', ikon: 'target' }, { v: 'tog', navn: 'Nattog', ikon: 'tram.fill' }, { v: 'flyt', navn: 'Fargeflyt', ikon: 'paintpalette.fill' }];
export const PALETTER: Record<string, string[]> = {
  nordlys: ['#3DF5A6', '#28C7E8', '#7A5CFF', '#D45CFF'], solnedgang: ['#FFD166', '#FF8C42', '#FF4F79', '#8A3FFC'], neon: ['#FF4FD8', '#8B5CFF', '#22D3EE', '#B8FF5C'], hav: ['#7DF9FF', '#2EA8FF', '#2563EB', '#5EEAD4'], baal: ['#FFE08A', '#FFB02E', '#FF7A1A', '#E8481F'], goth: ['#FFA8D9', '#C04FA0', '#7B3FA8', '#F5D0FF'],
};
export const FARGEVALG = [{ v: 'omslag', navn: 'Fra omslaget' }, { v: 'nordlys', navn: 'Nordlys' }, { v: 'solnedgang', navn: 'Solnedgang' }, { v: 'neon', navn: 'Neon' }, { v: 'hav', navn: 'Hav' }, { v: 'baal', navn: 'Bål' }, { v: 'goth', navn: 'Søt goth' }];
const N = 24;

/** Tallene som driver bildet. Bare bevegelse og gjennomsiktighet, så alt går på skjermens egen tråd. */
type Drift = { band: Animated.Value[]; niva: Animated.Value; slag: Animated.Value };

function useDrift(horer: boolean, spiller: boolean, vilt: Vilt, rolig: boolean) {
  const d = useRef<Drift>(undefined as never);
  d.current ??= { band: Array.from({ length: N }, () => new Animated.Value(0.12)), niva: new Animated.Value(0.2), slag: new Animated.Value(0) };
  // Uten mikrofon: hver søyle puster i sitt eget tempo. Med vilje uten felles takt.
  useEffect(() => {
    const { band, niva, slag } = d.current;
    if (horer) return;
    slag.setValue(0);
    const til = (v: Animated.Value, toValue: number, duration: number) => Animated.timing(v, { toValue, duration, easing: Easing.inOut(Easing.sin), useNativeDriver: true });
    if (!spiller || rolig) { const a = Animated.parallel([...band.map((v, i) => til(v, rolig && spiller ? 0.3 + 0.12 * Math.sin(i) : 0.1, 1800)), til(niva, spiller ? 0.4 : 0.15, 1800)]); a.start(); return () => a.stop(); }
    const topp = vilt === 'rolig' ? 0.42 : vilt === 'fest' ? 0.72 : 0.56;
    const a = Animated.parallel([...band, niva].map((v, i) => { const ms = 1700 + ((i * 733) % 1900), h = topp * (0.55 + 0.45 * Math.abs(Math.sin(i * 1.7))); return Animated.loop(Animated.sequence([til(v, h, ms), til(v, h * 0.35, ms * 1.1)])); }));
    a.start();
    return () => a.stop();
  }, [horer, spiller, vilt, rolig]);
  return d.current;
}

/** Leser mikrofontallene. Er bare på skjermen når han har slått den på, så kilden ellers aldri er bedt om. */
function Horer({ d, vilt, rolig, stille }: { d: Drift; vilt: Vilt; rolig: boolean; stille: (s: boolean) => void }) {
  const lyd = useKilde('lyd').data as Lyd | undefined;
  const r = useRef({ slag: 0, sistLyd: Date.now(), stille: false, topp: 0.25 });
  useEffect(() => {
    if (!lyd) return;
    const naa = Date.now(), s = r.current, styrke = rolig ? 0.35 : vilt === 'rolig' ? 0.62 : vilt === 'fest' ? 1.15 : 0.88;
    // Følger rommet: lav musikk skal også danse
    s.topp = Math.max(0.12, s.topp * 0.995, lyd.niva);
    const lengde = lyd.band.length || 1, ut = rolig ? 900 : vilt === 'rolig' ? 420 : 220;
    Animated.parallel([
      ...d.band.map((v, i) => { const x = (i / (N - 1)) * (lengde - 1), a = Math.floor(x), b = Math.min(lengde - 1, a + 1), y = (lyd.band[a] ?? 0) + ((lyd.band[b] ?? 0) - (lyd.band[a] ?? 0)) * (x - a); return Animated.timing(v, { toValue: Math.min(1, Math.max(0.05, y * styrke)), duration: ut * 0.6, easing: Easing.out(Easing.quad), useNativeDriver: true }); }),
      Animated.timing(d.niva, { toValue: Math.min(1, (lyd.niva / s.topp) * 0.85 * styrke), duration: ut * 1.4, easing: Easing.out(Easing.quad), useNativeDriver: true }),
    ]).start();
    // Høyst ett slag hvert 350. millisekund: aldri tre blink i sekundet
    if (lyd.slag && !rolig && vilt !== 'rolig' && naa - s.slag > 350) {
      s.slag = naa;
      Animated.sequence([Animated.timing(d.slag, { toValue: 1, duration: 110, easing: Easing.out(Easing.quad), useNativeDriver: true }), Animated.timing(d.slag, { toValue: 0, duration: 420, easing: Easing.out(Easing.quad), useNativeDriver: true })]).start();
    }
    if (lyd.niva > 0.035) s.sistLyd = naa;
    const st = naa - s.sistLyd > 15000;
    if (st !== s.stille) { s.stille = st; stille(st); }
  }, [lyd]);
  return null;
}

const mellom = (v: Animated.Value, a: number, b: number) => v.interpolate({ inputRange: [0, 1], outputRange: [a, b], extrapolate: 'clamp' });
const farge = (f: string[], t: number) => { const x = Math.min(0.9999, Math.max(0, t)) * (f.length - 1), i = Math.floor(x), k = x - i, p = (h: string) => [1, 3, 5].map((j) => parseInt(h.slice(j, j + 2), 16)), a = p(f[i]), b = p(f[i + 1] ?? f[i]); return `rgb(${a.map((y, j) => Math.round(y + (b[j] - y) * k)).join(',')})`; };
function useGang(ms: number, gaar: boolean) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => { if (!gaar) return; v.setValue(0); const a = Animated.loop(Animated.timing(v, { toValue: 1, duration: ms, easing: Easing.linear, useNativeDriver: true })); a.start(); return () => a.stop(); }, [ms, gaar]);
  return v;
}
type Del = { b: number; h: number; d: Drift; f: string[]; gaar: boolean; vilt: Vilt };

function Soyler({ b, h, d, f }: Del) {
  const n = b < 500 ? 16 : N * 2, luft = Math.max(3, b / n / 5), w = (b - luft * (n + 1)) / n;
  return (
    <View style={[StyleSheet.absoluteFill, { flexDirection: 'row', alignItems: 'flex-end', gap: luft, paddingHorizontal: luft }]}>
      {Array.from({ length: n }, (_, i) => {
        // Speilet fra midten, så bassen danser i midten av skjermen
        const j = Math.min(N - 1, Math.floor((Math.abs(i - (n - 1) / 2) / (n / 2)) * N)), v = d.band[j];
        return <Animated.View key={i} style={{ width: w, height: h * 0.92, borderTopLeftRadius: w / 2, borderTopRightRadius: w / 2, overflow: 'hidden', transform: [{ translateY: v.interpolate({ inputRange: [0, 1], outputRange: [h * 0.9, 0] }) }] }}><LinearGradient colors={[farge(f, j / N), farge(f, Math.min(1, j / N + 0.35))]} style={{ flex: 1 }} /></Animated.View>;
      })}
    </View>
  );
}

function Bolger({ b, h, d, f, gaar }: Del) {
  return <>{[0, 1, 2, 3].map((i) => <Bolge key={i} i={i} {...{ b, h, d, f, gaar }} />)}</>;
}
function Bolge({ i, b, h, d, f, gaar }: { i: number } & Omit<Del, 'vilt'>) {
  const x = useGang(9000 + i * 3700, gaar), H = h * 0.62;
  // To hele bølgelengder i bredden, så den kan gå rundt uten skjøt
  const sti = useMemo(() => { const l = b / (1 + (i % 2)), a = H * (0.26 - i * 0.03); let s = `M0 ${H * 0.5}`; for (let k = 0; k * l < b * 2; k++) s += `q${l / 4} ${-a} ${l / 2} 0t${l / 2} 0`; return `${s}V${H * 2}H0Z`; }, [b, H, i]);
  return (
    <Animated.View style={{ position: 'absolute', left: 0, bottom: -H * 0.5 - i * h * 0.03, width: b * 2, height: H * 1.5, opacity: mellom(d.niva, 0.5, 0.82), transform: [{ translateX: x.interpolate({ inputRange: [0, 1], outputRange: i % 2 ? [-b, 0] : [0, -b] }) }, { translateY: mellom(d.band[i * 5], H * 0.3, -H * 0.42) }, { scaleY: mellom(d.band[i * 5 + 2], 0.75, 1.35) }] }}>
      <Svg width={b * 2} height={H * 1.5}><Path d={sti} fill={farge(f, i / 3)} opacity={0.62} /></Svg>
    </Animated.View>
  );
}

function Partikler({ b, h, d, f, gaar, vilt }: Del) {
  const n = b < 500 ? 26 : vilt === 'fest' ? 70 : 48;
  return <>{Array.from({ length: n }, (_, i) => <Gnist key={i} i={i} {...{ b, h, d, f, gaar }} />)}</>;
}
function Gnist({ i, b, h, d, f, gaar }: { i: number } & Omit<Del, 'vilt'>) {
  const t = (k: number) => ((Math.sin(i * 127.1 + k * 311.7) * 43758.5) % 1 + 1) % 1, str = 6 + t(1) * Math.min(34, h * 0.07), v = d.band[i % N];
  const p = useRef(new Animated.Value(t(2))).current;
  useEffect(() => {
    if (!gaar) return;
    const ms = 7000 + t(3) * 9000, forste = Animated.timing(p, { toValue: 1, duration: ms * (1 - t(2)), easing: Easing.linear, useNativeDriver: true });
    let av = false, l: Animated.CompositeAnimation | null = null;
    forste.start(({ finished }) => { if (!finished || av) return; p.setValue(0); l = Animated.loop(Animated.timing(p, { toValue: 1, duration: ms, easing: Easing.linear, useNativeDriver: true })); l.start(); });
    return () => { av = true; forste.stop(); l?.stop(); };
  }, [gaar]);
  const c = farge(f, t(4)), x0 = t(5) * b, sving = 20 + t(6) * 60;
  return (
    <Animated.View style={{ position: 'absolute', left: x0, top: 0, width: str, height: str, opacity: p.interpolate({ inputRange: [0, 0.1, 0.85, 1], outputRange: [0, 0.95, 0.8, 0] }), transform: [{ translateY: p.interpolate({ inputRange: [0, 1], outputRange: [h, -str] }) }, { translateX: p.interpolate({ inputRange: [0, 0.25, 0.5, 0.75, 1], outputRange: [0, sving, 0, -sving, 0] }) }, { scale: mellom(v, 0.6, 2.1) }] }}>
      <View style={{ position: 'absolute', left: -str * 0.6, top: -str * 0.6, width: str * 2.2, height: str * 2.2, borderRadius: str * 1.1, backgroundColor: c, opacity: 0.2 }} /><View style={{ flex: 1, borderRadius: str / 2, backgroundColor: c }} />
    </Animated.View>
  );
}

function Sirkel({ b, h, d, f, gaar, omslag, vilt }: Del & { omslag?: string }) {
  const r = Math.min(b, h) * 0.22, n = 48, w = (Math.PI * 2 * r) / n * 0.62, lengde = Math.min(b, h) * 0.24, snurr = useGang(vilt === 'fest' ? 26000 : 60000, gaar);
  return (
    <View style={[StyleSheet.absoluteFill, { alignItems: 'center', justifyContent: 'center', bottom: h * 0.12 }]}>
      <Animated.View style={{ position: 'absolute', width: r * 3.4, height: r * 3.4, opacity: mellom(d.niva, 0.25, 0.6), transform: [{ scale: mellom(d.slag, 1, 1.12) }] }}><Glo str={r * 3.4} c={f[1]} id="sirkel" /></Animated.View>
      <Animated.View style={{ width: r * 2, height: r * 2, transform: [{ rotate: snurr.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '360deg'] }) }] }}>
        {Array.from({ length: n }, (_, i) => { const j = i < n / 2 ? i : n - 1 - i; return (
          <View key={i} style={{ position: 'absolute', left: r - w / 2, top: r - w / 2, width: w, height: w, transform: [{ rotate: `${(i * 360) / n}deg` }, { translateY: -r - lengde / 2 - 4 }] }}>
            <Animated.View style={{ position: 'absolute', left: 0, top: w / 2 - lengde / 2, width: w, height: lengde, borderRadius: w / 2, backgroundColor: farge(f, j / (n / 2)), transformOrigin: 'bottom', transform: [{ scaleY: mellom(d.band[j], 0.06, 1) }] }} />
          </View>
        ); })}
      </Animated.View>
      <Animated.View style={{ position: 'absolute', width: r * 1.84, height: r * 1.84, borderRadius: r, overflow: 'hidden', backgroundColor: '#1B1430', transform: [{ scale: mellom(d.slag, 1, 1.05) }] }}>
        {omslag ? <Image source={{ uri: omslag }} style={{ flex: 1 }} contentFit="cover" /> : <LinearGradient colors={[f[0], f[2]]} style={{ flex: 1 }} />}
      </Animated.View>
    </View>
  );
}

/** Pulsringer (skisse C): en stor i midten som går med bassen, en mindre på hver side */
function Ringer({ b, h, d, f }: Del) {
  const stor = Math.min(h * 0.82, b * 0.46), liten = stor * 0.66;
  return (
    <View style={StyleSheet.absoluteFill}>
      {[{ x: b * 0.5, s: stor, band: 1, c: 0 }, { x: b * 0.17, s: liten, band: 9, c: 1 }, { x: b * 0.83, s: liten, band: 17, c: 2 }].map((g) => [0, 1, 2].map((i) => {
        const str = g.s * (1 - i * 0.27), v = d.band[g.band + i * 2];
        return <Animated.View key={`${g.c}-${i}`} style={{ position: 'absolute', left: g.x - str / 2, top: h / 2 - str / 2, width: str, height: str, borderRadius: str / 2, borderWidth: 2 + i * 2, borderColor: farge(f, (g.c + i * 0.4) / 3), opacity: mellom(v, 0.35, 1), transform: [{ scale: mellom(v, 0.72, 1.2) }, { scale: mellom(d.slag, 1, 1.1) }] }} />;
      }))}
    </View>
  );
}

function Glo({ str, c, id }: { str: number; c: string; id: string }) {
  return <Svg width={str} height={str} viewBox="0 0 100 100"><Defs><RadialGradient id={'g' + id} cx="50" cy="50" r="50" gradientUnits="userSpaceOnUse"><Stop offset="0" stopColor={c} stopOpacity={0.95} /><Stop offset="0.45" stopColor={c} stopOpacity={0.42} /><Stop offset="1" stopColor={c} stopOpacity={0} /></RadialGradient></Defs><Circle cx={50} cy={50} r={50} fill={`url(#g${id})`} /></Svg>;
}

function Nordlys({ b, h, d, f, gaar }: Del) {
  return (
    <>
      <Svg width={b} height={h} style={StyleSheet.absoluteFill}>{Array.from({ length: 60 }, (_, i) => <Circle key={i} cx={(i * 173.3) % b} cy={(i * 97.7) % (h * 0.8)} r={0.7 + (i % 3) * 0.5} fill="#fff" opacity={0.35 + (i % 4) * 0.14} />)}</Svg>
      {[0, 1, 2, 3, 4, 5].map((i) => <Slor key={i} i={i} {...{ b, h, d, f, gaar }} />)}
      <Svg width={b} height={h * 0.2} style={{ position: 'absolute', left: 0, bottom: 0 }} viewBox="0 0 100 20" preserveAspectRatio="none"><Path d="M0 20V13L9 7L15 11L26 3L36 12L45 8L55 14L66 5L76 12L86 7L100 14V20Z" fill="#070A18" /></Svg>
    </>
  );
}
function Slor({ i, b, h, d, f, gaar }: { i: number } & Omit<Del, 'vilt'>) {
  const x = useRef(new Animated.Value(0)).current, w = b * 0.44;
  useEffect(() => { if (!gaar) return; const til = (toValue: number) => Animated.timing(x, { toValue, duration: 6500 + i * 1300, easing: Easing.inOut(Easing.sin), useNativeDriver: true }); const a = Animated.loop(Animated.sequence([til(1), til(0)])); a.start(); return () => a.stop(); }, [gaar]);
  const c = farge(f, i / 5), H = h * (0.66 + (i % 3) * 0.1);
  return (
    <Animated.View style={{ position: 'absolute', left: (i / 6) * b - w * 0.25, top: -h * 0.04 + (i % 2) * h * 0.06, width: w, height: H, transformOrigin: 'bottom', opacity: mellom(d.band[(i * 4) % N], 0.28, 0.95), transform: [{ translateX: x.interpolate({ inputRange: [0, 1], outputRange: [-w * 0.22, w * 0.22] }) }, { skewX: `${i % 2 ? 14 : -12}deg` }, { scaleY: mellom(d.band[(i * 4 + 1) % N], 0.72, 1.16) }] }}>
      <Svg width={w} height={H} viewBox="0 0 100 100" preserveAspectRatio="none">
        <Defs>
          <RadialGradient id={'slor' + i} cx="50" cy="50" r="50" fx="50" fy="62" gradientUnits="userSpaceOnUse"><Stop offset="0" stopColor={c} stopOpacity={0.75} /><Stop offset="0.5" stopColor={c} stopOpacity={0.3} /><Stop offset="1" stopColor={c} stopOpacity={0} /></RadialGradient>
          <SvgGradient id={'straale' + i} x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor={c} stopOpacity={0} /><Stop offset="0.6" stopColor={c} stopOpacity={0.34} /><Stop offset="0.78" stopColor="#fff" stopOpacity={0.3} /><Stop offset="1" stopColor={c} stopOpacity={0} /></SvgGradient>
        </Defs>
        <Rect x={0} y={0} width={100} height={100} fill={`url(#slor${i})`} />
        {/* Strålene som gjør at det ser ut som et teppe og ikke som en sky */}
        {Array.from({ length: 11 }, (_, k) => <Rect key={k} x={14 + k * 6.6} y={12 + ((k * 7 + i * 5) % 13)} width={1.4 + ((k + i) % 3)} height={64 - ((k * 5) % 14)} fill={`url(#straale${i})`} />)}
      </Svg>
    </Animated.View>
  );
}

/** Sett fra førerplass om natta: skinnene går innover, og lysene langs linja kommer mot deg og farer forbi */
function Tog({ b, h, d, f, gaar, vilt }: Del) {
  const n = 9, ms = vilt === 'fest' ? 3600 : vilt === 'rolig' ? 8000 : 5400, my = h * 0.44, mx = b / 2;
  return (
    <>
      <Animated.View style={{ position: 'absolute', left: mx - h * 0.55, top: my - h * 0.55, width: h * 1.1, height: h * 1.1, opacity: mellom(d.niva, 0.3, 0.75) }}><Glo str={h * 1.1} c={f[2]} id="tunnel" /></Animated.View>
      <Svg width={b} height={h} style={StyleSheet.absoluteFill}>
        <Path d={`M${mx - 3} ${my}L${mx - b * 0.3} ${h}H${mx + b * 0.3}L${mx + 3} ${my}Z`} fill="#0A0D1C" />
        {[-1, 1].map((s) => <Path key={s} d={`M${mx + s * 1.5} ${my}L${mx + s * b * 0.155} ${h}H${mx + s * b * 0.175}Z`} fill="#C9D4EE" opacity={0.85} />)}
      </Svg>
      {Array.from({ length: n * 2 }, (_, i) => <Lykt key={i} i={i} n={n} ms={ms} mx={mx} my={my} {...{ b, h, d, f, gaar }} />)}
    </>
  );
}
function Lykt({ i, n, ms, mx, my, b, h, d, f, gaar }: { i: number; n: number; ms: number; mx: number; my: number } & Omit<Del, 'vilt'>) {
  const side = i % 2 ? 1 : -1, start = Math.floor(i / 2) / n + (i % 2 ? 0.5 / n : 0), p = useRef(new Animated.Value(start)).current, str = Math.max(12, h * 0.085);
  useEffect(() => {
    if (!gaar) return;
    let av = false, l: Animated.CompositeAnimation | null = null;
    const a = Animated.timing(p, { toValue: 1, duration: ms * (1 - start), easing: Easing.linear, useNativeDriver: true });
    p.setValue(start);
    a.start(({ finished }) => { if (!finished || av) return; p.setValue(0); l = Animated.loop(Animated.timing(p, { toValue: 1, duration: ms, easing: Easing.linear, useNativeDriver: true })); l.start(); });
    return () => { av = true; a.stop(); l?.stop(); };
  }, [gaar, ms]);
  // Perspektiv: langt borte går det sakte og lyset er lite, nær går det fort
  const steg = [0, 0.3, 0.55, 0.75, 0.9, 1], z = steg.map((t) => 0.05 * Math.pow(26, t)), kurve = (g: (s: number) => number) => p.interpolate({ inputRange: steg, outputRange: z.map(g) });
  const c = farge(f, (Math.floor(i / 2) % 4) / 3);
  return (
    <Animated.View style={{ position: 'absolute', left: mx - str / 2, top: my - str / 2, width: str, height: str, opacity: p.interpolate({ inputRange: [0, 0.12, 0.92, 1], outputRange: [0, 1, 1, 0] }), transform: [{ translateX: kurve((s) => side * s * b * 0.5) }, { translateY: kurve((s) => -s * h * 0.3) }, { scale: kurve((s) => Math.max(0.12, s * 1.3)) }] }}>
      <View style={{ position: 'absolute', left: str * 0.46, top: str * 0.5, width: str * 0.08, height: str * 6, backgroundColor: '#39415E' }} />
      <Animated.View style={{ position: 'absolute', left: -str, top: -str, opacity: mellom(d.band[(i * 5) % N], 0.45, 1) }}><Glo str={str * 3} c={c} id={'lykt' + i} /></Animated.View>
      <View style={{ position: 'absolute', left: str * 0.26, top: str * 0.26, width: str * 0.48, height: str * 0.48, borderRadius: str, backgroundColor: '#FFF7E6' }} />
    </Animated.View>
  );
}

function Flyt({ b, h, d, f, gaar }: Del) {
  return <>{[0, 1, 2, 3, 4].map((i) => <Flekk key={i} i={i} {...{ b, h, d, f, gaar }} />)}</>;
}
function Flekk({ i, b, h, d, f, gaar }: { i: number } & Omit<Del, 'vilt'>) {
  const v = useGang(24000 + i * 7000, gaar), str = Math.max(b, h) * 0.85, t = Array.from({ length: 9 }, (_, k) => k / 8);
  return <Animated.View style={{ position: 'absolute', left: b / 2 - str / 2, top: h / 2 - str / 2, opacity: mellom(d.band[i * 4], 0.45, 0.95), transform: [{ translateX: v.interpolate({ inputRange: t, outputRange: t.map((x) => Math.cos(x * Math.PI * 2 + i * 1.26) * b * 0.36) }) }, { translateY: v.interpolate({ inputRange: t, outputRange: t.map((x) => Math.sin(x * Math.PI * 2 * (i % 2 ? 1 : -1) + i * 1.26) * h * 0.36) }) }, { scale: mellom(d.band[i * 4 + 1], 0.8, 1.2) }] }}><Glo str={str} c={farge(f, i / 4)} id={'flyt' + i} /></Animated.View>;
}

/** Rolige fargeskift i lampene, og tilbake til slik de var etterpå. Høyst ett kall hvert tredje sekund. */
function Lamper({ farger, valgte, lagret, husk }: { farger: string[]; valgte: string[]; lagret: unknown; husk: (v: unknown) => void }) {
  const hus = (useKilde('hus').data ?? []) as Enhet[];
  const r = useRef<{ hus: Enhet[]; farger: string[]; for_: ReturnType<typeof slikNa>[]; nr: number }>({ hus, farger, for_: [], nr: 0 });
  r.current.hus = hus; r.current.farger = farger;
  const klar = hus.length > 0;
  useEffect(() => {
    if (!klar) return;
    const s = r.current;
    // Uten valg: lampene som alt er på og kan skifte farge. Mørke rom blir ikke tent.
    const med = s.hus.filter((e) => e.slag === 'lys' && e.kan.includes('farge') && (valgte.length ? valgte.includes(e.id) : erPaa(e)));
    // Stoppet appen midt i forrige show, er det den gamle tilstanden som skal tilbake
    s.for_ = Array.isArray(lagret) && lagret.length ? (lagret as typeof s.for_) : med.map(slikNa);
    if (!med.length) return;
    husk(s.for_);
    // Én linje for hele showet, uansett hvor mange skift det blir
    boble('Lysshowet styrer lampene', undefined, { gjort: true, stille: true });
    const u = setInterval(() => { const e = med[s.nr % med.length], c = s.farger[(s.nr + Math.floor(s.nr / med.length)) % s.farger.length]; s.nr++; utfor('hus.lys', { id: e.id, paa: true, farge: [1, 3, 5].map((j) => parseInt(c.slice(j, j + 2), 16)), overgang: 2.5, iShow: true }); }, 3200);
    return () => { clearInterval(u); utfor('hus.flereLys', { lys: s.for_, iShow: true }); husk(null); };
  }, [klar, valgte.join()]);
  return null;
}

export type ShowProps = {
  b: number; h: number; stil: ShowStil; farger: string; vilt: Vilt;
  /** Mikrofonen er slått på av ham. Uten den: rolig animasjon. */
  mikrofon: boolean; spiller: boolean; omslag?: string; omslagFarger?: string[];
  /** Mørkere når det er stille */
  sluk?: boolean; lamper?: { valgte: string[]; lagret: unknown; husk: (v: unknown) => void };
  children?: ReactNode;
};

export function Lysshow({ b, h, stil, farger, vilt, mikrofon, spiller, omslag, omslagFarger, sluk = true, lamper, children }: ShowProps) {
  const rolig = useRolig(), [stille, settStille] = useState(false);
  const d = useDrift(mikrofon, spiller, vilt, rolig), igang = mikrofon ? !stille : spiller, gaar = igang && !rolig;
  const f = farger === 'omslag' ? (omslagFarger && omslagFarger.length > 1 ? omslagFarger : PALETTER.nordlys) : PALETTER[farger] ?? PALETTER.nordlys;
  const dempet = useRef(new Animated.Value(1)).current;
  useEffect(() => { Animated.timing(dempet, { toValue: igang || !sluk ? 1 : 0.22, duration: 2500, useNativeDriver: true }).start(); }, [igang, sluk]);
  const o = { b, h, d, f, gaar, vilt };
  return (
    <View style={{ width: b, height: h, overflow: 'hidden', backgroundColor: '#05060F' }}>
      {mikrofon ? <Horer d={d} vilt={vilt} rolig={rolig} stille={settStille} /> : null}
      {lamper && igang ? <Lamper farger={f} {...lamper} /> : null}
      <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { opacity: dempet }]} accessibilityElementsHidden>
        <LinearGradient colors={['#0A0C22', '#150B2B']} style={StyleSheet.absoluteFill} />
        {/* Fargene fra omslaget kommer av seg selv når bildet ligger uskarpt bak */}
        {farger === 'omslag' && omslag && stil !== 'nordlys' && stil !== 'tog' ? <><Image source={{ uri: omslag }} style={StyleSheet.absoluteFill} contentFit="cover" blurRadius={60} /><View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(5,6,15,.66)' }]} /></> : null}
        {stil === 'soyler' ? <Soyler {...o} /> : stil === 'bolger' ? <Bolger {...o} /> : stil === 'partikler' ? <Partikler {...o} /> : stil === 'sirkel' ? <Sirkel {...o} omslag={omslag} /> : stil === 'ringer' ? <Ringer {...o} /> : stil === 'tog' ? <Tog {...o} /> : stil === 'flyt' ? <Flyt {...o} /> : <Nordlys {...o} />}
      </Animated.View>
      {children}
    </View>
  );
}
