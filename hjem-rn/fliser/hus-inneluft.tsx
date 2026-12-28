import { View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { FELLES, form, GOD, type HusEnhet, Ikon, kort, Kort, malere, Mangler, maalt, OBS, plass, Rad, Rader, Ramme, svarer, SVARER_IKKE, tall, tallvalg, Tx, useHus, valgt, valgtIder } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Inneluft: ett ord som svar, og tallene bak. Grensene er norske der de finnes. Kildene står her og i KILDER-hus.md.

type Maaling = { id: string; navn: string; enhet: string; v: number; nivaa: 0 | 1 | 2; ord: string; hvorfor: string; andel: number; merke: number; grense: string; kilde: string };
const CO2 = 1000;

function maalinger(hus: HusEnhet[], valgteId: string[], co2: number): Maaling[] {
  // Alle tallene skal være fra samme boks. Den finnes fra måleren han har valgt, ellers fra den første med CO₂, støv eller radon.
  const luft = [...malere(hus, 'carbon_dioxide', /co2|carbon_dioxide/), ...malere(hus, 'pm25', /pm_?2_?5/), ...malere(hus, 'radon', /radon/)].filter(svarer), anker = hus.find((e) => valgteId.includes(e.id)) ?? luft[0];
  const rot = anker?.id.replace(/_(co2|carbon_dioxide|co|pm_?\d.*|radon.*|voc.*|volatile.*|humidity|temperature|battery.*|pressure.*|\w*fukt\w*)$/, ''), sammeBoks = (e: HusEnhet) => (anker?.attr.gruppe ? e.attr.gruppe === anker.attr.gruppe : !!rot && e.id.startsWith(`${rot}_`));
  const av = (klasse: string, ord: RegExp) => { const l = malere(hus, klasse, ord).filter((e) => maalt(e) !== undefined); return maalt(anker ? l.find(sammeBoks) : l.find((e) => !ute(e))); };
  const ut: Maaling[] = [], legg = (id: string, navn: string, enhet: string, v: number | undefined, nivaa: (v: number) => 0 | 1 | 2, ord: (v: number) => string, hvorfor: string, maks: number, merke: number, grense: string, kilde: string) => { if (v !== undefined) ut.push({ id, navn, enhet, v, nivaa: nivaa(v), ord: ord(v), hvorfor, andel: v / maks, merke: merke / maks, grense, kilde }); };
  legg('co2', 'CO₂', 'ppm', av('carbon_dioxide', /co2|carbon_dioxide/), (v) => (v > co2 * 1.5 ? 2 : v > co2 ? 1 : 0), () => 'Luft ut', 'Stiger når mange er i rommet', 2000, co2, `Under ${tall(co2)}`, 'Folkehelseinstituttet 2015');
  legg('pm', 'Svevestøv', 'µg/m³', av('pm25', /pm_?2_?5/), (v) => (v > 30 ? 2 : v > 15 ? 1 : 0), () => 'Støvete', 'Fra matlaging, stearinlys og fyring', 40, 15, 'Under 15 i snitt per døgn', 'Folkehelseinstituttet');
  legg('radon', 'Radon', 'Bq/m³', av('radon', /radon/), (v) => (v > 200 ? 2 : v > 100 ? 1 : 0), () => 'Luft ut', 'Kommer opp fra grunnen', 300, 100, 'Under 100 i snitt per år', 'strålevernet (DSA)');
  legg('voc', 'Gasser', 'ppb', av('volatile_organic_compounds_parts', /voc|volatile/), (v) => (v > 2000 ? 2 : v > 250 ? 1 : 0), () => 'Luft ut', 'Fra maling, vask, matlaging og folk', 2500, 250, 'Under 250', 'Airthings');
  legg('fukt', 'Fukt', '%', av('humidity', /humidity|fukt/), (v) => (v > 70 ? 2 : v > 60 || v < 20 ? 1 : 0), (v) => (v < 20 ? 'Tørt' : 'Fuktig'), 'For høy fukt gir mugg', 100, 60, 'Mellom 20 og 60', 'Folkehelseinstituttet 2015');
  legg('temp', 'Varme', '°', av('temperature', /temperature/), (v) => (v < 19 || v > 26 ? 1 : 0), (v) => (v < 19 ? 'Kjølig' : 'Varmt'), 'Behagelig for de fleste', 35, 26, 'Mellom 19 og 26', 'Folkehelseinstituttet 2015');
  return ut;
}
const ute = (e: HusEnhet) => /(^|[_ .])(ute|outdoor|outside)([_ .]|$)/i.test(`${e.id} ${e.navn}`) || /battery|vacuum|printer|cpu|processor/i.test(e.id);

/** Luftstrømmer som er roligere når lufta er god */
const Vind = ({ nivaa }: { nivaa: number }) => (
  <Svg width="100%" height="100%" viewBox="0 0 350 170" preserveAspectRatio="xMaxYMid slice">
    {[34, 74, 116, 150].map((y, i) => <Path key={y} d={`M${150 + i * 26} ${y}c40-22 70 18 110 0s50-10 100-4`} stroke="#fff" strokeOpacity={0.1} strokeWidth={7} strokeLinecap="round" fill="none" />)}
    {nivaa ? Array.from({ length: nivaa * 14 }, (_, i) => <Circle key={i} cx={130 + ((i * i * 37 + i * 61) % 215)} cy={12 + ((i * i * 53 + i * 29) % 148)} r={2 + (i % 3)} fill="#fff" opacity={0.16} />) : null}
  </Svg>
);
const farge = (m: Maaling) => (m.nivaa ? OBS : GOD);
const verdi = (m: Maaling) => (m.id === 'temp' || m.id === 'pm' ? kort(m.v) : tall(m.v)) + (m.enhet === '°' || m.enhet === '%' ? (m.enhet === '%' ? ' %' : '°') : '');
const enhet = (m: Maaling) => (m.enhet === '°' || m.enhet === '%' ? '' : m.enhet);
function Strek({ m }: { m: Maaling }) {
  const b = (x: number) => `${Math.max(0, Math.min(1, x)) * 100}%` as const;
  return <View style={{ height: 8, borderRadius: 4, backgroundColor: 'rgba(0,0,0,.2)' }}><View style={{ width: b(Math.max(0.02, m.andel)), height: 8, borderRadius: 4, backgroundColor: farge(m) }} /><View style={{ position: 'absolute', left: b(m.merke), top: -4, width: 3, height: 16, borderRadius: 2, backgroundColor: 'rgba(255,255,255,.85)' }} /></View>;
}
const rad = (m: Maaling) => ({ id: m.id, rad: <View style={{ gap: 5, paddingVertical: 3 }}><Rad><Tx str={17} vekt="600" style={{ flex: 1 }}>{m.navn}</Tx><Tx str={19} vekt="800" style={{ color: farge(m) }}>{verdi(m)}</Tx>{enhet(m) ? <Tx str={14} svak>{enhet(m)}</Tx> : null}</Rad><Strek m={m} /></View> });
const brikke = (m: Maaling) => <View key={m.id} style={{ alignItems: 'center', minWidth: 54 }}><Tx str={19} vekt="800" style={{ color: farge(m) }}>{verdi(m)}</Tx><Tx str={14} vekt="600" svak>{m.navn}</Tx></View>;

function Flis(p: FlisProps) {
  const hus = useHus(), f = form(p), { H } = plass(p), look = valgt<string>(p, 'utseende', 'ord'), l = maalinger(hus.alle, valgtIder(p, 'enhet'), tallvalg(p, 'co2', CO2)), verst = l.slice().sort((a, b) => b.nivaa - a.nivaa)[0], nivaa = verst?.nivaa ?? 0;
  const luft = l.some((m) => ['co2', 'voc', 'pm'].includes(m.id)), ord = nivaa ? verst.ord : luft ? 'Frisk' : 'Fint', avvik = l.filter((m) => m.nivaa).length;
  const under = nivaa ? `${verst.navn} er ${verdi(verst)}${enhet(verst) ? ` ${enhet(verst)}` : ''}${avvik > 1 ? `, ${avvik - 1} ${avvik > 2 ? 'andre målinger' : 'annen måling'} er også utenfor` : ''}` : l.length === 1 ? 'Målingen er innenfor' : `Alle ${l.length} målingene er innenfor`;
  const finnes = ['carbon_dioxide', 'pm25', 'radon'].some((k) => malere(hus.alle, k).length > 0);
  const Ord = ({ str }: { str: number }) => <View style={{ gap: 0 }}><Tx str={str} vekt="800" style={nivaa ? { color: OBS } : undefined}>{ord}</Tx><Tx str={p.stor ? 20 : 16} vekt="600" svak>{under}</Tx></View>;
  const inni = !l.length ? <Mangler p={p} hus={hus} ikon="wind" hva={finnes ? SVARER_IKKE : 'CO₂, støv, radon og fukt'} finner={finnes ? 'Luftmåleren er uten kontakt' : 'Fant ingen luftmåler i Home Assistant'} />
    : p.stor ? <><Ord str={72} /><View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{l.map((m) => (
      <Kort key={m.id} stil={{ width: '31%', flexGrow: 1, justifyContent: 'space-between', height: Math.min(260, (H - 150) / Math.ceil(l.length / 3)) }}>
        <Rad><Tx str={20} vekt="700" style={{ flex: 1 }}>{m.navn}</Tx>{m.nivaa ? <Tx str={17} vekt="800" style={{ color: OBS }}>{m.ord}</Tx> : <Ikon navn="checkmark.circle.fill" str={22} farge={GOD} />}</Rad>
        <Rad stil={{ alignItems: 'baseline' }}><Tx str={46} vekt="800" style={{ color: farge(m) }}>{verdi(m)}</Tx><Tx str={17} svak>{enhet(m)}</Tx></Rad><Strek m={m} />
        <View><Tx str={16} vekt="600">{m.grense}</Tx><Tx str={15} svak>{m.hvorfor}</Tx><Tx str={13} svak>{`Grense fra ${m.kilde}`}</Tx></View>
      </Kort>
    ))}</View></>
    : look === 'tall' && f === 'liten' ? <View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', alignContent: 'center', gap: 8 }}>{l.slice(0, 6).map((m) => <View key={m.id} style={{ width: '31%', flexGrow: 1 }}>{brikke(m)}</View>)}</View>
    : f === 'liten' ? <View style={{ flex: 1, justifyContent: 'space-between' }}><Ord str={36} /><Rad stil={{ justifyContent: 'space-between' }}>{l.slice(0, 4).map(brikke)}</Rad></View>
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 20 }}>{look === 'tall' ? null : <View style={{ flex: 1 }}><Ord str={48} /></View>}<Rad stil={look === 'tall' ? { flex: 1, justifyContent: 'space-between' } : { gap: 22 }}>{l.slice(0, 6).map(brikke)}</Rad></Rad>
    : f === 'hoy' ? <>{look === 'tall' ? null : <Ord str={44} />}<View style={{ flex: 1, marginTop: 4 }}><Rader p={p} luft={5} rader={l.slice().sort((a, b) => b.nivaa - a.nivaa).map(rad)} /></View></>
    : <Rad stil={{ flex: 1, gap: 26 }}><View style={{ flex: 1 }}><Ord str={64} /></View><View style={{ flex: 1, alignSelf: 'stretch' }}><Rader p={p} luft={3} rader={l.map(rad)} /></View></Rad>;
  return <Ramme p={p} farge={nivaa ? '#6D5A1E' : '#13706A'} til={nivaa ? '#9A7D25' : '#2A9D8A'} ikon="wind" tittel="Inneluft" bak={<Vind nivaa={nivaa} />}>{inni}</Ramme>;
}

export const inneluft: FlisType = {
  type: 'inneluft', navn: 'Inneluft', ikon: 'wind', farge: '#13706A', under: 'Ett ord om lufta, og CO₂, støv, radon og fukt', kategori: 'Hjemme', b: 1, h: 1, populær: 80, kilder: ['hus'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'ord', mulige: [{ v: 'ord', navn: 'Ett ord' }, { v: 'tall', navn: 'Bare tallene' }] }, { id: 'co2', navn: 'Si «Luft ut» når CO₂ er over', slag: 'tall', min: 600, maks: 2000, steg: 100, enhet: 'ppm', standard: CO2 }, { id: 'enhet', navn: 'Luftmåler', slag: 'fra', kilde: 'hus.luft' }, ...FELLES],
};
