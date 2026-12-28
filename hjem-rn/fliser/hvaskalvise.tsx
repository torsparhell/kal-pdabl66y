import { Image } from 'expo-image';
import { LinearGradient } from 'expo-linear-gradient';
import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, ScrollView, StyleSheet, View } from 'react-native';
import Svg, { Circle, G, Path, Text as SvgText } from 'react-native-svg';
import { useKilde } from './data';
import { useHar } from './data';
import { Kan } from './kan';
import type { FlisProps, FlisType } from './typer';
import { stokket } from './bilder';
import { dagerMellom, dagnokkel, FELLES_VALG, Felt, Ikon, Kn, passe, Ramme, Skjold, type Stil, st, Symbolknapp, tekstValg, Tx, useAngre, useBlekk, useNa, useRolig, varighet } from './kjente2/verktoy';

type Tittel = { id: string; navn: string; slag?: string; minutter?: number; bilde?: string; fortsett?: string; egen?: boolean };
const HJUL = ['#E8743B', '#7A4BD0', '#1C8C93', '#D4589B', '#2F7FE0', '#C99A1A', '#2E9E6B', '#A8432A'];
const kort = (t: Tittel) => [t.fortsett ?? t.slag, t.minutter ? varighet(t.minutter * 60) : ''].filter(Boolean).join(' · ');

function HvaSkalViSe(p: FlisProps) {
  const k = useKilde('seogse'), idag = dagnokkel(useNa(60000)), { gjor, vis, bobla } = useAngre();
  const egne = ((Array.isArray(p.valg.titler) ? p.valg.titler : []) as Tittel[]).map((t) => ({ ...t, egen: true })), alle: Tittel[] = [...((k.data ?? []) as Tittel[]), ...egne];
  const look = tekstValg(p.valg.utseende, 'plakat'), hopp = Number(p.valg.hopp) || 0, [ny, settNy] = useState(''), [vant, settVant] = useState<string | null>(null);
  // Tre nye forslag hver dag, det han er midt i kommer først
  const midtI = alle.filter((t) => t.fortsett), resten = alle.filter((t) => !t.fortsett), rekke = resten.length ? stokket(resten.length, dagerMellom('2026-01-01', idag) + 11).map((i) => resten[i]) : [];
  const forslag = [...midtI, ...rekke], start = forslag.length ? (hopp * 3) % forslag.length : 0, tre = [...forslag.slice(start), ...forslag.slice(0, start)].slice(0, 3);
  const harTv = useHar('tv.spill'), spill = (t: Tittel) => gjor('tv.spill', { id: t.id, navn: t.navn }, `${t.navn} starter på TV-en`);
  const leggTil = () => { const n = ny.trim(); settNy(''); if (n) { p.settValg({ titler: [...egne, { id: 'e' + Date.now().toString(36), navn: n }] }); vis(`${n} er på lista`, () => p.settValg({ titler: egne })); } };
  const stil: Stil = look === 'tradisjonell' ? { slag: 'system' } : { slag: 'farge', farger: ['#141428', '#3B2360'] };
  const lav = p.h === 1 && !p.stor, B = p.bredde - 32, H = p.hoyde - 60, bytt = alle.length > 3 ? <Symbolknapp ikon="arrow.triangle.2.circlepath" navn="Vis tre andre" trykk={() => p.settValg({ hopp: hopp + 1 })} /> : undefined;

  if (p.stor) return (
    <Ramme p={p} stil={stil} ikon="film.fill" tittel="Hva skal vi se?" aksent="#7A4BD0" under={bobla} gap={12}>
      <View style={{ flex: 1, flexDirection: 'row', gap: 28 }}>
        <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 18 }}>{alle.length > 1 ? <Lykkehjul titler={forslag.slice(0, 8)} str={Math.min(p.hoyde - 210, B * 0.44)} vant={settVant} /> : <Tx str={22} svak midt>Legg til minst to titler, så velger lykkehjulet for dere.</Tx>}
          {vant && alle.find((t) => t.id === vant) ? <View style={[st.rad, { gap: 14 }]}><Tx str={passe(alle.find((t) => t.id === vant)!.navn, 330, 32, 20)} v="800">{alle.find((t) => t.id === vant)!.navn}</Tx><Kan navn="tv.spill"><Kn tekst="Start på TV-en" ikon="play.fill" sterk trykk={() => spill(alle.find((t) => t.id === vant)!)} /></Kan></View> : null}</View>
        <View style={{ flex: 1, gap: 10 }}>
          <Tx str={22} v="700">Ønskelista</Tx>
          <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}><View style={{ gap: 8 }}>{forslag.map((t) => <Rad key={t.id} t={t} valgt={t.id === vant} spill={harTv ? () => spill(t) : undefined} slett={t.egen ? () => { p.settValg({ titler: egne.filter((x) => x.id !== t.id) }); vis(`${t.navn} er tatt bort`, () => p.settValg({ titler: egne })); } : undefined} />)}</View></ScrollView>
          <Skjold stil={st.rad}><Felt value={ny} onChangeText={settNy} onSubmitEditing={leggTil} submitBehavior="submit" placeholder="Noe dere vil se" accessibilityLabel="Legg til i ønskelista" style={{ flex: 1 }} /><Kn ikon="plus" navn="Legg til" sterk av={!ny.trim()} trykk={leggTil} /></Skjold>
        </View>
      </View>
    </Ramme>
  );
  let inni: ReactNode;
  if (!alle.length) inni = <Skjold stil={{ flex: 1, justifyContent: 'center', gap: 10 }}>{lav ? null : <><Ikon navn="film.fill" str={44} farge="#B79CFF" /><Tx str={24} v="700">Hva vil dere se?</Tx><Tx str={18} svak>Skriv inn noen titler, så foreslår flisa og lykkehjulet velger.</Tx></>}<View style={st.rad}><Felt value={ny} onChangeText={settNy} onSubmitEditing={leggTil} submitBehavior="submit" placeholder="Film eller serie" accessibilityLabel="Film eller serie" style={{ flex: 1 }} /><Kn ikon="plus" navn="Legg til" sterk av={!ny.trim()} trykk={leggTil} /></View></Skjold>;
  else if (look === 'hjul' && !lav) inni = <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', flexDirection: p.b > 1 ? 'row' : 'column', gap: 16 }}><Lykkehjul titler={forslag.slice(0, 8)} str={Math.min(H - (p.b > 1 ? 4 : 52), B * (p.b > 1 ? 0.5 : 1))} vant={settVant} liten />{vant || p.b > 1 ? <View style={{ flexShrink: 1, gap: 10, alignItems: p.b > 1 ? 'flex-start' : 'center', flexDirection: p.b > 1 ? 'column' : 'row' }}><Tx str={p.b > 1 ? 28 : 20} v="800">{vant ? alle.find((t) => t.id === vant)?.navn : 'Snurr hjulet'}</Tx>{vant ? <Kn tekst="Start" ikon="play.fill" sterk trykk={() => spill(alle.find((t) => t.id === vant)!)} /> : null}</View> : null}</View>;
  else if (p.b === 1 && !lav) { const h = (H - 16) / 3; inni = <View style={{ gap: 8 }}>{tre.map((t) => <Plakat key={t.id} t={t} b={B} h={h} trykk={harTv ? () => spill(t) : undefined} rad />)}</View>; }
  else { const n = Math.min(tre.length, p.b === 1 ? 1 : 3), b = (B - (n - 1) * 10) / n; inni = <View style={{ flex: 1, flexDirection: 'row', gap: 10 }}>{tre.slice(0, n).map((t) => <Plakat key={t.id} t={t} b={b} h={H} trykk={harTv ? () => spill(t) : undefined} />)}</View>; }
  return <Ramme p={p} stil={stil} ikon="film.fill" tittel="Hva skal vi se?" aksent="#7A4BD0" under={bobla} hoyre={look === 'hjul' && !lav ? undefined : bytt}>{inni}</Ramme>;
}

