import { View } from 'react-native';
import { Flaggermus, form, type Gjor, Hjerte, HjerteKryss, Ikon, Kn, Kort, Pynteskalle, Rad, Rader, Ring, Rolig, Spalte, Spalter, tallTekst, Tx, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import type { FlisProps } from './typer';

// 75 Hard: dag X av 75, dagens punkter og hele reisen som hjerter. Reglene er hennes egne; det hun har slått av, finnes ikke her.
export type Dagstatus = 'FULLFORT' | 'I_DAG' | 'KOMMENDE' | 'GLIPPET';
export type Hard75Data = {
  dato: string; start: string | null; dager: number; /** 1 = første dag, null = ikke startet */ dagNr: number | null; ferdig?: boolean; status: Dagstatus[];
  regler: { kosthold: boolean; alkohol: boolean; okter: number; minutter: number; vannMl: number; glassMl: number; sider: number; bilde: boolean };
  dag: { kosthold: boolean; ingenAlkohol: boolean; okter: boolean[]; vannMl: number; sider: number; bilde: boolean };
};
type Punkt = { id: string; navn: string; under?: string; ok: boolean; trykk?: () => void; pluss?: boolean };
export function punkter(d: Hard75Data, g: Gjor): Punkt[] {
  const { regler: r, dag } = d, sett = (tekst: string, felt: string, ny: unknown, foer: unknown) => () => { g.kjor(tekst, 'elisabeth.hard75.sett', { dato: d.dato, [felt]: ny }, () => { g.kjor('', 'elisabeth.hard75.sett', { dato: d.dato, [felt]: foer }); }); };
  const ut: Punkt[] = [];
  if (r.kosthold) ut.push({ id: 'kosthold', navn: 'Fulgte kostholdet', ok: dag.kosthold, trykk: sett(dag.kosthold ? 'Kostholdet er ikke krysset av' : 'Kostholdet er krysset av', 'kosthold', !dag.kosthold, dag.kosthold) });
  if (r.alkohol) ut.push({ id: 'alkohol', navn: 'Ingen alkohol', ok: dag.ingenAlkohol, trykk: sett(dag.ingenAlkohol ? 'Ingen alkohol er ikke krysset av' : 'Ingen alkohol er krysset av', 'ingenAlkohol', !dag.ingenAlkohol, dag.ingenAlkohol) });
  for (let i = 0; i < r.okter; i++) { const ok = !!dag.okter[i]; ut.push({ id: `okt${i}`, navn: r.okter > 1 ? `Økt ${i + 1}` : 'Økt', under: `${r.minutter} min`, ok, trykk: () => { g.kjor(ok ? `Økt ${i + 1} er ikke gjort` : `Økt ${i + 1} er gjort`, 'elisabeth.hard75.sett', { dato: d.dato, okt: i, gjort: !ok }, () => { g.kjor('', 'elisabeth.hard75.sett', { dato: d.dato, okt: i, gjort: ok }); }); } }); }
  if (r.vannMl > 0) { const n = tallTekst(dag.vannMl / r.glassMl); ut.push({ id: 'vann', navn: 'Vann', under: `${n} av ${tallTekst(r.vannMl / r.glassMl)} glass`, ok: dag.vannMl >= r.vannMl, pluss: true, trykk: () => { g.kjor('Ett glass vann', 'elisabeth.vann.endre', { dato: d.dato, endring: r.glassMl }, () => { g.kjor('', 'elisabeth.vann.endre', { dato: d.dato, endring: -r.glassMl }); }); } }); }
  if (r.sider > 0) { const ok = dag.sider >= r.sider, ny = ok ? 0 : r.sider; ut.push({ id: 'sider', navn: `Les ${r.sider} sider`, under: ok || !dag.sider ? undefined : `${dag.sider} lest`, ok, trykk: sett(ok ? 'Sidene er ikke lest' : `${r.sider} sider er lest`, 'sider', ny, dag.sider) }); }
  // Bildet tas og ligger bare på telefonen hennes
  if (r.bilde) ut.push({ id: 'bilde', navn: 'Dagens bilde', under: dag.bilde ? undefined : 'Tas på telefonen', ok: dag.bilde });
  return ut;
}

/** Hele reisen: ett hjerte per dag. En dag som glapp, er grå, aldri rød. */
export function Reise({ d, b, h, mus }: { d: Hard75Data; b: number; h: number; mus?: boolean }) {
  const s = useStil(), n = d.dager; let kol = 1;
  for (let k = 1; k <= n; k++) if ((b / k) * Math.ceil(n / k) <= h) { kol = k; break; }
  const str = Math.min(b / kol, h / Math.ceil(n / kol)), inni = str * 0.8;
  return (
    <View style={{ width: kol * str, flexDirection: 'row', flexWrap: 'wrap' }} accessibilityLabel={`${d.status.filter((x) => x === 'FULLFORT').length} av ${n} dager fullført`}>
      {d.status.map((x, i) => { const idag = i + 1 === d.dagNr; return <View key={i} style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>{mus ? <Flaggermus str={str * 0.94} farge={x === 'FULLFORT' ? s.aksent : x === 'GLIPPET' ? s.dempet : idag ? s.aksent2 : s.kort2} /> : <Hjerte str={inni} farge={x === 'FULLFORT' ? s.aksent : x === 'GLIPPET' ? s.dempet : idag ? s.aksent2 : s.kort2} tom={idag && x !== 'FULLFORT'} />}{str > 38 && !mus ? <Tx str={Math.max(14, str * 0.27)} vekt="700" farge={x === 'FULLFORT' ? s.paAksent : x === 'GLIPPET' ? s.bak : s.tekst} style={{ position: 'absolute', top: str * 0.29 }}>{i + 1}</Tx> : null}</View>; })}
    </View>
  );
}

function Inni({ p, d, g, kan }: { p: FlisProps; d: Hard75Data; g: Gjor; kan: boolean }) {
  const f = form(p), s = useStil(), l = punkter(d, g), n = l.filter((x) => x.ok).length, brikker = valgt(p, 'utseende', 'hjerter') === 'brikker', fullfort = d.status.filter((x) => x === 'FULLFORT').length;
  if (d.dagNr === null) return <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 130} />} hode="Ikke startet ennå" under="Du starter i appen 75 Hard." />;
  if (d.ferdig) return <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 150} />} hode={`Du klarte alle ${d.dager} dagene!`} under={`${fullfort} av ${d.dager} fullført`} />;
  const ring = (str: number) => <Ring str={str} tykk={str * 0.08} andel={d.dagNr! / d.dager}><Tx str={str * 0.13 < 14 ? 14 : str * 0.13} svak>Dag</Tx><Tx str={str * 0.33} vekt="800">{d.dagNr}</Tx><Tx str={str * 0.13 < 14 ? 14 : str * 0.13} svak>{`av ${d.dager}`}</Tx></Ring>;
  const sum = n === l.length ? 'Dagen er fullført' : `${n} av ${l.length} i dag`;
  const rad = (x: Punkt) => brikker ? <Kn gjort={!x.ok} paa={x.ok} av={!kan || !x.trykk} ikon={x.pluss && !x.ok ? 'plus' : x.ok ? 'checkmark' : 'heart'} tekst={x.under && x.pluss ? `${x.navn} ${x.under}` : x.navn} trykk={() => x.trykk?.()} stil={{ justifyContent: 'flex-start', flexGrow: 1 }} />
    : <HjerteKryss tekst={x.navn} under={x.under} paa={x.ok} trykk={kan ? x.trykk : undefined} str={p.stor ? 21 : 17} merke={x.pluss && !x.ok ? <Ikon navn="plus.circle.fill" str={25} farge={s.aksent2} /> : undefined} />;
  const liste = (kol: number) => <Rader p={p} kol={kol} rader={[...l].sort((a, b) => (p.stor ? 0 : Number(a.ok) - Number(b.ok))).map((x) => ({ id: x.id, rad: rad(x) }))} />;
  if (f === 'liten') return <Rad stil={{ flex: 1, gap: 14 }}>{ring(108)}<View style={{ flex: 1, height: '100%', gap: 4 }}><Tx str={17} vekt="700">{sum}</Tx>{liste(1)}</View></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 18 }}>{ring(112)}<View style={{ width: 116, gap: 2 }}><Tx str={19} vekt="800">{sum}</Tx><Tx str={15} svak>{`${d.dager - d.dagNr} dager igjen`}</Tx></View><View style={{ flex: 1, height: '100%' }}>{liste(2)}</View></Rad>;
  if (f === 'hoy') return <><Rad stil={{ gap: 14 }}>{ring(p.h > 2 ? 130 : 96)}<View style={{ flex: 1 }}><Tx str={21} vekt="800">{sum}</Tx><Tx str={16} svak>{`${d.dager - d.dagNr} dager igjen`}</Tx></View></Rad>{liste(1)}</>;
  if (f === 'midt') return <Spalter><View style={{ flex: 0.6, alignItems: 'center', justifyContent: 'center', gap: 10 }}>{ring(210)}<Tx str={20} vekt="800">{sum}</Tx></View><Spalte>{liste(l.length > 5 ? 2 : 1)}</Spalte></Spalter>;
  return <Spalter><Spalte del={0.95}><Rad stil={{ gap: 22 }}>{ring(170)}<View style={{ flex: 1 }}><Tx str={30} vekt="800">{sum}</Tx><Tx str={20} svak>{`${d.dager - d.dagNr} dager igjen`}</Tx></View></Rad><Rader p={p} kol={2} luft={10} rader={l.map((x) => ({ id: x.id, rad: rad(x) }))} /></Spalte><Spalte tittel={`Reisen: ${fullfort} fullført`}><Kort stil={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Reise d={d} b={460} h={480} /></Kort></Spalte></Spalter>;
}

