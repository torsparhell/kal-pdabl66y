import { useMemo, useRef, useState } from 'react';
import { PanResponder, View } from 'react-native';
import Svg, { Circle, Defs, LinearGradient, Path, Stop } from 'react-native-svg';
import { useKilde } from './data';
import { attr, FELLES, form, type Gjor, grader, type HusEnhet, Kn, kort, malere, Mangler, maalt, Merke, navnet, plass, Rad, Rader, Ramme, svarer, SVARER_IKKE, Tx, useGjor, useHus, utvalg, valgt } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Målt og ønsket temperatur. Dra på skiva for å endre. Sendes først når han slipper, og kan angres.

const MODUS: Record<string, string> = { heat: 'Varmer', cool: 'Kjøler', auto: 'Styrer seg selv', heat_cool: 'Styrer seg selv', dry: 'Tørker lufta', fan_only: 'Bare vifte' };
const GJOR: Record<string, string> = { heating: 'Varmer nå', preheating: 'Varmer nå', cooling: 'Kjøler nå', drying: 'Tørker lufta', fan: 'Bare vifte', idle: 'Holder varmen', defrosting: 'Tiner seg' };
const status = (e: HusEnhet) => (!svarer(e) ? SVARER_IKKE : e.tilstand === 'off' ? 'Av' : GJOR[String(e.attr.hvac_action ?? '')] ?? MODUS[e.tilstand] ?? 'På');
const grenser = (e: HusEnhet) => ({ min: attr(e, 'min_temp') ?? 7, maks: attr(e, 'max_temp') ?? 30, steg: attr(e, 'target_temp_step') ?? 0.5 });
const FRA = 135, SVEIP = 270;
const punkt = (r: number, a: number) => { const v = ((FRA + SVEIP * a) * Math.PI) / 180; return [50 + r * Math.cos(v), 50 + r * Math.sin(v)]; };
const bue = (r: number, a: number, b: number) => { const [x1, y1] = punkt(r, a), [x2, y2] = punkt(r, b); return `M${x1} ${y1}A${r} ${r} 0 ${(b - a) * SVEIP > 180 ? 1 : 0} 1 ${x2} ${y2}`; };

function settGrader(g: Gjor, e: HusEnhet, til: number) {
  const { min, maks } = grenser(e), for_ = attr(e, 'temperature'), n = Math.max(min, Math.min(maks, til));
  if (n === for_) return;
  g.kjor(`${navnet(e)}: ${grader(n)}`, 'hus.varme', { id: e.id, grader: n }, { ser: [{ e, attr: { temperature: n } }], angre: for_ === undefined ? undefined : () => { g.kjor(null, 'hus.varme', { id: e.id, grader: for_ }, { ser: [{ e, attr: { temperature: for_ } }] }); } });
}
function slaa(g: Gjor, e: HusEnhet) {
  const paa = e.tilstand === 'off', forrige = e.tilstand;
  g.kjor(`${navnet(e)} er ${paa ? 'på' : 'av'}`, 'hus.varme', { id: e.id, paa }, { ser: [{ e, tilstand: paa ? 'heat' : 'off' }], angre: () => { g.kjor(null, 'hus.varme', { id: e.id, paa: !paa, ...(paa ? {} : { modus: forrige }) }, { ser: [{ e, tilstand: forrige }] }); } });
}

