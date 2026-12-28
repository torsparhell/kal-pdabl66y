import { View } from 'react-native';
import Svg, { ClipPath, Defs, G, Path, Rect } from 'react-native-svg';
import { form, type Gjor, Hjerte, Hopp, Kn, Rad, Spalte, Spalter, Stolper, Stor, tallTekst, Tx, ukedag, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import type { FlisProps } from './typer';

// Vann, delt mellom Vaner og 75 Hard. Alltid i glass: ett glass er 2,5 dl, som i appene.
export type VannData = { dato: string; ml: number; maalMl: number; glassMl: number; /** Sju dager, i dag sist */ uke: { dato: string; ml: number }[] };
export const glass = (ml: number, g: number) => tallTekst(ml / (g || 250));
export function drikk(g: Gjor, d: VannData, n: number) {
  const endring = n * d.glassMl;
  g.kjor(n > 0 ? 'Ett glass vann' : 'Tok bort ett glass', 'elisabeth.vann.endre', { dato: d.dato, endring }, () => { g.kjor('', 'elisabeth.vann.endre', { dato: d.dato, endring: -endring }); });
}
/** En trylledrikk som fylles gjennom dagen */
export function Flaske({ andel, str }: { andel: number; str: number }) {
  const s = useStil(), a = Math.max(0, Math.min(1, andel)), y = 112 - 72 * a, form_ = 'M40 10H60V36Q88 48 88 78Q88 112 50 112Q12 112 12 78Q12 48 40 36Z';
  return (
    <Hopp ved={andel}><Svg width={str * 0.83} height={str} viewBox="0 0 100 120" accessibilityLabel={`${Math.round(a * 100)} prosent`}>
      <Defs><ClipPath id="flaske"><Path d={form_} /></ClipPath></Defs>
      <Path d={form_} fill={s.kort} />
      <G clipPath="url(#flaske)">{a > 0 ? <><Path d={`M0 ${y}Q25 ${y - 6} 50 ${y}T100 ${y}V120H0Z`} fill={s.aksent2} /><Path d={`M0 ${y + 7}Q25 ${y + 13} 50 ${y + 7}T100 ${y + 7}V120H0Z`} fill={s.mork ? '#fff' : s.tekst} opacity={0.12} /></> : null}</G>
      <Path d={form_} fill="none" stroke={s.tekst} strokeWidth={3.5} strokeLinejoin="round" /><Rect x={36} y={2} width={28} height={10} rx={4} fill={s.aksent} />
      <Path d="M50 92C41 85 36 80 36 74C36 69 40 67 43.500 67C46.500 67 49 69 50 71.500C51 69 53.500 67 56.500 67C60 67 64 69 64 74C64 80 59 85 50 92Z" fill={s.mork ? '#0B0D18' : s.tekst} />
    </Svg></Hopp>
  );
}
export const Glassrad = ({ d, str, kol }: { d: VannData; str: number; kol: number }) => { const s = useStil(), n = Math.floor(d.ml / d.glassMl), av = Math.max(1, Math.round(d.maalMl / d.glassMl)); return <View style={{ flexDirection: 'row', flexWrap: 'wrap', width: kol * (str + 6), gap: 6 }}>{Array.from({ length: Math.min(30, Math.max(av, n)) }, (_, i) => <Hjerte key={i} str={str} farge={i < n ? s.aksent2 : s.dempet} tom={i >= n} />)}</View>; };

function Inni({ p, d, g, kan }: { p: FlisProps; d: VannData; g: Gjor; kan: boolean }) {
  const f = form(p), hjerter = valgt(p, 'utseende', 'flaske') === 'hjerter', andel = d.maalMl ? d.ml / d.maalMl : 0, igjen = Math.max(0, d.maalMl - d.ml);
  const hode = `${glass(d.ml, d.glassMl)} av ${glass(d.maalMl, d.glassMl)} glass`, under = igjen ? `${glass(igjen, d.glassMl)} igjen til målet` : 'Målet er nådd';
  const pluss = (stor?: boolean) => (kan ? <Kn sterk stor={stor} ikon="plus" tekst="Ett glass" trykk={() => drikk(g, d, 1)} /> : null), minus = kan && d.ml >= d.glassMl ? <Kn ikon="minus" stor={p.stor} navn="Ta bort ett glass" trykk={() => drikk(g, d, -1)} /> : null;
  const bilde = (str: number, kol: number) => (hjerter ? <Glassrad d={d} str={Math.min(str / 4.4, kol === 5 ? 42 : 90)} kol={kol} /> : <Flaske andel={andel} str={str} />);
  const uke = <Stolper alle={p.stor} str={p.stor ? 17 : 14} verdi={(v) => tallTekst(v)} maal={d.maalMl / d.glassMl} data={d.uke.map((u) => ({ id: u.dato, navn: Stor(ukedag(u.dato).slice(0, 2)), v: u.ml / d.glassMl, naa: u.dato === d.dato }))} />;
  if (f === 'liten') return <Rad stil={{ flex: 1, gap: 14 }}>{hjerter ? <Glassrad d={d} str={20} kol={5} /> : <Flaske andel={andel} str={112} />}<View style={{ flex: 1, gap: 8 }}><View><Tx str={20} vekt="800">{hode}</Tx>{hjerter ? null : <Tx str={15} svak>{under}</Tx>}</View><Rad>{pluss()}</Rad></View></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}><View style={{ justifyContent: 'center' }}>{hjerter ? <Glassrad d={d} str={24} kol={5} /> : <Flaske andel={andel} str={114} />}</View><View style={{ flex: 1, gap: 8, justifyContent: 'center' }}><Tx str={24} vekt="800">{hode}</Tx><Tx str={16} svak>{under}</Tx><Rad>{pluss()}{minus}</Rad></View><View style={{ flex: 1 }}>{uke}</View></Rad>;
  if (f === 'hoy') return <><View style={{ flex: 1.2, alignItems: 'center', justifyContent: 'center' }}>{bilde(p.h > 2 ? 200 : 140, 5)}</View><View><Tx str={26} vekt="800" midt>{hode}</Tx><Tx str={16} svak midt>{under}</Tx></View>{p.h > 2 ? <View style={{ flex: 1 }}>{uke}</View> : null}<Rad stil={{ justifyContent: 'center' }}>{pluss()}{minus}</Rad></>;
  if (f === 'midt') return <Spalter><View style={{ justifyContent: 'center', alignItems: 'center', flex: 0.7 }}>{bilde(270, 5)}</View><Spalte><View><Tx str={34} vekt="800">{hode}</Tx><Tx str={18} svak>{under}</Tx></View><View style={{ flex: 1 }}>{uke}</View><Rad>{pluss()}{minus}</Rad></Spalte></Spalter>;
  return <Spalter><View style={{ flex: 0.75, alignItems: 'center', justifyContent: 'space-evenly' }}>{bilde(420, 4)}<Rad stil={{ gap: 14 }}>{pluss(true)}{minus}</Rad></View><Spalte><View><Tx str={52} vekt="800">{hode}</Tx><Tx str={24} svak>{under}</Tx></View><View style={{ flex: 1 }}>{uke}</View></Spalte></Spalter>;
}

export const eVann: PrivatFlis = {
  type: 'e-vann', navn: 'Vann', ikon: 'drop.fill', farge: '#5566AE', under: 'Glass for glass, med ett trykk', kategori: 'Hjemme', b: 1, h: 1, populær: 65, kunNaer: true, naarLaast: 'skjul', bareProfil: 'Elisabeth', kilder: ['elisabeth.vann'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'flaske', mulige: [{ v: 'flaske', navn: 'Trylledrikk' }, { v: 'hjerter', navn: 'Hjerter' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<VannData> p={p} app="vann" tittel="Vann" hva="Vannet ditt i dag">{(d, o) => <Inni p={p} d={d} {...o} />}</Privat>,
};
