import { GlidUt, useStaa, UT_TID } from '../kryss';
import { useState } from 'react';
import { View } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Vaersted, useKilde } from './data';
import { bytt, dagerFra, dato, Delt, Felt, form, Ikon, isoDag, Kn, Knapper, Kolonne, Kolonner, Kort, Kryss, mandag, naar, nyId, pluss, Rad, Rader, Ramme, Ring, Stor, Tx, uke, useGjor, useK, useLager, useSkjerm, uten, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Ferien: dager igjen, vær der, pakkeliste, plan og reisemål dere stemmer på. Starter med ett trykk; datoen finstilles i stor visning.
type Punkt = { id: string; tekst: string; ferdig: boolean };
type Lager = { sted: string; fra: string; til: string; pakk: Punkt[]; plan: Punkt[]; onsker: { id: string; tekst: string; stemmer: string[] }[] };
const PAKK = ['Pass', 'Ladere', 'Toalettmappe', 'Sko til å gå i', 'Regnjakke', 'Medisiner'].map((tekst, i) => ({ id: 'p' + i, tekst, ferdig: false }));

function Landskap({ slag, stor }: { slag: string; stor: boolean }) {
  return (
    <Svg width="100%" height="100%" viewBox="0 0 350 170" preserveAspectRatio="xMidYMax slice">
      <Circle cx={292} cy={40} r={26} fill="#FFE08A" opacity={stor ? 0.18 : 0.5} />
      {slag === 'by' ? <Path d="M0 170 V120 H30 V90 H60 V126 H92 V70 H124 V130 H170 V98 H206 V130 H240 V84 H274 V120 H312 V100 H350 V170Z" fill="#fff" opacity={0.13} />
        : slag === 'vinter' ? <><Path d="M0 170 L80 78 L140 140 L214 58 L350 170Z" fill="#fff" opacity={0.16} /><Path d="M190 84 L214 58 L240 80 L224 78 L214 88 L204 78Z" fill="#fff" opacity={0.5} /></>
          : <><Path d="M0 140 Q44 124 88 140 T176 140 T264 140 T352 140 V170 H0Z" fill="#fff" opacity={0.16} /><Path d="M0 154 Q44 142 88 154 T176 154 T264 154 T352 154 V170 H0Z" fill="#fff" opacity={0.16} /></>}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), { profil } = useSkjerm(), l = useLager<Lager>('ferien', { sted: '', fra: '', til: '', pakk: PAKK, plan: [], onsker: [] }, g), [fane, settFane] = useState<'pakk' | 'plan'>('pakk');
  const idag = isoDag(na), sted = l.v.sted, slutt = l.v.til || l.v.fra, tom = !l.v.fra || slutt < idag, fra = tom ? '' : l.v.fra, til = tom ? '' : slutt, n = fra ? dagerFra(na, fra) : 0, her = !tom && fra <= idag;
  const ferievaer = useKilde('vaer.ferie').data, stedene = useKilde('vaer').data, vaer = (ferievaer ?? (stedene as Vaersted[] | undefined)?.find((x) => !!sted && x.sted.toLowerCase() === sted.toLowerCase())) as Vaersted | undefined, vakter = useKilde('vakter').data;
  const uferdige = useStaa(l.v.pakk, (x) => x.ferdig, (a) => a.filter((x) => !x.ferdig), UT_TID);
  const pakket = l.v.pakk.filter((x) => x.ferdig).length, slag = valgt(p, 'utseende', 'sjo');
  // Neste vinterferie (uke 8), påske og fellesferie: ett trykk, så teller flisa ned
  const aar = new Date(na).getFullYear();
  const paske = (a: number) => { const c = Math.floor(a / 100), g2 = a % 19, h = (c - Math.floor(c / 4) - Math.floor((8 * c + 13) / 25) + 19 * g2 + 15) % 30, i = h - Math.floor(h / 28) * (1 - Math.floor(29 / (h + 1)) * Math.floor((21 - g2) / 11)), j = (a + Math.floor(a / 4) + i + 2 - c + Math.floor(c / 4)) % 7, d = i - j, m = 3 + Math.floor((d + 40) / 44); return `${a}-${String(m).padStart(2, '0')}-${String(d + 28 - 31 * Math.floor(m / 4)).padStart(2, '0')}`; };
  const neste = (lag: (a: number) => string) => [lag(aar), lag(aar + 1)].find((x) => x > idag)!;
  const starter: [string, string, number][] = ([['Vinterferien', neste((a) => pluss(mandag(`${a}-01-04`), 49)), 6], ['Påska', neste((a) => pluss(paske(a), -8)), 9], ['Sommeren', neste((a) => mandag(`${a}-07-10`)), 20]] as [string, string, number][]).sort((a, b) => a[1].localeCompare(b[1]));
  const sett = (navn: string, d: string, lang: number) => l.gjor(`${navn}: ${dato(d)}`, (v) => ({ ...v, fra: d, til: pluss(d, lang) }));
  const start = <Knapper>{starter.map(([navn, d, lang]) => <Kn key={navn} tekst={navn} trykk={() => sett(navn, d, lang)} />)}</Knapper>;
  const hode = tom ? 'Når har dere ferie?' : her ? 'Dere har ferie!' : n === 1 ? 'I morgen!' : `${n} dager`, under = tom ? '' : [sted, her ? `hjem ${naar(til, na)}` : `${dato(fra)}`].filter(Boolean).join(', '), varmt = vaer ? `${Math.round(vaer.naa.temp)}° i ${sted || vaer.sted} nå` : '';
  const kryss = (liste: 'pakk' | 'plan') => (x: Punkt) => <Kryss key={x.id} tekst={x.tekst} paa={x.ferdig} str={p.stor ? 20 : 17} trykk={() => l.gjor(null, (v) => ({ ...v, [liste]: bytt(v[liste], x.id, (y) => ({ ...y, ferdig: !y.ferdig })) }))} hoyre={p.stor ? <Kn ikon="xmark" navn={`Ta bort ${x.tekst}`} trykk={() => l.gjor(`${x.tekst} er tatt bort`, (v) => ({ ...v, [liste]: uten(v[liste], x.id) }))} /> : undefined} />;
  // Hele uker uten vakt, bare så langt vaktene er hentet
  const siste = vakter?.length ? isoDag(Math.max(...vakter.map((v) => v.start))) : '', ledige = siste ? Array.from({ length: 12 }, (_, i) => pluss(mandag(idag), 7 * (i + 1))).filter((m) => pluss(m, 6) <= siste && !vakter!.some((v) => { const d = isoDag(v.start); return d >= m && d <= pluss(m, 6); })) : [];
  const kk = useK(), forste = mandag(idag), uker = !tom && !her ? Math.min(9, Math.ceil(n / 7) + 1) : 0;
  const flytt = (d: number, felt: 'begge' | 'til') => l.gjor(null, (v) => (felt === 'til' ? (pluss(v.til, d) < v.fra ? v : { ...v, til: pluss(v.til, d) }) : { ...v, fra: pluss(v.fra, d), til: pluss(v.til, d) }));
  return (
    <Ramme p={p} farge={slag === 'vinter' ? '#2D5F8C' : slag === 'by' ? '#4A3F86' : '#0F6A80'} til={slag === 'vinter' ? '#47789F' : slag === 'by' ? '#8A4F7B' : '#1F7F78'} ikon="airplane" tittel="Ferien" g={g} bak={<Landskap slag={slag} stor={p.stor} />}>
      {f === 'liten' ? (tom ? <><Tx str={21} vekt="800">{hode}</Tx><View style={{ flex: 1 }} /><Rad stil={{ gap: 6 }}>{starter.slice(0, 2).map(([navn, d, lang]) => <Kn key={navn} fyll tekst={navn} trykk={() => sett(navn, d, lang)} />)}</Rad></> : <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={her ? 27 : 46} vekt="800">{hode}</Tx><Tx str={17}>{under}</Tx>{varmt ? <Tx str={15} svak>{varmt}</Tx> : null}</View>)
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18 }}><View style={{ flex: 1, gap: 6 }}><Tx str={tom ? 26 : 54} vekt="800">{hode}</Tx>{tom ? start : <Tx str={18}>{under}</Tx>}</View>{tom ? null : <View style={{ gap: 6 }}>{varmt ? <Tx str={18} vekt="700">{varmt}</Tx> : null}<Tx str={17}>{`Pakket ${pakket} av ${l.v.pakk.length}`}</Tx></View>}</Rad>
        : f === 'stor' ? (
          <Kolonner>
            <Kolonne>
              <Tx str={tom ? 36 : 76} vekt="800">{hode}</Tx>
              {tom ? start : <>
                <Tx str={22}>{under}</Tx>
                <Felt key={'s' + sted} ikon="mappin" hint="Hvor drar dere?" start={sted} ferdig={(t) => l.gjor(null, (v) => ({ ...v, sted: t }))} />
                <Rad><Tx str={17} style={{ flex: 1 }}>{`Fra ${dato(fra)}`}</Tx><Kn tekst="−1" navn="En dag før" trykk={() => flytt(-1, 'begge')} /><Kn tekst="+1" navn="En dag seinere" trykk={() => flytt(1, 'begge')} /><Kn tekst="+7" navn="En uke seinere" trykk={() => flytt(7, 'begge')} /></Rad>
                <Rad><Tx str={17} style={{ flex: 1 }}>{`Til ${dato(til)}`}</Tx><Kn tekst="−1" navn="Hjem en dag før" trykk={() => flytt(-1, 'til')} /><Kn tekst="+1" navn="Hjem en dag seinere" trykk={() => flytt(1, 'til')} /></Rad>
              </>}
              {vaer ? <Kort><Tx str={20} vekt="700">{varmt}</Tx>{vaer.dager.slice(0, 4).map((d) => <Rad key={d.dato}><Tx str={17} style={{ flex: 1 }}>{Stor(naar(d.dato, na))}</Tx><Tx str={17} vekt="700">{`${Math.round(d.min)}° til ${Math.round(d.maks)}°`}</Tx></Rad>)}</Kort> : null}
              {uker ? <View style={{ gap: 5 }}>{Array.from({ length: uker }, (_, u) => <Rad key={u} stil={{ gap: 5 }}><Tx str={14} svak style={{ width: 52 * kk }}>{`Uke ${uke(pluss(forste, u * 7))}`}</Tx>{Array.from({ length: 7 }, (_, d) => { const iso = pluss(forste, u * 7 + d); return <View key={d} style={{ flex: 1, height: 18, borderRadius: 6, backgroundColor: iso >= fra && iso <= til ? '#FFE08A' : iso < idag ? 'rgba(255,255,255,.1)' : 'rgba(255,255,255,.28)' }} />; })}</Rad>)}</View> : null}
            </Kolonne>
            <Kolonne>
              <Knapper><Kn paa={fane === 'pakk'} tekst={`Pakket ${pakket} av ${l.v.pakk.length}`} trykk={() => settFane('pakk')} /><Kn paa={fane === 'plan'} tekst="Planen" trykk={() => settFane('plan')} /></Knapper>
              {l.v[fane].map(kryss(fane))}
              {fane === 'plan' && !l.v.plan.length ? <Tx str={17} svak>Bestillinger, turer og ting dere vil rekke.</Tx> : null}
              <Felt key={fane} hint={fane === 'pakk' ? 'Noe som skal med' : 'Bestilling eller tur'} ferdig={(t) => l.gjor(`${t} er lagt til`, (v) => ({ ...v, [fane]: [...v[fane], { id: nyId(), tekst: t, ferdig: false }] }))} />
            </Kolonne>
            <Kolonne tittel="Hvor vil dere neste gang?">
              {[...l.v.onsker].sort((a, b) => b.stemmer.length - a.stemmer.length).map((x) => <Rad key={x.id} stil={{ minHeight: 48 }}><View style={{ flex: 1 }}><Tx str={20} vekt="700">{x.tekst}</Tx><Tx str={15} svak>{x.stemmer.length > 1 ? 'Begge vil dit' : x.stemmer.length ? `${x.stemmer[0]} vil dit` : ''}</Tx></View><Kn paa={x.stemmer.includes(profil)} ikon={x.stemmer.includes(profil) ? 'heart.fill' : 'heart'} navn={`Stem på ${x.tekst}`} trykk={() => l.gjor(null, (v) => ({ ...v, onsker: bytt(v.onsker, x.id, (y) => ({ ...y, stemmer: y.stemmer.includes(profil) ? y.stemmer.filter((s) => s !== profil) : [...y.stemmer, profil] })) }))} /><Kn ikon="xmark" navn={`Ta bort ${x.tekst}`} trykk={() => l.gjor(`${x.tekst} er tatt bort`, (v) => ({ ...v, onsker: uten(v.onsker, x.id) }))} /></Rad>)}
              <Felt hint="Et sted" ferdig={(t) => l.gjor(`${t} er på lista`, (v) => ({ ...v, onsker: [...v.onsker, { id: nyId(), tekst: t, stemmer: [profil] }] }))} />
              {ledige.length ? <Kort><Rad><Ikon navn="calendar" str={22} /><Tx str={18} style={{ flex: 1 }}>{`Uker uten vakt: ${ledige.map(uke).join(', ')}`}</Tx></Rad></Kort> : null}
            </Kolonne>
          </Kolonner>
        ) : f === 'midt' && !tom ? (
          <Delt venstre={<><Tx str={her ? 40 : 76} vekt="800">{hode}</Tx><Tx str={20}>{under}</Tx>{varmt ? <Tx str={18} svak>{varmt}</Tx> : null}</>} hoyre={<><Rad><Ring andel={pakket / Math.max(1, l.v.pakk.length)} str={40} tykk={6} farge="#FFE08A" /><Tx str={18} vekt="700">{`Pakket ${pakket} av ${l.v.pakk.length}`}</Tx></Rad><Rader p={p} rader={uferdige.vis.map((x) => ({ id: x.id, rad: <GlidUt ut={uferdige.holdt(x.id)}>{kryss('pakk')(x)}</GlidUt> }))} /></>} />
        ) : (
          <><Tx str={tom ? 26 : her ? 32 : 58} vekt="800">{hode}</Tx>{tom ? start : <Tx str={18}>{under}</Tx>}{varmt ? <Tx str={17} svak>{varmt}</Tx> : null}
            {tom ? <View style={{ flex: 1 }} /> : <><Rad stil={{ marginTop: 4 }}><Ring andel={pakket / Math.max(1, l.v.pakk.length)} str={36} tykk={6} farge="#FFE08A" /><Tx str={17} vekt="700">{`Pakket ${pakket} av ${l.v.pakk.length}`}</Tx></Rad><Rader p={p} rader={uferdige.vis.map((x) => ({ id: x.id, rad: <GlidUt ut={uferdige.holdt(x.id)}>{kryss('pakk')(x)}</GlidUt> }))} /></>}</>
        )}
    </Ramme>
  );
}

export const ferien: FlisType = {
  type: 'ferien', navn: 'Ferien', ikon: 'airplane', farge: '#0F6A80', under: 'Dager igjen, pakkeliste og neste reisemål', kategori: 'Oss', b: 1, h: 1, populær: 82, kilder: ['lager.ferien'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'sjo', mulige: [{ v: 'sjo', navn: 'Sjø' }, { v: 'vinter', navn: 'Fjell og snø' }, { v: 'by', navn: 'By' }] }], Flis,
};
