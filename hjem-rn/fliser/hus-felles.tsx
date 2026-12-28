import * as Haptics from 'expo-haptics';
import { LinearGradient } from 'expo-linear-gradient';
import { type ReactNode, useEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import { Animated, type LayoutChangeEvent, PanResponder, Pressable, ScrollView, StyleSheet, type TextProps, useColorScheme, View, type ViewStyle } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import { Ikon, T } from '../felles';
import { type Enhet, type Kilde, type Kvittering, useKilde, utfor } from './data';
import type { FlisProps, Valg } from './typer';

// Felles for flisene fra Home Assistant: enhetene med norske navn på tilstandene, svar med en gang når noe trykkes, ramme og knapper.

export { Ikon };
export const SVAK = 'rgba(255,255,255,.82)';
export const FLATE = 'rgba(255,255,255,.16)';
/** Oransje i stedet for rødt når noe trenger ham */
export const OBS = '#FFD27A', GOD = '#B9F5C8';

export function Tx({ str = 17, vekt = '500', svak, midt, style, ...p }: TextProps & { str?: number; vekt?: '400' | '500' | '600' | '700' | '800'; svak?: boolean; midt?: boolean }) {
  return <T maxFontSizeMultiplier={str > 26 ? 1 : 1.1} {...p} style={[{ fontSize: str, lineHeight: Math.round(str * 1.2), fontWeight: vekt, color: svak ? SVAK : '#fff', textAlign: midt ? 'center' : undefined, fontVariant: ['tabular-nums'] }, style]} />;
}

// ---------- Enhetene ----------
/** `hus` har flere slag enn i data.ts. De nye står i KILDER-hus.md. */
export type HusEnhet = Omit<Enhet, 'slag'> & { slag: Enhet['slag'] | 'uttak' | 'bevegelse' | 'person' | 'tv' | 'lydbok' };
const BORTE = ['unavailable', 'unknown', 'none', ''];
export const svarer = (e?: HusEnhet): e is HusEnhet => !!e && !BORTE.includes(String(e.tilstand ?? '').toLowerCase());
export const SVARER_IKKE = 'Svarer ikke nå';
export const attr = (e: HusEnhet | undefined, k: string): number | undefined => {
  const v = e?.attr?.[k], n = typeof v === 'string' && v.trim() ? Number(v) : v;
  return typeof n === 'number' && Number.isFinite(n) ? n : undefined;
};
export const tekstAttr = (e: HusEnhet | undefined, k: string) => (typeof e?.attr?.[k] === 'string' && (e.attr[k] as string).trim() ? (e.attr[k] as string).trim() : undefined);
/** Måleren som tall. Ukjent og utilgjengelig gir undefined, aldri 0. */
export const maalt = (e?: HusEnhet) => { if (!svarer(e)) return undefined; const n = Number(e.tilstand); return Number.isFinite(n) ? n : undefined; };
const AV = ['off', 'idle', 'standby', 'docked', 'paused', 'closed'];
export const paaNa = (e: HusEnhet) => svarer(e) && !AV.includes(e.tilstand);
export const erTv = (e: HusEnhet) => e.slag === 'tv' || (e.slag === 'musikk' && e.attr.device_class === 'tv');
/** Plantelys følger sin egen plan og tas aldri med når lysene slås av samlet */
export const erPlantelys = (e: HusEnhet) => /plant|vekstlys|grow/i.test(`${e.id} ${e.navn}`);
/** Uttak som alltid skal stå på: de kan aldri slås av herfra, heller ikke når de er valgt */
export const alltidPaa = (e: HusEnhet) => /frys|kjøl|kjol|fridge|freezer|ruter|router|modem|nettverk|server|alarm|(^|[ ._])(nas|wifi|poe)([ ._]|$)/i.test(`${e.id} ${e.navn}`);
/** Målere av ett slag. Enheten etter device_class; mangler den, teller navnet på måleren. */
export const malere = (hus: HusEnhet[], klasse: string, ord?: RegExp) => hus.filter((e) => e.slag === 'maler' && (e.attr.device_class === klasse || (!!ord && ord.test(e.id))));
const etternavn = (id: string) => id.slice(id.indexOf('.') + 1);
/** Målerne som hører til en enhet: vacuum.x har sensor.x_battery_level osv. */
export const tilhorer = (hus: HusEnhet[], e: HusEnhet | undefined, del: string) => (e ? hus.find((m) => m.slag === 'maler' && etternavn(m.id) === `${etternavn(e.id)}_${del}`) : undefined);

// Det han nettopp trykket, vises med en gang og gjelder til Home Assistant svarer (eller i 20 sekunder)
type Foran = { tilstand?: string; attr?: Record<string, unknown>; ved: string; tid: number };
let foran: Record<string, Foran> = {};
const lyttere = new Set<() => void>();
const settForan = (f: typeof foran) => { foran = f; lyttere.forEach((l) => l()); };
const avtrykk = (e?: HusEnhet) => (e ? `${e.tilstand}|${JSON.stringify(e.attr)}` : '');
const FORAN_TID = 20000;

export type Hus = { kilde: Kilde<HusEnhet[]>; alle: HusEnhet[]; klar: boolean };
export function useHus(): Hus {
  const kilde = useKilde('hus') as unknown as Kilde<HusEnhet[]>;
  const f = useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => foran);
  const alle = useMemo(() => (kilde.data ?? []).map((e) => { const x = f[e.id]; return x && x.ved === avtrykk(e) && Date.now() - x.tid < FORAN_TID ? { ...e, tilstand: x.tilstand ?? e.tilstand, attr: { ...e.attr, ...x.attr } } : e; }), [kilde.data, f]);
  return { kilde, alle, klar: kilde.status === 'klar' || !!kilde.data };
}
export type Endring = { e: HusEnhet; tilstand?: string; attr?: Record<string, unknown> };
/** Navnet slik det er i Home Assistant, med stor forbokstav */
export const navnet = (e: HusEnhet) => { const n = (e.navn || etternavn(e.id).replace(/_/g, ' ')).trim(); return n.charAt(0).toUpperCase() + n.slice(1); };

