import { useEffect, useMemo, useRef, useState } from 'react';
import { PanResponder, Pressable, ScrollView, View } from 'react-native';
import type { Enhet } from '../../data';
import { Felt, Ikon, Kn, Skyver, st, Tx, trykkLett, useBlekk } from '../verktoy';
import { borte, type Egne, erPaa, type Gjor, kanFarge, kanStyrke, kelvinFarge, lysfarge, romIkon, settFlere, settLys, styrke } from './hus';

export const lysnavn = (e: Enhet, egne: Egne) => egne[e.id]?.navn || e.navn;
const ikon = (e: Enhet, egne: Egne) => egne[e.id]?.ikon || (erPaa(e) ? 'lightbulb.fill' : 'lightbulb');

/** Den vanlige, lille knappen: gul når den er på. Lik flisa fra før. */
export function Liten({ navn, symbol, paa, trykk, h, av }: { navn: string; symbol: string; paa: boolean; trykk: () => void; h: number; av?: boolean }) {
  const b = useBlekk();
  return (
    <Pressable onPress={() => { trykkLett(); trykk(); }} disabled={av} accessibilityRole="button" accessibilityLabel={navn} accessibilityState={{ selected: paa }}
      style={({ pressed }) => [{ flex: 1, height: h, alignItems: 'center', justifyContent: 'center', gap: 4, borderRadius: 14, borderCurve: 'continuous', backgroundColor: paa ? '#FFCC00' : b.felt }, av && { opacity: 0.45 }, pressed && { opacity: 0.6 }]}>
      <Ikon navn={symbol} str={h > 74 ? 28 : 24} farge={paa ? '#000' : b.blekk} />
      <Tx str={h > 74 ? 16 : 14} v="600" midt farge={paa ? '#000' : undefined}>{navn}</Tx>
    </Pressable>
  );
}

/** Stor bryter: trykk slår av og på, dra opp og ned dimmer. Fyllet viser hvor sterkt det lyser. */
export function Bryter({ e, egne, gjor, h }: { e: Enhet; egne: Egne; gjor: Gjor; h: number }) {
  const b = useBlekk(), v0 = styrke(e) / 100, kan = kanStyrke(e);
  const [drar, sett] = useState<number | null>(null);
  const r = useRef({ v0, v: v0, e, gjor, h, dratt: false });
  Object.assign(r.current, { v0, e, gjor, h });
  useEffect(() => sett(null), [v0]);
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true,
    onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: () => { r.current.dratt = false; r.current.v = r.current.v0; },
    onPanResponderMove: (_, g) => { if (!kan || (!r.current.dratt && Math.abs(g.dy) < 8)) return; r.current.dratt = true; r.current.v = Math.min(1, Math.max(0, r.current.v0 - g.dy / r.current.h)); sett(r.current.v); },
    onPanResponderRelease: () => {
      trykkLett();
      const { e: x, gjor: g, v, dratt } = r.current;
      if (!dratt) { sett(erPaa(x) ? 0 : 1); settLys(g, x, { paa: !erPaa(x) }); return; }
      settLys(g, x, v < 0.03 ? { paa: false } : { paa: true, styrke: Math.round(v * 100) });
    },
    onPanResponderTerminate: () => sett(null),
  }), [kan]);
  const v = drar ?? v0, paa = v > 0;
  return (
    <View {...pan.panHandlers} accessible accessibilityRole="button" accessibilityLabel={`${lysnavn(e, egne)}, ${paa ? `${Math.round(v * 100)} prosent` : 'av'}`} accessibilityActions={[{ name: 'activate' }]} onAccessibilityAction={() => settLys(gjor, e, { paa: !erPaa(e) })}
      style={{ flex: 1, height: h, borderRadius: 20, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: b.felt, opacity: borte(e) ? 0.45 : 1 }}>
      <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, bottom: 0, height: `${v * 100}%`, backgroundColor: erPaa(e) ? lysfarge(e) : '#FFC58A' }} />
      <View pointerEvents="none" style={{ flex: 1, padding: 12, justifyContent: 'space-between' }}>
        <View style={[st.rad, { justifyContent: 'space-between' }]}><Ikon navn={ikon(e, egne)} str={26} farge={v > 0.85 ? '#1C1C1E' : b.blekk} /><Tx str={16} v="700" tall farge={v > 0.85 ? '#1C1C1E' : undefined}>{paa ? `${Math.round(v * 100)} %` : 'Av'}</Tx></View>
        <Tx str={17} v="700" farge={v > 0.24 ? '#1C1C1E' : undefined}>{lysnavn(e, egne)}</Tx>
      </View>
    </View>
  );
}

