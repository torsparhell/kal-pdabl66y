import { Image } from 'expo-image';
import { View } from 'react-native';
import Svg, { Circle, Ellipse, Path } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { Boks, dagerFra, Delt, form, Hopp, Ikon, isoDag, klokka, Kn, Knapper, Kolonne, Kolonner, Kort, naar, nyId, pluss, Rad, Rader, Ramme, Stor, stokk, tall, Tx, useGjor, useK, useLager, useSkjerm, uten, valgt } from './nye-felles';
import { type Bilde, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';

// Monster: hvem ga mat og når, så ingen mater to ganger. Føres rett på flisa og er lik på alle skjermene.
type Slag = 'mat' | 'vann' | 'sand' | 'tablett' | 'kos';
type Hendelse = { id: string; slag: Slag; tid: number; av: string };
const SLAG: Record<Slag, { navn: string; gjort: string; ikon: string }> = {
  mat: { navn: 'Mat', gjort: 'Fikk mat', ikon: 'fork.knife' }, vann: { navn: 'Vann', gjort: 'Fikk vann', ikon: 'drop.fill' }, sand: { navn: 'Sand', gjort: 'Byttet sand', ikon: 'tray.fill' },
  tablett: { navn: 'Tablett', gjort: 'Fikk tablett', ikon: 'pills.fill' }, kos: { navn: 'Kos', gjort: 'Fikk kos', ikon: 'heart.fill' },
};

function Katt({ str, mett }: { str: number; mett: boolean }) {
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100">
      <Path d="M20 46 L22 14 L42 28 Q50 26 58 28 L78 14 L80 46 Q86 62 76 76 Q64 90 50 90 Q36 90 24 76 Q14 62 20 46Z" fill="#2B2B33" />
      <Path d="M26 34 L27 22 L36 29Z M74 34 L73 22 L64 29Z" fill="#FF9EBB" />
      {mett ? <><Path d="M30 54 Q37 47 44 54 M56 54 Q63 47 70 54" stroke="#C5F277" strokeWidth={4} fill="none" strokeLinecap="round" /></>
        : <><Ellipse cx={37} cy={53} rx={8} ry={9} fill="#C5F277" /><Ellipse cx={63} cy={53} rx={8} ry={9} fill="#C5F277" /><Ellipse cx={37} cy={53} rx={2.6} ry={7} fill="#1C1C1E" /><Ellipse cx={63} cy={53} rx={2.6} ry={7} fill="#1C1C1E" /></>}
      <Path d="M46 65 L54 65 L50 70Z" fill="#FF9EBB" />
      <Path d="M50 70 Q46 77 40 74 M50 70 Q54 77 60 74 M26 66 L10 62 M26 71 L11 74 M74 66 L90 62 M74 71 L89 74" stroke="#F3F3F5" strokeWidth={2} fill="none" strokeLinecap="round" />
      <Circle cx={50} cy={91} r={4} fill="#FFD166" />
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), { profil } = useSkjerm(), bilder = (useKilde('bilder.monster').data ?? []) as Bilde[];
  const l = useLager<{ hendelser: Hendelse[] }>('monster', { hendelser: [] }, g), idag = isoDag(na);
  const siste = (slag: Slag) => l.v.hendelser.filter((x) => x.slag === slag).sort((a, b) => b.tid - a.tid)[0];
  const mat = siste('mat'), matIdag = l.v.hendelser.filter((x) => x.slag === 'mat' && isoDag(x.tid) === idag).sort((a, b) => a.tid - b.tid), maal = tall(p, 'maaltider', 2);
  const mett = !!mat && na - mat.tid < 5 * 3600000;
  // Eldre enn 60 dager trengs ikke
  const gi = (slag: Slag) => l.gjor(SLAG[slag].gjort, (x) => ({ hendelser: [...x.hendelser.filter((h) => na - h.tid < 60 * 86400000), { id: nyId(), slag, tid: Date.now(), av: profil }] }));
  const naarTid = (t: number) => (isoDag(t) === idag ? klokka(t) : `${naar(isoDag(t), na)} ${klokka(t)}`);
  const knapp = (s: Slag, sterk = false) => <Kn gjort key={s} sterk={sterk} ikon={SLAG[s].ikon} tekst={SLAG[s].gjort} trykk={() => gi(s)} />;
  const bilde = bilder.length && valgt(p, 'utseende', 'tegning') === 'bilde' ? stokk(bilder, idag)[0] : null;
  const kattb = (str: number) => <Hopp ved={mat?.id}>{bilde ? <Image source={bilde.adresse} style={{ width: str, height: str, borderRadius: str * 0.28 }} contentFit="cover" transition={300} accessibilityLabel="Bilde av Monster" /> : <Katt str={str} mett={mett} />}</Hopp>;
  const hode = mat ? `Mat ${naarTid(mat.tid)}` : 'Ikke ført ennå', av = mat ? `av ${mat.av}` : 'Trykk når Monster har fått mat';
  const skaaler = <Rad stil={{ gap: 6 }}>{Array.from({ length: Math.max(maal, matIdag.length) }, (_, i) => <Boks key={i} str={30} rund farge={i < matIdag.length ? '#C5F277' : 'rgba(255,255,255,.18)'}><Ikon navn="fork.knife" str={16} farge={i < matIdag.length ? '#1C1C1E' : 'rgba(255,255,255,.6)'} /></Boks>)}<Tx str={16} svak>{`${matIdag.length} av ${maal} i dag`}</Tx></Rad>;
  const bursdag = valgt(p, 'bursdag', ''), nesteBursdag = bursdag ? [0, 1].map((a) => `${new Date(na).getFullYear() + a}${bursdag.slice(4)}`).find((x) => x >= idag) : undefined, aar = nesteBursdag ? Number(nesteBursdag.slice(0, 4)) - Number(bursdag.slice(0, 4)) : 0;
  const kk = useK(), vet = valgt(p, 'veterinar', '');
  const rader = l.v.hendelser.filter((x) => isoDag(x.tid) >= pluss(idag, p.stor ? -2 : 0)).sort((a, b) => b.tid - a.tid);
  const logg = (x: Hendelse) => <Rad stil={{ minHeight: p.stor ? 48 : 34, gap: 10 }}><Ikon navn={SLAG[x.slag].ikon} str={20} /><View style={{ flex: 1 }}><Tx str={18} vekt="700">{SLAG[x.slag].gjort}</Tx>{p.stor ? <Tx str={16} svak>{`${Stor(naarTid(x.tid))}, ${x.av}`}</Tx> : null}</View>{p.stor ? null : <Tx str={17}>{`${x.av} ${naarTid(x.tid)}`}</Tx>}{p.stor ? <Kn ikon="xmark" navn={`Ta bort ${SLAG[x.slag].gjort} ${klokka(x.tid)}`} trykk={() => l.gjor('Tatt bort', (v) => ({ hendelser: uten(v.hendelser, x.id) }))} /> : null}</Rad>;
  return (
    <Ramme p={p} farge="#5A3E8E" til="#7F5BB5" ikon="pawprint.fill" tittel="Monster" g={g}>
      {f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 12 }}>{kattb(p.visTittel ? 92 : 110)}<View style={{ flex: 1, gap: 4 }}><Tx str={21} vekt="800">{hode}</Tx><Tx str={15}>{av}</Tx>{knapp('mat', true)}</View></Rad>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 18 }}>{kattb(104)}<View style={{ flex: 1, gap: 6 }}><Tx str={26} vekt="800">{hode}</Tx><Tx str={16}>{av}</Tx>{skaaler}</View><View style={{ gap: 6 }}>{knapp('mat', true)}{knapp('sand')}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne>
            <View style={{ alignItems: 'center' }}>{kattb(300)}</View>
            <Tx str={36} vekt="800" midt>{hode}</Tx><Tx str={19} midt>{av}</Tx>
            <View style={{ alignItems: 'center' }}>{skaaler}</View>
          </Kolonne>
          <Kolonne tittel="Siste dager">{rader.length ? rader.map((x) => <View key={x.id}>{logg(x)}</View>) : <Tx str={18} svak>Trykk på knappene, så står det her hvem som gjorde det.</Tx>}</Kolonne>
          <Kolonne tittel="Før det med ett trykk">
            {(Object.keys(SLAG) as Slag[]).map((s) => { const x = siste(s); return <Rad key={s}><View style={{ flex: 1 }}>{knapp(s, s === 'mat')}</View><Tx str={16} svak style={{ width: 92 * kk }}>{x ? Stor(naar(isoDag(x.tid), na)) : 'Ikke ført'}</Tx></Rad>; })}
            {nesteBursdag ? <Kort><Rad><Ikon navn="birthday.cake.fill" str={24} /><Tx str={18} style={{ flex: 1 }}>{dagerFra(na, nesteBursdag) === 0 ? `Monster er ${aar} år i dag!` : `Fyller ${aar} om ${dagerFra(na, nesteBursdag)} dager`}</Tx></Rad></Kort> : null}
            {vet && vet >= idag ? <Kort><Rad><Ikon navn="cross.case.fill" str={24} /><Tx str={18} style={{ flex: 1 }}>{`Veterinær ${naar(vet, na)}`}</Tx></Rad></Kort> : null}
            {bilder.length > 1 ? <Rad>{stokk(bilder, idag).slice(0, 3).map((x) => <Image key={x.id} source={x.adresse} style={{ flex: 1, aspectRatio: 1, borderRadius: 16 }} contentFit="cover" />)}</Rad> : null}
          </Kolonne>
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt venstre={<View style={{ alignItems: 'center' }}>{kattb(250)}</View>} hoyre={<><Tx str={36} vekt="800">{hode}</Tx><Tx str={18}>{av}</Tx>{skaaler}<Rader p={p} rader={rader.map((x) => ({ id: x.id, rad: logg(x) }))} /><Knapper>{knapp('mat', true)}{knapp('sand')}</Knapper></>} />
      ) : (
        <>
          <View style={{ alignItems: 'center' }}>{kattb(p.h > 2 ? 210 : 116)}</View>
          <Tx str={26} vekt="800" midt>{hode}</Tx><Tx str={16} midt>{av}</Tx>
          <View style={{ alignItems: 'center' }}>{skaaler}</View>
          {p.h > 2 ? <Rader p={p} rader={rader.map((x) => ({ id: x.id, rad: logg(x) }))} /> : <View style={{ flex: 1 }} />}
          <View style={{ alignItems: 'center' }}><Knapper>{knapp('mat', true)}{knapp('sand')}</Knapper></View>
        </>
      )}
    </Ramme>
  );
}

export const monster: FlisType = {
  type: 'monster', navn: 'Monster', ikon: 'pawprint.fill', farge: '#5A3E8E', under: 'Hvem ga mat, og når', kategori: 'Hjemme', b: 1, h: 1, populær: 90, kilder: ['lager.monster'],
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tegning', mulige: [{ v: 'tegning', navn: 'Tegnet katt' }, { v: 'bilde', navn: 'Bilder fra albumet' }] },
    { id: 'maaltider', navn: 'Måltider om dagen', slag: 'tall', min: 1, maks: 6, standard: 2 },
    { id: 'bursdag', navn: 'Bursdag', slag: 'dato' }, { id: 'veterinar', navn: 'Neste veterinær', slag: 'dato' },
  ],
  Flis,
};
