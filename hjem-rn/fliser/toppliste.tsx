import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Pressable, ScrollView, View } from 'react-native';
import { useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { stokket } from './bilder';
import { dagerMellom, dagnokkel, FELLES_VALG, Felt, Ikon, Kn, passe, Person, personFarge, Ramme, Skjold, type Stil, st, tekstValg, trykkLett, Tx, useAngre, useBlekk, useNa, useRolig } from './kjente2/verktoy';

/** `poeng`: høyest vinner. For «Finn parene» er det forsøk, og færrest vinner. */
type Res = { id: string; navn: string; spill: string; poeng: number; dato: string };
const BRIKKER = ['🚂', '🐈', '🏔️', '☕', '🌲', '⭐', '🍕', '🎸', '🚀', '🦊', '🌈', '🍉'];
const best = (r: Res[]) => { const m = new Map<string, Res>(); for (const x of r) { const s = m.get(x.navn); if (!s || x.poeng < s.poeng) m.set(x.navn, x); } return [...m.values()].sort((a, b) => a.poeng - b.poeng); };
const forsok = (n: number) => `${n} forsøk`;

function Toppliste(p: FlisProps) {
  const na = useNa(60000), idag = dagnokkel(na), { vis, bobla } = useAngre(), fraSpill = (useKilde('toppliste').data ?? []) as Res[];
  const egne = (Array.isArray(p.valg.resultater) ? p.valg.resultater : []) as Res[], alle = [...egne, ...fraSpill].filter((x) => x.spill === 'par');
  const look = tekstValg(p.valg.utseende, 'pall'), [hvem, settHvem] = useState<string | null>(null), [gjest, settGjest] = useState<string | null>(null), [tid, settTid] = useState<'dag' | 'uke' | 'alt'>('dag');
  const dagens = best(alle.filter((x) => x.dato === idag)), B = p.bredde - 32, lav = p.h === 1 && !p.stor;
  useEffect(() => { if (!p.stor) settHvem(null); }, [p.stor]);
  const stil: Stil = look === 'liste' ? { slag: 'system' } : { slag: 'farge', farger: ['#4A2C8F', '#8A4BD6'] };
  // Seire: én per dag til den som var best
  const seire = useMemo(() => { const s: Record<string, number> = {}; for (const d of new Set(alle.map((x) => x.dato))) { const v = best(alle.filter((x) => x.dato === d))[0]; if (v) s[v.navn] = (s[v.navn] ?? 0) + 1; } return Object.entries(s).sort((a, b) => b[1] - a[1]); }, [alle.length, idag]);
  const spillKnapp = <Kn tekst={dagens.length ? 'Slå rekorden' : 'Spill dagens'} ikon="play.fill" sterk trykk={p.maksimer} />;

  if (p.stor) {
    const brikke = ((p.bredde - 58) * 0.625 - 36) / 4 * 0.9;
    const utvalg = alle.filter((x) => tid === 'alt' || dagerMellom(x.dato, idag) < (tid === 'dag' ? 1 : 7));
    return (
      <Ramme p={p} stil={stil} ikon="trophy.fill" tittel="Husets toppliste" aksent="#7A4BD0" under={bobla} gap={12}>
        <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
          <View style={{ flex: 0.75, gap: 12 }}>
            <View style={st.rad}>{([['dag', 'I dag'], ['uke', 'Uka'], ['alt', 'Alltid']] as const).map(([v, n]) => <Kn key={v} tekst={n} valgt={v === tid} trykk={() => settTid(v)} />)}</View>
            {utvalg.length ? <Pall r={best(utvalg).slice(0, 3)} b={(p.bredde - 58) * 0.375} h={Math.min(330, p.hoyde * 0.46)} /> : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 12 }}><Ikon navn="trophy.fill" str={150} farge="#FFD23F" /><Tx str={26} v="700" midt>Ingen har spilt ennå. Vær først!</Tx></View>}
            <ScrollView style={{ flex: utvalg.length ? 1 : 0 }} showsVerticalScrollIndicator={false}><View style={{ gap: 6 }}>{best(utvalg).slice(3).map((x, i) => <Rad key={x.navn} x={x} nr={i + 4} str={24} />)}
              {seire.length ? <View style={{ gap: 10, paddingTop: 8 }}><Tx str={20} v="700">Dager som best</Tx>{seire.slice(0, 4).map(([n, s]) => <View key={n} style={[st.rad, { gap: 12 }]}><Person navn={n} str={38} /><View style={{ flex: 1, height: 30, borderRadius: 10, overflow: 'hidden' }}><View style={{ width: `${Math.max(14, (s / seire[0][1]) * 100)}%`, height: 30, borderRadius: 10, backgroundColor: personFarge(n), alignItems: 'flex-end', justifyContent: 'center', paddingRight: 10 }}><Tx str={19} v="800" farge="#fff">{String(s)}</Tx></View></View></View>)}</View> : null}</View></ScrollView>
          </View>
          <View style={{ flex: 1.25 }}>
            {hvem ? <Par nokkel={idag} navn={hvem} str={Math.min(p.hoyde - 190, (p.bredde - 58) * 0.62)} ferdig={(n) => { const r: Res = { id: Date.now().toString(36), navn: hvem, spill: 'par', poeng: n, dato: idag }; p.settValg({ resultater: [r, ...egne].slice(0, 400) }); vis(`${hvem} brukte ${forsok(n)}`, () => p.settValg({ resultater: egne })); }} bytt={() => settHvem(null)} /> : (
              <Skjold stil={{ flex: 1, justifyContent: 'center', gap: 18 }}>
                <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{BRIKKER.slice(0, 8).map((x) => <View key={x} style={{ width: brikke, height: brikke, borderRadius: brikke * 0.2, borderCurve: 'continuous', backgroundColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Tx str={brikke * 0.54}>{x}</Tx></View>)}</View>
                <Tx str={46} v="800">Finn parene</Tx><Tx str={21} svak>Snu to og to brikker. Færrest forsøk vinner. Alle får det samme brettet i dag.</Tx>
                <Tx str={24} v="700">Hvem spiller?</Tx>
                <View style={st.brikker}>{['Tor', 'Elisabeth'].map((n) => <Kn key={n} tekst={n} str={22} sterk farge={personFarge(n)} trykk={() => settHvem(n)} />)}<Kn tekst="Gjest" str={22} ikon="person.fill" valgt={gjest !== null} trykk={() => settGjest(gjest === null ? '' : null)} /></View>
                {gjest !== null ? <View style={st.rad}><Felt value={gjest} onChangeText={settGjest} autoFocus placeholder="Navnet på gjesten" accessibilityLabel="Navnet på gjesten" onSubmitEditing={() => settHvem(gjest.trim() || 'Gjest')} style={{ flex: 1 }} /><Kn tekst="Start" ikon="play.fill" sterk trykk={() => settHvem(gjest.trim() || 'Gjest')} /></View> : null}
              </Skjold>
            )}
          </View>
        </View>
      </Ramme>
    );
  }
  let inni: ReactNode;
  if (!dagens.length) inni = <View style={{ flex: 1, gap: 10, justifyContent: 'center', alignItems: 'flex-start' }}>{lav ? null : <View style={{ flexDirection: 'row', gap: 8 }}>{BRIKKER.slice(0, p.b > 1 ? 6 : 3).map((x) => <View key={x} style={{ width: 64, height: 64, borderRadius: 14, backgroundColor: 'rgba(255,255,255,.92)', alignItems: 'center', justifyContent: 'center' }}><Tx str={36}>{x}</Tx></View>)}</View>}<Tx str={passe('Hvem er best i dag?', B, lav ? 27 : 34, 20)} v="800">Hvem er best i dag?</Tx>{spillKnapp}</View>;
  else if (look === 'pall' && !lav) inni = <><Pall r={dagens.slice(0, 3)} b={B} h={p.hoyde - 32 - 28 - 54} /><View style={[st.rad, { justifyContent: 'center' }]}>{spillKnapp}</View></>;
  else if (lav) inni = <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 14 }}><Ikon navn="trophy.fill" str={56} farge="#FFD23F" /><View style={{ flex: 1, gap: 2 }}><Tx str={passe(dagens[0].navn, B - 80, 32, 18)} v="800">{dagens[0].navn}</Tx><Tx str={18} svak>{`leder med ${forsok(dagens[0].poeng)}`}</Tx></View>{p.b > 1 ? <View style={{ gap: 6, flex: 1 }}>{dagens.slice(1, 3).map((x, i) => <Rad key={x.navn} x={x} nr={i + 2} str={19} />)}</View> : null}{p.b > 1 ? spillKnapp : null}</View>;
  else inni = <><View style={{ flex: 1, gap: 8 }}>{dagens.slice(0, p.h > 2 ? 6 : 4).map((x, i) => <Rad key={x.navn} x={x} nr={i + 1} str={22} />)}</View><View style={{ flexDirection: 'row' }}>{spillKnapp}</View></>;
  return <Ramme p={p} stil={stil} ikon="trophy.fill" tittel="Husets toppliste" aksent="#7A4BD0" under={bobla}>{inni}</Ramme>;
}