function Skive({ e, g, str, trykk }: { e: HusEnhet; g: Gjor; str: number; /** Trykk midt i skiva */ trykk?: () => void }) {
  const { min, maks, steg } = grenser(e), maal = attr(e, 'temperature'), naa = attr(e, 'current_temperature'), virker = svarer(e) && e.tilstand !== 'off' && maal !== undefined;
  const [dra, settDra] = useState<number | null>(null), ref = useRef({ e, g, str, virker, trykk, start: [0, 0] });
  ref.current = { ...ref.current, e, g, str, virker, trykk };
  const fra = (x: number, y: number) => {
    const m = ref.current.str / 2;
    let a = (Math.atan2(y - m, x - m) * 180) / Math.PI - FRA;
    while (a < 0) a += 360;
    // Åpningen nederst: nærmeste ende
    if (a > SVEIP) a = a > SVEIP + (360 - SVEIP) / 2 ? 0 : SVEIP;
    return Math.round((min + (a / SVEIP) * (maks - min)) / steg) * steg;
  };
  const naaFra = useRef(fra);
  naaFra.current = fra;
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => ref.current.virker, onMoveShouldSetPanResponder: () => ref.current.virker, onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: (h) => { ref.current.start = [h.nativeEvent.locationX, h.nativeEvent.locationY]; },
    onPanResponderMove: (_, d) => { if (Math.abs(d.dx) + Math.abs(d.dy) > 3) settDra(naaFra.current(ref.current.start[0] + d.dx, ref.current.start[1] + d.dy)); },
    onPanResponderRelease: (_, d) => {
      const [x, y] = ref.current.start, m = ref.current.str / 2, r = Math.hypot(x - m, y - m);
      settDra(null);
      // Et trykk teller bare på selve ringen, ikke midt i tallet
      if (Math.abs(d.dx) + Math.abs(d.dy) > 3 || r > m * 0.66) settGrader(ref.current.g, ref.current.e, naaFra.current(x + d.dx, y + d.dy)); else ref.current.trykk?.();
    },
    onPanResponderTerminate: () => settDra(null),
  }), []);
  const v = dra ?? maal, and = (t: number) => Math.max(0, Math.min(1, (t - min) / (maks - min || 1))), id = `v${e.id.replace(/\W/g, '')}`, [kx, ky] = punkt(42, and(v ?? min)), [ax, ay] = punkt(33, and(naa ?? min)), [bx, by] = punkt(27, and(naa ?? min));
  return (
    <View {...pan.panHandlers} accessibilityRole="adjustable" accessibilityLabel={`${navnet(e)}, ønsket temperatur`} accessibilityValue={{ text: grader(v) }} accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]}
      onAccessibilityAction={(h) => { if (virker) settGrader(g, e, maal! + (h.nativeEvent.actionName === 'increment' ? steg : -steg)); }} style={{ width: str, height: str }}>
      <View pointerEvents="none" style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
        <Svg width={str} height={str} viewBox="0 0 100 100" style={{ position: 'absolute' }}>
          <Defs><LinearGradient id={id} gradientUnits="userSpaceOnUse" x1="8" y1="0" x2="92" y2="0"><Stop offset="0" stopColor="#8FD3FF" /><Stop offset="0.5" stopColor="#FFE3A6" /><Stop offset="1" stopColor="#FF9A5C" /></LinearGradient></Defs>
          <Path d={bue(42, 0, 1)} stroke="rgba(0,0,0,.22)" strokeWidth={11} strokeLinecap="round" fill="none" />
          {virker && v !== undefined ? <Path d={bue(42, 0, Math.max(0.005, and(v)))} stroke={`url(#${id})`} strokeWidth={11} strokeLinecap="round" fill="none" /> : null}
          {naa !== undefined && svarer(e) ? <Path d={`M${ax} ${ay}L${bx} ${by}`} stroke="#fff" strokeWidth={2.6} strokeLinecap="round" /> : null}
          {virker ? <><Circle cx={kx} cy={ky} r={7.6} fill="#fff" /><Circle cx={kx} cy={ky} r={3} fill="#D2622A" /></> : null}
        </Svg>
        <Tx str={str * 0.27} vekt="800">{virker ? grader(v) : grader(svarer(e) ? naa : undefined)}</Tx>
        {str > 105 ? <Tx str={Math.max(13, str * 0.085)} vekt="600" svak>{virker ? 'ønsket' : 'målt nå'}</Tx> : null}
      </View>
    </View>
  );
}