const FARGER: { navn: string; f?: number[]; k?: number }[] = [{ navn: 'Stearinlys', k: 2000 }, { navn: 'Varmt', k: 2700 }, { navn: 'Vanlig', k: 4000 }, { navn: 'Dagslys', k: 6500 }, { navn: 'Oransje', f: [255, 120, 40] }, { navn: 'Rosa', f: [255, 90, 170] }, { navn: 'Lilla', f: [150, 90, 255] }, { navn: 'Blå', f: [60, 130, 255] }, { navn: 'Grønn', f: [70, 220, 130] }];
const rgb = (f: number[]) => `rgb(${f.join(',')})`;

/** Fargene under ei lampe. Bare de lampa tåler. */
export function Fargevalg({ e, gjor }: { e: Enhet; gjor: Gjor }) {
  const b = useBlekk();
  return (
    <ScrollView horizontal showsHorizontalScrollIndicator={false} style={{ height: 44, flexGrow: 0 }}>
      {FARGER.filter((x) => (x.k ? e.kan.includes('kelvin') : e.kan.includes('farge'))).map((x) => (
        <Pressable key={x.navn} onPress={() => { trykkLett(); settLys(gjor, e, { paa: true, ...(x.k ? { kelvin: x.k } : { farge: x.f }) }, `${e.navn} lyser ${x.navn.toLowerCase()}`); }} accessibilityRole="button" accessibilityLabel={`${x.navn} lys`} style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}>
          <View style={{ width: 32, height: 32, borderRadius: 16, backgroundColor: x.k ? kelvinFarge(x.k) : rgb(x.f!), borderWidth: 2, borderColor: b.strek }} />
        </Pressable>
      ))}
    </ScrollView>
  );
}

/** Ei lampe i den store visningen: navn, av/på, dimming og farge */
export function LysKort({ e, egne, gjor, rom }: { e: Enhet; egne: Egne; gjor: Gjor; /** Rommet har bare denne lampa: ett kort for begge */ rom?: string }) {
  const b = useBlekk(), paa = erPaa(e), [farger, settFarger] = useState(false);
  return (
    <View style={{ gap: 6, opacity: borte(e) ? 0.5 : 1 }}>
      <View style={st.rad}>
        <Pressable onPress={() => { trykkLett(); settLys(gjor, e, { paa: !paa }); }} disabled={borte(e)} accessibilityRole="switch" accessibilityState={{ checked: paa }} accessibilityLabel={lysnavn(e, egne)} style={({ pressed }) => [st.rad, { flex: 1, minHeight: 44 }, pressed && { opacity: 0.6 }]}>
          <View style={{ width: 36, height: 36, borderRadius: 18, alignItems: 'center', justifyContent: 'center', backgroundColor: paa ? lysfarge(e) : b.felt }}><Ikon navn={rom ? romIkon(rom) : ikon(e, egne)} str={20} farge={paa ? '#1C1C1E' : b.blekk} /></View>
          <Tx str={rom ? 22 : 19} v={rom ? '700' : '600'} stil={{ flex: 1 }}>{rom ?? lysnavn(e, egne)}</Tx>
          {borte(e) ? <Tx str={15} svak>Svarer ikke</Tx> : null}
        </Pressable>
        {kanFarge(e) && paa ? <Kn ikon="paintpalette.fill" navn={`Farge på ${lysnavn(e, egne)}`} valgt={farger} trykk={() => settFarger(!farger)} /> : null}
      </View>
      {/* Fargene står der skyveren var, så kortet beholder høyden */}
      {farger && paa ? <Fargevalg e={e} gjor={gjor} /> : kanStyrke(e) && !borte(e) ? <Skyver navn={`Lysstyrke ${lysnavn(e, egne)}`} verdi={styrke(e) / 100} farge={paa ? lysfarge(e) : '#FFC58A'} tekst={(v) => (v < 0.01 ? 'Av' : `${Math.round(v * 100)} %`)} slipp={(v) => settLys(gjor, e, v < 0.03 ? { paa: false } : { paa: true, styrke: Math.round(v * 100) })} /> : null}
    </View>
  );
}