function Reisen({ p, d }: { p: FlisProps; d: Hard75Data }) {
  const f = form(p), mus = valgt(p, 'utseende', 'hjerter') === 'mus', full = d.status.filter((x) => x === 'FULLFORT').length;
  if (d.dagNr === null) return <Rolig p={p} bilde={<Pynteskalle str={p.h === 1 && !p.stor ? 80 : 130} />} hode="Ikke startet ennå" under="Du starter i appen 75 Hard." />;
  let rekke = 0; for (let i = d.dagNr - 1 - (d.status[d.dagNr - 1] === 'FULLFORT' ? 0 : 1); i >= 0 && d.status[i] === 'FULLFORT'; i--) rekke++;
  const hode = <Tx str={p.stor ? 34 : f === 'liten' ? 17 : 22} vekt="800">{`Dag ${d.dagNr} av ${d.dager}`}</Tx>, ib = p.bredde - (p.stor ? 48 : 28), ih = p.hoyde - (p.stor ? 48 : 28) - (p.visTittel ? 28 : 0);
  if (f === 'liten') return <>{hode}<Reise mus={mus} d={d} b={ib} h={ih - 30} /></>;
  if (f === 'bred' || f === 'midt') return <Rad stil={{ flex: 1, gap: 20 }}><View style={{ width: 190, gap: 4 }}>{hode}<Tx str={17} svak>{`${full} fullført`}</Tx><Tx str={17} svak>{`${rekke} på rad`}</Tx>{f === 'midt' ? <View style={{ marginTop: 12 }}><Pynteskalle str={130} /></View> : null}</View><View style={{ flex: 1, alignItems: 'center' }}><Reise mus={mus} d={d} b={ib - 220} h={ih - 4} /></View></Rad>;
  if (f === 'hoy') return <>{hode}<View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Reise mus={mus} d={d} b={ib} h={ih - 74} /></View><Rad stil={{ justifyContent: 'space-between' }}><Tx str={17}>{`${full} fullført`}</Tx><Tx str={17}>{`${rekke} på rad`}</Tx></Rad></>;
  const tall = (n: number | string, t: string) => <Kort stil={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 0 }}><Tx str={44} vekt="800">{n}</Tx><Tx str={18} svak>{t}</Tx></Kort>;
  return <Rad stil={{ flex: 1, gap: 24, alignItems: 'stretch' }}><View style={{ width: 250, gap: 14 }}>{hode}{tall(full, 'fullført')}{tall(rekke, 'på rad')}{tall(d.dager - d.dagNr, 'dager igjen')}</View><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Reise mus={mus} d={d} b={730} h={540} /></View></Rad>;
}