// ---------- Boble med Angre, inni flisa ----------
type Boble = { tekst: string; angre?: () => void; knapp?: string };
export type Gjor = {
  boble: Boble | null; vis: (b: Boble | null) => void;
  /** Gjør noe med huset. `vis` er slik enhetene ser ut med en gang; `angre` står i bobla. */
  kjor: (tekst: string | null, handling: string, data: Record<string, unknown>, o?: { ser?: Endring[]; angre?: () => void }) => Promise<Kvittering>;
  /** For det som ikke kan gjøres om: sendes først når bobla er borte, så Angre virker */
  senere: (tekst: string, handling: string, data: Record<string, unknown>, o?: { angret?: () => void }) => void;
};
const VENT = 6000;
export function useGjor(raa: HusEnhet[] = []): Gjor {
  const [boble, settBoble] = useState<Boble | null>(null);
  const lever = useRef(true), venter = useRef<{ send: () => void; u: ReturnType<typeof setTimeout> } | null>(null), siste = useRef(raa);
  siste.current = raa;
  const send = () => { const v = venter.current; venter.current = null; if (v) { clearTimeout(v.u); v.send(); } };
  const vis = (b: Boble | null) => { if (lever.current) settBoble(b); };
  // Lukkes flisa før tida er ute, sendes det som venter
  useEffect(() => { lever.current = true; return () => { lever.current = false; send(); }; }, []);
  useEffect(() => {
    if (!boble) return;
    const u = setTimeout(() => settBoble((b) => (b === boble ? null : b)), boble.knapp ? 12000 : VENT);
    return () => clearTimeout(u);
  }, [boble]);
  const feilet = (k: Kvittering, igjen: () => void) => vis({ tekst: `Det gikk ikke: ${k.feil ?? 'huset svarte ikke'}`, knapp: 'Prøv igjen', angre: igjen });
  const kjor: Gjor['kjor'] = async (tekst, handling, data, o = {}) => {
    Haptics.selectionAsync();
    const tid = Date.now(), ider = (o.ser ?? []).map((x) => x.e.id);
    if (o.ser) settForan({ ...foran, ...Object.fromEntries(o.ser.map((x) => [x.e.id, { tilstand: x.tilstand, attr: x.attr, tid, ved: avtrykk(siste.current.find((r) => r.id === x.e.id)) }])) });
    const slipp = () => { const ny = { ...foran }; for (const id of ider) if (ny[id]?.tid === tid) delete ny[id]; settForan(ny); };
    const k = await utfor(handling, data);
    if (k.ok) { if (ider.length) setTimeout(slipp, FORAN_TID); if (tekst) vis({ tekst, angre: o.angre ?? k.angre }); } else { slipp(); feilet(k, () => { kjor(tekst, handling, data, o); }); }
    return k;
  };
  const senere: Gjor['senere'] = (tekst, handling, data, o = {}) => {
    Haptics.selectionAsync();
    send();
    const gjoer = async () => { const k = await utfor(handling, data); if (!k.ok) { o.angret?.(); feilet(k, () => { gjoer(); }); } };
    venter.current = { send: gjoer, u: setTimeout(send, VENT + 200) };
    vis({ tekst, angre: () => { if (venter.current) clearTimeout(venter.current.u); venter.current = null; o.angret?.(); } });
  };
  return { boble, vis, kjor, senere };
}

