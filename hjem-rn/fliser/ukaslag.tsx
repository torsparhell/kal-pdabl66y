import { GlidUt, useStaa, UT_TID } from '../kryss';
import { useState } from 'react';
import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { type Gjoremal, useKilde } from './data';
import { bryter, Delt, Fast, Felt, form, Hopp, Ikon, isoDag, Kn, KobleTil, Kolonne, Kolonner, Kort, Kryss, mandag, naar, nyId, Plakat, Rad, Rader, Ramme, Ring, statusTekst, stokk, Stor, tall, Tx, uke, useGjor, useLager, useSkjerm, uten, utseende, valgt } from './nye-felles';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import type { FlisProps, FlisType } from './typer';

// Husarbeid sammen: poengene deres mot et felles mål. Laget vinner. Bidragene kan vises, men aldri som en taper.
const FARGER: Record<string, string> = { Tor: '#7FE0B0', Elisabeth: '#FF9FCB' };

/** En krukke med én kule for hver tidel av målet */
function Krukke({ andel, str }: { andel: number; str: number }) {
  const n = Math.min(10, Math.floor(andel * 10 + 0.001)), kule = ['#FFD166', '#7FE0B0', '#FF9FCB', '#9CC9FF'];
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100">
      <Rect x={30} y={6} width={40} height={11} rx={4} fill="#FFE0B0" /><Path d="M32 19 H68 Q82 25 82 40 V80 Q82 94 68 94 H32 Q18 94 18 80 V40 Q18 25 32 19Z" fill="rgba(255,255,255,.16)" stroke="#fff" strokeOpacity={0.7} strokeWidth={2.5} />
      {Array.from({ length: n }, (_, i) => { const rad = Math.floor(i / 3); return <Circle key={i} cx={32 + (i % 3) * 18 + (rad % 2 ? 4 : -1)} cy={83 - rad * 17} r={8.6} fill={kule[i % 4]} />; })}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('gjoremal'), { profil } = useSkjerm(), [runde, settRunde] = useState(0);
  const l = useLager<{ premier: { id: string; tekst: string }[]; trukket?: { uke: string; tekst: string } }>('ukaslag', { premier: [] }, g);
  const forste = mandag(isoDag(na)), alle = (k.data ?? []).filter((x) => x.husarbeid), gjort = alle.filter((x) => x.gjort && isoDag(x.gjort) >= forste).sort((a, b) => b.gjort! - a.gjort!);
  const poeng = (x: Gjoremal) => x.poeng ?? 1, sum = gjort.reduce((s, x) => s + poeng(x), 0), maal = tall(p, 'maal', 100), naadd = sum >= maal;
  const av = (hvem: string) => gjort.filter((x) => x.av === hvem).reduce((s, x) => s + poeng(x), 0), tor = av('Tor'), eli = av('Elisabeth');
  const bunke = stokk(alle.filter((x) => !x.gjort), isoDag(na)), tre = bunke.length ? Array.from({ length: Math.min(3, bunke.length) }, (_, i) => bunke[(runde * 3 + i) % bunke.length]) : [];
  const valg = useStaa(alle, (x) => !!x.gjort, () => tre, UT_TID);
  const ta = (x: Gjoremal) => g.kjor(`${x.tekst}: ${poeng(x)} poeng til laget`, 'gjoremal.kryss', { id: x.id, av: profil });
  const visHvem = bryter(p, 'hvem', true) && tor + eli > 0;
  const hode = naadd ? 'Målet er nådd!' : sum ? `${maal - sum} poeng til målet` : 'Ny uke, blanke ark', trukket = l.v.trukket?.uke === forste ? l.v.trukket.tekst : null;
  const ring = (str: number) => (
    <Hopp ved={sum}><View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <View style={{ position: 'absolute' }}><Ring andel={sum / maal} str={str} tykk={str * 0.09} farge={visHvem ? FARGER.Elisabeth : '#FFD166'} /></View>
      {visHvem && tor ? <View style={{ position: 'absolute' }}><Ring andel={Math.min(1, sum / maal) * (tor / (tor + eli))} str={str} tykk={str * 0.09} farge={FARGER.Tor} /></View> : null}
      <Fast><Tx str={str * 0.3} vekt="800">{sum}</Tx>{str > 130 ? <Tx str={Math.max(14, str * 0.085)} svak>{`av ${maal} poeng`}</Tx> : null}</Fast>
    </View></Hopp>
  );
  const sammen = visHvem ? <Rad stil={{ gap: 14, flexWrap: 'wrap' }}>{([['Tor', tor], ['Elisabeth', eli]] as const).map(([n, v]) => <Rad key={n} stil={{ gap: 6 }}><View style={{ width: 14, height: 14, borderRadius: 7, backgroundColor: FARGER[n] }} /><Tx str={16} vekt="700">{`${n} ${v}`}</Tx></Rad>)}</Rad> : null;
  const oppgave = (x: Gjoremal) => <GlidUt key={x.id} ut={valg.holdt(x.id)}><Kryss tekst={x.tekst} under={p.stor || p.b > 1 ? [x.rom, x.minutter ? `${x.minutter} min` : ''].filter(Boolean).join(' · ') || undefined : undefined} paa={valg.holdt(x.id)} trykk={() => { ta(x); }} hoyre={<Tx str={17} vekt="800" style={{ color: '#FFE08A' }}>{`+${poeng(x)}`}</Tx>} str={p.stor ? 21 : 17} /></GlidUt>;
  const andre = bunke.length > 3 ? <Kn ikon="arrow.triangle.2.circlepath" tekst="Vis tre andre" trykk={() => settRunde(runde + 1)} /> : null;
  if (!k.data) return <Ramme p={p} farge="#1E5B4F" til="#3B7F54" ikon="hands.clap.fill" tittel="Husarbeid sammen"><KobleTil p={p} ikon="hands.clap.fill" hva="Poengene deres mot et felles mål" hvordan={statusTekst(k, 'Husarbeidet kommer fra Gjøreliste.')} /></Ramme>;
  return (
    <Ramme p={p} farge="#1E5B4F" til="#3B7F54" ikon="hands.clap.fill" tittel="Husarbeid sammen" g={g}>
      {valgt(p, 'utseende', 'ring') === 'krukke' && !p.stor ? (
        <Plakat p={p} bilde={(b) => <Hopp ved={sum}><Krukke andel={sum / maal} str={b} /></Hopp>} over={naadd ? 'Målet er nådd!' : 'Sammen denne uka'} stort={`${sum} poeng`} under={naadd ? undefined : `Målet er ${maal}`} knapp={p.h > 1 && tre[0] ? <Kn ikon="list.bullet" tekst="Velg en oppgave" trykk={p.maksimer} /> : undefined} />
      ) : f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 14 }}>{ring(p.visTittel ? 100 : 118)}<View style={{ flex: 1, gap: 3 }}><Tx str={19} vekt="800">{hode}</Tx>{sammen ?? <Tx str={15} svak>{`Uke ${uke(forste)}`}</Tx>}</View></Rad>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 16 }}>{ring(108)}<View style={{ flex: 0.8, gap: 4 }}><Tx str={21} vekt="800">{hode}</Tx>{sammen}</View><View style={{ flex: 1.2 }}>{valg.vis.slice(0, 2).map(oppgave)}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne><View style={{ alignItems: 'center' }}>{ring(300)}</View><Tx str={30} vekt="800" midt>{hode}</Tx><View style={{ alignItems: 'center' }}>{sammen}</View>
            {naadd ? <Kort>{trukket ? <><Tx str={17} svak>Premien denne uka</Tx><Tx str={26} vekt="800">{trukket}</Tx></> : l.v.premier.length ? <Kn sterk ikon="gift.fill" tekst="Trekk premien" trykk={() => { const x = l.v.premier[Math.floor(Math.random() * l.v.premier.length)]; l.gjor(`Premien er ${x.tekst}`, (v) => ({ ...v, trukket: { uke: forste, tekst: x.tekst } })); }} /> : <Tx str={18}>Skriv noen premier, så kan dere trekke én.</Tx>}</Kort> : null}
          </Kolonne>
          <Kolonne tittel="Tre å velge mellom">{valg.vis.length ? valg.vis.map(oppgave) : <Tx str={19}>Alt er gjort. Godt lagarbeid!</Tx>}{andre}
            <Tx str={18} vekt="700" svak>Premier</Tx>
            {l.v.premier.map((x) => <Rad key={x.id} stil={{ minHeight: 44 }}><Ikon navn="gift.fill" str={20} farge="#FFE08A" /><Tx str={18} style={{ flex: 1 }}>{x.tekst}</Tx><Kn ikon="xmark" navn={`Ta bort ${x.tekst}`} trykk={() => l.gjor(`${x.tekst} er tatt bort`, (v) => ({ ...v, premier: uten(v.premier, x.id) }))} /></Rad>)}
            <Felt hint="Noe dere har lyst på" ferdig={(t) => l.gjor(`${t} er en premie`, (v) => ({ ...v, premier: [...v.premier, { id: nyId(), tekst: t }] }))} />
          </Kolonne>
          <Kolonne tittel="Gjort denne uka">{gjort.length ? gjort.filter((x) => !valg.holdt(x.id)).map((x) => <Rad key={x.id} stil={{ minHeight: 44 }}><Ikon navn="checkmark.circle.fill" str={22} farge={FARGER[x.av ?? ''] ?? '#B9F5C8'} /><View style={{ flex: 1 }}><Tx str={18}>{x.tekst}</Tx><Tx str={15} svak>{[Stor(naar(isoDag(x.gjort!), na)), x.av].filter(Boolean).join(', ')}</Tx></View><Tx str={18} vekt="800" style={{ color: '#FFE08A' }}>{`+${poeng(x)}`}</Tx></Rad>) : <Tx str={18} svak>Det første dere gjør, står her.</Tx>}</Kolonne>
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt venstre={<View style={{ alignItems: 'center', gap: 8 }}>{ring(210)}<Tx str={24} vekt="800" midt>{hode}</Tx>{sammen}</View>} hoyre={<><Rader p={p} rader={tre.map((x) => ({ id: x.id, rad: oppgave(x) }))} />{andre ? <Rad>{andre}</Rad> : null}</>} />
      ) : (
        <><Rad stil={{ gap: 14 }}>{ring(116)}<View style={{ flex: 1, gap: 4 }}><Tx str={19} vekt="800">{hode}</Tx>{sammen}</View></Rad><Rader p={p} rader={tre.map((x) => ({ id: x.id, rad: oppgave(x) }))} />{andre ? <Rad>{andre}</Rad> : null}</>
      )}
    </Ramme>
  );
}

export const ukaslag: FlisType = {
  type: 'ukaslag', navn: 'Husarbeid sammen', ikon: 'hands.clap.fill', farge: '#1E5B4F', under: 'Felles poengmål for uka, og en premie', kategori: 'Oss', b: 1, h: 2, populær: 84, kilder: ['gjoremal'],
  valg: [utseende(['ring', 'Ring'], ['krukke', 'Krukke som fylles']), { id: 'maal', navn: 'Ukas mål', slag: 'tall', min: 10, maks: 1000, steg: 10, enhet: 'poeng', standard: 100 }, { id: 'hvem', navn: 'Vis hva hver av dere har gjort', slag: 'bryter', standard: true }], Flis,
};
