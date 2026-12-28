import { type ReactNode, useMemo } from 'react';
import { ScrollView, View } from 'react-native';
import Svg, { Circle, Defs, G, Line, Path, RadialGradient, Stop, Text as SvgText } from 'react-native-svg';
import { type Vaersted, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { BILDER, KJENTE, mane, manefase, manelys, manenavn, nesteFullmane, NORSKE, oppNed, planet, PLANETER, plass, retning, solOppNed, STANDARDSTED, type Sted, STJERNER, SVERMER } from './kjente2/astro';
import { dagnokkel, FELLES_VALG, fristTekst, Ikon, Kn, klokke, Ramme, st, tekstValg, Tx, useAngre, useBlekk, useNa } from './kjente2/verktoy';

type Nordlys = { sjanse?: number; kp?: number; fra?: number; til?: number };
type Pass = { start: number; slutt: number; fra?: string; til?: string; hoyde?: number };
type Hendelse = { id: string; ikon: string; navn: string; under: string; nar?: number };

function Himmel(p: FlisProps) {
  const na = useNa(300000), posisjon = useKilde('posisjon').data as Sted | undefined, vaer = (useKilde('vaer').data ?? []) as Vaersted[], nl = useKilde('nordlys').data as Nordlys | undefined, iss = (useKilde('romstasjon').data ?? []) as Pass[];
  const { gjor, bobla } = useAngre(), sted = posisjon ?? STANDARDSTED, idag = dagnokkel(na), look = tekstValg(p.valg.utseende, 'maane');
  const a = useMemo(() => {
    const s = solOppNed(na, sted), m = oppNed(mane, new Date(na).setHours(12, 0, 0, 0), sted, 0.1), fase = manefase(na), full = nesteFullmane(na);
    // Planetene slik de står når det er blitt mørkt, eller nå hvis det alt er det
    const kveld = s.ned && s.opp && na > s.opp && na < s.ned + 4800000 ? s.ned + 4800000 : na;
    const synlige = PLANETER.map((x) => ({ ...x, ...plass(planet(x.navn, kveld), kveld, sted) })).filter((x) => x.hoyde > 6).sort((x, y) => y.hoyde - x.hoyde);
    return { s, m, fase, full, kveld, synlige };
  }, [Math.floor(na / 300000), sted.lat, sted.lon]);
  const opp = vaer[0]?.opp ?? a.s.opp, ned = vaer[0]?.ned ?? a.s.ned;
  const md = idag.slice(5), sverm = SVERMER.find((x) => x.fra <= md && md <= x.til);
  // Skyer om kvelden, når værkilden har det
  const skyer = vaer[0]?.timer.filter((t) => t.tid > a.kveld - 1800000 && t.tid < a.kveld + 4 * 3600000).map((t) => t.symbol).join(' ') ?? '', skyet = !!skyer && !/clear|fair|partly/.test(skyer);
  const hendelser: Hendelse[] = [
    ...(nl?.sjanse ? [{ id: 'nordlys', ikon: 'sparkles', navn: `Nordlys ${nl.sjanse >= 60 ? 'er sannsynlig' : nl.sjanse >= 25 ? 'er mulig' : 'er lite trolig'}`, under: `${nl.sjanse} %${nl.fra && nl.til ? `, best ${klokke(nl.fra)} til ${klokke(nl.til)}` : ''}`, nar: nl.fra }] : []),
    ...iss.filter((x) => x.slutt > na).slice(0, 1).map((x) => ({ id: 'iss', ikon: 'airplane', navn: `Romstasjonen ${klokke(x.start)}`, under: `Fra ${x.fra ?? 'vest'} mot ${x.til ?? 'øst'} i ${Math.max(1, Math.round((x.slutt - x.start) / 60000))} minutter`, nar: x.start })),
    ...(sverm ? [{ id: 'sverm', ikon: 'star.fill', navn: sverm.navn, under: `Stjerneskudd, flest ${sverm.md === md ? 'i natt' : `${Number(sverm.md.slice(3))}. ${['januar', 'februar', 'mars', 'april', 'mai', 'juni', 'juli', 'august', 'september', 'oktober', 'november', 'desember'][Number(sverm.md.slice(0, 2)) - 1]}`}` }] : []),
    ...a.synlige.slice(0, 3).map((x) => ({ id: x.navn, ikon: 'circle.fill', navn: x.navn, under: `${x.hoyde > 40 ? 'Høyt' : x.hoyde > 18 ? 'Midt' : 'Lavt'} i ${retning(x.asimut)}` })),
  ];
  const lav = p.h === 1 && !p.stor, tider = <View style={[st.rad, { gap: 14 }]}>{opp ? <View style={[st.rad, { gap: 5 }]}><Ikon navn="sunrise.fill" str={20} farge="#FFD166" /><Tx str={18} v="700" tall>{klokke(opp)}</Tx></View> : null}{ned ? <View style={[st.rad, { gap: 5 }]}><Ikon navn="sunset.fill" str={20} farge="#FF9A62" /><Tx str={18} v="700" tall>{klokke(ned)}</Tx></View> : null}{!opp && !ned ? <Tx str={17} svak>Sola går ikke ned eller opp i dag</Tx> : null}</View>;
  const stil = { slag: 'farge' as const, farger: ['#070B22', '#2A2560'] as [string, string] }, rad = (h: Hendelse, knapp?: boolean) => <Rad key={h.id} h={h} varsle={knapp && h.nar && h.nar > na ? () => gjor('varsel.sett', { tid: h.nar! - 600000, tekst: h.navn, id: h.id }, `Sier fra ti minutter før`) : undefined} />;

  if (p.stor) { const str = p.hoyde - 32; return (
    <Ramme p={p} stil={stil} bak={<Stjerner b={p.bredde} h={p.hoyde} />} under={bobla} ikon="moon.stars.fill" tittel="Himmelen i kveld">
      <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
        <View style={{ width: str - 28, alignItems: 'center' }}><Stjernekart t={a.kveld} s={sted} str={str - 50} /><Tx str={15} svak>{`Slik er himmelen ${Math.abs(a.kveld - na) < 600000 ? 'nå' : `klokka ${klokke(a.kveld)}`}, sett fra ${posisjon ? 'huset' : 'Sør-Norge'}. Hold kartet over hodet.`}</Tx></View>
        <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}><View style={{ gap: 14, paddingTop: 40 }}>
          <View style={[st.rad, { gap: 16 }]}><Mane fase={a.fase} str={92} /><View style={{ flex: 1 }}><Tx str={22} v="700">{manenavn(a.fase)}</Tx><Tx str={17} svak>{`${Math.round(manelys(a.fase) * 100)} % lyst${a.full ? `, full ${fristTekst(dagnokkel(a.full), idag).toLowerCase()}` : ''}`}</Tx>{a.m.opp || a.m.ned ? <Tx str={17} svak>{[a.m.opp ? `opp ${klokke(a.m.opp)}` : '', a.m.ned ? `ned ${klokke(a.m.ned)}` : ''].filter(Boolean).join(', ')}</Tx> : null}</View></View>
          {tider}{skyet ? <Tx str={17} svak>Det er meldt skyer i kveld.</Tx> : null}
          {hendelser.map((h) => rad(h, true))}
        </View></ScrollView>
      </View>
    </Ramme>
  ); }
  const B = p.bredde - 32, H = p.hoyde - 60; let inni: ReactNode;
  if (look === 'kart' && !lav) { const str = Math.min(H, B * (p.b > 1 ? 0.5 : 1)); inni = <View style={{ flex: 1, flexDirection: 'row', gap: 20, alignItems: 'center', justifyContent: 'center' }}><Stjernekart t={a.kveld} s={sted} str={str} enkel />{p.b > 1 ? <View style={{ flex: 1, gap: 10 }}><Tx str={22} v="700">{manenavn(a.fase)}</Tx>{tider}{hendelser.slice(0, 3).map((h) => rad(h))}</View> : null}</View>; }
  else if (lav) inni = <View style={{ flex: 1, flexDirection: 'row', gap: 16, alignItems: 'center' }}><Mane fase={a.fase} str={86} /><View style={{ flex: 1, gap: 5 }}><Tx str={manenavn(a.fase).length > 15 ? 19 : 23} v="700">{manenavn(a.fase)}</Tx>{tider}{p.b === 1 && hendelser[0] ? <Tx str={15} v="600" svak>{hendelser[0].navn}</Tx> : null}</View>{p.b > 1 ? <View style={{ flex: 1, gap: 8 }}>{hendelser.slice(0, 2).map((h) => rad(h))}</View> : null}</View>;
  else { const n = p.b > 1 ? 4 : p.h > 2 ? 5 : 2; inni = <View style={{ flex: 1, flexDirection: p.b > 1 ? 'row' : 'column', gap: 14, alignItems: p.b > 1 ? 'center' : 'stretch' }}><View style={{ flex: p.b > 1 ? 1 : undefined, flexDirection: p.b > 1 ? 'column' : 'row', gap: 14, alignItems: 'center' }}><Mane fase={a.fase} str={p.b > 1 ? 170 : 104} /><View style={{ flex: p.b > 1 ? undefined : 1, gap: 6, alignItems: p.b > 1 ? 'center' : 'flex-start' }}><Tx str={22} v="700" midt={p.b > 1}>{manenavn(a.fase)}</Tx>{tider}</View></View><View style={{ flex: 1, gap: 10, justifyContent: 'center' }}>{hendelser.slice(0, n).map((h) => rad(h))}{!hendelser.length ? <Tx str={18} svak>Ingen planeter i kveld, bare stjernene.</Tx> : null}</View></View>; }
  return <Ramme p={p} stil={stil} bak={<Stjerner b={p.bredde} h={p.hoyde} />} ikon="moon.stars.fill" tittel="Himmelen i kveld" under={bobla}>{inni}</Ramme>;
}