// ---------- Tid og tall ----------
const MIN = 60000, TIME = 60 * MIN, DAG = 24 * TIME;
const to = (n: number) => String(n).padStart(2, '0');
export const klokka = (ms: number) => { const d = new Date(ms); return `${to(d.getHours())}.${to(d.getMinutes())}`; };
const MND = ['jan.', 'feb.', 'mars', 'april', 'mai', 'juni', 'juli', 'aug.', 'sep.', 'okt.', 'nov.', 'des.'];
const UKEDAG = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
const dogn = (ms: number) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 12).getTime(); };
const dagerSiden = (na: number, da: number) => Math.round((dogn(na) - dogn(da)) / DAG);
/** «i dag 09.10», «i går 21.40», «fredag 12.05», «3. des.» */
export function nar(ms: number, na: number) {
  const n = dagerSiden(na, ms), d = new Date(ms);
  return n === 0 ? `i dag ${klokka(ms)}` : n === 1 ? `i går ${klokka(ms)}` : n > 1 && n < 7 ? `${UKEDAG[d.getDay()]} ${klokka(ms)}` : `${d.getDate()}. ${MND[d.getMonth()]}`;
}
/** «for 2 dager siden» */
export function siden(ms: number, na: number) {
  const m = Math.floor((na - ms) / MIN);
  if (m < 2) return 'nettopp';
  if (m < 60) return `for ${m} minutter siden`;
  const t = Math.round(m / 60);
  if (t < 24) return t === 1 ? 'for en time siden' : `for ${t} timer siden`;
  const d = Math.max(1, dagerSiden(na, ms));
  return d === 1 ? 'i går' : `for ${d} dager siden`;
}
/** Tidspunkt fra Home Assistant: ISO-tekst, sekunder eller millisekunder */
export function tidspunkt(v: unknown): number | undefined {
  const n = typeof v === 'number' ? v : typeof v === 'string' && /^\d+(\.\d+)?$/.test(v) ? Number(v) : undefined;
  const t = n !== undefined ? (n < 1e11 ? n * 1000 : n) : typeof v === 'string' ? Date.parse(v) : NaN;
  return Number.isFinite(t) && t > 0 ? t : undefined;
}
export const tall = (n: number, des = 0) => { const [h, d] = Math.abs(n).toFixed(des).split('.'); return `${n < 0 && Number(n.toFixed(des)) !== 0 ? '−' : ''}${h.replace(/\B(?=(\d{3})+$)/g, '\u00a0')}${d ? `,${d}` : ''}`; };
/** Ett siffer etter komma, men «21» i stedet for «21,0» */
export const kort = (n: number) => (Math.abs(n - Math.round(n)) < 0.05 ? tall(n) : tall(n, 1));
export const grader = (n?: number) => (n === undefined ? '–' : `${kort(n)}°`);
export const antall = (n: number, en: string, flere: string) => `${n} ${n === 1 ? en : flere}`;
export const ogListe = (l: string[]) => (l.length < 2 ? l.join('') : `${l.slice(0, -1).join(', ')} og ${l[l.length - 1]}`);

