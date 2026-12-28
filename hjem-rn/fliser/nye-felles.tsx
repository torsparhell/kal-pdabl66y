import * as Haptics from 'expo-haptics';
import { LinearGradient } from 'expo-linear-gradient';
import { Children, createContext, Fragment, isValidElement, type ReactNode, useContext, useEffect, useRef, useState, useSyncExternalStore } from 'react';
import { Animated, type LayoutChangeEvent, Pressable, ScrollView, StyleSheet, TextInput, type TextProps, useColorScheme, View, type ViewStyle } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { useRull } from '../meny/rull';
import { Rulleliste } from './rulleliste';
import { Ikon as Symbol, T } from '../felles';
import { type Kilde, type Kvittering, useKilde, utfor } from './data';
import type { FlisProps } from './typer';

// Felles byggeklosser for de nye flisene: ramme, knapper, ring, hele rader, angreboble og eget lager.

// ---------- Den store flisa vokser til flata er fylt ----------
// Kolonnene melder hvor høye de er, og alt i dem (tekst, knapper, symboler) får samme forstørrelse: så stor som den høyeste kolonnen tåler.
const STORST = 1.7;
/** Tre smale kolonner tåler mindre før ordene deles */
const STORST_TRE = 1.3;
type Meld = (id: number, plass: number, innhold: number) => void;
const Skala = createContext<{ k: number; ferdig: boolean; meld: Meld }>({ k: 1, ferdig: true, meld: () => {} });
/** Forstørrelsen nå. Alltid 1 i de små flisene. */
export const useK = () => useContext(Skala).k;
/** Det inni en ring eller et symbol: størrelsen er allerede bestemt av det rundt */
export const Fast = ({ children }: { children: ReactNode }) => <Skala.Provider value={FAST}>{children}</Skala.Provider>;
const FAST = { k: 1, ferdig: true, meld: () => {} };
/** Sist brukte forstørrelse for hver flis, så den åpner riktig neste gang */
const husket = new Map<string, number>();

export function medSkala(Flis: (p: FlisProps) => ReactNode) {
  return function Skalert(p: FlisProps) { return p.stor ? <Voksende p={p} Flis={Flis} /> : <Flis {...p} />; };
}
function Voksende({ p, Flis }: { p: FlisProps; Flis: (p: FlisProps) => ReactNode }) {
  const [k, settK] = useState(husket.get(p.id) ?? 1), [ferdig, settFerdig] = useState(false), [runde, settRunde] = useState(0);
  const maal = useRef(new Map<number, { plass: number; innhold: number }>()), lo = useRef(1), hi = useRef(STORST), sist = useRef(0);
  /** Hvor mye plass den trangeste kolonnen har til overs. 1: akkurat full. */
  const luft = () => Math.min(9, ...[...maal.current.values()].filter((m) => m.innhold > 0 && m.plass > 0).map((m) => m.plass / m.innhold));
  useEffect(() => {
    if (ferdig) return;
    const u = setTimeout(() => {
      if (maal.current.size > 2) hi.current = Math.min(hi.current, STORST_TRE);
      const l = luft(), storst = maal.current.size > 2 ? STORST_TRE : STORST, slutt = (v: number) => { husket.set(p.id, v); sist.current = Date.now(); settK(v); settFerdig(true); };
      if (l === 9) { slutt(1); return; }
      if (l >= 1) lo.current = Math.max(lo.current, k); else hi.current = Math.min(hi.current, k);
      if ((l >= 1 && (l < 1.06 || k >= storst - 0.001)) || hi.current - lo.current < 0.04 || runde > 7) { slutt(l >= 1 ? k : lo.current); return; }
      const gjett = k * Math.pow(l, 0.7);
      settK(Math.min(storst, gjett >= storst && hi.current === storst ? storst : gjett > lo.current + 0.02 && gjett < hi.current - 0.02 ? gjett : hi.current < storst ? (lo.current + hi.current) / 2 : hi.current));
      settRunde(runde + 1);
    }, 60);
    return () => clearTimeout(u);
  }, [runde, ferdig]);
  const meld: Meld = (id, plass, innhold) => {
    if (!plass) { maal.current.delete(id); return; }
    maal.current.set(id, { plass, innhold });
    // Kom det mer eller mindre innhold etterpå, måles det på nytt
    if (ferdig && Date.now() - sist.current > 900) { const l = luft(); if ((l < 0.98 && k > 1) || (l > 1.3 && k < (maal.current.size > 2 ? STORST_TRE : STORST) - 0.01)) { sist.current = Date.now(); lo.current = 1; hi.current = STORST; settRunde(0); settFerdig(false); } }
  };
  return <Skala.Provider value={{ k, ferdig, meld }}><View style={{ flex: 1, opacity: ferdig || husket.has(p.id) ? 1 : 0 }}><Flis {...p} /></View></Skala.Provider>;
}

