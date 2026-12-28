import * as Haptics from 'expo-haptics';
import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { SymbolView } from 'expo-symbols';
import { symbol, vaerfarge } from '../ikoner';
import { createContext, type ReactNode, useContext, useEffect, useMemo, useRef, useState } from 'react';
import { ActivityIndicator, Animated, Easing, type LayoutChangeEvent, Pressable, StyleSheet, Text, type TextProps, useColorScheme, View, type ViewStyle } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { utfor, useKilde, type Kilde, type Vakt } from './data';
import { useRull } from '../meny/rull';
import { useStil } from '../tema/stil';
import { Rulleliste } from './rulleliste';
import type { FlisProps, Valg } from './typer';

// Delene flisene i gruppa «kjente1» deler: ramma i Livlig og Tradisjonell, tekst, rader som aldri deles, ringer og Angre.

/** Veggen kan sende med at Husarbeid-flisa er framme. Da viser ikke Gjøreliste husarbeidet en gang til. */
export type Props = FlisProps & { husarbeidPaaVeggen?: boolean };

export type Tema = { livlig: boolean; mork: boolean; tekst: string; svak: string; strek: string; flate: string; aksent: string; skala: number };
const MORK: Tema = { livlig: true, mork: true, tekst: '#fff', svak: 'rgba(255,255,255,.75)', strek: 'rgba(255,255,255,.22)', flate: 'rgba(255,255,255,.15)', aksent: '#fff', skala: 1 };
const TemaKontekst = createContext<Tema>(MORK);
export const useTema = () => useContext(TemaKontekst);

/** Fargene i Swift-flisene (VeggFarge) */
export const FLISFARGE = {
  jobb: ['#2B2978', '#8A4AAD'], formue: ['#0A8278', '#26A873'], sparemal: ['#D94B4B', '#DD7A25'], klokke: ['#141733', '#383D7A'],
  brev: ['#0F54A8', '#1F87D1'], budsjett: ['#4D339E', '#7554CC'], vaerDag: ['#3395FF', '#0A6FE8'], vaerNatt: ['#6F6DDB', '#4A48BE'], gronn: ['#1F6B54', '#299466'],
} as const;
export const VAKTFARGE: Record<Vakt['slag'], [string, string]> = {
  tidlig: ['#A65310', '#D98B22'], dag: ['#1B5A9E', '#3685CC'], sen: ['#5B2A86', '#9546AF'], natt: ['#12183F', '#3B4193'], reserve: ['#2F4858', '#4C7387'], annet: ['#2B2978', '#8A4AAD'],
};
export const VAKTNAVN: Record<Vakt['slag'], string> = { tidlig: 'Tidlig', dag: 'Dag', sen: 'Sen', natt: 'Natt', reserve: 'Reserve', annet: 'Vakt' };

export const lysere = (hex: string, m = 1.12) => {
  const n = parseInt(hex.slice(1, 7), 16);
  return '#' + [16, 8, 0].map((d) => Math.min(255, Math.round(((n >> d) & 255) * m + 14)).toString(16).padStart(2, '0')).join('');
};
export const gjennomsiktig = (hex: string, a: number) => {
  const h = hex.length === 4 ? [...hex.slice(1)].map((c) => c + c).join('') : hex.slice(1, 7), n = parseInt(h, 16);
  return `rgba(${(n >> 16) & 255},${(n >> 8) & 255},${n & 255},${a})`;
};

/** Fargen lagt oppå flata uten å være gjennomsiktig, så streker bak ikke synes gjennom */
export const blandet = (hex: string, bunn: string, a: number) => {
  const n = parseInt(hex.slice(1, 7), 16), m = parseInt(bunn.slice(1, 7), 16);
  return '#' + [16, 8, 0].map((d) => Math.round(((n >> d) & 255) * a + ((m >> d) & 255) * (1 - a)).toString(16).padStart(2, '0')).join('');
};

// MARK: Valgene

