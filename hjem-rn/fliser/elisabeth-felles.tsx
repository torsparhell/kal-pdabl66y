import * as Haptics from 'expo-haptics';
import { createContext, type ReactNode, useContext, useEffect, useRef, useState } from 'react';
import { Animated, type LayoutChangeEvent, Pressable, ScrollView, StyleSheet, type TextProps, View, type ViewStyle } from 'react-native';
import Svg, { Circle, Defs, G, LinearGradient, Path, RadialGradient, Rect, Stop } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { Ikon as Symbol, T } from '../felles';
import { useKilde, utfor } from './data';
import type { FlisProps } from './typer';

// Felles for Gjøry-flisene og Elisabeths egne fliser: farger, tegninger, ramme, knapper, hele rader og angreboble.

// ---------- Farger ----------
export type Stil = { bak: string; kort: string; kort2: string; aksent: string; paAksent: string; aksent2: string; tekst: string; dempet: string; linje: string; mork: boolean; skog?: boolean };
/** De samme fargene som i appene hennes (elisabeth-felles/Tema.kt) */
export const TEMA: Record<string, Stil> = {
  CREEPY_CUTE: { bak: '#05070F', kort: '#141A31', kort2: '#232B52', aksent: '#C4263F', paAksent: '#FFF4F5', aksent2: '#7C95E8', tekst: '#F5ECF0', dempet: '#C3BFD6', linje: '#2A335C', mork: true, skog: true },
  SOT_GOTH: { bak: '#0C0810', kort: '#1C1224', kort2: '#331F40', aksent: '#FFA8D8', paAksent: '#3A0A2C', aksent2: '#C8A0FF', tekst: '#F6E4F2', dempet: '#C6A9C2', linje: '#3A2548', mork: true },
  MORK_LIME: { bak: '#121417', kort: '#1D2126', kort2: '#2F353D', aksent: '#C6F432', paAksent: '#121417', aksent2: '#9FE1CB', tekst: '#F2F4F5', dempet: '#A2A9B1', linje: '#363C45', mork: true },
  LYST: { bak: '#F6F7F2', kort: '#FFFFFF', kort2: '#E3E8DA', aksent: '#4E6B00', paAksent: '#FFFFFF', aksent2: '#0F6E56', tekst: '#15181B', dempet: '#525961', linje: '#D3D8CB', mork: false },
  KAWAII: { bak: '#0C0810', kort: '#1C1224', kort2: '#38224A', aksent: '#FFA8D8', paAksent: '#4A0A38', aksent2: '#D8B8F0', tekst: '#F6E4F2', dempet: '#DEC4DA', linje: '#38224A', mork: true },
  HALLOWEEN: { bak: '#0A0710', kort: '#191122', kort2: '#32224A', aksent: '#FFA64D', paAksent: '#3C1C00', aksent2: '#B890F0', tekst: '#F2E8F6', dempet: '#D4C4DC', linje: '#32224A', mork: true },
  STJERNE: { bak: '#0A0E24', kort: '#161C3E', kort2: '#2A3256', aksent: '#B8C4FF', paAksent: '#0F1A5C', aksent2: '#D8B8F8', tekst: '#E4E6F8', dempet: '#C4C8E0', linje: '#2A3256', mork: true },
  LILLA: { bak: '#130F18', kort: '#1F1A26', kort2: '#352E40', aksent: '#D0B8F0', paAksent: '#2F1458', aksent2: '#E8B8D0', tekst: '#E8E0EC', dempet: '#CBC3D0', linje: '#352E40', mork: true },
  GROENN: { bak: '#F7FBF1', kort: '#FFFFFF', kort2: '#DDE6D5', aksent: '#3B6939', paAksent: '#FFFFFF', aksent2: '#39656B', tekst: '#181D17', dempet: '#424940', linje: '#C2C9BD', mork: false },
};
const StilCtx = createContext<Stil>(TEMA.CREEPY_CUTE);
export const useStil = () => useContext(StilCtx);
/** Andre farger på en del av flisa, for eksempel hvitt på fargen til et rom */
export const StilPaa = ({ stil, children }: { stil: Stil; children: ReactNode }) => <StilCtx.Provider value={stil}>{children}</StilCtx.Provider>;

