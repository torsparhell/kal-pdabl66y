import { View } from 'react-native';
import Svg, { Path } from 'react-native-svg';
import { antall, erPlantelys, FELLES, form, type HusEnhet, Kn, Mangler, navnet, ogListe, paaNa, plass, Rad, Ramme, svarer, SVARER_IKKE, Tx, useGjor, useHus, utvalg, valgt } from './hus-felles';
import { settPaa } from './hus-paa';
import { stov } from './hus-robot';
import type { FlisProps, FlisType } from './typer';

// Hjemme nå: bare «hjemme» eller «borte», aldri hvor noen er (Tor 28.12.2026).

const FARGER = ['#F2A65A', '#6EC1E4', '#B08CE8', '#7BCB8B', '#F08AA8'];
const hjemme = (e: HusEnhet) => e.tilstand === 'home' || e.tilstand === 'on';
const fornavn = (e: HusEnhet) => navnet(e).split(' ')[0];

function Hode({ e, nr, str, navn }: { e: HusEnhet; nr: number; str: number; navn?: boolean }) {
  const her = svarer(e) && hjemme(e);
  return (
    <View style={{ alignItems: 'center', gap: 3, opacity: her ? 1 : 0.62 }} accessibilityLabel={`${fornavn(e)} er ${!svarer(e) ? 'ukjent' : her ? 'hjemme' : 'borte'}`}>
      <View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: her ? FARGER[nr % FARGER.length] : 'rgba(255,255,255,.12)', borderWidth: 3, borderStyle: her ? 'solid' : 'dashed', borderColor: '#fff', alignItems: 'center', justifyContent: 'center' }}><Tx str={str * 0.46} vekt="800" style={{ color: her ? '#1C1C1E' : '#fff' }}>{fornavn(e)[0]}</Tx></View>
      {navn ? <Tx str={Math.max(15, str * 0.2)} vekt="700">{fornavn(e)}</Tx> : null}
    </View>
  );
}
const Tak = ({ B, H, lyst, children }: { B: number; H: number; lyst: boolean; children: React.ReactNode }) => (
  <View style={{ width: B, height: H, alignItems: 'center', justifyContent: 'flex-end' }}>
    <Svg width={B} height={H} viewBox="0 0 200 140" preserveAspectRatio="none" style={{ position: 'absolute' }}><Path d="M22 62v72h156V62L100 14z" fill={lyst ? 'rgba(255,215,94,.34)' : 'rgba(255,255,255,.1)'} /><Path d="M8 66L100 10l92 56" stroke="#fff" strokeWidth={6} strokeLinecap="round" strokeLinejoin="round" fill="none" /></Svg>
    <View style={{ height: H * 0.6, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 10, paddingBottom: H * 0.04 }}>{children}</View>
  </View>
);

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), { B, H } = plass(p), look = valgt<string>(p, 'utseende', 'huset');
  const alle = utvalg(p, hus.alle.filter((e) => e.slag === 'person')), virker = alle.filter(svarer), her = virker.filter(hjemme), borte = alle.filter((e) => !her.includes(e)), nr = (e: HusEnhet) => alle.indexOf(e);
  const tittel = !virker.length ? SVARER_IKKE : !her.length ? 'Ingen hjemme' : her.length === virker.length && virker.length > 1 ? (virker.length === 2 ? 'Begge er hjemme' : 'Alle er hjemme') : `${ogListe(her.map(fornavn))} er hjemme`;
  const vekke = borte.filter(svarer), under = her.length && vekke.length ? `${ogListe(vekke.map(fornavn))} er borte` : undefined;
  // Tomt hus: det som er nyttig å gjøre da
  const lys = hus.alle.filter((e) => e.slag === 'lys' && paaNa(e) && !erPlantelys(e)), v = hus.alle.find((e) => e.slag === 'stovsuger' && svarer(e)), tomt = virker.length > 0 && !her.length, kanStov = v && stov(hus.alle, v).slag === 'klar';
  const slaaAv = lys.length ? <Kn sterk={tomt} ikon="lightbulb.slash" tekst={`Slå av ${antall(lys.length, 'lys', 'lys')}`} trykk={() => settPaa(g, lys, false, `${antall(lys.length, 'lys', 'lys')} er slått av`)} /> : null;
  const stovsug = kanStov ? <Kn ikon="fan.fill" tekst="Støvsug nå" trykk={() => { g.kjor(`${navnet(v)} er i gang`, 'hus.stovsuger', { id: v.id, hva: 'start' }, { ser: [{ e: v, tilstand: 'cleaning' }], angre: () => { g.kjor(null, 'hus.stovsuger', { id: v.id, hva: 'hjem' }, { ser: [{ e: v, tilstand: 'returning' }] }); } }); }} /> : null;
  const huset = (b: number, h: number, str: number, navn?: boolean) => <Rad stil={{ gap: 16, justifyContent: 'center' }}><Tak B={b} H={h} lyst={her.length > 0}>{her.map((e) => <Hode key={e.id} e={e} nr={nr(e)} str={str} navn={navn} />)}</Tak>{borte.length ? <View style={{ gap: 8, height: h, justifyContent: 'flex-end', paddingBottom: h * 0.04 }}>{borte.map((e) => <Hode key={e.id} e={e} nr={nr(e)} str={str * 0.86} navn={navn} />)}</View> : null}</Rad>;
  const ord = (str: number, midt?: boolean) => <View style={midt ? { alignItems: 'center' } : undefined}><Tx str={str} vekt="800" midt={midt}>{tittel}</Tx>{under ? <Tx str={p.stor ? 20 : 16} vekt="600" svak midt={midt}>{under}</Tx> : null}</View>;
  const inni = !alle.length ? <Mangler p={p} hus={hus} ikon="house.fill" hva="Hvem som er hjemme" finner="Fant ingen personer i Home Assistant" />
    : p.stor && look !== 'navn' ? <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 22 }}>{huset(Math.min(B * (borte.length ? 0.68 : 0.8), 720), H - (tomt ? 176 : 110) - (under ? 26 : 0), alle.length > 3 ? 110 : 150, true)}{ord(52, true)}{tomt ? <Rad stil={{ gap: 12 }}>{slaaAv}{stovsug}</Rad> : null}</View>
    : look === 'navn' ? <View style={{ flex: 1, flexDirection: f === 'hoy' ? 'column' : 'row', alignItems: 'center', justifyContent: 'space-evenly', gap: 12 }}>{alle.slice(0, 5).map((e) => <View key={e.id} style={{ alignItems: 'center' }}><Hode e={e} nr={nr(e)} str={p.stor ? Math.min(260, B / alle.length - 40) : f === 'liten' || f === 'bred' ? 58 : 96} navn /><Tx str={p.stor ? 26 : 15} svak>{!svarer(e) ? SVARER_IKKE : hjemme(e) ? 'Hjemme' : 'Borte'}</Tx></View>)}</View>
    : f === 'liten' ? (tomt ? <Rad stil={{ flex: 1, gap: 14 }}>{huset(100, Math.min(96, H), 40)}<View style={{ flex: 1, gap: 8 }}>{ord(22)}<Rad>{slaaAv ?? stovsug}</Rad></View></Rad> : <Rad stil={{ flex: 1, gap: 14 }}>{huset(her.length > 1 ? 150 : 120, Math.min(112, H), 48)}<View style={{ flex: 1 }}>{ord(21)}</View></Rad>)
    : f === 'bred' ? <Rad stil={{ flex: 1, gap: 22 }}>{huset(180, H, 54)}<View style={{ flex: 1 }}>{ord(30)}</View>{tomt ? <View style={{ gap: 8 }}>{slaaAv}{stovsug}</View> : null}</Rad>
    : <View style={{ flex: 1, alignItems: 'center', justifyContent: 'space-evenly', gap: 8 }}>{huset(Math.min(B * (borte.length ? 0.68 : 0.85), 380), Math.min(H - (tomt ? 116 : 76), 230), 64, true)}{ord(f === 'midt' ? 32 : 26, true)}{tomt ? <Rad>{slaaAv}{f === 'midt' ? stovsug : null}</Rad> : null}</View>;
  return <Ramme p={p} farge={her.length ? '#8A5A12' : '#34445C'} til={her.length ? '#C98A2B' : '#51698C'} ikon="house.fill" tittel="Hjemme nå" g={g}>{inni}</Ramme>;
}

export const hjemmenaa: FlisType = {
  type: 'hjemmenaa', navn: 'Hjemme nå', ikon: 'house.fill', farge: '#C98A2B', under: 'Hjemme eller borte, aldri hvor', kategori: 'Oss', b: 1, h: 1, populær: 58, kilder: ['hus'], Flis,
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'huset', mulige: [{ v: 'huset', navn: 'Huset' }, { v: 'navn', navn: 'Bare navnene' }] }, { id: 'enheter', navn: 'Hvem som er med', slag: 'fra', kilde: 'hus.person', flere: true }, ...FELLES],
};