type Vid<X> = X extends string ? string : X extends number ? number : boolean;
export const v = <X extends string | number | boolean>(p: { valg: Record<string, unknown> }, id: string, standard: X): Vid<X> => {
  const x = p.valg[id];
  return (typeof x === typeof standard ? x : standard) as Vid<X>;
};
export const liste = (p: { valg: Record<string, unknown> }, id: string): string[] => {
  const x = p.valg[id];
  return Array.isArray(x) ? x.filter((s): s is string => typeof s === 'string') : typeof x === 'string' && x ? [x] : [];
};
export const ett = (id: string, navn: string, standard: string, mulige: [string, string][]): Valg => ({ id, navn, slag: 'ett', standard, mulige: mulige.map(([v, navn]) => ({ v, navn })) });
export const bryter = (id: string, navn: string, standard = false): Valg => ({ id, navn, slag: 'bryter', standard });
export const farger = (standard: 'livlig' | 'tradisjonell'): Valg => ett('utseende', 'Farger', standard, [['livlig', 'Livlig'], ['tradisjonell', 'Tradisjonell']]);
/** Fliser som sto på veggen fra før, har ikke valget og ser ut som før. «Legg til» skriver STARTVALG på nye fliser (Tor 28.12.2026). */
export const FYLL = ett('fyll', 'Innhold', 'for', [['for', 'Som før'], ['mer', 'Fyll hele flisa']]);
export const STARTVALG = { fyll: 'mer' };
export const merInnhold = (p: { valg: Record<string, unknown>; stor?: boolean }) => !!p.stor || v(p, 'fyll', 'for') === 'mer';
/** Det samme bak blyanten på alle flisene. `Ramme` og `Tx` bruker dem. */
export const FELLESVALG: Valg[] = [
  { id: 'navn', navn: 'Eget navn', slag: 'tekst', hint: 'Navnet på flisa' },
  { id: 'farge', navn: 'Egen farge', slag: 'farge' },
  ett('skrift', 'Skrift', 'vanlig', [['liten', 'Liten'], ['vanlig', 'Vanlig'], ['stor', 'Stor']]),
];

// MARK: Tekst og symboler

export function Tx({ s = 17, w, svak, farge, fast, style, ...p }: TextProps & { s?: number; w?: '400' | '500' | '600' | '700' | '800' | '300'; svak?: boolean; farge?: string; fast?: boolean }) {
  const t = useTema(), st_ = useStil(), str = s * st_.vegg * (fast ? 1 : t.skala);
  return (
    <Text maxFontSizeMultiplier={fast ? 1 : 1.2} {...p}
      style={[{ color: farge ?? (svak ? t.svak : t.tekst), fontSize: str, lineHeight: Math.round(str * 1.22), fontWeight: w, fontFamily: st_.skrift !== 'ui-rounded' ? st_.skrift : t.livlig ? 'ui-rounded' : undefined }, style]} />
  );
}

/** De flerfargede værsymbolene har hvite skyer. På lys bunn males skyen grå, som VaerSymbol i Swift. */
const palett = (n: string) => (n.includes('sun') && n.includes('cloud') ? ['#8494A5', '#F5A623', '#2F86F0'] : n.includes('moon') && n.includes('cloud') ? ['#8494A5', '#7B78D8', '#2F86F0'] : n.startsWith('cloud') ? ['#8494A5', '#2F86F0'] : null);
export function Sym({ navn, str = 18, farge, flere }: { navn: string; str?: number; farge?: string; flere?: boolean }) {
  const t = useTema(), farger = flere && t.tekst !== '#fff' ? palett(navn) : null, android = flere ? vaerfarge(navn, t.tekst === '#fff') : null;
  if (android) return <SymbolView {...symbol(navn)} size={str} tintColor={android} />;
  if (farger) return <SymbolView {...symbol(navn)} size={str} type="palette" colors={farger} />;
  return <SymbolView {...symbol(navn)} size={str} tintColor={flere ? undefined : farge ?? t.tekst} type={flere ? 'multicolor' : 'monochrome'} />;
}

// MARK: Ramma

type RammeProps = {
  p: FlisProps; farger: readonly [string, string] | readonly string[] | null; standard: 'livlig' | 'tradisjonell'; ikon?: string; tittel?: string;
  /** Livlig stil med systemets lyse eller mørke bunn i stedet for farger (Gjøreliste, Almanakk) */
  bunn?: 'system'; tone?: string; luft?: number; mellom?: number; bak?: ReactNode; aksent?: string; children: ReactNode; hoyre?: ReactNode;
};