export function Ikon({ str = 18, ...p }: { navn: string; str?: number; farge?: string }) { return <Symbol {...p} str={str * useK()} />; }
/** Symbol uten forstørrelse, der størrelsen allerede er valgt */
export const Symbolet = Symbol;
/** Farget felt med et symbol eller en bokstav i */
export function Boks({ str, farge, rund, children }: { str: number; farge: string; rund?: boolean; children: ReactNode }) {
  const b = str * useK();
  return <View style={{ width: b, height: b, borderRadius: rund ? b / 2 : b * 0.28, backgroundColor: farge, alignItems: 'center', justifyContent: 'center' }}>{children}</View>;
}
export const SVAK = 'rgba(255,255,255,.8)';
export const FLATE = 'rgba(255,255,255,.16)';
const MIN = 60000, TIME = 60 * MIN, DAG = 24 * TIME;

/** Rutene har faste mål, så teksten følger bare litt med på skriftstørrelsen i systemet */
export function Tx({ str = 17, vekt = '500', svak, midt, style, ...p }: TextProps & { str?: number; vekt?: '400' | '500' | '600' | '700' | '800'; svak?: boolean; midt?: boolean }) {
  // Store overskrifter vokser mindre enn resten
  const k = useK(), st = str * (str > 40 ? Math.min(k, 1.2) : str > 26 ? Math.min(k, 1.4) : k);
  return <T maxFontSizeMultiplier={str > 26 ? 1 : 1.1} {...p} style={[{ fontSize: st, lineHeight: Math.round(st * 1.2), fontWeight: vekt, color: svak ? SVAK : '#fff', textAlign: midt ? 'center' : undefined, fontVariant: str > 26 ? ['tabular-nums'] : undefined }, style]} />;
}

// ---------- Tid ----------
export const to = (n: number) => String(n).padStart(2, '0');
export const klokka = (ms: number) => { const d = new Date(ms); return `${to(d.getHours())}.${to(d.getMinutes())}`; };
export const isoDag = (ms: number) => { const d = new Date(ms); return `${d.getFullYear()}-${to(d.getMonth() + 1)}-${to(d.getDate())}`; };
export const fraIso = (s: string) => { const [a, m, d] = s.split('-').map(Number); return new Date(a, m - 1, d, 12).getTime(); };
/** Datoen n dager fram. Går via middag, så sommertid ikke flytter dagen. */
export const pluss = (iso: string, n: number) => { const d = new Date(fraIso(iso)); d.setDate(d.getDate() + n); return isoDag(d.getTime()); };
export const dagerFra = (na: number, iso: string) => Math.round((fraIso(iso) - fraIso(isoDag(na))) / DAG);
export const UKEDAG = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
export const MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
export const ukedag = (iso: string) => UKEDAG[new Date(fraIso(iso)).getDay()];
export const dato = (iso: string) => { const d = new Date(fraIso(iso)); return `${d.getDate()}. ${MND[d.getMonth()]}`; };
/** «i dag», «i morgen», «fredag», «fredag 9. januar» */
export function naar(iso: string, na: number) {
  const n = dagerFra(na, iso);
  return n === 0 ? 'i dag' : n === 1 ? 'i morgen' : n === -1 ? 'i går' : (n > 1 || n < -1) && Math.abs(n) < 7 ? ukedag(iso) : `${ukedag(iso)} ${dato(iso)}`;
}
export const Stor = (t: string) => t.charAt(0).toUpperCase() + t.slice(1);
/** «2 t 10 min» */
export function lengde(ms: number) {
  const m = Math.max(0, Math.round(ms / MIN));
  if (m < 60) return `${m} min`;
  const t = Math.floor(m / 60);
  return t >= 48 ? `${Math.round(t / 24)} dager` : m % 60 && t < 24 ? `${t} t ${m % 60} min` : `${t} t`;
}
/** Uke etter norsk kalender */
export function uke(iso: string) {
  const d = new Date(fraIso(iso));
  d.setDate(d.getDate() + 4 - (d.getDay() || 7));
  return Math.ceil(((d.getTime() - new Date(d.getFullYear(), 0, 1, 12).getTime()) / DAG + 1) / 7);
}
export const mandag = (iso: string) => pluss(iso, -((new Date(fraIso(iso)).getDay() + 6) % 7));
export const nyId = () => Date.now().toString(36) + Math.floor(Math.random() * 46656).toString(36);
/** Samme trekk hele dagen: rekkefølgen er lik på alle skjermene */
export function stokk<X>(liste: X[], fro: string): X[] {
  let h = 7;
  for (const c of fro) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  const ut = [...liste];
  for (let i = ut.length - 1; i > 0; i--) { h = (h * 1103515245 + 12345) >>> 0; const j = Math.floor((h / 4294967296) * (i + 1)); [ut[i], ut[j]] = [ut[j], ut[i]]; }
  return ut;
}