const felles = { kategori: 'Hjemme' as const, kunNaer: true, naarLaast: 'skjul' as const, bareProfil: 'Elisabeth' as const, kilder: ['elisabeth.hard75'] };
export const eHard75: PrivatFlis = {
  type: 'e-hard75', navn: '75 Hard', ikon: 'flame.fill', farge: '#8A2A44', under: 'Dagens punkter, og hvilken dag du er på', b: 1, h: 2, populær: 64, ...felles,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'hjerter', mulige: [{ v: 'hjerter', navn: 'Hjerter' }, { v: 'brikker', navn: 'Brikker' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<Hard75Data> p={p} app="hard75" tittel="75 Hard" hva="Dagen din i 75 Hard">{(d, o) => <Inni p={p} d={d} {...o} />}</Privat>,
};
export const eReisen: PrivatFlis = {
  type: 'e-reisen', navn: 'Reisen', ikon: 'heart.fill', farge: '#C4263F', under: 'Alle 75 dagene som hjerter', b: 1, h: 1, populær: 58, ...felles,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'hjerter', mulige: [{ v: 'hjerter', navn: 'Hjerter' }, { v: 'mus', navn: 'Flaggermus' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<Hard75Data> p={p} app="hard75" tittel="Reisen" hva="Alle dagene som hjerter">{(d) => <Reisen p={p} d={d} />}</Privat>,
};