// ---------- Valg ----------
export const valgt = <X extends string>(p: FlisProps, id: string, std: X): X => (typeof p.valg[id] === 'string' && p.valg[id] ? (p.valg[id] as X) : std);
export const tallvalg = (p: FlisProps, id: string, std: number) => { const v = p.valg[id], n = typeof v === 'string' && v.trim() ? Number(v) : v; return typeof n === 'number' && Number.isFinite(n) ? n : std; };
export const bryter = (p: FlisProps, id: string, std: boolean) => (typeof p.valg[id] === 'boolean' ? (p.valg[id] as boolean) : std);
/** «fra»-valgene lagrer én id eller en liste. Tomt: flisa finner selv. */
export const valgtIder = (p: FlisProps, id: string): string[] => { const v = p.valg[id]; return Array.isArray(v) ? v.filter((x): x is string => typeof x === 'string') : typeof v === 'string' && v ? [v] : []; };
/** Den han har valgt, ellers den første som svarer */
export function velg(p: FlisProps, liste: HusEnhet[], id = 'enhet') { const v = valgtIder(p, id)[0]; return liste.find((e) => e.id === v) ?? liste.find(svarer) ?? liste[0]; }
/** De han har valgt, ellers alle */
export function utvalg(p: FlisProps, liste: HusEnhet[], id = 'enheter') { const v = valgtIder(p, id), l = liste.filter((e) => v.includes(e.id)); return l.length ? l : liste; }
export const FELLES: Valg[] = [{ id: 'navn', navn: 'Navn', slag: 'tekst', hint: 'Eget navn på flisa' }, { id: 'farge', navn: 'Farge', slag: 'farge' }];
export const TOM: Valg = { id: 'tom', navn: 'Når alt er i orden', slag: 'ett', standard: 'staa', mulige: [{ v: 'staa', navn: 'Vis «Alt i orden»' }, { v: 'skjul', navn: 'Skjul flisa' }] };

// ---------- Ramma ----------
function bland(hex: string, lys: number) {
  const n = parseInt(hex.slice(1), 16);
  return '#' + [16, 8, 0].map((d) => { const v = (n >> d) & 255; return Math.max(0, Math.min(255, Math.round(lys > 0 ? v + (255 - v) * lys : v * (1 + lys)))).toString(16).padStart(2, '0'); }).join('');
}
export type Form = 'liten' | 'bred' | 'hoy' | 'midt' | 'stor';
export const form = (p: FlisProps): Form => (p.stor ? 'stor' : p.h === 1 ? (p.b === 1 ? 'liten' : 'bred') : p.b === 1 ? 'hoy' : 'midt');
export const kant = (p: FlisProps) => (p.stor ? 24 : 14);
/** Plassen inni ramma, under tittelen. `knapper`: den store har knapper øverst til høyre, også uten tittel. */
export const plass = (p: FlisProps, knapper = false) => ({ B: p.bredde - 2 * kant(p), H: p.hoyde - 2 * kant(p) - (p.visTittel ? (p.stor ? 42 : 26) : p.stor && knapper ? 58 : 0) });