/** Ett rom med alle lampene sine */
export function RomKort({ navn, lys, egne, gjor }: { navn: string; lys: Enhet[]; egne: Egne; gjor: Gjor }) {
  const b = useBlekk(), paa = lys.filter(erPaa);
  if (lys.length === 1) return <View style={{ backgroundColor: b.felt, borderRadius: 22, borderCurve: 'continuous', padding: 14 }}><LysKort e={lys[0]} egne={egne} gjor={gjor} rom={navn} /></View>;
  return (
    <View style={{ backgroundColor: b.felt, borderRadius: 22, borderCurve: 'continuous', padding: 14, gap: 12 }}>
      <View style={st.rad}><Ikon navn={romIkon(navn)} str={22} farge={b.blekk} /><Tx str={22} v="700" stil={{ flex: 1 }}>{navn}</Tx><Kn tekst={paa.length ? 'Slå av' : 'Slå på'} trykk={() => settFlere(gjor, lys.filter((e) => !borte(e)), !paa.length, `${navn}: lyset er ${paa.length ? 'av' : 'på'}`)} /></View>
      {lys.map((e) => <LysKort key={e.id} e={e} egne={egne} gjor={gjor} />)}
    </View>
  );
}

/** Rommet som én rad: trykk slår hele rommet av eller på */
export function RomRad({ navn, lys, gjor }: { navn: string; lys: Enhet[]; gjor: Gjor }) {
  const b = useBlekk(), paa = lys.filter(erPaa), snitt = paa.length ? Math.round(paa.reduce((s, e) => s + styrke(e), 0) / paa.length) : 0;
  return (
    <Pressable onPress={() => { trykkLett(); settFlere(gjor, lys.filter((e) => !borte(e)), !paa.length, `${navn}: lyset er ${paa.length ? 'av' : 'på'}`); }} accessibilityRole="switch" accessibilityState={{ checked: !!paa.length }} accessibilityLabel={navn}
      style={({ pressed }) => [st.rad, { minHeight: 48, gap: 12, paddingHorizontal: 10, borderRadius: 14, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: b.felt }, pressed && { opacity: 0.6 }]}>
      <View style={{ position: 'absolute', left: 0, top: 0, bottom: 0, width: `${snitt}%`, backgroundColor: paa.length ? lysfarge(paa[0]) : 'transparent', opacity: b.mork ? 0.5 : 0.8 }} />
      <Ikon navn={romIkon(navn)} str={22} farge={b.blekk} /><Tx str={19} v="600" stil={{ flex: 1 }}>{navn}</Tx><Tx str={17} v="700" tall>{paa.length ? `${snitt} %` : 'Av'}</Tx>
    </Pressable>
  );
}

const IKONER = ['lightbulb.fill', 'bed.double.fill', 'sofa.fill', 'fork.knife', 'book.fill', 'tv.fill', 'leaf.fill', 'heart.fill', 'star.fill', 'cat.fill'];
/** Eget navn og symbol på enhetene. Lagres mens han skriver. */
export function Navngi({ alle, egne, sett }: { alle: Enhet[]; egne: Egne; sett: (e: Egne) => void }) {
  return (
    <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false} keyboardShouldPersistTaps="handled">
      <View style={{ gap: 10 }}>
        <Tx str={18} svak>Trykk på symbolet for å bytte det. Skriv et eget navn, eller la feltet stå tomt.</Tx>
        {alle.map((e) => {
          const i = egne[e.id]?.ikon ?? IKONER[0];
          return <View key={e.id} style={st.rad}><Kn ikon={i} navn={`Bytt symbol på ${e.navn}`} trykk={() => sett({ ...egne, [e.id]: { ...egne[e.id], ikon: IKONER[(IKONER.indexOf(i) + 1) % IKONER.length] } })} /><Felt defaultValue={egne[e.id]?.navn} placeholder={e.navn} accessibilityLabel={`Navn på ${e.navn}`} onChangeText={(navn) => sett({ ...egne, [e.id]: { ...egne[e.id], navn } })} style={{ flex: 1 }} /></View>;
        })}
      </View>
    </ScrollView>
  );
}