/** Livlig: farger og hvit tekst. Tradisjonell: hvit eller svart etter systemet. */
export function Ramme({ p, farger: f, standard, ikon, tittel, bunn, tone, luft = 16, mellom = 8, bak, aksent, children, hoyre }: RammeProps) {
  const mork = useColorScheme() === 'dark';
  const livlig = v(p, 'utseende', standard as string) === 'livlig';
  const egen = v(p, 'farge', '');
  const farge = egen.startsWith('#') ? [egen, lysere(egen)] : f;
  const farget = (livlig || !!egen) && !!farge && (bunn !== 'system' || !!egen);
  const skala = v(p, 'skrift', 'vanlig') === 'liten' ? 0.9 : v(p, 'skrift', 'vanlig') === 'stor' ? 1.15 : 1;
  const tema = useMemo<Tema>(() => farget ? { ...MORK, livlig, skala, aksent: aksent && !egen ? aksent : '#fff' } : {
    livlig, mork, skala, tekst: mork ? '#fff' : '#111', svak: mork ? 'rgba(235,235,245,.68)' : 'rgba(60,60,67,.72)', strek: mork ? 'rgba(255,255,255,.16)' : 'rgba(60,60,67,.18)',
    flate: mork ? 'rgba(255,255,255,.09)' : 'rgba(60,60,67,.07)', aksent: aksent ?? (mork ? '#4A9BFF' : '#0A66D8'),
  }, [farget, livlig, mork, skala, aksent, egen]);
  const navn = v(p, 'navn', '') || tittel;
  const inni = (
    <>
      {bak}
      {p.visTittel && navn ? (
        <View style={st.topp}>
          {ikon ? <Sym navn={ikon} str={15} farge={tema.svak} /> : null}
          <Tx s={14} w="700" svak style={{ flexShrink: 1 }}>{navn.toUpperCase()}</Tx>
          {hoyre ? <View style={{ position: 'absolute', right: 0, top: 0 }}>{hoyre}</View> : null}
        </View>
      ) : null}
      {children}
    </>
  );
  const stil: ViewStyle = { flex: 1, borderRadius: 28, borderCurve: 'continuous', padding: luft, gap: mellom, overflow: 'hidden' };
  return (
    <TemaKontekst.Provider value={tema}>
      {farget ? <LinearGradient colors={farge as [string, string]} start={{ x: 0, y: 0 }} end={{ x: 1, y: 1 }} style={stil}>{inni}</LinearGradient>
        : (
          <View style={[stil, { backgroundColor: mork ? '#1C1C1E' : '#fff' }]}>
            {tone && livlig ? <View style={[StyleSheet.absoluteFill, { backgroundColor: tone }]} pointerEvents="none" /> : null}
            {inni}
          </View>
        )}
    </TemaKontekst.Provider>
  );
}

export function Bakbilde({ adresse }: { adresse: string }) {
  return (
    <View style={[StyleSheet.absoluteFill, { margin: -16 }]} pointerEvents="none">
      <Image source={adresse} contentFit="cover" style={StyleSheet.absoluteFill} />
      <View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(8,10,24,.45)' }]} />
    </View>
  );
}

const SMAAORD = /\s+(?:i|på|hos|med|en|et|ei|til|av|og|for|fra|ved|om|den|det|de)$/i;
/** Teksten delt på hele ord i høyst så mange linjer. Ord som ikke får plass, utelates – aldri et ord delt på midten. */
export function heleOrd(tekst: string, bredde: number, str: number, linjer = 1): { linjer: string[]; str: number; hel: boolean } {
  const ord = tekst.trim().split(/\s+/), tegn = (s: number) => bredde / (s * 0.56), ut: string[] = [];
  // Er det første ordet for langt, blir skriften litt mindre
  const s = Math.max(str * 0.82, Math.min(str, bredde / (Math.max(1, ord[0].length) * 0.58)));
  let i = 0;
  while (i < ord.length && ut.length < linjer) {
    let l = ord[i++];
    while (i < ord.length && (l + ' ' + ord[i]).length <= tegn(s)) l += ' ' + ord[i++];
    ut.push(l);
  }
  const hel = i >= ord.length;
  if (!hel) { let x = ut[ut.length - 1]; while (SMAAORD.test(x)) x = x.replace(SMAAORD, ''); ut[ut.length - 1] = x; }
  return { linjer: ut, str: s, hel };
}