// ---------- Hvem og hvor ----------
export function useSkjerm() {
  const s = useKilde('skjerm').data;
  return { profil: s?.profil ?? 'Tor', naer: !!s?.naer, besok: !!s?.besok };
}

/** Hvor mye flisa kan vise nå. Valget `naarLaast` settes bak blyanten på hver flis (Tor 28.12.2026); `std` er det som gjelder før han har valgt.
 *  «litt» er flisas egen, trygge utgave. «skjul» tar veggen seg av; blir flisa tegnet likevel, vises den som «litt». */
export function useAapent(p: FlisProps, std: 'skjul' | 'litt' | 'alltid') {
  const s = useSkjerm();
  return (s.naer && !s.besok) || valgt(p, 'naarLaast', std) === 'alltid';
}

// ---------- Boble med Angre, inni flisa ----------
type Boble = { tekst: string; angre?: () => void; knapp?: string };
export type Gjor = { boble: Boble | null; vis: (b: Boble | null) => void; kjor: (tekst: string, handling: string, data?: Record<string, unknown>, angre?: () => void) => Promise<Kvittering> };
export function useGjor(): Gjor {
  const [boble, vis] = useState<Boble | null>(null);
  const lever = useRef(true);
  useEffect(() => { lever.current = true; return () => { lever.current = false; }; }, []);
  useEffect(() => {
    if (!boble) return;
    const u = setTimeout(() => vis(null), boble.knapp ? 12000 : 6000);
    return () => clearTimeout(u);
  }, [boble]);
  const kjor: Gjor['kjor'] = async (tekst, handling, data = {}, angre) => {
    Haptics.selectionAsync();
    const k = await utfor(handling, data);
    if (lever.current) vis(k.ok ? { tekst, angre: k.angre ?? angre } : { tekst: `Det gikk ikke: ${k.feil ?? 'ukjent feil'}`, angre: () => { kjor(tekst, handling, data, angre); }, knapp: 'Prøv igjen' });
    return k;
  };
  return { boble, vis, kjor };
}

// ---------- Eget lager, delt mellom skjermene ----------
// Endringen vises med en gang og sendes med utfor('lager.sett'). Svarer lageret nei, går den tilbake og «Prøv igjen» vises.
const venter: Record<string, { v: unknown; ved: unknown; ute: number }> = {};
const lyttere = new Set<() => void>();
const meld = () => lyttere.forEach((l) => l());
const TOMT = {};

export type Lager<D> = { v: D; klar: boolean; status: Kilde<D>['status']; /** `ogsaa` kjøres sammen med Angre, for det som ble gjort et annet sted samtidig */
  gjor: (tekst: string | null, f: (naa: D) => D, ogsaa?: () => void) => void };