const MEDALJE = ['#FFD23F', '#D5DBE6', '#E0955A'];
function Rad({ x, nr, str }: { x: Res; nr: number; str: number }) {
  const b = useBlekk();
  return <View style={[st.rad, { gap: 10, minHeight: str * 1.9 }]}><View style={{ width: str * 1.4, height: str * 1.4, borderRadius: str, alignItems: 'center', justifyContent: 'center', backgroundColor: MEDALJE[nr - 1] ?? b.felt }}><Tx str={str * 0.75} v="800" farge={nr < 4 ? '#2A1D00' : undefined}>{String(nr)}</Tx></View><Tx str={str} v="700" stil={{ flex: 1 }}>{x.navn}</Tx><Tx str={str} v="800" tall>{String(x.poeng)}</Tx></View>;
}

/** Seierspallen, vinneren i midten */
function Pall({ r, b, h }: { r: Res[]; b: number; h: number }) {
  const bredde = Math.min(150, (b - 16) / 3), topp = 84, H = [1, 0.7, 0.5].map((x) => Math.max(34, (h - topp) * x));
  return (
    <View style={{ height: h, flexDirection: 'row', alignItems: 'flex-end', justifyContent: 'center', gap: 8 }}>
      {[1, 0, 2].map((i) => { const x = r[i]; return x ? (
        <View key={i} style={{ width: bredde, alignItems: 'center', gap: 4 }}>
          <Person navn={x.navn} str={i ? 38 : 46} /><Tx str={passe(x.navn, bredde, 19, 13)} v="700" midt>{x.navn}</Tx>
          <View style={{ width: bredde, height: H[i], borderTopLeftRadius: 14, borderTopRightRadius: 14, backgroundColor: MEDALJE[i], alignItems: 'center', justifyContent: 'center' }}><Tx str={i ? 26 : 34} v="800" farge="#2A1D00" tall>{String(x.poeng)}</Tx></View>
        </View>
      ) : <View key={i} style={{ width: bredde }} />; })}
    </View>
  );
}