// MARK: Trykk

export function Knapp({ tekst, ikon, trykk, sterk, liten, navn, bred }: { tekst?: string; ikon?: string; trykk: () => void; sterk?: boolean; liten?: boolean; navn?: string; bred?: boolean }) {
  const t = useTema();
  const bak = sterk ? (t.mork && t.aksent === '#fff' ? '#fff' : t.aksent) : t.flate;
  const paa = sterk ? (bak === '#fff' ? '#14213A' : '#fff') : t.tekst;
  return (
    <Pressable onPress={() => { Haptics.selectionAsync(); trykk(); }} accessibilityRole="button" accessibilityLabel={navn ?? tekst} hitSlop={liten ? 4 : 0}
      style={({ pressed }) => [st.knapp, { backgroundColor: bak }, liten && { minHeight: 38, paddingHorizontal: 12 }, !tekst && { width: 44, paddingHorizontal: 0 }, bred && { flex: 1 }, pressed && { opacity: 0.6 }]}>
      {ikon ? <Sym navn={ikon} str={liten ? 15 : 17} farge={paa} /> : null}
      {tekst ? <Tx s={liten ? 15 : 17} w="600" farge={paa} fast>{tekst}</Tx> : null}
    </Pressable>
  );
}

/** Valg på rad inne i flisa. Det som velges, lagres i flisas valg. */
export function Brikker({ mulige, valgt, velg }: { mulige: { v: string; navn: string }[]; valgt: string; velg: (v: string) => void }) {
  const t = useTema();
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>
      {mulige.map((m) => (
        <Pressable key={m.v} onPress={() => { Haptics.selectionAsync(); velg(m.v); }} accessibilityRole="button" accessibilityState={{ selected: m.v === valgt }} accessibilityLabel={m.navn} hitSlop={3}
          style={({ pressed }) => [st.knapp, { minHeight: 40, paddingHorizontal: 14, backgroundColor: m.v === valgt ? t.tekst : t.flate }, pressed && { opacity: 0.6 }]}>
          <Tx s={16} w="600" fast farge={m.v === valgt ? (t.tekst === '#fff' ? '#14213A' : '#fff') : t.tekst}>{m.navn}</Tx>
        </Pressable>
      ))}
    </View>
  );
}

// MARK: Hele ting, aldri halve

const maal = (sett: (h: number) => void) => (e: LayoutChangeEvent) => sett(Math.ceil(e.nativeEvent.layout.height));

/** Den første utgaven som får plass i høyden, som ViewThatFits. Får ingen plass, vises ingenting. */
export function Passer({ utgaver }: { utgaver: ReactNode[] }) {
  const [plass, settPlass] = useState(0);
  const [h, settH] = useState<Record<number, number>>({});
  const klar = plass > 0 && utgaver.every((_, i) => h[i] !== undefined);
  const n = klar ? utgaver.findIndex((_, i) => h[i] <= plass + 1) : -1;
  return (
    <View style={{ flex: 1, overflow: 'hidden' }} onLayout={maal(settPlass)}>
      {utgaver.map((u, i) => (
        <View key={i} onLayout={maal((x) => settH((f) => (f[i] === x ? f : { ...f, [i]: x })))} style={[st.oppe, i !== n && { opacity: 0 }]}
          pointerEvents={i === n ? 'box-none' : 'none'} accessibilityElementsHidden={i !== n} importantForAccessibility={i === n ? 'auto' : 'no-hide-descendants'}>{u}</View>
      ))}
    </View>
  );
}