export function useLager<D extends object>(navn: string, standard: D, g: Gjor): Lager<D> {
  const k = useKilde('lager.' + navn) as Kilde<D>;
  const o = useSyncExternalStore((l) => { lyttere.add(l); return () => { lyttere.delete(l); }; }, () => venter[navn]);
  const data = useRef(k.data);
  data.current = k.data;
  // Serveren har svart med noe nytt: da gjelder det
  useEffect(() => { const x = venter[navn]; if (x && !x.ute && x.ved !== k.data) { delete venter[navn]; meld(); } }, [k.data, o]);
  const les = (): D => ({ ...standard, ...((venter[navn]?.v ?? data.current ?? TOMT) as object) }) as D;
  // «mangler» er et tomt lager. Mens det hentes, eller når det feilet, skrives ingenting: da kunne det overskrevet det som ligger der.
  const klar = !!k.data || !!o || k.status === 'mangler' || k.status === 'klar';
  const send = async (ny: D, tekst: string | null, angre?: () => void) => {
    const for_ = venter[navn], grunn = data.current;
    venter[navn] = { v: ny, ved: grunn, ute: (for_?.ute ?? 0) + 1 };
    meld();
    const svar = await utfor('lager.sett', { navn, verdi: ny, grunn: for_?.v ?? grunn ?? null });
    const x = venter[navn];
    if (x) { x.ute--; if (!svar.ok && x.v === ny) { if (for_) venter[navn] = { ...for_, ute: x.ute }; else delete venter[navn]; } else venter[navn] = { ...x }; meld(); }
    if (!svar.ok) g.vis({ tekst: `Lagret ikke: ${svar.feil ?? 'ukjent feil'}`, knapp: 'Prøv igjen', angre: () => { send(ny, tekst, angre); } });
    else if (tekst) g.vis({ tekst, angre });
  };
  const gjor = (tekst: string | null, f: (naa: D) => D, ogsaa?: () => void) => {
    if (!klar) return;
    Haptics.selectionAsync();
    const for_ = les() as Record<string, unknown>, ny = f(for_ as D) as Record<string, unknown>;
    // Angre setter bare tilbake det som ble endret, så noe annet som kom imens, blir stående
    const endret = Object.keys({ ...for_, ...ny }).filter((n) => for_[n] !== ny[n]);
    send(ny as D, tekst, () => { ogsaa?.(); const t = { ...les() } as Record<string, unknown>; for (const n of endret) t[n] = for_[n]; send(t as D, null); });
  };
  return { v: les(), klar, status: k.status, gjor };
}

// ---------- Ramma ----------
function bland(hex: string, lys: number) {
  const n = parseInt(hex.slice(1), 16);
  return '#' + [16, 8, 0].map((d) => { const v = (n >> d) & 255; return Math.max(0, Math.min(255, Math.round(lys > 0 ? v + (255 - v) * lys : v * (1 + lys)))).toString(16).padStart(2, '0'); }).join('');
}
const tekstvalg = (v: unknown) => (typeof v === 'string' && v.trim() ? v.trim() : undefined);
export type Form = 'liten' | 'bred' | 'hoy' | 'midt' | 'stor';
export const form = (p: FlisProps): Form => (p.stor ? 'stor' : p.h === 1 ? (p.b === 1 ? 'liten' : 'bred') : p.b === 1 ? 'hoy' : 'midt');
export const kant = (p: FlisProps) => (p.stor ? 24 : 14);

export function Ramme({ p, farge, til, ikon, tittel, g, bak, children, stil }: { p: FlisProps; farge: string; til?: string; ikon: string; tittel: string; g?: Gjor; bak?: ReactNode; children: ReactNode; stil?: ViewStyle }) {
  const mork = useColorScheme() === 'dark';
  const f = /^#[0-9a-f]{6}$/i.test(String(p.valg.farge ?? '')) ? String(p.valg.farge) : farge;
  const egen = f !== farge;
  const a = bland(f, mork ? -0.22 : 0), b = bland(!egen && til ? til : f, mork ? -0.12 : til && !egen ? 0 : 0.1);
  return (
    <LinearGradient colors={[a, b]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={[s.flate, { padding: kant(p), gap: p.stor ? 14 : 6 }]}>
      {bak ? <View style={StyleSheet.absoluteFill} pointerEvents="none">{bak}</View> : null}
      {p.visTittel ? (
        <View style={[s.rad, { minHeight: 20, marginRight: 34 }]}>
          <Ikon navn={tekstvalg(p.valg.ikon) ?? ikon} str={p.stor ? 22 : 16} farge={SVAK} />
          <Tx str={p.stor ? 20 : 15} vekt="700" svak style={{ flexShrink: 1 }}>{(tekstvalg(p.valg.navn) ?? tittel).toUpperCase()}</Tx>
        </View>
      ) : null}
      <View style={[{ flex: 1, minHeight: 0, gap: p.stor ? 14 : 6 }, stil]}>{children}</View>
      {g?.boble ? <BobleVis {...g.boble} lukk={() => g.vis(null)} /> : null}
    </LinearGradient>
  );
}

function BobleVis({ tekst, angre, knapp, lukk }: Boble & { lukk: () => void }) {
  return (
    <Pressable onPress={() => {}} accessible={false} style={s.boble} accessibilityLiveRegion="polite">
      <Tx str={16} vekt="600" style={{ flex: 1 }}>{tekst}</Tx>
      {angre ? <Kn tekst={knapp ?? 'Angre'} ikon={knapp ? 'arrow.clockwise' : 'arrow.uturn.backward'} trykk={() => { lukk(); angre(); }} /> : null}
    </Pressable>
  );
}

// ---------- Knapper og felt ----------
export function Kn({ tekst, ikon, trykk, sterk, paa, fyll, av, navn }: { tekst?: string; ikon?: string; trykk: () => void; sterk?: boolean; paa?: boolean; fyll?: boolean; av?: boolean; navn?: string }) {
  const hvit = sterk || paa, k = useK();
  return (
    <Pressable onPress={trykk} disabled={av} accessibilityRole="button" accessibilityLabel={navn ?? tekst} accessibilityState={{ selected: paa, disabled: av }}
      style={({ pressed }) => [s.knapp, { minHeight: 44 * k, borderRadius: 22 * k }, !tekst && { width: 44 * k, paddingHorizontal: 0 }, fyll && { flex: 1 }, hvit && { backgroundColor: '#fff' }, (pressed || av) && { opacity: 0.55 }]}>
      {ikon ? <Ikon navn={ikon} str={17} farge={hvit ? '#1C1C1E' : '#fff'} /> : null}
      {tekst ? <Tx str={16} vekt="700" midt style={{ color: hvit ? '#1C1C1E' : '#fff', flexShrink: 1 }}>{tekst}</Tx> : null}
    </Pressable>
  );
}

export const Rad = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[s.rad, stil]}>{children}</View>;
export const Knapper = ({ children }: { children: ReactNode }) => <View style={[s.rad, { flexWrap: 'wrap' }]}>{children}</View>;