/** «Finn parene»: 4 × 4 brikker. Brettet er det samme for alle hele dagen. */
function Par({ nokkel, navn, str, ferdig, bytt }: { nokkel: string; navn: string; str: number; ferdig: (forsok: number) => void; bytt: () => void }) {
  const fro = Number(nokkel.replace(/-/g, '')), [runde, settRunde] = useState(0);
  const brett = useMemo(() => { const valgt = stokket(BRIKKER.length, fro + 7).slice(0, 8), par = [...valgt, ...valgt]; return stokket(16, fro).map((i) => BRIKKER[par[i]]); }, [fro]);
  const [apne, settApne] = useState<number[]>([]), [tatt, settTatt] = useState<string[]>([]), [n, settN] = useState(0), vent = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(vent.current), []);
  const snu = (i: number) => {
    if (apne.includes(i) || tatt.includes(brett[i])) return;
    // Rask spiller: et nytt trykk lukker de to som ikke passet, med en gang
    if (apne.length === 2) { clearTimeout(vent.current); settApne([i]); trykkLett(); return; }
    trykkLett();
    const ny = [...apne, i];
    settApne(ny);
    if (ny.length < 2) return;
    const m = n + 1; settN(m);
    if (brett[ny[0]] === brett[ny[1]]) { const t = [...tatt, brett[i]]; settTatt(t); settApne([]); if (t.length === 8) ferdig(m); }
    else vent.current = setTimeout(() => settApne([]), 900);
  };
  const igjen = () => { settApne([]); settTatt([]); settN(0); settRunde(runde + 1); };
  const rute = (str - 30) / 4, alt = tatt.length === 8;
  return (
    <Skjold stil={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 14 }}>
      <View style={[st.rad, { width: str }]}><Person navn={navn} str={34} /><Tx str={24} v="700" stil={{ flex: 1 }}>{alt ? 'Ferdig!' : navn}</Tx><Tx str={24} v="800" tall>{forsok(n)}</Tx></View>
      <View style={{ width: str, flexDirection: 'row', flexWrap: 'wrap', gap: 10 }}>{brett.map((x, i) => <Brikke key={`${runde}.${i}`} x={x} str={rute} oppe={apne.includes(i) || tatt.includes(x)} tatt={tatt.includes(x)} nr={i} trykk={() => snu(i)} />)}</View>
      <View style={st.rad}>{alt ? <Kn tekst="En gang til" ikon="arrow.counterclockwise" sterk trykk={igjen} /> : null}<Kn tekst="Bytt spiller" ikon="person.2.fill" trykk={bytt} /></View>
    </Skjold>
  );
}
function Brikke({ x, str, oppe, tatt, nr, trykk }: { x: string; str: number; oppe: boolean; tatt: boolean; nr: number; trykk: () => void }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(oppe ? 1 : 0)).current;
  useEffect(() => { Animated.timing(v, { toValue: oppe ? 1 : 0, duration: rolig ? 0 : 260, easing: Easing.inOut(Easing.quad), useNativeDriver: true }).start(); }, [oppe]);
  const side = { position: 'absolute' as const, width: str, height: str, borderRadius: str * 0.2, borderCurve: 'continuous' as const, alignItems: 'center' as const, justifyContent: 'center' as const, backfaceVisibility: 'hidden' as const };
  return (
    <Pressable onPress={trykk} accessibilityRole="button" accessibilityLabel={oppe ? `Brikke ${nr + 1}, ${x}` : `Brikke ${nr + 1}, skjult`} style={{ width: str, height: str, opacity: tatt ? 0.55 : 1 }}>
      <Animated.View style={[side, { backgroundColor: '#2C1A5C', borderWidth: 2, borderColor: 'rgba(255,255,255,.35)', transform: [{ perspective: 700 }, { rotateY: v.interpolate({ inputRange: [0, 1], outputRange: ['0deg', '180deg'] }) }] }]}><Ikon navn="tram.fill" str={str * 0.36} farge="rgba(255,255,255,.5)" /></Animated.View>
      <Animated.View style={[side, { backgroundColor: '#fff', transform: [{ perspective: 700 }, { rotateY: v.interpolate({ inputRange: [0, 1], outputRange: ['180deg', '360deg'] }) }] }]}><Tx str={str * 0.54}>{x}</Tx></Animated.View>
    </Pressable>
  );
}

export const toppliste: FlisType = {
  type: 'toppliste', navn: 'Husets toppliste', ikon: 'trophy.fill', farge: '#7A4BD0', under: 'Dagens minispill, og hvem som leder', kategori: 'Moro', b: 1, h: 2, populær: 68,
  kilder: ['toppliste'], Flis: Toppliste,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'pall', mulige: [{ v: 'pall', navn: 'Seierspall' }, { v: 'liste', navn: 'Rolig liste' }] }, ...FELLES_VALG],
};