export type Rad = { id: string; rad: ReactNode };
/** Så mange hele rader som får plass, i én eller flere spalter. `rest` tegnes under når noen ikke fikk plass (får antallet). */
export function Rader({ rader, spalter = 1, mellom = 8, luft = 16, midt, fyll, antall }: { rader: Rad[]; spalter?: number; mellom?: number; luft?: number; midt?: boolean; /** Er det luft til overs, fordeles radene utover flata */ fyll?: boolean; antall?: (n: number) => void }) {
  const [plass, settPlass] = useState(0);
  const [hoyder, settHoyder] = useState<Record<string, number>>({});
  const rull = useRull(), linjer: Rad[][] = [];
  rader.forEach((r, i) => { if (i % spalter === 0) linjer.push([]); linjer[linjer.length - 1].push(r); });
  const klar = plass > 0 && rader.every((r) => hoyder[r.id] !== undefined);
  const faar = (tak: number) => {
    let sum = 0, n = 0;
    for (const l of linjer) {
      sum += Math.max(...l.map((r) => hoyder[r.id])) + (n ? mellom : 0);
      if (sum > tak + 1) break;
      n++;
    }
    return n;
  };
  const n = klar ? faar(plass) : 0;
  const vist = Math.min(rader.length, n * spalter), igjen = rader.length - vist;
  useEffect(() => { if (rull) antall?.(rader.length); else if (klar) antall?.(vist); }, [klar, vist, rull, rader.length]);
  if (rull) return <Rulleliste rull gap={mellom} rader={linjer.map((l) => ({ id: l[0].id, n: l.length, rad: <View style={{ flexDirection: 'row', gap: luft }}>{l.map((r) => <View key={r.id} style={{ flex: 1 }}>{r.rad}</View>)}{Array.from({ length: spalter - l.length }, (_, k) => <View key={k} style={{ flex: 1 }} />)}</View> }))} />;
  return (
    <View style={{ flex: 1, overflow: 'hidden', justifyContent: midt ? 'center' : fyll && klar && !igjen ? 'space-around' : 'flex-start', gap: mellom }} onLayout={maal(settPlass)}>
      {linjer.map((l, i) => (
        <View key={l[0].id} style={[{ flexDirection: 'row', gap: luft }, i >= n && st.skjult]} pointerEvents={i < n ? 'box-none' : 'none'} accessibilityElementsHidden={i >= n} importantForAccessibility={i < n ? 'auto' : 'no-hide-descendants'}>
          {l.map((r) => <View key={r.id} style={{ flex: 1, alignSelf: 'flex-start' }} onLayout={maal((h) => settHoyder((f) => (f[r.id] === h ? f : { ...f, [r.id]: h })))}>{r.rad}</View>)}
          {Array.from({ length: spalter - l.length }, (_, k) => <View key={k} style={{ flex: 1 }} />)}
        </View>
      ))}
    </View>
  );
}

// MARK: Når data mangler, hentes eller er låst

export function Mangler({ ikon, viser, koble, liten }: { ikon: string; viser: string; koble: string; liten?: boolean }) {
  const t = useTema();
  return (
    <View style={{ flex: 1, justifyContent: 'center', gap: liten ? 4 : 10 }}>
      {liten ? null : <View style={[st.merke, { backgroundColor: t.flate }]}><Sym navn={ikon} str={26} /></View>}
      <Tx s={liten ? 17 : 20} w="700">{viser}</Tx>
      <Tx s={liten ? 14 : 16} svak>{koble}</Tx>
    </View>
  );
}

/** Tegner innholdet når kilden har data, ellers hva flisa viser og hva som må kobles til. Gamle data blir stående ved feil. */
export function Data<D>({ k, navn, p, ikon, viser, koble, children }: { k: Kilde<D>; navn: string; p: FlisProps; ikon: string; viser: string; koble: string; children: (d: D) => ReactNode }) {
  const t = useTema();
  if (k.status === 'laast') return <Laast />;
  if (k.data !== undefined && k.status !== 'mangler') return k.status === 'feil' ? <>{children(k.data)}<Feillinje tekst={k.feil ?? `Fikk ikke hentet ${viser.toLowerCase()}`} navn={navn} /></> : <>{children(k.data)}</>;
  if (k.status === 'henter') return <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 10 }}><ActivityIndicator color={t.tekst} /><Tx svak>Henter</Tx></View>;
  if (k.status === 'feil') {
    return (
      <View style={{ flex: 1, justifyContent: 'center', gap: 10, alignItems: 'flex-start' }}>
        <Tx s={17} w="600">{`Fikk ikke hentet ${viser.toLowerCase()}${k.feil ? ` (${k.feil})` : ''}`}</Tx>
        <Knapp tekst="Prøv igjen" ikon="arrow.clockwise" trykk={() => { void utfor('kilde.hent', { navn }); }} />
      </View>
    );
  }
  return <Mangler ikon={ikon} viser={viser} koble={koble} liten={p.h === 1 && !p.stor} />;
}