/** Trykk i skrivefeltet skal ikke minimere flisa */
export function Felt({ hint, ferdig, start = '', ikon = 'plus' }: { hint: string; ferdig: (t: string) => void; start?: string; ikon?: string }) {
  const [t, sett] = useState(start), k = useK();
  const siste = useRef(t);
  siste.current = t;
  const lever = () => { const v = siste.current.trim(); if (!v || v === start) return; siste.current = start; sett(start ? v : ''); ferdig(v); };
  const l = useRef(lever);
  l.current = lever;
  // Skrevet, men ikke sendt da siden ble lukket: ta vare på det
  useEffect(() => () => l.current(), []);
  return (
    <Pressable style={[s.felt, { minHeight: 44 * k, borderRadius: 22 * k }]} accessible={false} onPress={() => {}}>
      <Ikon navn={ikon} str={18} farge={SVAK} />
      <TextInput value={t} onChangeText={sett} onSubmitEditing={lever} onBlur={lever} submitBehavior="submit" placeholder={hint} placeholderTextColor={SVAK} returnKeyType="done"
        maxFontSizeMultiplier={1.1} style={[s.skriv, { fontSize: 18 * k, minHeight: 44 * k }]} accessibilityLabel={hint} />
    </Pressable>
  );
}

export function Kryss({ tekst, under, paa, trykk, hoyre, str = 19 }: { tekst: string; under?: string; paa: boolean; trykk: () => void; hoyre?: ReactNode; str?: number }) {
  return (
    <View style={s.rad}>
      <Pressable onPress={trykk} accessibilityRole="checkbox" accessibilityState={{ checked: paa }} accessibilityLabel={tekst} style={({ pressed }) => [s.rad, { flex: 1, minHeight: 44, paddingVertical: 2 }, pressed && { opacity: 0.6 }]}>
        <Ikon navn={paa ? 'checkmark.circle.fill' : 'circle'} str={26} farge={paa ? '#B9F5C8' : '#fff'} />
        <View style={{ flex: 1 }}>
          <Tx str={str} style={paa ? { color: SVAK, textDecorationLine: 'line-through' } : undefined}>{tekst}</Tx>
          {under ? <Tx str={15} svak>{under}</Tx> : null}
        </View>
      </Pressable>
      {hoyre}
    </View>
  );
}