function Rad({ h, varsle }: { h: Hendelse; varsle?: () => void }) {
  return <View style={[st.rad, { gap: 12 }]}><View style={{ width: 36, height: 36, borderRadius: 18, backgroundColor: 'rgba(255,255,255,.14)', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={h.ikon} str={h.ikon === 'circle.fill' ? 14 : 20} farge={h.ikon === 'circle.fill' ? PLANETER.find((x) => x.navn === h.navn)?.farge ?? '#fff' : h.id === 'nordlys' ? '#6BFFB8' : '#fff'} /></View><View style={{ flex: 1 }}><Tx str={18} v="700">{h.navn}</Tx><Tx str={15} svak>{h.under}</Tx></View>{varsle ? <Kn tekst="Si fra" ikon="bell.fill" trykk={varsle} /> : null}</View>;
}

/** Månen slik den ser ut i kveld, med riktig side lyst */
function Mane({ fase, str }: { fase: number; str: number }) {
  // Skillet mellom lys og skygge er en halv ellipse. Voksende måne er lys til høyre.
  const k = Math.cos(fase * 2 * Math.PI), hoyre = fase < 0.5, rx = Math.abs(k) * 46, id = 'm' + Math.round(str);
  const lys = `M50 4A46 46 0 0 ${hoyre ? 1 : 0} 50 96A${rx} 46 0 0 ${(k < 0) === hoyre ? 1 : 0} 50 4Z`;
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100" accessibilityLabel={manenavn(fase)}>
      <Defs><RadialGradient id={id} cx="50" cy="50" r="50" gradientUnits="userSpaceOnUse"><Stop offset="0" stopColor="#FFFBEC" /><Stop offset="1" stopColor="#E3D9BC" /></RadialGradient></Defs>
      <Circle cx={50} cy={50} r={49} fill="#FFF6D8" opacity={0.08} /><Circle cx={50} cy={50} r={46} fill="#2C2B4C" /><Path d={lys} fill={`url(#${id})`} />
      <G opacity={0.16} fill="#5A4E36"><Circle cx={38} cy={34} r={10} /><Circle cx={58} cy={28} r={6} /><Circle cx={62} cy={52} r={11} /><Circle cx={42} cy={62} r={7} /><Circle cx={56} cy={76} r={5} /><Circle cx={26} cy={52} r={5} /></G>
    </Svg>
  );
}

function Stjerner({ b, h }: { b: number; h: number }) { return <Svg width={b} height={h}>{Array.from({ length: Math.round((b * h) / 5200) }, (_, i) => <Circle key={i} cx={(i * 137.5 + (i * i * 7) % 61) % b} cy={(i * 91.7 + (i * i * 3) % 47) % h} r={0.6 + (i % 4) * 0.32} fill="#fff" opacity={0.18 + (i % 5) * 0.09} />)}</Svg>; }

/** Hele himmelen på én gang: midten er rett opp, kanten er horisonten. Nord er øverst, og øst er til venstre, som når du ser opp. */
function Stjernekart({ t, s, str, enkel }: { t: number; s: Sted; str: number; enkel?: boolean }) {
  const f = useBlekk(), kart = useMemo(() => {
    const pkt = (h: number, az: number) => { const r = (90 - h) / 90 * 92; return [100 - r * Math.sin((az * Math.PI) / 180), 100 - r * Math.cos((az * Math.PI) / 180)]; };
    const st_ = new Map(STJERNER.map(([navn, ra, dek, mag]) => { const p = plass({ ra: ra * 15, dek }, t, s); return [navn, { navn, mag, oppe: p.hoyde > 0, p: pkt(p.hoyde, p.asimut) }] as const; }));
    const pl = PLANETER.map((x) => ({ ...x, ...plass(planet(x.navn, t), t, s) })).filter((x) => x.hoyde > 0).map((x) => ({ ...x, p: pkt(x.hoyde, x.asimut) })), m = plass(mane(t), t, s);
    return { st_, pl, m: m.hoyde > 0 ? pkt(m.hoyde, m.asimut) : null };
  }, [t, s.lat, s.lon]);
  const tekst = (x: number, y: number, n: string, c = 'rgba(255,255,255,.85)', str_ = 5.2) => <SvgText x={x > 150 ? x - 3.5 : x + 3.5} y={y + 1.8} fill={c} fontSize={str_} fontWeight="600" fontFamily="ui-rounded" textAnchor={x > 150 ? 'end' : 'start'}>{n}</SvgText>;
  return (
    <Svg width={str} height={str} viewBox="0 0 200 200" accessibilityLabel="Stjernekart">
      <Circle cx={100} cy={100} r={92} fill="rgba(4,6,22,.72)" stroke="rgba(255,255,255,.35)" strokeWidth={0.8} />{[31, 61].map((r) => <Circle key={r} cx={100} cy={100} r={r} fill="none" stroke="rgba(255,255,255,.1)" strokeWidth={0.5} />)}
      {BILDER.map((b) => { const alle = b.linjer.flat().map((n) => kart.st_.get(n)!), oppe = alle.every((x) => x.oppe); if (!oppe) return null; const u = [...new Set(alle)], mx = u.reduce((a, x) => a + x.p[0], 0) / u.length, my = u.reduce((a, x) => a + x.p[1], 0) / u.length; return <G key={b.navn}>{b.linjer.flatMap((l, i) => l.slice(1).map((n, j) => { const [x1, y1] = kart.st_.get(l[j])!.p, [x2, y2] = kart.st_.get(n)!.p; return <Line key={`${i}.${j}`} x1={x1} y1={y1} x2={x2} y2={y2} stroke="#8FA6FF" strokeWidth={0.7} opacity={0.7} />; }))}{!enkel && !['Lyren', 'Svanen', 'Kusken'].includes(b.navn) ? <SvgText x={mx} y={my + 9} fill="#A9B8FF" fontSize={5} fontWeight="600" fontFamily="ui-rounded" textAnchor="middle">{b.navn}</SvgText> : null}</G>; })}
      {[...kart.st_.values()].filter((x) => x.oppe).map((x) => <G key={x.navn}><Circle cx={x.p[0]} cy={x.p[1]} r={Math.max(0.7, 2.3 - x.mag * 0.5)} fill="#fff" />{!enkel && KJENTE.has(x.navn) ? tekst(x.p[0], x.p[1], NORSKE[x.navn] ?? x.navn) : null}</G>)}
      {kart.pl.map((x) => <G key={x.navn}><Circle cx={x.p[0]} cy={x.p[1]} r={enkel ? 3.4 : 2.8} fill={x.farge} />{tekst(x.p[0], x.p[1], x.navn, x.farge, enkel ? 8 : 5.8)}</G>)}
      {kart.m ? <G><Circle cx={kart.m[0]} cy={kart.m[1]} r={5} fill="#FFF3CC" />{tekst(kart.m[0] + 3, kart.m[1], 'Månen', '#FFF3CC', enkel ? 8 : 5.8)}</G> : null}
      {([['N', 100, 6.5], ['S', 100, 199], ['Ø', 3.5, 102.5], ['V', 196.5, 102.5]] as const).map(([n, x, y]) => <SvgText key={n} x={x} y={y} fill={f.blekk} fontSize={7} fontWeight="800" fontFamily="ui-rounded" textAnchor="middle">{n}</SvgText>)}
    </Svg>
  );
}

export const himmel: FlisType = {
  type: 'himmel', navn: 'Himmelen i kveld', ikon: 'moon.stars.fill', farge: '#2A2560', under: 'Måne, sol, planeter, nordlys og stjernekart', kategori: 'Tid og vær', b: 1, h: 2, populær: 64,
  kilder: ['vaer', 'posisjon', 'nordlys', 'romstasjon'], Flis: Himmel,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'maane', mulige: [{ v: 'maane', navn: 'Månen' }, { v: 'kart', navn: 'Stjernekart' }] }, ...FELLES_VALG.filter((x) => x.id !== 'farge')],
};