/** De forrige tallene står, og feilen under med «Prøv igjen», som i Swift-flisene */
function Feillinje({ tekst, navn }: { tekst: string; navn: string }) {
  return <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Tx s={14} w="600" farge="#FF9F0A" style={{ flex: 1 }}>{tekst}</Tx><Knapp liten ikon="arrow.clockwise" tekst="Prøv igjen" trykk={() => { void utfor('kilde.hent', { navn }); }} /></View>;
}

/** Skjermen er åpen for Tor. Vet vi det ikke, regnes den som låst. */
export function useNaer() {
  const s = useKilde('skjerm');
  return s.status === 'klar' && !!s.data?.naer && !s.data.besok;
}

/** Hva flisa viser nå: alt, litt eller ingenting. Valget «naarLaast» settes bak blyanten (Tor 28.12.2026 kl. 11.50). */
export function useSynlig(p: FlisProps, k?: Kilde<unknown>): 'alt' | 'litt' | 'skjul' {
  const naer = useNaer(), valg = v(p, 'naarLaast', 'skjul');
  if (k?.status !== 'laast' && (naer || valg === 'alltid')) return 'alt';
  return valg === 'skjul' ? 'skjul' : 'litt';
}

/** Rolige grå streker i stedet for innholdet. Trykk låser opp med fingeren. */
export function Laast({ rader = 3, prikk = true }: { rader?: number; prikk?: boolean }) {
  const t = useTema();
  return (
    <Pressable onPress={() => { void utfor('skjerm.laasOpp'); }} accessibilityRole="button" accessibilityLabel="Lås opp veggen med fingeren" style={({ pressed }) => [{ gap: 14, minHeight: 48 }, pressed && { opacity: 0.6 }]}>
      {Array.from({ length: rader }, (_, i) => (
        <View key={i} style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
          {prikk ? <View style={{ width: 32, height: 32, borderRadius: 16, backgroundColor: t.strek }} /> : null}
          <View style={{ flex: 1, gap: 7 }}><View style={{ width: 90 + ((i * 37) % 50), height: 10, borderRadius: 5, backgroundColor: t.strek }} /><View style={{ width: `${70 - ((i * 17) % 30)}%`, height: 8, borderRadius: 4, backgroundColor: t.strek }} /></View>
        </View>
      ))}
    </Pressable>
  );
}

// MARK: Angre

export type Boble = { tekst: string; angre?: () => void };
/** Gjør noe og viser boblen med Angre nederst i flisa i seks sekunder. Feiler det, står det der i stedet. */
export function useAngre() {
  const [boble, sett] = useState<Boble | null>(null);
  useEffect(() => {
    if (!boble) return;
    const u = setTimeout(() => sett(null), 6000);
    return () => clearTimeout(u);
  }, [boble]);
  const gjor = async (handling: string, data: Record<string, unknown>, tekst: string, etterAngre?: () => void) => {
    const k = await utfor(handling, data);
    sett(k.ok ? { tekst, angre: k.angre ? () => { k.angre?.(); etterAngre?.(); } : undefined } : { tekst: `Det gikk ikke${k.feil ? `: ${k.feil}` : ''}` });
    return k.ok;
  };
  const vis = boble ? (
    <View style={st.boble} accessibilityLiveRegion="polite">
      <Text style={{ color: '#fff', fontSize: 16, flex: 1 }} maxFontSizeMultiplier={1.2}>{boble.tekst}</Text>
      {boble.angre ? (
        <Pressable onPress={() => { Haptics.selectionAsync(); boble.angre?.(); sett(null); }} accessibilityRole="button" accessibilityLabel="Angre" style={({ pressed }) => [st.angre, pressed && { opacity: 0.6 }]}>
          <Text style={{ color: '#fff', fontSize: 16, fontWeight: '700' }} maxFontSizeMultiplier={1.2}>Angre</Text>
        </Pressable>
      ) : null}
    </View>
  ) : null;
  return { gjor, vis, sett };
}