// ---------- Hele rader ----------
const hoyden = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));
/** Så mange hele rader som får plass, ikke noe mer (Tor 28.12.2026: aldri «og 3 til»). Resten står i den store flisa. */
export function Rader({ rader, p, luft = 4 }: { rader: { id: string; rad: ReactNode }[]; p: FlisProps; luft?: number }) {
  const [plass, settPlass] = useState(0);
  const [h, settH] = useState<Record<string, number>>({}), rull = useRull();
  if (p.stor) return <Kolonner><Kolonne fyll>{rader.map((r) => <View key={r.id}>{r.rad}</View>)}</Kolonne></Kolonner>;
  if (rull) return <Rulleliste rull gap={luft} rader={rader} />;
  const klar = plass > 0 && rader.every((r) => h[r.id] !== undefined);
  const passer = (hoyde: number) => { let n = 0, sum = 0; for (const r of rader) { sum += h[r.id] + (n ? luft : 0); if (sum > hoyde + 1) break; n++; } return n; };
  const n = klar ? passer(plass) : 0;
  // Den ledige høyden deles mellom radene, så lista fyller flata
  const ledig = n > 1 ? Math.min(20, Math.floor((plass - rader.slice(0, n).reduce((x, r) => x + h[r.id], 0) - luft * (n - 1)) / n)) : 0;
  return (
    <View style={{ flex: 1, minHeight: 0, overflow: 'hidden' }} onLayout={hoyden(settPlass)}>
      {rader.map((r, i) => (
        <View key={r.id} onLayout={hoyden((x) => settH((f) => (f[r.id] === x ? f : { ...f, [r.id]: x })))} pointerEvents={i < n ? 'auto' : 'none'} accessibilityElementsHidden={i >= n}
          style={i < n ? { marginTop: i ? luft + Math.max(0, ledig) : 0 } : s.skjult}>{r.rad}</View>
      ))}
    </View>
  );
}

/** Sidene i den store flisa: kolonner ved siden av hverandre, hver med egen rulling */
export function Kolonner({ children }: { children: ReactNode }) { return <View style={{ flex: 1, flexDirection: 'row', gap: 20, minHeight: 0 }}>{children}</View>; }
const flat = (b: ReactNode): ReactNode[] => Children.toArray(b).flatMap((x) => (isValidElement<{ children?: ReactNode }>(x) && x.type === Fragment ? flat(x.props.children) : [x]));
let nrKolonne = 0;
/** `fast`: fyller høyden selv (en tegning med flex), og vokser ikke. `fyll`: radene deler hele høyden mellom seg. */
export function Kolonne({ tittel, children, del = 1, fast, fyll }: { tittel?: string; children: ReactNode; del?: number; fast?: boolean; fyll?: boolean }) {
  const { k, ferdig, meld } = useContext(Skala), id = useRef(0), [plass, settPlass] = useState(0), [innhold, settInnhold] = useState(0);
  id.current ||= ++nrKolonne;
  const barn = flat(children), luft = 10 * k, ekstra = ferdig && !fyll && barn.length > 1 && innhold ? Math.max(0, Math.min(22, (plass - innhold - 4) / (barn.length - 1))) : 0;
  const brukt = useRef(0);
  brukt.current = ekstra * Math.max(0, barn.length - 1);
  useEffect(() => { if (!fast && !(fyll && ferdig)) meld(id.current, plass, innhold); }, [plass, innhold, ferdig]);
  useEffect(() => () => meld(id.current, 0, 0), []);
  const strekk = !!fyll && ferdig;
  if (fast) return <View style={{ flex: del, minWidth: 0, gap: 10 }}><Fast>{tittel ? <Tx str={18} vekt="700" svak>{tittel}</Tx> : null}<View style={{ flex: 1, gap: 10 }}>{children}</View></Fast></View>;
  return (
    <View style={{ flex: del, minWidth: 0, gap: luft }}>
      {tittel ? <Tx str={18} vekt="700" svak>{tittel}</Tx> : null}
      <ScrollView style={{ flex: 1 }} onLayout={hoyden(settPlass)} onContentSizeChange={(_, h) => { if (!strekk) settInnhold(Math.ceil(h - brukt.current)); }} contentContainerStyle={[{ gap: luft + ekstra }, strekk && { flexGrow: 1 }]} showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled">
        {fyll ? barn.map((x, i) => <View key={i} style={[s.kort, { justifyContent: 'center' }, strekk && { flexGrow: 1, maxHeight: 320 }]}>{x}</View>) : barn}
      </ScrollView>
    </View>
  );
}
export const Kort = ({ children, stil }: { children: ReactNode; stil?: ViewStyle }) => <View style={[s.kort, stil]}>{children}</View>;

/** Den brede, høye flisa (2×2): bilde eller tall til venstre, resten til høyre */
export function Delt({ venstre, hoyre, del = 1 }: { venstre: ReactNode; hoyre: ReactNode; del?: number }) {
  return <View style={{ flex: 1, flexDirection: 'row', gap: 24, minHeight: 0 }}><View style={{ flex: del, minWidth: 0, gap: 8, justifyContent: 'center' }}>{venstre}</View><View style={{ flex: 1, minWidth: 0, gap: 8 }}>{hoyre}</View></View>;
}

