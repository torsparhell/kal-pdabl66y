import { useEffect, useState } from 'react';
import { View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { type Kilde, useKilde } from './data';
import { FELLES, form, GOD, type HusEnhet, kort, malere, Mangler, maalt, navnet, OBS, plass, Rad, radhoyde, Rader, Ramme, svarer, SVARER_IKKE, tall, Tx, useHus, utvalg, valgt } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Strømbruk: det som er brukt i dag mot en vanlig dag til samme tid. Uten historikk vises bare det som brukes akkurat nå.

/** Kilden hus.strom, regnet ut fra statistikken i Home Assistant */
type Bruk = { id: string; navn: string; /** kWh så langt i dag */ idag: number; /** kWh til samme tid en vanlig dag */ vanlig?: number; /** Watt nå */ naa?: number; /** kWh per time i dag, og en vanlig dag */ timer?: number[]; vanligeTimer?: number[]; dager?: { dag: string; kwh: number }[] };
const watt = (n: number) => (n >= 1000 ? `${kort(n / 1000)} kW` : `${tall(n)} W`);
const mot = (b: Bruk): { ord: string; tekst: string; farge?: string } => {
  if (!b.vanlig || b.vanlig < 0.05) return { ord: 'Så langt i dag', tekst: 'Vanlig dag kommer etter en uke' };
  const d = Math.round((b.idag / b.vanlig - 1) * 100);
  return Math.abs(d) <= 10 ? { ord: 'Som vanlig', tekst: 'Omtrent som en vanlig dag' } : d > 0 ? { ord: 'Mer enn vanlig', tekst: `${d} % mer enn til vanlig nå`, farge: OBS } : { ord: 'Mindre enn vanlig', tekst: `${-d} % mindre enn til vanlig nå`, farge: GOD };
};

/** Time for time i dag. Den svake søylen bak er en vanlig dag. */
function Timer({ b, H }: { b: Bruk; H: number }) {
  const t = b.timer ?? [], v = b.vanligeTimer ?? [], maks = Math.max(0.05, ...t, ...v);
  return <View><View style={{ flexDirection: 'row', height: H, alignItems: 'flex-end', gap: 3 }}>{Array.from({ length: 24 }, (_, i) => <View key={i} style={{ flex: 1, height: H, justifyContent: 'flex-end' }}><View style={{ position: 'absolute', bottom: 0, left: 0, right: 0, height: ((v[i] ?? 0) / maks) * H, borderRadius: 4, backgroundColor: 'rgba(255,255,255,.2)' }} /><View style={{ marginHorizontal: '16%', height: t[i] === undefined ? 0 : Math.max(2, (t[i] / maks) * H), borderRadius: 4, backgroundColor: (t[i] ?? 0) > (v[i] ?? Infinity) * 1.25 ? OBS : '#fff' }} /></View>)}</View><Rad stil={{ justifyContent: 'space-between', marginTop: 4 }}>{['00', '06', '12', '18', '24'].map((x) => <Tx key={x} str={14} svak>{x}</Tx>)}</Rad></View>;
}
function Stolper({ b }: { b: Bruk }) {
  const maks = Math.max(b.idag, b.vanlig ?? 0, 0.1), rad = (navn: string, n: number, farge: string) => <Rad><Tx str={15} vekt="600" svak style={{ width: 52 }}>{navn}</Tx><View style={{ flex: 1 }}><View style={{ width: `${Math.max(3, (n / maks) * 100)}%`, height: 14, borderRadius: 7, backgroundColor: farge }} /></View><Tx str={16} vekt="700" style={{ minWidth: 40, textAlign: 'right' }}>{kort(n)}</Tx></Rad>;
  return <View style={{ gap: 5 }}>{rad('I dag', b.idag, mot(b).farge ?? '#fff')}{b.vanlig ? rad('Vanlig', b.vanlig, 'rgba(255,255,255,.4)') : null}</View>;
}

/** Målingene fra de siste to timene på denne skjermen, så kurven lever mens han ser på den */
const prover: { t: number; w: number }[] = [];
const kW = (w: number) => (w / 1000).toFixed(w >= 9950 ? 0 : 1).replace('.', ',');
/** Forbruket akkurat nå, stort, med dagen som kurve (skisse 9, Tor 29.12.2026). Aldri kroner: Tibber regner med spotpris, og han har fastpris. */
function Direkte({ b, w, p, H }: { b: Bruk; w: number; p: FlisProps; H: number }) {
  const [, tegn] = useState(0), f = form(p), B = p.bredde - (p.stor ? 48 : 28);
  useEffect(() => { const t = Date.now(); if (prover.at(-1)?.w !== w || t - (prover.at(-1)?.t ?? 0) > 60000) { prover.push({ t, w }); while (prover.length > 600 || (prover[0] && t - prover[0].t > 7200000)) prover.shift(); tegn((x) => x + 1); } }, [w]);
  const naa = Date.now(), start = new Date(naa).setHours(0, 0, 0, 0), fra = prover[0]?.t ?? naa;
  // Hele timer fra Home Assistant er snittet i timen. De siste minuttene er målingene herfra.
  const pkt = [...(b.timer ?? []).map((k, i) => ({ t: start + (i + 0.5) * 3600000, w: k * 1000 })).filter((x) => x.t < Math.min(fra, naa)), ...prover, { t: naa, w }];
  const maks = Math.max(1000, ...pkt.map((x) => x.w)), tid = Math.max(1, naa - pkt[0].t), gh = p.stor ? Math.max(160, H - 240) : Math.max(0, Math.min(H - (f === 'liten' ? 200 : 128), 260)), gb = p.b > 1 && !p.stor ? B * 0.52 : B;
  const xy = pkt.map((x) => [7 + ((x.t - pkt[0].t) / tid) * (gb - 16), 8 + (1 - x.w / maks) * (gh - 14)]), d = xy.map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`).join(''), sist = xy[xy.length - 1];
  const topp = <View><Rad stil={{ alignItems: 'baseline' }}><Tx str={p.stor ? 104 : f === 'liten' ? 46 : 64} vekt="800">{kW(w)}</Tx><Tx str={p.stor ? 34 : 22} vekt="700" svak>kW nå</Tx></Rad><Tx str={p.stor ? 22 : 16} vekt="600" svak>{`${kort(b.idag)} kWh i dag`}</Tx>{f === 'liten' ? null : <Tx str={p.stor ? 20 : 16} vekt="600">{mot(b).tekst}</Tx>}</View>;
  const kurve = (h: number) => (h < 50 ? null : pkt.length < 3 ? (b.vanligeTimer?.length || (b.timer?.length ?? 0) > 1 ? <View style={{ width: gb }}><Timer b={b} H={h - 24} /></View> : null) : <Svg width={gb} height={h} accessibilityLabel="Forbruket i dag"><Path d={`${d}L${sist[0]} ${h}L${xy[0][0]} ${h}Z`} fill="rgba(255,255,255,.2)" /><Path d={d} stroke="#fff" strokeWidth={3} fill="none" strokeLinejoin="round" /><Circle cx={sist[0]} cy={sist[1]} r={6} fill="#FFD23F" /></Svg>);
  return p.b > 1 && !p.stor ? <Rad stil={{ flex: 1, gap: 20 }}><View style={{ flex: 1 }}>{topp}</View>{kurve(gh)}</Rad> : <View style={{ flex: 1, justifyContent: 'space-between' }}>{topp}{kurve(gh)}</View>;
}

function Flis(p: FlisProps) {
  const hus = useHus(), k = useKilde('hus.strom') as Kilde<Bruk[]>, f = form(p), { H } = plass(p), look = valgt<string>(p, 'utseende', 'direkte');
  const effekt = utvalg(p, malere(hus.alle, 'power')), naaw = (e: HusEnhet) => (e.attr.unit_of_measurement === 'kW' ? (maalt(e) ?? 0) * 1000 : maalt(e) ?? 0);
  const bruk = (() => { const v = Array.isArray(p.valg.enheter) ? (p.valg.enheter as string[]) : [], l = (k.data ?? []).filter((b) => v.includes(b.id)); return l.length ? l : k.data ?? []; })();
  const sum: Bruk | undefined = bruk.length > 1 ? { id: 'sum', navn: 'Til sammen', idag: bruk.reduce((a, b) => a + b.idag, 0), vanlig: bruk.every((b) => b.vanlig) ? bruk.reduce((a, b) => a + b.vanlig!, 0) : undefined, naa: bruk.some((b) => b.naa !== undefined) ? bruk.reduce((a, b) => a + (b.naa ?? 0), 0) : undefined, timer: legg(bruk.map((b) => b.timer)), vanligeTimer: legg(bruk.map((b) => b.vanligeTimer)) } : bruk[0];
  const bak = (inni: React.ReactNode) => <Ramme p={p} farge="#1D3F72" til="#2F7FA8" ikon="bolt.fill" tittel="Strømbruk">{inni}</Ramme>;
  // Hele huset fra Tibber, hvert kvarte minutt
  const huset = bruk.find((b) => b.naa !== undefined), maaler = hus.alle.find((e) => /^sensor\.power_/.test(e.id) && !/production|factor/.test(e.id) && svarer(e));
  if (look === 'direkte' && huset) return bak(<Direkte b={huset} w={maaler ? naaw(maaler) : huset.naa!} p={p} H={p.stor ? p.hoyde - 60 : H} />);
  if (!sum) {
    const l = effekt.filter(svarer).sort((a, b) => naaw(b) - naaw(a));
    if (!l.length) return bak(<Mangler p={p} hus={hus} ikon="bolt.fill" hva={effekt.length ? SVARER_IKKE : 'Strøm i dag mot en vanlig dag'} finner={effekt.length ? 'Strømmålerne er uten kontakt' : 'Fant ingen strømmålere i Home Assistant'} />);
    const til = l.reduce((a, e) => a + naaw(e), 0), stort = <View><Tx str={p.stor ? 72 : f === 'liten' ? 38 : 46} vekt="800">{watt(til)}</Tx><Tx str={16} vekt="600" svak>{l.length > 1 ? `akkurat nå, fra ${l.length} målere` : `${navnet(l[0])} akkurat nå`}</Tx></View>;
    const rader = l.map((e) => ({ id: e.id, rad: <Rad stil={{ minHeight: p.stor ? radhoyde(H - 130, l.length, 44, 96, 4) : 36 }}><Tx str={p.stor ? 24 : 18} vekt="600" style={{ flex: 1 }}>{navnet(e)}</Tx><Tx str={p.stor ? 30 : 18} vekt="800">{watt(naaw(e))}</Tx></Rad> }));
    return bak(f === 'liten' ? <View style={{ flex: 1, justifyContent: 'center' }}>{stort}</View> : <View style={{ flex: 1, flexDirection: p.b > 1 && !p.stor ? 'row' : 'column', gap: 14 }}><View style={p.b > 1 && !p.stor ? { flex: 1 } : undefined}>{stort}</View><View style={{ flex: 1 }}><Rader p={p} rader={rader} /></View></View>);
  }
  const m = mot(sum), stort = (str: number) => <View><Rad stil={{ alignItems: 'baseline' }}><Tx str={str} vekt="800" style={m.farge ? { color: m.farge } : undefined}>{kort(sum.idag)}</Tx><Tx str={str * 0.42} vekt="700" svak>kWh</Tx>{sum.naa !== undefined && f !== 'liten' ? <Tx str={17} vekt="600" svak style={{ flex: 1, textAlign: 'right' }}>{`${watt(sum.naa)} nå`}</Tx> : null}</Rad><Tx str={p.stor ? 20 : 16} vekt="600" svak>{m.tekst}</Tx></View>;
  const del = (b: Bruk) => ({ id: b.id, rad: <View style={{ gap: 4, paddingVertical: 4 }}><Rad><Tx str={18} vekt="700" style={{ flex: 1 }}>{b.navn}</Tx>{b.naa === undefined ? null : <Tx str={15} svak>{`${watt(b.naa)} nå`}</Tx>}</Rad><Stolper b={b} /></View> }), harTimer = !!sum.timer?.length;
  if (p.stor) return bak(<>{stort(76)}{harTimer ? <Timer b={sum} H={Math.max(160, H - 340)} /> : null}{harTimer ? <Rad stil={{ gap: 18 }}><Rad><View style={{ width: 14, height: 14, borderRadius: 4, backgroundColor: '#fff' }} /><Tx str={15} svak>I dag</Tx></Rad><Rad><View style={{ width: 14, height: 14, borderRadius: 4, backgroundColor: 'rgba(255,255,255,.3)' }} /><Tx str={15} svak>En vanlig dag</Tx></Rad></Rad> : null}<View style={{ flexDirection: 'row', gap: 26 }}>{bruk.slice(0, 3).map((b) => <View key={b.id} style={{ flex: 1 }}>{del(b).rad}{b.vanlig ? <Tx str={16} vekt="600" style={{ color: mot(b).farge ?? '#fff' }}>{mot(b).ord}</Tx> : null}</View>)}</View></>);
  if (f === 'liten') return bak(<View style={{ flex: 1, justifyContent: 'space-between' }}>{stort(look === 'timer' && harTimer ? 28 : 38)}{look === 'timer' && harTimer ? <Timer b={sum} H={H - 82} /> : <Stolper b={sum} />}</View>);
  if (f === 'bred') return bak(<Rad stil={{ flex: 1, gap: 26 }}><View style={{ flex: 1 }}>{stort(48)}</View><View style={{ flex: 1 }}>{harTimer && look === 'timer' ? <Timer b={sum} H={H - 26} /> : <Stolper b={sum} />}</View></Rad>);
  if (f === 'hoy') return bak(<>{stort(46)}{look === 'timer' && harTimer ? <View style={{ flex: 1, justifyContent: 'flex-end' }}><Timer b={sum} H={Math.min(H - 110, 240)} /></View> : <View style={{ flex: 1, marginTop: 6 }}><Rader p={p} luft={6} rader={bruk.map(del)} /></View>}{look !== 'timer' && harTimer && p.h > 2 ? <Timer b={sum} H={150} /> : null}</>);
  return bak(<Rad stil={{ flex: 1, gap: 26 }}><View style={{ flex: 1, alignSelf: 'stretch', justifyContent: 'space-between' }}>{stort(54)}{harTimer ? <Timer b={sum} H={H - 140} /> : null}</View><View style={{ flex: 1, alignSelf: 'stretch' }}><Rader p={p} luft={8} rader={bruk.map(del)} /></View></Rad>);
}
const legg = (l: (number[] | undefined)[]) => (l.every((x) => x?.length) && l.length ? Array.from({ length: Math.max(...l.map((x) => x!.length)) }, (_, i) => l.reduce((a, x) => a + (x![i] ?? 0), 0)) : undefined);

export const strom: FlisType = {
  type: 'husstrom', navn: 'Strømbruk', ikon: 'bolt.fill', farge: '#1D3F72', under: 'Live fra Tibber, og dagen mot en vanlig dag', kategori: 'Hjemme', b: 1, h: 1, populær: 66, kilder: ['hus', 'hus.strom'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'direkte', mulige: [{ v: 'direkte', navn: 'Akkurat nå' }, { v: 'sammenlign', navn: 'I dag mot vanlig' }, { v: 'timer', navn: 'Time for time' }] }, { id: 'enheter', navn: 'Målere som er med', slag: 'fra', kilde: 'hus.strom', flere: true }, ...FELLES],
};