// MARK: Myke tall, ringer og nivåer

/** Tallet glir mot målet på et halvt sekund. Med «Reduser bevegelse» hopper det rett dit. */
export function useMykt(til: number, ms = 500) {
  const rolig = useRolig();
  const [naa, sett] = useState(til);
  const fra = useRef(til);
  useEffect(() => {
    if (rolig || fra.current === til) { fra.current = til; sett(til); return; }
    const start = Date.now(), a = fra.current;
    let id = 0;
    const steg = () => {
      const t = Math.min(1, (Date.now() - start) / ms), e = 1 - (1 - t) ** 3;
      fra.current = a + (til - a) * e;
      sett(fra.current);
      if (t < 1) id = requestAnimationFrame(steg);
    };
    id = requestAnimationFrame(steg);
    return () => cancelAnimationFrame(id);
  }, [til, rolig]);
  return naa;
}

export function Ring({ str, andel, tykk = 7, farge, spor, children }: { str: number; andel: number; tykk?: number; farge?: string; spor?: string; children?: ReactNode }) {
  const t = useTema(), a = useMykt(Math.min(1, Math.max(0, andel))), r = (str - tykk) / 2, o = 2 * Math.PI * r;
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} style={StyleSheet.absoluteFill}>
        <Circle cx={str / 2} cy={str / 2} r={r} stroke={spor ?? gjennomsiktig(farge ?? (t.tekst === '#fff' ? '#ffffff' : '#111111'), 0.2)} strokeWidth={tykk} fill="none" />
        {a > 0.001 ? <Circle cx={str / 2} cy={str / 2} r={r} stroke={farge ?? t.tekst} strokeWidth={tykk} fill="none" strokeLinecap="round" strokeDasharray={[o * a, o]} transform={`rotate(-90 ${str / 2} ${str / 2})`} /> : null}
      </Svg>
      {children}
    </View>
  );
}

export function Stolpe({ andel, hoyde = 12, farge, spor }: { andel: number; hoyde?: number; farge?: string; spor?: string }) {
  const t = useTema(), a = useMykt(Math.min(1, Math.max(0, andel)));
  return (
    <View style={{ height: hoyde, borderRadius: hoyde / 2, backgroundColor: spor ?? t.strek, overflow: 'hidden' }}>
      <View style={{ width: `${a * 100}%`, height: hoyde, borderRadius: hoyde / 2, backgroundColor: farge ?? t.tekst }} />
    </View>
  );
}

const PAPIR = ['#FF8A5B', '#FFD23F', '#3BCEAC', '#5DA9FF', '#FF8FD0'];
/** Konfetti inne i én flis, én gang og kort */
export function Konfettiregn({ b, h }: { b: number; h: number }) {
  const rolig = useRolig();
  const biter = useMemo(() => Array.from({ length: 36 }, (_, i) => ({ x: Math.random() * b, s: 6 + Math.random() * 8, f: PAPIR[i % 5], v: Math.random() * 350, sving: 20 + Math.random() * 40, a: new Animated.Value(0) })), []);
  useEffect(() => {
    if (rolig) return;
    const a = Animated.parallel(biter.map((x) => Animated.sequence([Animated.delay(x.v), Animated.timing(x.a, { toValue: 1, duration: 1300, easing: Easing.in(Easing.quad), useNativeDriver: true })])));
    a.start();
    return () => a.stop();
  }, [rolig]);
  if (rolig) return null;
  return (
    <View style={StyleSheet.absoluteFill} pointerEvents="none">
      {biter.map((x, i) => (
        <Animated.View key={i} style={{ position: 'absolute', left: x.x, top: -20, width: x.s, height: i % 3 ? x.s * 1.6 : x.s, borderRadius: i % 3 ? 2 : x.s, backgroundColor: x.f, opacity: x.a.interpolate({ inputRange: [0, 0.7, 1], outputRange: [1, 1, 0] }),
          transform: [{ translateY: x.a.interpolate({ inputRange: [0, 1], outputRange: [0, h + 40] }) }, { translateX: x.a.interpolate({ inputRange: [0, 0.5, 1], outputRange: [0, x.sving, 0] }) }, { rotate: x.a.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '720deg'] }) }] }} />
      ))}
    </View>
  );
}