function Plakat({ t, b, h, trykk, rad }: { t: Tittel; b: number; h: number; trykk?: () => void; rad?: boolean }) {
  const str = passe(t.navn, b - 64, h > 200 ? 28 : 21, 15, h > 200 ? 2 : 1), i = [...t.navn].reduce((a, c) => a + c.charCodeAt(0), 0) % HJUL.length;
  return (
    <Pressable onPress={trykk} disabled={!trykk} accessibilityRole={trykk ? 'button' : undefined} accessibilityLabel={trykk ? `Start ${t.navn} på TV-en` : t.navn} style={({ pressed }) => [{ width: b, height: h, borderRadius: 18, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: HJUL[i], justifyContent: 'flex-end', padding: 12 }, pressed && { opacity: 0.7 }]}>
      {t.bilde ? <Image source={{ uri: t.bilde }} style={StyleSheet.absoluteFill} contentFit="cover" transition={400} /> : null}
      <LinearGradient colors={['rgba(0,0,0,.05)', 'rgba(0,0,0,.78)']} style={StyleSheet.absoluteFill} />
      <View style={[st.rad, { alignItems: 'flex-end' }]}><View style={{ flex: 1 }}><Tx str={str} v="800" farge="#fff">{t.navn}</Tx>{kort(t) && (rad || h > 80) ? <Tx str={15} v="500" farge="rgba(255,255,255,.88)">{kort(t)}</Tx> : null}</View>{trykk ? <View style={{ width: 34, height: 34, borderRadius: 17, backgroundColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Ikon navn="play.fill" str={17} farge="#000" /></View> : null}</View>
    </Pressable>
  );
}

function Rad({ t, valgt, spill, slett }: { t: Tittel; valgt: boolean; spill?: () => void; slett?: () => void }) {
  const b = useBlekk();
  return <View style={[st.rad, { gap: 12, padding: 8, borderRadius: 16, borderCurve: 'continuous', backgroundColor: valgt ? b.strek : b.felt }]}>{t.bilde ? <Image source={{ uri: t.bilde }} style={{ width: 64, height: 48, borderRadius: 8 }} contentFit="cover" /> : <View style={{ width: 64, height: 48, borderRadius: 8, backgroundColor: b.felt, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="film.fill" str={22} farge={b.svak} /></View>}<View style={{ flex: 1 }}><Tx str={19} v="700">{t.navn}</Tx>{kort(t) ? <Tx str={15} svak>{kort(t)}</Tx> : null}</View>{slett ? <Kn ikon="minus.circle" navn={`Ta bort ${t.navn}`} trykk={slett} /> : null}{spill ? <Kn ikon="play.fill" navn={`Start ${t.navn} på TV-en`} trykk={spill} /> : null}</View>;
}

/** Lykkehjulet. Snurrer to–tre sekunder og stopper på en tilfeldig tittel. Uten bevegelse velger det med en gang. */
function Lykkehjul({ titler, str, vant, liten }: { titler: Tittel[]; str: number; vant: (id: string | null) => void; liten?: boolean }) {
  const v = useRef(new Animated.Value(0)).current, staar = useRef(0), [snurrer, sett] = useState(false), rolig = useRolig(), n = titler.length, del = 360 / n;
  useEffect(() => () => v.stopAnimation(), []);
  const snurr = () => {
    if (snurrer) return;
    const i = Math.floor(Math.random() * n), maal = 360 - (i + 0.5) * del, naa = ((staar.current % 360) + 360) % 360, til = staar.current + 360 * (rolig ? 0 : 5) + ((maal - naa + 360) % 360);
    vant(null); sett(true); staar.current = til;
    Animated.timing(v, { toValue: til, duration: rolig ? 0 : 3200, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start(({ finished }) => { if (finished) { sett(false); vant(titler[i].id); } });
  };
  const pkt = (g: number, r: number) => `${100 + r * Math.sin((g * Math.PI) / 180)} ${100 - r * Math.cos((g * Math.PI) / 180)}`;
  return (
    <Pressable onPress={snurr} accessibilityRole="button" accessibilityLabel="Snurr lykkehjulet" style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Animated.View style={{ position: 'absolute', width: str, height: str, transform: [{ rotate: v.interpolate({ inputRange: [0, 360], outputRange: ['0deg', '360deg'] }) }] }}>
        <Svg width={str} height={str} viewBox="0 0 200 200">
          <Circle cx={100} cy={100} r={98} fill="#fff" />
          {titler.map((t, i) => { const m = (i + 0.5) * del, f = Math.min(12, 60 / (t.navn.length * 0.56)); return <G key={t.id}><Path d={`M100 100L${pkt(i * del, 93)}A93 93 0 ${del > 180 ? 1 : 0} 1 ${pkt((i + 1) * del, 93)}Z`} fill={HJUL[i % HJUL.length]} />{f > 5.4 ? <SvgText x={100} y={100} fill="#fff" fontSize={f} fontWeight="700" fontFamily="ui-rounded" textAnchor="end" transform={`rotate(${m - 90} 100 100) translate(86 ${f * 0.35})`}>{t.navn}</SvgText> : null}</G>; })}
        </Svg>
      </Animated.View>
      <View style={{ position: 'absolute', top: -4, width: 0, height: 0, borderLeftWidth: str * 0.045, borderRightWidth: str * 0.045, borderTopWidth: str * 0.085, borderLeftColor: 'transparent', borderRightColor: 'transparent', borderTopColor: '#FFD23F' }} />
      <View style={{ width: str * 0.24, height: str * 0.24, borderRadius: str, backgroundColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Tx str={liten ? Math.max(14, str * 0.065) : 24} v="800" farge="#141428">Snurr</Tx></View>
    </Pressable>
  );
}

export const hvaskalvise: FlisType = {
  type: 'hvaskalvise', navn: 'Hva skal vi se?', ikon: 'film.fill', farge: '#3B2360', under: 'Tre forslag, og et lykkehjul som velger', kategori: 'Oss', b: 2, h: 1, populær: 70,
  kilder: ['seogse'], Flis: HvaSkalViSe,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'plakat', mulige: [{ v: 'plakat', navn: 'Plakater' }, { v: 'hjul', navn: 'Lykkehjul' }, { v: 'tradisjonell', navn: 'Rolig' }] }, ...FELLES_VALG],
};