export function Ramme({ p, farge, til, ikon, tittel, antall: i_alt, g, bak, hoyre, children, stil }: { p: FlisProps; farge: string; til?: string; ikon: string; tittel: string; /** Hvor mange det er i alt, i overskriften */ antall?: number; g?: Gjor; bak?: ReactNode; hoyre?: ReactNode; children: ReactNode; stil?: ViewStyle }) {
  const mork = useColorScheme() === 'dark', egen = /^#[0-9a-f]{6}$/i.test(String(p.valg.farge ?? '')) ? String(p.valg.farge) : undefined;
  const a = bland(egen ?? farge, mork ? -0.22 : 0), b = bland(egen ?? til ?? farge, mork ? -0.14 : til && !egen ? 0 : 0.1), navn = typeof p.valg.navn === 'string' && p.valg.navn.trim() ? p.valg.navn.trim() : tittel;
  return (
    <LinearGradient colors={[a, b]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={[s.flate, { padding: kant(p), gap: p.stor ? 14 : 6 }]}>
      {bak ? <View style={StyleSheet.absoluteFill} pointerEvents="none">{bak}</View> : null}
      {p.visTittel ? (
        <View style={[s.rad, { height: p.stor ? 28 : 20, marginRight: p.stor ? 0 : 34 }]}>
          <Ikon navn={ikon} str={p.stor ? 22 : 16} farge={SVAK} />
          <Tx str={p.stor ? 20 : 15} vekt="700" svak style={{ flexShrink: 1 }}>{navn.toUpperCase() + (i_alt ? ` · ${i_alt}` : '')}</Tx>
          {p.stor && hoyre ? <><View style={{ flex: 1 }} />{hoyre}</> : null}
        </View>
      ) : p.stor && hoyre ? <View style={{ flexDirection: 'row', justifyContent: 'flex-end' }}>{hoyre}</View> : null}
      <View style={[{ flex: 1, minHeight: 0, gap: p.stor ? 14 : 6 }, stil]}>{children}</View>
      {g?.boble ? <BobleVis {...g.boble} lukk={() => g.vis(null)} smal={p.b === 1 && !p.stor} /> : null}
    </LinearGradient>
  );
}
function BobleVis({ tekst, angre, knapp, lukk, smal }: Boble & { lukk: () => void; smal: boolean }) {
  return (
    <View style={[s.boble, smal ? { left: 8, right: 8 } : { alignSelf: 'center', maxWidth: '90%' }]} accessibilityLiveRegion="polite">
      <Tx str={16} vekt="600" style={{ flexShrink: 1, flexGrow: smal ? 1 : 0 }}>{tekst}</Tx>
      {angre ? <Kn tekst={knapp ?? 'Angre'} ikon={knapp ? 'arrow.clockwise' : 'arrow.uturn.backward'} trykk={() => { lukk(); angre(); }} /> : null}
    </View>
  );
}

// ---------- Knapper ----------
export function Kn({ tekst, ikon, trykk, sterk, paa, fyll, av, navn }: { tekst?: string; ikon?: string; trykk: () => void; sterk?: boolean; paa?: boolean; fyll?: boolean; av?: boolean; navn?: string }) {
  const hvit = sterk || paa;
  return (
    <Pressable onPress={av ? () => {} : trykk} accessibilityRole="button" accessibilityLabel={navn ?? tekst} accessibilityState={{ selected: paa, disabled: av }}
      style={({ pressed }) => [s.knapp, !tekst && { width: 44, paddingHorizontal: 0 }, fyll && { flex: 1 }, hvit && { backgroundColor: '#fff' }, (pressed || av) && { opacity: 0.5 }]}>
      {ikon ? <Ikon navn={ikon} str={17} farge={hvit ? '#1C1C1E' : '#fff'} /> : null}
      {tekst ? <Tx str={16} vekt="700" midt style={{ color: hvit ? '#1C1C1E' : '#fff', flexShrink: 1 }}>{tekst}</Tx> : null}
    </Pressable>
  );
}
export const Rad = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[s.rad, stil]}>{children}</View>;
export const Knapper = ({ children, stil }: { children: ReactNode; stil?: ViewStyle | false }) => <View style={[s.rad, { flexWrap: 'wrap' }, stil || null]}>{children}</View>;
export const Kort = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[s.kort, stil]}>{children}</View>;
export const Merke = ({ ikon, tekst, farge }: { ikon?: string; tekst: string; farge?: string }) => <View style={[s.rad, { gap: 5 }]}>{ikon ? <Ikon navn={ikon} str={16} farge={farge ?? SVAK} /> : null}<Tx str={16} vekt="600" svak={!farge} style={farge ? { color: farge } : undefined}>{tekst}</Tx></View>;

