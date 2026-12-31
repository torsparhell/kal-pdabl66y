import { feir } from '../kryss';
import { Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { type Vaersted, useKilde } from './data';
import { Felt, form, Hopp, Ikon, isoDag, klokka, Kn, Knapper, Kolonne, Kolonner, Kryss, nyId, Rad, Rader, Ramme, Tx, useGjor, useK, useLager, uten, valgt } from './nye-felles';
import { nesteVakt } from './nye-vakt';
import { useReise } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Ut døra: det han må ha med akkurat i dag, etter hva slags dag det er og været. Når alt er tatt, blir flisa grønn.
type Ting = { id: string; tekst: string; ikon: string };
type Slag = 'vakt' | 'mote' | 'fri';
const START: Record<Slag, Ting[]> = {
  vakt: [{ id: 'kort', tekst: 'Nøkkelkort', ikon: 'person.text.rectangle.fill' }, { id: 'mat', tekst: 'Matboks', ikon: 'takeoutbag.and.cup.and.straw.fill' }, { id: 'lykt', tekst: 'Hodelykt', ikon: 'flashlight.on.fill' }, { id: 'brett', tekst: 'Nettbrett', ikon: 'ipad' }],
  mote: [{ id: 'pc', tekst: 'PC og lader', ikon: 'laptopcomputer' }, { id: 'nokler', tekst: 'Nøkler', ikon: 'key.fill' }],
  fri: [{ id: 'nokler', tekst: 'Nøkler', ikon: 'key.fill' }, { id: 'lommebok', tekst: 'Lommebok', ikon: 'creditcard.fill' }],
};
const NAVN: Record<Slag, string> = { vakt: 'Til vakta', mote: 'Til møtet', fri: 'Ut en tur' };

function vaerting(v: Vaersted | undefined, fra: number, bil: boolean): Ting[] {
  const timer = v?.timer.filter((t) => t.tid >= fra - 3600000 && t.tid < fra + 10 * 3600000) ?? [];
  if (!timer.length) return [];
  const regn = timer.reduce((s, t) => s + t.nedbor, 0), lavest = Math.min(...timer.map((t) => t.temp)), ut: Ting[] = [];
  if (regn > 0.5) ut.push(lavest > 1 ? { id: 'v-regn', tekst: 'Regntøy', ikon: 'umbrella.fill' } : { id: 'v-sko', tekst: 'Vintersko', ikon: 'snowflake' });
  if (lavest <= 1 && lavest > -8 && regn > 0.1) ut.push({ id: 'v-brodder', tekst: 'Brodder', ikon: 'shoe.2.fill' });
  if (lavest <= 2) ut.push({ id: 'v-lue', tekst: 'Lue og votter', ikon: 'thermometer.snowflake' });
  if (bil && lavest <= 0) ut.push({ id: 'v-skrape', tekst: 'Isskrape', ikon: 'windshield.front.and.wiper' });
  const t = new Date(fra);
  if (v?.ned && v.opp ? fra > v.ned || fra < v.opp : t.getHours() >= 20 || t.getHours() < 6) ut.push({ id: 'v-refleks', tekst: 'Refleks', ikon: 'sparkles' });
  return ut;
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), vakter = useKilde('vakter').data, moter = useKilde('moter').data, vaer = useKilde('vaer').data as Vaersted[] | undefined, hus = useKilde('hus').data;
  const l = useLager<{ lister: Partial<Record<Slag, Ting[]>>; tatt: { nokkel: string; ider: string[] }; slag?: { dag: string; v: Slag } }>('utdora', { lister: {}, tatt: { nokkel: '', ider: [] } }, g);
  const { min } = useReise(p), kk = useK(), v = nesteVakt(vakter, na), mote = moter?.filter((m) => m.start > na).sort((a, b) => a.start - b.start)[0], idag = isoDag(na);
  const vaktSnart = !!v && v.start > na && v.start - na < 14 * 3600000, moteSnart = !!mote && mote.start - na < 14 * 3600000;
  const auto: Slag = vaktSnart && (!moteSnart || v.start < mote!.start) ? 'vakt' : moteSnart ? 'mote' : 'fri', slag = l.v.slag?.dag === idag ? l.v.slag.v : auto;
  const reise = min * 60000, gaa = slag === 'vakt' && v ? v.start - reise : slag === 'mote' && mote ? mote.start - reise : 0;
  const faste = l.v.lister[slag] ?? START[slag], ting = [...vaerting(vaer?.[0], gaa > na ? gaa : na, !!hus?.some((x) => x.slag === 'bil')), ...faste];
  const nokkel = `${slag}-${gaa ? isoDag(gaa) : idag}`, tatt = l.v.tatt.nokkel === nokkel ? l.v.tatt.ider : [], igjen = ting.filter((x) => !tatt.includes(x.id)), alt = !!ting.length && !igjen.length;
  const ta = (x: Ting) => l.gjor(null, (y) => { const i = y.tatt.nokkel === nokkel ? y.tatt.ider : []; return { ...y, tatt: { nokkel, ider: i.includes(x.id) ? i.filter((n) => n !== x.id) : [...i, x.id] } }; });
  const alle = () => l.gjor('Alt er med. God tur!', (y) => ({ ...y, tatt: { nokkel, ider: ting.map((x) => x.id) } }));
  const hode = alt ? 'Alt er med!' : gaa > na ? `${NAVN[slag]}, gå ${klokka(gaa)}` : NAVN[slag];
  const rute = (x: Ting, str: number) => {
    const ja = tatt.includes(x.id);
    return (
      <Pressable key={x.id} onPress={(e) => { if (!ja) feir(e); ta(x); }} accessibilityRole="checkbox" accessibilityState={{ checked: ja }} accessibilityLabel={x.tekst} style={({ pressed }) => [{ width: str, height: str * 0.86, alignItems: 'center', justifyContent: 'center', gap: 4, borderRadius: 18, padding: 4, backgroundColor: ja ? '#C5F277' : 'rgba(255,255,255,.17)' }, pressed && { opacity: 0.6 }]}>
        <Hopp ved={ja}><Ikon navn={ja ? 'checkmark' : x.ikon} str={str * 0.34} farge={ja ? '#1C1C1E' : '#fff'} /></Hopp>
        <Tx str={str > 110 ? 16 : 14} vekt="700" midt style={{ color: ja ? '#1C1C1E' : '#fff' }}>{x.tekst}</Tx>
      </Pressable>
    );
  };
  // Bare hele ruter: resten står i den store visningen
  const lav = f === 'liten' || f === 'bred', pr = f === 'liten' ? 3 : f === 'bred' ? 6 : f === 'hoy' ? (p.h > 2 && ting.length > 6 ? 3 : 2) : ting.length > 6 ? 4 : 3, antall = lav ? pr : pr * (f === 'hoy' && p.h > 2 ? 3 : 2);
  // Tittel, overskrift og knapperad er trukket fra høyden før rutene deler resten
  const rader = Math.ceil(Math.min(antall, ting.length) / pr), str = Math.min(Math.floor((p.bredde - 28 - (pr - 1) * 8 - 1) / pr), lav ? 108 : Math.floor(((p.hoyde - (p.visTittel ? 54 : 28) - 26 - 44 - 20) / rader - 8) / 0.86)), vises = [...igjen, ...ting.filter((x) => tatt.includes(x.id))].slice(0, antall);
  const lys = hus?.some((x) => x.slag === 'lys' && x.tilstand === 'on'), stov = hus?.find((x) => x.slag === 'stovsuger' && x.kan.includes('start')), liste = valgt(p, 'utseende', 'ruter') === 'liste';
  return (
    <Ramme p={p} farge={alt ? '#1B6B3E' : '#7A3E10'} til={alt ? '#2A7F4B' : '#9A5718'} ikon="door.left.hand.open" tittel={alt ? 'Ut døra' : f === 'liten' ? `${hode}: ${igjen.length} ting` : `Ut døra: ${igjen.length} ting`} g={g}>
      {f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.5} fast>
            <Tx str={42} vekt="800">{hode}</Tx>
            <Knapper>{(['vakt', 'mote', 'fri'] as const).map((s) => <Kn key={s} tekst={NAVN[s]} paa={s === slag} trykk={() => l.gjor(null, (y) => ({ ...y, slag: { dag: idag, v: s } }))} />)}</Knapper>
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12, flex: 1, alignContent: 'flex-start' }}>{ting.slice(0, 12).map((x) => rute(x, ting.length <= 6 ? 184 : ting.length <= 8 ? 138 : 134))}</View>
            <Knapper>
              {alt ? null : <Kn gjort sterk ikon="checkmark" tekst="Har alt" trykk={alle} />}
              {lys ? <Kn ikon="lightbulb.slash.fill" tekst="Slå av lysene" trykk={() => { g.kjor('Lysene er av', 'hus.lysAv', {}); }} /> : null}
              {stov ? <Kn ikon="fan.fill" tekst="Start støvsugeren" trykk={() => { g.kjor('Støvsugeren er i gang', 'hus.stovsug', { id: stov.id }); }} /> : null}
            </Knapper>
          </Kolonne>
          <Kolonne tittel={`Alltid med: ${NAVN[slag].toLowerCase()}`}>
            {faste.map((x) => <Rad key={x.id} stil={{ minHeight: 44 }}><Ikon navn={x.ikon} str={22} /><Tx str={19} style={{ flex: 1 }}>{x.tekst}</Tx><Kn ikon="xmark" navn={`Ta bort ${x.tekst}`} trykk={() => l.gjor(`${x.tekst} er tatt bort`, (y) => ({ ...y, lister: { ...y.lister, [slag]: uten(faste, x.id) } }))} /></Rad>)}
            <Felt key={slag} hint="Noe mer" ferdig={(t) => l.gjor(`${t} er lagt til`, (y) => ({ ...y, lister: { ...y.lister, [slag]: [...(y.lister[slag] ?? START[slag]), { id: nyId(), tekst: t, ikon: 'bag.fill' }] } }))} />
            <Tx str={16} svak>Klær etter været kommer med av seg selv.</Tx>
          </Kolonne>
        </Kolonner>
      ) : alt ? (
        <View style={{ flex: 1, flexDirection: lav ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 12 }}><Ikon navn="checkmark.circle.fill" str={lav ? 60 : 110} farge="#C5F277" /><View><Tx str={26} vekt="800" midt={!lav}>Alt er med!</Tx><Tx str={17} midt={!lav}>God tur</Tx></View></View>
      ) : (
        <>
          {f === 'liten' || (f === 'bred' && p.visTittel) ? null : <Tx str={lav ? 18 : 22} vekt="800">{hode}</Tx>}
          {liste && !lav ? <Rader p={p} rader={ting.map((x) => ({ id: x.id, rad: <Kryss tekst={x.tekst} paa={tatt.includes(x.id)} trykk={() => ta(x)} /> }))} />
            : <View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', gap: 8, alignContent: lav ? 'center' : 'flex-start' }}>{vises.map((x) => rute(x, str))}</View>}
          {lav ? null : <Rad><Kn gjort sterk ikon="checkmark" tekst="Har alt" trykk={alle} /></Rad>}
        </>
      )}
    </Ramme>
  );
}

export const utdora: FlisType = {
  type: 'utdora', navn: 'Ut døra', ikon: 'door.left.hand.open', farge: '#7A3E10', under: 'Det du må ha med i dag, etter vakt og vær', kategori: 'Hjemme', b: 1, h: 1, populær: 94, kilder: ['lager.utdora'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'ruter', mulige: [{ v: 'ruter', navn: 'Ruter' }, { v: 'liste', navn: 'Liste' }] }, { id: 'reise', navn: 'Reisetid (0 regner den ut)', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 0 }], Flis,
};