// MARK: Tid og tall på norsk

export const TIME = 3600000, DAG = 86400000;
export const UKEDAG = ['søndag', 'mandag', 'tirsdag', 'onsdag', 'torsdag', 'fredag', 'lørdag'];
export const MND = ['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'];
export const Stor = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);
export const to = (n: number) => String(n).padStart(2, '0');
export const kl = (ms: number) => { const d = new Date(ms); return `${to(d.getHours())}:${to(d.getMinutes())}`; };
export const midnatt = (ms: number, pluss = 0) => { const d = new Date(ms); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + pluss).getTime(); };
export const dagerMellom = (a: number, b: number) => Math.round((midnatt(b) - midnatt(a)) / DAG);
export const langDato = (ms: number) => { const d = new Date(ms); return `${Stor(UKEDAG[d.getDay()])} ${d.getDate()}. ${MND[d.getMonth()]}`; };
export const mandag = (ms: number) => { const d = new Date(ms); return midnatt(ms, -((d.getDay() + 6) % 7)); };
export const ukenr = (ms: number) => {
  const t = new Date(mandag(ms) + 3.5 * DAG), forste = mandag(new Date(t.getFullYear(), 0, 4).getTime());
  return Math.round((mandag(ms) - forste) / (7 * DAG)) + 1;
};
export const varighet = (ms: number) => {
  const m = Math.max(0, Math.ceil(ms / 60000));
  if (m < 60) return `${m} min`;
  if (m < 48 * 60) return m % 60 && m < 24 * 60 ? `${Math.floor(m / 60)} t ${m % 60} min` : `${Math.round(m / 60)} t`;
  return `${Math.round(m / 1440)} dager`;
};
export const om = (start: number, naa: number) => (start <= naa ? 'Nå' : `Om ${varighet(start - naa)}`);
export const dagnavn = (ms: number, naa: number) => { const n = dagerMellom(naa, ms); return n === 0 ? 'I dag' : n === 1 ? 'I morgen' : langDato(ms); };
/** «I dag», «I morgen», «Neste onsdag», ellers hele datoen, som i Swift-flisa */
export const nar = (start: number, naa: number) => {
  const n = dagerMellom(naa, start);
  return n < 1 ? (start <= naa ? 'Nå' : 'I dag') : n === 1 ? 'I morgen' : n <= 7 ? `Neste ${UKEDAG[new Date(start).getDay()]}` : langDato(start);
};
const tusen = (n: number) => String(Math.abs(Math.round(n))).replace(/\B(?=(\d{3})+(?!\d))/g, '\u00a0');
export const kr = (n: number) => `${n < -0.5 ? '−' : ''}${tusen(n)}\u00a0kr`;
export const krKort = (n: number) => (Math.abs(n) >= 1e6 ? `${(n / 1e6).toFixed(1).replace('.', ',')}\u00a0mill` : Math.abs(n) >= 1e4 ? `${Math.round(n / 1000)}k` : `${n < -0.5 ? '−' : ''}${tusen(n)}`);
export const flertall = (n: number, en: string, flere: string) => `${n} ${n === 1 ? en : flere}`;

const st = StyleSheet.create({
  topp: { flexDirection: 'row', alignItems: 'center', gap: 7, minHeight: 20, paddingRight: 34 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 7, minHeight: 44, borderRadius: 22, paddingHorizontal: 16 },
  oppe: { position: 'absolute', left: 0, right: 0, top: 0 },
  skjult: { position: 'absolute', left: 0, right: 0, top: 0, opacity: 0 },
  merke: { width: 48, height: 48, borderRadius: 24, alignItems: 'center', justifyContent: 'center' },
  boble: { zIndex: 5, position: 'absolute', left: 8, right: 8, bottom: 8, minHeight: 52, borderRadius: 24, paddingLeft: 18, paddingRight: 6, flexDirection: 'row', alignItems: 'center', gap: 8, backgroundColor: 'rgba(44,44,46,.97)' },
  angre: { minHeight: 44, minWidth: 72, alignItems: 'center', justifyContent: 'center', borderRadius: 22, backgroundColor: 'rgba(255,255,255,.18)' },
});