/** Bryter som på iPhone. Hele raden kan trykkes. */
export function BryterRad({ ikon, navn, under, paa, trykk, borte, hoy = 44 }: { hoy?: number; ikon?: string; navn: string; under?: string; paa: boolean; trykk: () => void; borte?: boolean }) {
  return (
    <Pressable onPress={borte ? () => {} : trykk} accessibilityRole="switch" accessibilityState={{ checked: paa, disabled: borte }} accessibilityLabel={navn} style={({ pressed }) => [s.rad, { minHeight: hoy, gap: 10 }, pressed && !borte && { opacity: 0.6 }]}>
      {ikon ? <Ikon navn={ikon} str={22} farge={paa ? '#fff' : SVAK} /> : null}
      <View style={{ flex: 1 }}><Tx str={hoy > 60 ? 22 : 18} vekt="600">{navn}</Tx>{under ? <Tx str={15} svak>{under}</Tx> : null}</View>
      {borte ? null : <View style={{ width: 50, height: 30, borderRadius: 15, padding: 2, backgroundColor: paa ? '#34C759' : 'rgba(0,0,0,.28)', alignItems: paa ? 'flex-end' : 'flex-start' }}><View style={{ width: 26, height: 26, borderRadius: 13, backgroundColor: '#fff' }} /></View>}
    </Pressable>
  );
}

/** Dra eller trykk på skinna. Verdien følger fingeren, og `slipp` kalles først når han slipper. */
export function Skyver({ verdi, min, maks, steg = 1, slipp, navn, ikon, tekst, av }: { verdi: number; min: number; maks: number; steg?: number; slipp: (v: number) => void; navn: string; ikon?: string; tekst: (v: number) => string; av?: boolean }) {
  const [dra, settDra] = useState<number | null>(null), bredde = useRef(1), start = useRef(0);
  const naa = useRef({ slipp, min, maks, steg, av, verdi });
  naa.current = { slipp, min, maks, steg, av, verdi };
  const v = dra ?? verdi, andel = Math.max(0, Math.min(1, (v - min) / (maks - min || 1)));
  const fra = (x: number) => { const n = naa.current, r = n.min + Math.max(0, Math.min(1, x / bredde.current)) * (n.maks - n.min); return Math.max(n.min, Math.min(n.maks, Math.round(r / n.steg) * n.steg)); };
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: (h) => { if (naa.current.av) return; start.current = h.nativeEvent.locationX; settDra(fra(start.current)); },
    onPanResponderMove: (_, d) => { if (!naa.current.av) settDra(fra(start.current + d.dx)); },
    onPanResponderRelease: (_, d) => { if (naa.current.av) return; const n = fra(start.current + d.dx); settDra(null); if (n !== naa.current.verdi) naa.current.slipp(n); },
    onPanResponderTerminate: () => settDra(null),
  }), []);
  return (
    <View {...pan.panHandlers} accessibilityRole="adjustable" accessibilityLabel={navn} accessibilityValue={{ text: tekst(v) }} accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={(h) => { const n = Math.max(min, Math.min(maks, verdi + (h.nativeEvent.actionName === 'increment' ? steg : -steg))); if (n !== verdi && !av) slipp(n); }}
      onLayout={(h) => { bredde.current = h.nativeEvent.layout.width; }} style={{ height: 46, borderRadius: 23, backgroundColor: 'rgba(0,0,0,.22)', overflow: 'hidden', opacity: av ? 0.5 : 1 }}>
      <View pointerEvents="none" style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: `${Math.max(andel * 100, 12)}%`, borderRadius: 23, backgroundColor: 'rgba(255,255,255,.38)' }} />
      <View pointerEvents="none" style={[s.rad, { flex: 1, paddingHorizontal: 14 }]}>{ikon ? <Ikon navn={ikon} str={19} /> : null}<Tx str={16} vekt="700" style={{ flex: 1 }}>{navn}</Tx><Tx str={18} vekt="800">{tekst(v)}</Tx></View>
    </View>
  );
}