/** Rett skinne med samme regler som skiva */
function Skinne({ e, g }: { e: HusEnhet; g: Gjor }) {
  const { min, maks, steg } = grenser(e), maal = attr(e, 'temperature'), naa = attr(e, 'current_temperature'), virker = svarer(e) && e.tilstand !== 'off' && maal !== undefined, [dra, settDra] = useState<number | null>(null);
  const ref = useRef({ b: 1, x: 0, e, g, min, maks, steg, virker });
  ref.current = { ...ref.current, e, g, min, maks, steg, virker };
  const fra = (x: number) => { const r = ref.current; return Math.round((r.min + Math.max(0, Math.min(1, (x - 14) / (r.b - 28))) * (r.maks - r.min)) / r.steg) * r.steg; };
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => ref.current.virker, onMoveShouldSetPanResponder: () => ref.current.virker, onPanResponderTerminationRequest: () => false,
    onPanResponderGrant: (h) => { ref.current.x = h.nativeEvent.locationX; settDra(fra(ref.current.x)); }, onPanResponderMove: (_, d) => settDra(fra(ref.current.x + d.dx)),
    onPanResponderRelease: (_, d) => { settDra(null); settGrader(ref.current.g, ref.current.e, fra(ref.current.x + d.dx)); }, onPanResponderTerminate: () => settDra(null),
  }), []);
  const v = dra ?? maal, pos = (t: number) => `${Math.max(0, Math.min(1, (t - min) / (maks - min || 1))) * 100}%` as const;
  return (
    <View style={{ gap: 2 }}>
      <Rad><Tx str={32} vekt="800">{grader(svarer(e) ? naa : undefined)}</Tx><Tx str={15} svak style={{ flex: 1 }}>nå</Tx>{virker ? <><Tx str={15} svak>ønsket</Tx><Tx str={32} vekt="800" style={{ color: '#FFE3A6' }}>{grader(v)}</Tx></> : <Tx str={17} vekt="700">{status(e)}</Tx>}</Rad>
      <View {...pan.panHandlers} onLayout={(h) => { ref.current.b = h.nativeEvent.layout.width; }} accessibilityRole="adjustable" accessibilityLabel={`${navnet(e)}, ønsket temperatur`} accessibilityValue={{ text: grader(v) }} style={{ height: 44, justifyContent: 'center', opacity: virker ? 1 : 0.4 }}>
        <View pointerEvents="none" style={{ height: 14, borderRadius: 7, backgroundColor: 'rgba(0,0,0,.24)', marginHorizontal: 14 }}>
          {virker ? <View style={{ width: pos(v!), height: 14, borderRadius: 7, backgroundColor: '#FFC27A' }} /> : null}
          {naa === undefined ? null : <View style={{ position: 'absolute', left: pos(naa), top: -5, width: 4, height: 24, marginLeft: -2, borderRadius: 2, backgroundColor: '#fff' }} />}
          {virker ? <View style={{ position: 'absolute', left: pos(v!), top: -8, width: 30, height: 30, marginLeft: -15, borderRadius: 15, backgroundColor: '#fff', borderWidth: 7, borderColor: '#D2622A' }} /> : null}
        </View>
      </View>
    </View>
  );
}

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { B, H } = plass(p), look = valgt<string>(p, 'utseende', 'skive'), vaer = useKilde('vaer').data?.[0]?.naa?.temp;
  const alle = utvalg(p, hus.alle.filter((e) => e.slag === 'varme')).slice().sort((a, b) => Number(svarer(b)) - Number(svarer(a))), e = alle[0];
  const uteM = malere(hus.alle, 'temperature').find((x) => /(^|[^a-zæøå])(ute|utendørs|outdoor|outside)([^a-zæøå]|$)/i.test(`${x.id.replace(/_/g, ' ')} ${x.navn}`) && svarer(x)), ute = maalt(uteM) ?? vaer;
  const Ute = ute === undefined ? null : <Merke ikon="thermometer.medium" tekst={`${grader(ute)} ute`} />;
  const knapper = (x: HusEnhet, liten?: boolean) => { const m = attr(x, 'temperature'), s = grenser(x).steg; return !svarer(x) ? null : x.tilstand === 'off' ? <Kn sterk ikon="power" tekst="Slå på" trykk={() => slaa(g, x)} /> : m === undefined ? null : <Rad><Kn ikon="minus" navn="Kaldere" trykk={() => settGrader(g, x, m - s)} /><Kn ikon="plus" navn="Varmere" trykk={() => settGrader(g, x, m + s)} />{liten ? null : <Kn ikon="power" navn="Slå av" trykk={() => slaa(g, x)} />}</Rad>; };
  const maalNaa = (x: HusEnhet) => (attr(x, 'current_temperature') !== undefined && svarer(x) && x.tilstand !== 'off' ? `${grader(attr(x, 'current_temperature'))} nå` : undefined);
  const kortet = (x: HusEnhet, str: number) => (
    <View key={x.id} style={{ alignItems: 'center', justifyContent: 'center', gap: 6, flex: 1 }}>
      <Tx str={p.stor ? 22 : 18} vekt="700" midt>{navnet(x)}</Tx><View style={{ marginBottom: -str * 0.09 }}><Skive e={x} g={g} trykk={p.stor ? undefined : p.maksimer} str={str} /></View>
      <Tx str={p.stor ? 18 : 16} vekt="600" svak midt>{[maalNaa(x), status(x)].filter(Boolean).join(' · ')}</Tx>{knapper(x)}
    </View>
  );
  const inni = !e ? <Mangler p={p} hus={hus} ikon="thermometer.medium" hva="Målt og ønsket temperatur" finner="Fant ingen varme eller varmepumpe i Home Assistant" />
    : p.stor ? <><View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', gap: 20 }}>{alle.slice(0, 4).map((x) => kortet(x, Math.min(470, B / Math.min(4, alle.length) - 24, H - (Ute || alle.length > 4 ? 166 : 132))))}</View>{Ute || alle.length > 4 ? <Rad stil={{ gap: 22, justifyContent: 'center' }}>{Ute}{alle.slice(4).map((x) => <Merke key={x.id} tekst={`${navnet(x)} ${grader(attr(x, 'current_temperature'))}`} />)}</Rad> : null}</>
    : look === 'skinne' ? <Rader p={p} luft={8} rader={alle.map((x) => ({ id: x.id, rad: <View>{alle.length > 1 && p.h > 1 ? <Tx str={17} vekt="700">{navnet(x)}</Tx> : null}<Skinne e={x} g={g} /></View> }))} />
    : f === 'liten' ? <Rad stil={{ flex: 1, gap: 14 }}><Skive e={e} g={g} trykk={p.stor ? undefined : p.maksimer} str={Math.min(136, H + 6)} /><View style={{ flex: 1, gap: 4, justifyContent: 'center' }}><Tx str={18} vekt="800">{navnet(e)}</Tx><Tx str={15} vekt="600" svak>{maalNaa(e) ?? status(e)}</Tx>{knapper(e, true) ?? Ute}</View></Rad>
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}>{alle.slice(0, 2).map((x) => <Rad key={x.id} stil={{ flex: 1, gap: 14 }}><Skive e={x} g={g} trykk={p.stor ? undefined : p.maksimer} str={Math.min(136, H + 6)} /><View style={{ flex: 1, gap: 4 }}><Tx str={18} vekt="800">{navnet(x)}</Tx><Tx str={15} vekt="600" svak>{[maalNaa(x), status(x)].filter(Boolean).join(' · ')}</Tx>{knapper(x, true)}</View></Rad>)}{alle.length < 2 && Ute ? Ute : null}</Rad>
    : f === 'hoy' ? <View style={{ flex: 1, justifyContent: 'space-between', alignItems: 'center' }}>{alle.slice(0, p.h > 2 ? 2 : 1).map((x) => kortet(x, Math.min(B - 40, p.h > 2 && alle.length > 1 ? H / 2 - 120 : H - (Ute ? 138 : 112))))}{Ute}</View>
    : <><View style={{ flex: 1, flexDirection: 'row' }}>{alle.slice(0, 2).map((x) => kortet(x, Math.min(B / 2 - 30, H - (Ute ? 138 : 112))))}{alle.length === 1 && Ute ? <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Tx str={64} vekt="800">{kort(ute!)}°</Tx><Tx str={20} svak>ute</Tx></View> : null}</View>{alle.length > 1 && Ute ? <View style={{ alignItems: 'center' }}>{Ute}</View> : null}</>;
  return <Ramme p={p} farge="#8A3B1C" til="#C4622B" ikon="thermometer.medium" tittel="Varme" antall={!p.stor && alle.length > (look === 'skinne' ? (p.h > 1 ? 2 : 1) : p.b > 1 || p.h > 2 ? 2 : 1) ? alle.length : undefined} g={g}>{inni}</Ramme>;
}

export const varme: FlisType = {
  type: 'varme', navn: 'Varme', ikon: 'thermometer.medium', farge: '#C4622B', under: 'Målt og ønsket temperatur. Dra for å endre', kategori: 'Hjemme', b: 1, h: 1, populær: 82, kilder: ['hus', 'vaer'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'skive', mulige: [{ v: 'skive', navn: 'Skive' }, { v: 'skinne', navn: 'Skinne' }] }, { id: 'enheter', navn: 'Rom og varmepumper', slag: 'fra', kilde: 'hus.varme', flere: true }, ...FELLES],
};