/** Lite å vise i en høy flis: ett bilde og kort tekst midt i, i stedet for en tom flate */
export function Midt({ bilde, hode, under, children }: { bilde: ReactNode; hode: string; under?: string; children?: ReactNode }) {
  return <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 }}>{bilde}<Tx str={28} vekt="800" midt>{hode}</Tx>{under ? <Tx str={18} midt>{under}</Tx> : null}{children}</View>;
}

/** «3 dager», «I morgen» */
export const omDager = (n: number) => (n <= 0 ? 'I dag' : n === 1 ? 'I morgen' : `${n} dager`);
/** Det andre utseendet på mange av flisene: én ting, så stor som mulig, leselig tvers over rommet */
export function Plakat({ p, bilde, over, stort, under, knapp }: { p: FlisProps; bilde: (str: number) => ReactNode; over?: string; stort: string; under?: string; knapp?: ReactNode }) {
  const lav = p.h === 1, bred = p.b > 1, rad = lav || bred, b = lav ? (bred ? 118 : 84) : bred ? Math.min(250, p.hoyde - 90) : p.h > 2 ? 200 : knapp ? 92 : 128;
  const plass = p.bredde - 28 - (rad ? b + 20 : 0) - (lav && bred && knapp ? 190 : 0), lengst = Math.max(...stort.split(' ').map((o) => o.length));
  // Så stor at hele teksten står på én linje, og lengste ord aldri deles
  const str = Math.max(20, Math.min(lav ? (bred ? 52 : 44) : bred ? 92 : knapp && p.h < 3 ? 52 : 66, Math.max(plass / (stort.length * 0.58), Math.min(lav ? 24 : bred ? 44 : 34, plass / (lengst * 0.62)))));
  return (
    <View style={{ flex: 1, flexDirection: rad ? 'row' : 'column', alignItems: 'center', justifyContent: rad ? undefined : 'center', gap: rad ? 20 : 10 }}>
      {bilde(b)}
      <View style={[{ gap: 3 }, rad ? { flex: 1 } : { alignItems: 'center' }]}>
        {over ? <Tx str={lav ? 16 : bred ? 22 : 18} vekt="700" svak midt={!rad}>{over}</Tx> : null}
        <Tx str={str} vekt="800" midt={!rad}>{stort}</Tx>
        {under ? <Tx str={lav ? 16 : bred ? 21 : 18} midt={!rad}>{under}</Tx> : null}
        {knapp && !lav ? <View style={{ marginTop: 8, flexDirection: 'row', flexWrap: 'wrap', gap: 8, justifyContent: rad ? undefined : 'center' }}>{knapp}</View> : null}
      </View>
      {knapp && lav && bred ? <View style={{ gap: 6, maxWidth: 180 }}>{knapp}</View> : null}
    </View>
  );
}
export const utseende = (standard: [string, string], andre: [string, string]) => ({ id: 'utseende', navn: 'Utseende', slag: 'ett' as const, standard: standard[0], mulige: [{ v: standard[0], navn: standard[1] }, { v: andre[0], navn: andre[1] }] });