// ---------- Hele rader ----------
const hoyden = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));
/** Bare hele rader, så mange som får plass. Hvor mange det er i alt, står i overskriften, og den store viser alle. */
export function Rader({ rader, p, luft = 4 }: { rader: { id: string; rad: ReactNode }[]; p: FlisProps; luft?: number }) {
  const [hoyde, settHoyde] = useState(0), [h, settH] = useState<Record<string, number>>({});
  if (p.stor) return <Rull luft={luft}>{rader.map((r) => <View key={r.id}>{r.rad}</View>)}</Rull>;
  let n = 0;
  if (hoyde > 0 && rader.every((r) => h[r.id] !== undefined)) for (let sum = 0; n < rader.length; n++) { sum += h[rader[n].id] + (n ? luft : 0); if (sum > hoyde + 1) break; }
  return (
    <View style={{ flex: 1, minHeight: 0, overflow: 'hidden' }} onLayout={hoyden(settHoyde)}>
      {rader.map((r, i) => (
        <View key={r.id} onLayout={hoyden((x) => settH((f) => (f[r.id] === x ? f : { ...f, [r.id]: x })))} pointerEvents={i < n ? 'auto' : 'none'} accessibilityElementsHidden={i >= n} style={i < n ? { marginTop: i ? luft : 0 } : s.skjult}>{r.rad}</View>
      ))}
    </View>
  );
}
/** Radhøyden i den store: radene deler høyden, men blir aldri for lave eller for høye */
export const radhoyde = (hoyde: number, antall: number, min: number, maks: number, luft = 10) => Math.max(min, Math.min(maks, Math.floor(hoyde / Math.max(1, antall)) - luft));
export const Rull = ({ children, luft = 10 }: { children: ReactNode; luft?: number }) => <ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: luft, paddingBottom: 10 }} showsVerticalScrollIndicator={false}>{children}</ScrollView>;
export function Kolonner({ children }: { children: ReactNode }) { return <View style={{ flex: 1, flexDirection: 'row', gap: 22, minHeight: 0 }}>{children}</View>; }
export function Kolonne({ tittel, children, del = 1, fast }: { tittel?: string; children: ReactNode; del?: number; fast?: boolean }) {
  return <View style={{ flex: del, minWidth: 0, gap: 10 }}>{tittel ? <Tx str={18} vekt="700" svak>{tittel}</Tx> : null}{fast ? <View style={{ flex: 1, gap: 10 }}>{children}</View> : <Rull>{children}</Rull>}</View>;
}

