import { View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { erPlantelys, FELLES, form, type HusEnhet, Ikon, Kn, klokka, Kort, Mangler, navnet, paaNa, plass, Rad, Ramme, siden, svarer, SVARER_IKKE, tidspunkt, Tx, useGjor, useHus, utvalg, valgt, valgtIder } from './hus-felles';
import { settPaa } from './hus-paa';
import type { FlisProps, FlisType } from './typer';

// Plantelyset: på eller av, siden når, og når det skifter av seg selv.

type Plan = { id: string; navn: string; tid: string; dager?: string; paa: boolean; enhet?: string; gjor?: 'paa' | 'av' };
function Plante({ str, paa }: { str: number; paa: boolean }) {
  const blad = paa ? '#8BE08F' : '#5E9C73', mork = paa ? '#5CC46C' : '#457F5B';
  return (
    <Svg width={str} height={str} viewBox="0 0 120 120">
      {paa ? <Path d="M38 20h44l28 88H10z" fill="#FFD0F2" opacity={0.28} /> : null}
      <Rect x={34} y={10} width={52} height={11} rx={5.5} fill={paa ? '#FFE9FA' : 'rgba(255,255,255,.4)'} /><Path d="M60 0v10" stroke="rgba(255,255,255,.6)" strokeWidth={4} />
      <Path d="M60 92V50" stroke={mork} strokeWidth={5} strokeLinecap="round" />
      <Path d="M60 74C40 76 28 66 26 50c18-2 32 6 34 24z" fill={blad} /><Path d="M60 66c18 2 32-8 34-26-18-2-33 8-34 26z" fill={mork} /><Path d="M60 54c-12-6-14-18-8-28 11 5 15 16 8 28z" fill={blad} />
      <Path d="M42 90h36l-5 24H47z" fill="#D98A5B" /><Rect x={38} y={86} width={44} height={9} rx={4} fill="#EBA173" />{paa ? <Circle cx={60} cy={15.5} r={2.5} fill="#E36AC4" /> : null}
    </Svg>
  );
}

/** Døgnet som en ring. Den lyse delen er når lyset er på, og prikken er nå. */
function Dogn({ str, paa, fra, til, na }: { str: number; paa: boolean; fra?: number; til?: number; na: number }) {
  const d = new Date(na), naa = (d.getHours() + d.getMinutes() / 60) / 24, r = 42, o = 2 * Math.PI * r, v = 2 * Math.PI * naa - Math.PI / 2, del = fra === undefined || til === undefined ? undefined : (til - fra + 24) % 24 || 24;
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} viewBox="0 0 100 100" style={{ position: 'absolute' }}>
        <Circle cx={50} cy={50} r={r} stroke="rgba(0,0,0,.25)" strokeWidth={9} fill="none" />
        {del === undefined ? null : <Circle cx={50} cy={50} r={r} stroke="#FFB3EA" strokeWidth={9} fill="none" strokeDasharray={`${(o * del) / 24} ${o}`} transform={`rotate(${(fra! / 24) * 360 - 90} 50 50)`} />}
        <Circle cx={50 + r * Math.cos(v)} cy={50 + r * Math.sin(v)} r={6.5} fill="#fff" />
      </Svg>
      <Ikon navn="leaf.fill" str={str * 0.26} farge={paa ? '#A9F0AC' : 'rgba(255,255,255,.6)'} /><Tx str={Math.max(14, str * 0.14)} vekt="800">{paa ? 'På' : 'Av'}</Tx>
    </View>
  );
}

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), na = useNa(60000), { B, H } = plass(p), plan = (useKilde('hus.tidsplan').data ?? []) as Plan[];
  const mulige = hus.alle.filter((e) => e.slag === 'uttak' || e.slag === 'lys'), alle = valgtIder(p, 'enheter').length ? utvalg(p, mulige) : mulige.filter(erPlantelys), e = alle[0], virker = alle.filter(svarer), paa = virker.some(paaNa);
  const mine = (x: HusEnhet) => plan.filter((r) => r.paa && (r.enhet === x.id || (!r.enhet && /plant|vekstlys/i.test(r.navn)))), planer = e ? mine(e) : [];
  // Neste gang det skifter: tidspunkt i dag, ellers i morgen
  const neste = planer.filter((r) => r.gjor === (paa ? 'av' : 'paa')).map((r) => { const [t, m] = r.tid.split(/[.:]/).map(Number), d = new Date(na); d.setHours(t, m, 0, 0); if (d.getTime() <= na) d.setDate(d.getDate() + 1); return d.getTime(); }).filter(Number.isFinite).sort((a, b) => a - b)[0];
  const endret = tidspunkt(e?.attr.last_changed), siste = endret ? `${paa ? 'På' : 'Av'} siden ${na - endret < 20 * 3600000 ? klokka(endret) : siden(endret, na).replace(/^for (.*) siden$/, '$1')}` : undefined;
  const under = !virker.length ? 'Sjekk at uttaket har strøm' : neste ? `${paa ? 'Slås av' : 'Slås på'} ${klokka(neste)}` : siste ?? (paa ? 'Plantene får lys nå' : 'Plantene hviler'), tittel = !virker.length ? SVARER_IKKE : paa ? 'Lyset er på' : 'Lyset er av';
  const knapp = virker.length ? <Kn sterk={!paa} ikon="power" tekst={paa ? 'Slå av' : 'Slå på'} trykk={() => settPaa(g, virker, !paa, `Plantelyset er ${paa ? 'av' : 'på'}`)} /> : null;
  const time = (g: 'paa' | 'av') => { const r = planer.find((x) => x.gjor === g)?.tid.split(/[.:]/).map(Number); return r && Number.isFinite(r[0]) ? r[0] + (r[1] || 0) / 60 : undefined; }, dogn = valgt<string>(p, 'utseende', 'planter') === 'dogn';
  const planter = (n: number, str: number) => dogn ? <Dogn str={str * (n > 1 ? 1.15 : 1)} paa={paa} fra={time('paa')} til={time('av')} na={na} /> : <View style={{ flexDirection: 'row' }}>{Array.from({ length: n }, (_, i) => <Plante key={i} str={str} paa={paa} />)}</View>, ord = (str: number, midt?: boolean) => <View style={midt ? { alignItems: 'center' } : undefined}><Tx str={str} vekt="800" midt={midt}>{tittel}</Tx><Tx str={p.stor ? 20 : 16} vekt="600" svak midt={midt}>{under}</Tx></View>;
  const inni = !e ? <Mangler p={p} hus={hus} ikon="leaf.fill" hva="Lyset til plantene, og når det skifter" finner="Velg plantelyset bak blyanten" />
    : p.stor ? <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 20 }}>{dogn ? planter(1, 330) : planter(3, 310)}{ord(48, true)}{knapp}<Rad stil={{ gap: 14 }}>{siste && neste ? <Kort><Tx str={18} vekt="700">{siste}</Tx></Kort> : null}{planer.map((r) => <Kort key={r.id}><Rad stil={{ gap: 12 }}><Tx str={26} vekt="800">{r.tid.replace(':', '.')}</Tx><View><Tx str={17} vekt="700">{r.gjor === 'av' ? 'Slås av' : r.gjor === 'paa' ? 'Slås på' : r.navn}</Tx>{r.dager ? <Tx str={15} svak>{r.dager}</Tx> : null}</View></Rad></Kort>)}{alle.length > 1 ? alle.map((x) => <Kort key={x.id}><Tx str={18} vekt="700">{navnet(x)}</Tx><Tx str={15} svak>{!svarer(x) ? SVARER_IKKE : paaNa(x) ? 'På' : 'Av'}</Tx></Kort>) : null}</Rad></View>
    : f === 'liten' ? <Rad stil={{ flex: 1, gap: 12 }}>{planter(1, Math.min(118, H))}<View style={{ flex: 1, gap: 8 }}>{ord(24)}<Rad>{knapp}</Rad></View></Rad>
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 22 }}>{dogn ? planter(1, Math.min(126, H)) : planter(2, Math.min(126, H))}<View style={{ flex: 1 }}>{ord(34)}</View>{knapp}</Rad>
    : f === 'hoy' ? <View style={{ flex: 1, alignItems: 'center', justifyContent: 'space-between' }}>{planter(1, Math.min(B, H - 120, 250))}{ord(28, true)}{knapp}</View>
    : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'space-between' }}>{dogn ? planter(1, H - 74) : planter(3, Math.min(B / 3, H - 74))}<Rad stil={{ gap: 24 }}>{ord(28)}{knapp}</Rad></View>;
  return <Ramme p={p} farge={paa ? '#5B2A6E' : '#26463A'} til={paa ? '#A24B96' : '#3B6B57'} ikon="leaf.fill" tittel="Plantelys" g={g}>{inni}</Ramme>;
}

export const plantelys: FlisType = {
  type: 'plantelys', navn: 'Plantelys', ikon: 'leaf.fill', farge: '#5B2A6E', under: 'Av og på, og når det skifter av seg selv', kategori: 'Hjemme', b: 1, h: 1, populær: 40, kilder: ['hus', 'hus.tidsplan'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'planter', mulige: [{ v: 'planter', navn: 'Planter' }, { v: 'dogn', navn: 'Døgnet' }] }, { id: 'enheter', navn: 'Plantelys', slag: 'fra', kilde: 'hus.lysOgUttak', flere: true }, ...FELLES],
};