/** Kilden mangler: hva flisa skal vise, og hva som må kobles til. Aldri oppdiktede tall. */
export function KobleTil({ p, ikon, hva, hvordan }: { p: FlisProps; ikon: string; hva: string; hvordan: string }) {
  const liten = p.h === 1;
  return (
    <View style={{ flex: 1, flexDirection: liten ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: liten ? 14 : 10 }}>
      <View style={{ width: liten ? 54 : 84, height: liten ? 54 : 84, borderRadius: 42, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={liten ? 28 : 42} /></View>
      <View style={liten ? { flex: 1, gap: 2 } : { alignItems: 'center', gap: 4, maxWidth: 420 }}>
        <Tx str={liten ? 17 : p.stor ? 26 : 20} vekt="700" midt={!liten}>{hva}</Tx>
        <Tx str={liten ? 15 : 17} svak midt={!liten}>{hvordan}</Tx>
      </View>
    </View>
  );
}
/** Sier om kilden er på vei, og ellers hva som må til */
export const statusTekst = (k: Kilde<unknown>, ellers: string) => (k.status === 'henter' ? 'Henter …' : k.status === 'feil' ? `Fikk ikke hentet: ${k.feil ?? 'ukjent feil'}` : k.status === 'laast' ? 'Vises når veggen er låst opp' : ellers);

export function Ring({ andel, str, tykk = 10, farge = '#fff', children }: { andel: number; str: number; tykk?: number; farge?: string; children?: ReactNode }) {
  const r = (str - tykk) / 2, o = 2 * Math.PI * r, a = Math.max(0, Math.min(1, andel || 0));
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} style={StyleSheet.absoluteFill}>
        <Circle cx={str / 2} cy={str / 2} r={r} stroke="rgba(255,255,255,.22)" strokeWidth={tykk} fill="none" />
        {a > 0 ? <Circle cx={str / 2} cy={str / 2} r={r} stroke={farge} strokeWidth={tykk} fill="none" strokeLinecap="round" strokeDasharray={`${o * a} ${o}`} transform={`rotate(-90 ${str / 2} ${str / 2})`} /> : null}
      </Svg>
      <Fast>{children}</Fast>
    </View>
  );
}
export function Stolpe({ andel, farge = '#fff', tykk = 10 }: { andel: number; farge?: string; tykk?: number }) {
  return <View style={{ height: tykk, borderRadius: tykk / 2, backgroundColor: 'rgba(255,255,255,.22)', overflow: 'hidden' }}><View style={{ width: `${Math.max(0, Math.min(1, andel || 0)) * 100}%`, height: tykk, borderRadius: tykk / 2, backgroundColor: farge }} /></View>;
}

/** Et lite hopp når `ved` endrer seg. Av når «Reduser bevegelse» er på. */
export function Hopp({ ved, children }: { ved: unknown; children: ReactNode }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(1)).current, forste = useRef(true);
  useEffect(() => {
    if (forste.current) { forste.current = false; return; }
    if (rolig) return;
    v.setValue(0.8);
    const a = Animated.spring(v, { toValue: 1, friction: 4, tension: 120, useNativeDriver: true });
    a.start();
    return () => { a.stop(); v.setValue(1); };
  }, [ved]);
  return <Animated.View style={{ transform: [{ scale: v }] }}>{children}</Animated.View>;
}
/** Toner inn når `ved` endrer seg */
export function Toning({ ved, children, stil }: { ved: unknown; children: ReactNode; stil?: ViewStyle }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(1)).current, forste = useRef(true);
  useEffect(() => {
    if (forste.current) { forste.current = false; return; }
    if (rolig) return;
    v.setValue(0);
    const a = Animated.timing(v, { toValue: 1, duration: 450, useNativeDriver: true });
    a.start();
    return () => { a.stop(); v.setValue(1); };
  }, [ved]);
  return <Animated.View style={[stil, { opacity: v }]}>{children}</Animated.View>;
}

export const bytt = <X extends { id: string }>(l: X[], id: string, f: (x: X) => X) => l.map((x) => (x.id === id ? f(x) : x));
export const uten = <X extends { id: string }>(l: X[], id: string) => l.filter((x) => x.id !== id);
export const valgt = (p: FlisProps, id: string, std: string): string => (typeof p.valg[id] === 'string' ? (p.valg[id] as string) : std);
export const tall = (p: FlisProps, id: string, std: number) => (typeof p.valg[id] === 'number' ? (p.valg[id] as number) : std);
export const bryter = (p: FlisProps, id: string, std: boolean) => (typeof p.valg[id] === 'boolean' ? (p.valg[id] as boolean) : std);

const s = StyleSheet.create({
  flate: { flex: 1, borderRadius: 28, borderCurve: 'continuous', overflow: 'hidden' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 8 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6, paddingHorizontal: 14, paddingVertical: 4, minHeight: 44, borderRadius: 22, backgroundColor: 'rgba(255,255,255,.2)' },
  felt: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 44, paddingHorizontal: 12, borderRadius: 22, backgroundColor: 'rgba(0,0,0,.18)' },
  skriv: { flex: 1, minWidth: 0, minHeight: 44, color: '#fff', fontSize: 18, fontFamily: 'ui-rounded' },
  kort: { backgroundColor: FLATE, borderRadius: 20, borderCurve: 'continuous', padding: 14, gap: 6 },
  skjult: { position: 'absolute', left: 0, right: 0, top: 0, opacity: 0 },
  boble: { position: 'absolute', left: 8, right: 8, bottom: 8, minHeight: 56, flexDirection: 'row', alignItems: 'center', gap: 10, paddingLeft: 18, paddingRight: 6, borderRadius: 28, backgroundColor: 'rgba(28,28,30,.97)' },
});