// ---------- Når noe mangler ----------
/** Kilden mangler eller har ikke enheten: hva flisa viser, og hva som må til. Aldri oppdiktede tall. */
export function Mangler({ p, hus, ikon, hva, finner }: { p: FlisProps; hus: Hus; ikon: string; hva: string; finner: string }) {
  const k = hus.kilde, liten = p.h === 1;
  const under = k.status === 'henter' ? 'Spør huset' : k.status === 'feil' ? `Huset svarte ikke: ${k.feil ?? 'ukjent feil'}` : k.status === 'laast' ? 'Vises når veggen er låst opp' : hus.klar ? finner : 'Kommer når veggen er koblet til Home Assistant';
  return (
    <View style={{ flex: 1, flexDirection: liten ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: liten ? 14 : 10 }}>
      <View style={{ width: liten ? 54 : 84, height: liten ? 54 : 84, borderRadius: 42, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={liten ? 28 : 42} /></View>
      <View style={liten ? { flex: 1, gap: 2 } : { alignItems: 'center', gap: 4, maxWidth: 420 }}>
        <Tx str={liten ? 17 : p.stor ? 26 : 20} vekt="700" midt={!liten}>{hva}</Tx><Tx str={liten ? 15 : 17} svak midt={!liten}>{under}</Tx>
      </View>
    </View>
  );
}
/** «Alt i orden»: rolig, med det som er sjekket */
export function AltIOrden({ p, under, ikon = 'checkmark' }: { p: FlisProps; under: string; ikon?: string }) {
  const liten = p.h === 1;
  return (
    <View style={{ flex: 1, flexDirection: liten ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 14 }}>
      <View style={{ width: liten ? 62 : 96, height: liten ? 62 : 96, borderRadius: 48, backgroundColor: 'rgba(185,245,200,.25)', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={liten ? 32 : 50} farge={GOD} /></View>
      <View style={liten ? { flex: 1, gap: 2 } : { alignItems: 'center', gap: 4 }}><Tx str={liten ? 25 : 30} vekt="800" midt={!liten}>Alt i orden</Tx><Tx str={16} svak midt={!liten}>{under}</Tx></View>
    </View>
  );
}

// ---------- Tegninger ----------
export function Ring({ andel, str, tykk = 10, farge = '#fff', children }: { andel: number; str: number; tykk?: number; farge?: string; children?: ReactNode }) {
  const r = (str - tykk) / 2, o = 2 * Math.PI * r, a = Math.max(0, Math.min(1, andel || 0));
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} style={StyleSheet.absoluteFill}>
        <Circle cx={str / 2} cy={str / 2} r={r} stroke="rgba(255,255,255,.22)" strokeWidth={tykk} fill="none" />
        {a > 0 ? <Circle cx={str / 2} cy={str / 2} r={r} stroke={farge} strokeWidth={tykk} fill="none" strokeLinecap="round" strokeDasharray={`${o * a} ${o}`} transform={`rotate(-90 ${str / 2} ${str / 2})`} /> : null}
      </Svg>
      {children}
    </View>
  );
}
export function Stolpe({ andel, farge = '#fff', tykk = 10, merke }: { andel: number; farge?: string; tykk?: number; merke?: number }) {
  const b = (x: number) => `${Math.max(0, Math.min(1, x || 0)) * 100}%` as const;
  return (
    <View style={{ height: tykk, borderRadius: tykk / 2, backgroundColor: 'rgba(255,255,255,.22)' }}>
      <View style={{ width: b(andel), height: tykk, borderRadius: tykk / 2, backgroundColor: farge }} />
      {merke === undefined ? null : <View style={{ position: 'absolute', left: b(merke), top: -4, bottom: -4, width: 3, marginLeft: -1.5, borderRadius: 2, backgroundColor: '#fff' }} />}
    </View>
  );
}
/** En verdi som går fram og tilbake mellom 0 og 1, så lenge `gaar` er sann. Står stille når «Reduser bevegelse» er på. */
export function usePuls(gaar: boolean, ms: number) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!gaar) { v.setValue(0); return; }
    const a = Animated.loop(Animated.sequence([Animated.timing(v, { toValue: 1, duration: ms, useNativeDriver: true }), Animated.timing(v, { toValue: 0, duration: ms, useNativeDriver: true })]));
    a.start();
    return () => { a.stop(); v.setValue(0); };
  }, [gaar, ms]);
  return v;
}

export const s = StyleSheet.create({
  flate: { flex: 1, borderRadius: 28, borderCurve: 'continuous', overflow: 'hidden' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6, paddingHorizontal: 14, paddingVertical: 4, minHeight: 44, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.2)' },
  kort: { backgroundColor: FLATE, borderRadius: 20, borderCurve: 'continuous', padding: 14, gap: 6 },
  skjult: { position: 'absolute', left: 0, right: 0, top: 0, opacity: 0 },
  boble: { position: 'absolute', bottom: 8, minHeight: 56, flexDirection: 'row', alignItems: 'center', gap: 14, paddingLeft: 18, paddingRight: 6, borderRadius: 28, backgroundColor: 'rgba(28,28,30,.97)' },
});