export function mork(hex: string, f: number) { return '#' + [1, 3, 5].map((i) => Math.max(0, Math.min(255, Math.round(parseInt(hex.slice(i, i + 2), 16) * f))).toString(16).padStart(2, '0')).join(''); }

// ---------- Tekst ----------
/** Rutene har faste mål, så teksten følger bare litt med på skriftstørrelsen i systemet */
export function Tx({ str = 17, vekt = '500', svak, midt, farge, style, ...p }: TextProps & { str?: number; vekt?: '400' | '500' | '600' | '700' | '800'; svak?: boolean; midt?: boolean; farge?: string }) {
  const s = useStil();
  return <T maxFontSizeMultiplier={str > 24 ? 1 : 1.1} {...p} style={[{ fontSize: str, lineHeight: Math.round(str * 1.2), fontWeight: vekt, color: farge ?? (svak ? s.dempet : s.tekst), textAlign: midt ? 'center' : undefined, fontVariant: str > 24 ? ['tabular-nums'] : undefined }, style]} />;
}
export function Ikon({ navn, str = 20, farge }: { navn: string; str?: number; farge?: string }) { return <Symbol navn={navn} str={str} farge={farge ?? useStil().tekst} />; }

// ---------- Tid ----------
const DAG = 86400000;
const to = (n: number) => String(n).padStart(2, '0');
export const isoDag = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${to(d.getMonth() + 1)}-${to(d.getDate())}`; };
/** Dagnummer: hele dager, uavhengig av sommertid */
export const nr = (iso: string) => { const [a, m, d] = iso.slice(0, 10).split('-').map(Number); return Math.round(Date.UTC(a, m - 1, d) / DAG); };
export const fraNr = (n: number) => new Date(n * DAG).toISOString().slice(0, 10);
export const pluss = (iso: string, n: number) => fraNr(nr(iso) + n);
export const klokka = (ms: number) => { const d = new Date(ms); return `${to(d.getHours())}.${to(d.getMinutes())}`; };
/** Uke etter norsk kalender */
export const uke = (iso: string) => { const t = nr(iso) + 3 - ukedagNr(iso), a = Number(fraNr(t).slice(0, 4)); return Math.floor((t - Math.round(Date.UTC(a, 0, 1) / DAG)) / 7) + 1; };
const UKEDAG = ['mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag', 'søndag'];
export const MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
/** 0 = mandag */
export const ukedagNr = (iso: string) => (((nr(iso) + 3) % 7) + 7) % 7;
export const ukedag = (iso: string) => UKEDAG[ukedagNr(iso)];
export const mandag = (iso: string) => pluss(iso, -ukedagNr(iso));
export const datoTekst = (iso: string) => `${Number(iso.slice(8, 10))}. ${MND[Number(iso.slice(5, 7)) - 1]}`;
/** «i dag», «i går», «fredag», «9. januar» */
export function naar(iso: string, idag: string) { const n = nr(iso) - nr(idag); return n === 0 ? 'i dag' : n === -1 ? 'i går' : n === 1 ? 'i morgen' : Math.abs(n) < 7 ? ukedag(iso) : datoTekst(iso); }
export const Stor = (t: string) => t.charAt(0).toUpperCase() + t.slice(1);
export const tallTekst = (x: number, des = 1) => String(Math.round(x * 10 ** des) / 10 ** des).replace('.', ',').replace(/\B(?=(\d{3})+(?!\d))/g, x >= 1000 ? '\u00a0' : '');

// ---------- Valg ----------
export const valgt = (p: FlisProps, id: string, std: string) => (typeof p.valg[id] === 'string' && p.valg[id] ? (p.valg[id] as string) : std);
export const bryter = (p: FlisProps, id: string, std: boolean) => (typeof p.valg[id] === 'boolean' ? (p.valg[id] as boolean) : std);
export type Form = 'liten' | 'bred' | 'hoy' | 'midt' | 'stor';
export const form = (p: FlisProps): Form => (p.stor ? 'stor' : p.h === 1 ? (p.b === 1 ? 'liten' : 'bred') : p.b === 1 ? 'hoy' : 'midt');

// ---------- Skjermen ----------
/** Er det ikke kjent hvem som er her, er svaret «ikke Elisabeth»: private fliser holder seg lukket. */
export function useSkjerm() { const s = useKilde('skjerm').data; return { kjent: !!s, profil: s?.profil ?? 'Tor', naer: !!s?.naer, besok: !!s?.besok }; }

// ---------- Tegningene (egne, ingen kjente figurer) ----------
export const HJERTE = 'M12 21C5 15 1 11 1 6.600C1 3 4 1 6.800 1C9 1 11 2.300 12 4.300C13 2.300 15 1 17.200 1C20 1 23 3 23 6.600C23 11 19 15 12 21Z';
export const FLAGGERMUS = 'M0 3Q7 0 11 6L13 2.500L15 4.500L17 2.500L19 6Q23 0 30 3Q26 6 26 11Q21 8 18.500 13L15 17L11.500 13Q9 8 4 11Q4 6 0 3Z';
export const Hjerte = ({ str = 14, farge, tom }: { str?: number; farge: string; tom?: boolean }) => <Svg width={str} height={str} viewBox="0 0 24 22" style={{ flexShrink: 0 }}><Path d={HJERTE} fill={tom ? 'none' : farge} stroke={farge} strokeWidth={tom ? 2 : 0} transform={tom ? 'translate(1.2 1.1) scale(.9)' : undefined} /></Svg>;
export const Flaggermus = ({ str = 24, farge }: { str?: number; farge: string }) => <Svg width={str} height={str * 0.58} viewBox="0 0 30 17.5"><Path d={FLAGGERMUS} fill={farge} /></Svg>;

/** Liten flaggermus med store øyne og hoggtenner, samme tegning som i appene hennes */
export function Chibi({ str, tone = 0 }: { str: number; tone?: number }) {
  const [v, k] = [['#5566AE', '#323D73'], ['#7284D2', '#46549A'], ['#3E4D93', '#252C58']][tone % 3];
  const vinge = 'M30 -10Q75 -85 100 -20Q82 5 70 35Q55 10 40 35Q35 15 25 30Z', ore = 'M18 -35L34 -78L42 -30Z';
  return (
    <Svg width={str} height={str * 0.7} viewBox="-102 -84 204 143">
      {[1, -1].map((s) => <G key={s} transform={`scale(${s} 1)`}><Path d={vinge} fill={v} /><Path d={ore} fill={k} /></G>)}
      <Circle cx={0} cy={2} r={46} fill={k} />
      {[1, -1].map((s) => <G key={s} transform={`scale(${s} 1)`}><Circle cx={20} cy={-2} r={13.5} fill="#fff" /><Circle cx={20} cy={-1} r={8} fill="#C4263F" /><Circle cx={33} cy={20} r={7} fill="#FF8FA3" opacity={0.65} /><Path d="M5.500 22H12.500L9 34Z" fill="#fff" /></G>)}
    </Svg>
  );
}
/** Søt hodeskalle med sløyfe */
export function Skalle({ str, ben, hull, sloyfe }: { str: number; ben: string; hull: string; sloyfe: string }) {
  return (
    <Svg width={str} height={str} viewBox="-120 -140 250 270">
      <Circle r={100} fill={ben} /><Rect x={-62} y={35} width={124} height={85} rx={30} fill={ben} />
      <Circle cx={-38} cy={8} r={30} fill={hull} /><Circle cx={38} cy={8} r={30} fill={hull} /><Circle cx={-30} cy={0} r={9} fill={ben} /><Circle cx={46} cy={0} r={9} fill={ben} />
      <Path d="M0 32L-10 48L10 48Z" fill={hull} /><Path d="M-22 84V112M0 84V112M22 84V112" stroke={hull} strokeWidth={7} strokeLinecap="round" />
      <Path d="M55 -78L0 -112V-44ZM55 -78L112 -112V-44Z" fill={sloyfe} strokeLinejoin="round" stroke={sloyfe} strokeWidth={10} /><Circle cx={55} cy={-78} r={17} fill={hull} />
    </Svg>
  );
}

/** Natt bak innholdet: stjerner, måne og granskog. Rolig nok til at teksten kan leses. */
function Skog({ b, h, maane }: { b: number; h: number; maane?: boolean }) {
  let s = 12345;
  const r = () => { s = (s * 1103515245 + 12345) % 2147483648; return (s % 10000) / 10000; };
  const stjerner = Array.from({ length: Math.round((b * h) / 11000) }, () => [r() * b, r() * h * 0.7, 0.6 + r() * 1.1, 0.3 + r() * 0.5]);
  const trehoyde = Math.min(90, h * 0.24);
  const trar = (bunn: number, hoyde: number, bredde: number) => {
    let d = `M0 ${h}V${bunn}`;
    for (let x = -bredde / 2; x < b + bredde; x += bredde * 0.62) { const th = hoyde * (0.6 + r() * 0.5), w = bredde * 0.5; d += `L${x - w} ${bunn}L${x - w * 0.45} ${bunn - th * 0.45}L${x - w * 0.62} ${bunn - th * 0.45}L${x} ${bunn - th}L${x + w * 0.62} ${bunn - th * 0.45}L${x + w * 0.45} ${bunn - th * 0.45}L${x + w} ${bunn}`; }
    return d + `L${b} ${h}Z`;
  };
  // Månen står i tittellinja, aldri bak tekst
  const mr = h > 600 ? 24 : 13, mx = b - (h > 600 ? 104 : 66), my = h > 600 ? 40 : 25;
  return (
    <Svg width={b} height={h} style={StyleSheet.absoluteFill}>
      <Defs>
        <LinearGradient id="natt" x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor="#04050C" /><Stop offset=".5" stopColor="#0A1230" /><Stop offset="1" stopColor="#18234F" /></LinearGradient>
        <RadialGradient id="glod"><Stop offset="0" stopColor="#F2E8C8" stopOpacity={0.3} /><Stop offset="1" stopColor="#F2E8C8" stopOpacity={0} /></RadialGradient>
      </Defs>
      <Rect width={b} height={h} fill="url(#natt)" />
      {stjerner.map(([x, y, st, o], i) => <Circle key={i} cx={x} cy={y} r={st} fill="#F5EFD8" opacity={o} />)}
      {maane ? <G><Circle cx={mx} cy={my} r={mr * 2.4} fill="url(#glod)" /><Circle cx={mx} cy={my} r={mr} fill="#D9D2B8" /><Circle cx={mx - mr * 0.35} cy={my - mr * 0.25} r={mr * 0.2} fill="#BDB495" /><Circle cx={mx + mr * 0.3} cy={my + mr * 0.2} r={mr * 0.13} fill="#BDB495" /></G> : null}
      <Path d={trar(h - trehoyde * 0.28, trehoyde, 44)} fill="#0B1126" /><Path d={trar(h - trehoyde * 0.05, trehoyde * 0.75, 36)} fill="#020308" />
    </Svg>
  );
}
/** Pynten i de andre temaene: svake hjerter og flaggermus i hjørnene, aldri under teksten i midten */
function Pynt({ b, h, s }: { b: number; h: number; s: Stil }) {
  const st: [number, number, number, boolean][] = [[b - 78, h - 46, 58, true], [b * 0.46, 6, 30, true], [10, h - 26, 18, false], [b - 24, h * 0.45, 14, false]];
  return <Svg width={b} height={h} style={StyleSheet.absoluteFill}>{st.map(([x, y, w, f], i) => <Path key={i} d={f ? FLAGGERMUS : HJERTE} fill={i % 2 ? s.aksent2 : s.aksent} opacity={s.mork ? 0.16 : 0.1} transform={`translate(${x} ${y}) scale(${w / (f ? 30 : 24)})`} />)}</Svg>;
}

/** Figuren til temaet: flaggermusa i creepy-cute, ellers skallen med sløyfe */
export function Pynteskalle({ str, sloyfe }: { str: number; sloyfe?: string }) { const s = useStil(); return s.skog ? <Chibi str={str * 1.2} /> : <Skalle str={str} ben={s.mork ? s.tekst : '#FFFFFF'} hull={s.mork ? s.bak : s.tekst} sloyfe={sloyfe ?? s.aksent} />; }

// ---------- Boble med Angre ----------
type Boble = { tekst: string; angre?: () => void; knapp?: string };
export type Gjor = { boble: Boble | null; vis: (b: Boble | null) => void; kjor: (tekst: string, handling: string, data?: Record<string, unknown>, angre?: () => void) => Promise<boolean> };
export function useGjor(): Gjor {
  const [boble, vis] = useState<Boble | null>(null), lever = useRef(true);
  useEffect(() => { lever.current = true; return () => { lever.current = false; }; }, []);
  useEffect(() => { if (!boble) return; const u = setTimeout(() => vis(null), boble.knapp ? 12000 : 7000); return () => clearTimeout(u); }, [boble]);
  const kjor: Gjor['kjor'] = async (tekst, handling, data = {}, angre) => {
    Haptics.selectionAsync();
    const k = await utfor(handling, data);
    if (lever.current) vis(k.ok ? (tekst ? { tekst, angre: angre ?? k.angre } : null) : { tekst: 'Ble ikke lagret', knapp: 'Prøv igjen', angre: () => { kjor(tekst, handling, data, angre); } });
    return k.ok;
  };
  return { boble, vis, kjor };
}

// ---------- Ramma ----------
export function Ramme({ p, stil, tittel, ikon, g, pynt = true, hoyre, children }: { p: FlisProps; stil: Stil; tittel: string; ikon?: ReactNode; g?: Gjor; pynt?: boolean; hoyre?: ReactNode; children: ReactNode }) {
  const egen = typeof p.valg.navn === 'string' && p.valg.navn.trim() ? p.valg.navn.trim() : tittel;
  return (
    <StilCtx.Provider value={stil}>
      <View style={[f.flate, { backgroundColor: stil.bak, padding: p.stor ? 24 : 14, gap: p.stor ? 16 : 6 }]}>
        {pynt ? <View style={StyleSheet.absoluteFill} pointerEvents="none">{stil.skog ? <Skog b={p.bredde} h={p.hoyde} maane={p.visTittel} /> : <Pynt b={p.bredde} h={p.hoyde} s={stil} />}</View> : null}
        {p.visTittel || (hoyre && p.stor) ? (
          <View style={[f.rad, { minHeight: 20, marginRight: p.stor ? 52 : 34 }]}>
            {p.visTittel ? <>{ikon ?? <Hjerte str={15} farge={stil.aksent} />}<Tx str={p.stor ? 20 : 15} vekt="700" svak style={{ flexShrink: 1 }}>{egen.toUpperCase()}</Tx></> : null}
            {hoyre && p.stor ? <View style={{ flex: 1, alignItems: 'flex-end' }}>{hoyre}</View> : null}
          </View>
        ) : null}
        <View style={{ flex: 1, minHeight: 0, gap: p.stor ? 14 : 8 }}>{children}</View>
        {g?.boble ? <BobleVis {...g.boble} lukk={() => g.vis(null)} /> : null}
      </View>
    </StilCtx.Provider>
  );
}
function BobleVis({ tekst, angre, knapp, lukk }: Boble & { lukk: () => void }) {
  return (
    <Pressable onPress={() => {}} accessible={false} style={f.boble} accessibilityLiveRegion="polite">
      <Tx str={16} vekt="600" farge="#fff" style={{ flex: 1 }}>{tekst}</Tx>
      {angre ? <Pressable onPress={() => { lukk(); angre(); }} accessibilityRole="button" accessibilityLabel={knapp ?? 'Angre'} style={({ pressed }) => [f.knapp, { backgroundColor: 'rgba(255,255,255,.2)' }, pressed && { opacity: 0.6 }]}><Ikon navn={knapp ? 'arrow.clockwise' : 'arrow.uturn.backward'} str={17} farge="#fff" /><Tx str={16} vekt="700" farge="#fff">{knapp ?? 'Angre'}</Tx></Pressable> : null}
    </Pressable>
  );
}

// ---------- Knapper ----------
export function Kn({ tekst, ikon, trykk, sterk, paa, stor, fyll, av, navn, stil }: { tekst?: string; ikon?: string; trykk: () => void; sterk?: boolean; paa?: boolean; stor?: boolean; fyll?: boolean; av?: boolean; navn?: string; stil?: ViewStyle }) {
  const s = useStil(), full = sterk || paa, fg = full ? s.paAksent : s.tekst;
  return (
    <Pressable onPress={trykk} disabled={av} accessibilityRole="button" accessibilityLabel={navn ?? tekst} accessibilityState={{ selected: paa, disabled: av }}
      style={({ pressed }) => [f.knapp, { backgroundColor: full ? s.aksent : s.kort2 }, stor && { minHeight: 60, borderRadius: 30, paddingHorizontal: 22 }, !tekst && { width: stor ? 60 : 44, paddingHorizontal: 0 }, fyll && { flex: 1 }, (pressed || av) && { opacity: 0.5 }, stil]}>
      {ikon ? <Ikon navn={ikon} str={stor ? 24 : 18} farge={fg} /> : null}
      {tekst ? <Tx str={stor ? 20 : 16} vekt="700" midt farge={fg} style={{ flexShrink: 1 }}>{tekst}</Tx> : null}
    </Pressable>
  );
}
export const Rad = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[f.rad, stil]}>{children}</View>;
export const Kort = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[f.kort, { backgroundColor: useStil().kort }, stil]}>{children}</View>;

/** Et hjerte som fylles når det er gjort */
export function HjerteKryss({ tekst, under, paa, trykk, hoyre, str = 18, merke }: { tekst: string; under?: string; paa: boolean; trykk?: () => void; hoyre?: ReactNode; str?: number; merke?: ReactNode }) {
  const s = useStil();
  return (
    <Pressable onPress={trykk} disabled={!trykk} accessibilityRole="checkbox" accessibilityState={{ checked: paa }} accessibilityLabel={tekst} style={({ pressed }) => [f.rad, f.kryss, { backgroundColor: paa ? s.kort2 : s.kort, gap: 10 }, pressed && { opacity: 0.6 }]}>
      <Hopp ved={paa}>{merke ?? <Hjerte str={24} farge={s.aksent} tom={!paa} />}</Hopp>
      <View style={{ flex: 1 }}><Tx str={str} vekt="600" svak={paa}>{tekst}</Tx>{under ? <Tx str={15} svak>{under}</Tx> : null}</View>
      {hoyre}
    </Pressable>
  );
}

// ---------- Hele rader ----------
/** Bare hele rader, i én eller flere spalter. Det som ikke får plass, tegnes ikke. Et trykk i flisa viser alt. */
export function Rader({ rader, p, kol = 1, luft = 6, hele }: { rader: { id: string; rad: ReactNode }[]; p: FlisProps; kol?: number; luft?: number; /** Hele rader også når flisa er stor, i stedet for rulling */ hele?: boolean }) {
  const [flate, settFlate] = useState({ b: 0, h: 0 }), [h, settH] = useState<Record<string, number>>({});
  if (p.stor && kol === 1 && !hele) return <ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: luft, flexGrow: 1 }} showsVerticalScrollIndicator={false}>{rader.map((r) => <View key={r.id} style={{ flexGrow: 1, maxHeight: rader.length < 8 ? 112 : undefined, justifyContent: 'center' }}>{r.rad}</View>)}</ScrollView>;
  const alle = rader.slice(0, 14 * kol), sb = (flate.b - 12 * (kol - 1)) / kol, klar = flate.h > 0 && alle.every((r) => h[r.id] !== undefined);
  const spalter: (typeof rader)[] = [], per = Math.ceil(alle.length / kol), hoyd = (sp: typeof rader) => sp.reduce((x, r) => x + (h[r.id] ?? 0), 0) + luft * (sp.length - 1);
  let i = 0;
  // Får alt plass, deles det likt mellom spaltene
  const likt = kol > 1 && klar ? Array.from({ length: kol }, (_, n) => alle.slice(n * per, (n + 1) * per)).filter((x) => x.length) : [];
  if (likt.length && likt.every((x) => hoyd(x) <= flate.h + 1)) { spalter.push(...likt); i = alle.length; }
  while (klar && spalter.length < kol && i < alle.length) {
    const sp: typeof rader = []; let sum = 0;
    while (i < alle.length) { const n = sum + h[alle[i].id] + (sp.length ? luft : 0); if (n > flate.h + 1) break; sum = n; sp.push(alle[i++]); }
    if (!sp.length) break;
    spalter.push(sp);
  }
  const brukt = (sp: typeof rader) => sp.reduce((x, r) => x + h[r.id], 0);
  return (
    <View style={{ flex: 1, minHeight: 0, flexDirection: 'row', gap: 12, overflow: 'hidden' }} onLayout={(e: LayoutChangeEvent) => { const { width: b, height } = e.nativeEvent.layout; if (Math.abs(b - flate.b) > 0.5 || Math.abs(height - flate.h) > 0.5) settFlate({ b, h: height }); }}>
      {flate.b ? <View style={{ position: 'absolute', opacity: 0, width: sb, left: 0, top: 0 }} pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants">
        {alle.map((r) => <View key={r.id} onLayout={(e) => { const v = Math.ceil(e.nativeEvent.layout.height); settH((x) => (x[r.id] === v ? x : { ...x, [r.id]: v })); }}>{r.rad}</View>)}
      </View> : null}
      {spalter.map((sp, n) => { const ekstra = Math.max(0, (flate.h - brukt(spalter[0].length > sp.length ? spalter[0] : sp) - luft * (Math.max(sp.length, spalter[0].length) - 1)) / Math.max(sp.length, spalter[0].length)); return <View key={n} style={{ width: sb, gap: luft }}>{sp.map((r) => <View key={r.id} style={{ minHeight: h[r.id] + Math.min(ekstra, 44), justifyContent: 'center' }}>{r.rad}</View>)}</View>; })}
    </View>
  );
}
export function Spalter({ children }: { children: ReactNode }) { return <View style={{ flex: 1, flexDirection: 'row', gap: 24, minHeight: 0 }}>{children}</View>; }
export function Spalte({ tittel, del = 1, children }: { tittel?: string; del?: number; children: ReactNode }) { return <View style={{ flex: del, minWidth: 0, minHeight: 0, gap: 12 }}>{tittel ? <Tx str={18} vekt="700" svak>{tittel}</Tx> : null}{children}</View>; }

/** Lite å vise: én tegning og kort tekst, samme plass som innholdet ellers */
export function Rolig({ p, bilde, hode, under, children }: { p: FlisProps; bilde?: ReactNode; hode: string; under?: string; children?: ReactNode }) {
  const lav = p.h === 1 && !p.stor;
  return (
    <View style={{ flex: 1, flexDirection: lav ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: lav ? 14 : 14 }}>
      {bilde}
      <View style={lav ? { flex: 1, gap: 4 } : { alignItems: 'center', gap: 6, maxWidth: 460 }}><Tx str={p.stor ? 30 : lav ? 19 : 22} vekt="700" midt={!lav}>{hode}</Tx>{under ? <Tx str={p.stor ? 20 : lav ? 15 : 17} svak midt={!lav}>{under}</Tx> : null}{lav && p.b === 1 && children ? <View style={f.rad}>{children}</View> : null}</View>
      {lav && p.b === 1 ? null : children}
    </View>
  );
}

// ---------- Figurer ----------
export function Ring({ andel, str, tykk = 10, farge, spor, children }: { andel: number; str: number; tykk?: number; farge?: string; spor?: string; children?: ReactNode }) {
  const s = useStil(), r = (str - tykk) / 2, o = 2 * Math.PI * r, a = Math.max(0, Math.min(1, andel || 0));
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} style={StyleSheet.absoluteFill}><Circle cx={str / 2} cy={str / 2} r={r} stroke={spor ?? s.kort2} strokeWidth={tykk} fill={s.kort} />{a > 0 ? <Circle cx={str / 2} cy={str / 2} r={r} stroke={farge ?? s.aksent} strokeWidth={tykk} fill="none" strokeLinecap="round" strokeDasharray={`${o * a} ${o}`} transform={`rotate(-90 ${str / 2} ${str / 2})`} /> : null}</Svg>
      {children}
    </View>
  );
}
/** Stolper med navn under. `verdi` skrives over den siste, eller over alle når det er plass. */
export function Stolper({ data, verdi, farge, maal, alle, str = 15 }: { data: { id: string; navn: string; v: number; naa?: boolean }[]; verdi: (v: number) => string; farge?: string; maal?: number; alle?: boolean; str?: number }) {
  const s = useStil(), [h, sett] = useState(0), topp = Math.max(1e-9, maal ?? 0, ...data.map((d) => d.v)), plass = Math.max(0, h - str * 1.3 * 2 - 6);
  return (
    <View style={{ flex: 1, minHeight: 0, flexDirection: 'row', alignItems: 'flex-end', gap: 6 }} onLayout={(e) => sett(e.nativeEvent.layout.height)}>
      {h && maal ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, bottom: str * 1.3 + 3 + (plass * maal) / topp, borderTopWidth: 1.5, borderStyle: 'dashed', borderColor: s.dempet }} /> : null}
      {h ? data.map((d) => <View key={d.id} style={{ flex: 1, alignItems: 'center', gap: 3 }}>
        {(alle || d.naa) && d.v > 0 ? <Tx str={str} vekt="700" midt numberOfLines={1} style={{ marginHorizontal: -14 }}>{verdi(d.v)}</Tx> : null}
        <View style={{ width: '78%', maxWidth: 64, height: d.v > 0 ? Math.max(5, (plass * d.v) / topp) : 3, borderTopLeftRadius: 8, borderTopRightRadius: 8, backgroundColor: d.v > 0 ? (d.naa ? farge ?? s.aksent : s.aksent2) : s.kort2 }} />
        <Tx str={str} svak={!d.naa} vekt={d.naa ? '700' : '500'} midt numberOfLines={1}>{d.navn}</Tx>
      </View>) : null}
    </View>
  );
}
/** Et lite hopp når `ved` endrer seg. Av når «Reduser bevegelse» er på. */
export function Hopp({ ved, children }: { ved: unknown; children: ReactNode }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(1)).current, forste = useRef(true);
  useEffect(() => {
    if (forste.current) { forste.current = false; return; }
    if (rolig) return;
    v.setValue(0.75);
    const a = Animated.spring(v, { toValue: 1, friction: 4, tension: 120, useNativeDriver: true });
    a.start();
    return () => { a.stop(); v.setValue(1); };
  }, [ved]);
  return <Animated.View style={{ transform: [{ scale: v }] }}>{children}</Animated.View>;
}

const f = StyleSheet.create({
  flate: { flex: 1, borderRadius: 28, borderCurve: 'continuous', overflow: 'hidden' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6, paddingHorizontal: 14, paddingVertical: 4, minHeight: 44, borderRadius: 22 },
  kort: { borderRadius: 20, borderCurve: 'continuous', padding: 16, gap: 8 },
  kryss: { minHeight: 48, flexGrow: 1, borderRadius: 18, borderCurve: 'continuous', paddingHorizontal: 12, paddingVertical: 6 },
  boble: { position: 'absolute', left: 8, right: 8, bottom: 8, minHeight: 56, flexDirection: 'row', alignItems: 'center', gap: 10, paddingLeft: 18, paddingRight: 6, borderRadius: 28, backgroundColor: 'rgba(28,28,30,.97)' },
});
