import { View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { useNa } from '../nyeFliser';
import { type Vaersted, useKilde } from './data';
import { bytt, dagerFra, Delt, Felt, form, Hopp, Ikon, isoDag, Kn, Kolonne, Kolonner, Kort, Kryss, naar, nyId, Plakat, Rad, Rader, Ramme, Ring, Stolpe, Stor, Tx, useAapent, useGjor, useLager, uten, utseende, valgt } from './nye-felles';
import { Filbilde, Kan } from './kan';
import type { FlisProps, FlisType } from './typer';

// Plattingen: legges planke for planke etter hvert som stegene blir gjort. Sparingen vises i prosent, og bare når det er åpent.
type Punkt = { id: string; tekst: string; ferdig: boolean };
type Lager = { steg: Punkt[]; varer: Punkt[]; bilder: { id: string; adresse: string; dato: string }[] };
const START: Punkt[] = ['Måle opp og tegne', 'Bestemme høyde og trapp', 'Sjekke om den må søkes om', 'Hente inn tilbud', 'Bestille materialer', 'Grave og sette stolper', 'Legge bjelker', 'Legge plankene', 'Bygge trapp', 'Olje eller beise'].map((tekst, i) => ({ id: 's' + i, tekst, ferdig: false }));

function Tegning({ andel, b }: { andel: number; b: number }) {
  const n = 14, lagt = Math.round(n * andel);
  return (
    <Svg width={b} height={b * 0.52} viewBox="0 0 250 130">
      <Rect x={0} y={0} width={250} height={34} rx={6} fill="#EADBC8" /><Rect x={30} y={8} width={34} height={20} fill="#9CC9FF" /><Rect x={150} y={5} width={62} height={29} fill="#9CC9FF" /><Path d="M181 5v29" stroke="#EADBC8" strokeWidth={3} />
      <Path d="M22 36 H228 L246 124 H4Z" fill="rgba(255,255,255,.14)" stroke="rgba(255,255,255,.55)" strokeWidth={1.5} strokeDasharray="5 5" />
      {Array.from({ length: lagt }, (_, i) => { const t = i / n, u = (i + 0.86) / n, x = (q: number) => 22 - 18 * q, y = (q: number) => 36 + 88 * q; return <Path key={i} d={`M${x(t)} ${y(t)} L${250 - x(t)} ${y(t)} L${250 - x(u)} ${y(u)} L${x(u)} ${y(u)}Z`} fill={i % 2 ? '#C98F52' : '#D8A163'} />; })}
      {andel >= 1 ? <><Circle cx={186} cy={76} r={15} fill="#FF8F70" /><Rect x={70} y={66} width={48} height={16} rx={6} fill="#6FBF73" /></> : null}
    </Svg>
  );
}

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), l = useLager<Lager>('platting', { steg: START, varer: [], bilder: [] }, g), aapent = useAapent(p, 'litt');
  const vaer = useKilde('vaer').data as Vaersted[] | undefined, penger = useKilde('penger').data;
  const { steg, varer, bilder } = l.v, gjort = steg.filter((x) => x.ferdig).length, andel = steg.length ? gjort / steg.length : 0, neste = steg.find((x) => !x.ferdig);
  // Uten valg: sparemålet som heter noe med platting
  const id = valgt(p, 'sparemal', ''), mal = aapent ? penger?.find((x) => !!x.mal && (id ? x.id === id : /platting|terrasse/i.test(x.navn))) : undefined, spart = mal ? mal.naa / mal.mal! : null;
  const dager = vaer?.[0]?.dager.filter((d) => d.dato >= isoDag(na)) ?? [], torre = dager.filter((d) => d.nedbor < 0.5 && d.maks >= 5);
  const kryss = (liste: 'steg' | 'varer', x: Punkt) => l.gjor(x.ferdig ? `${x.tekst} er åpnet igjen` : `${x.tekst} er gjort`, (v) => ({ ...v, [liste]: bytt(v[liste], x.id, (y) => ({ ...y, ferdig: !y.ferdig })) }));
  const rad = (liste: 'steg' | 'varer') => (x: Punkt) => <Kryss key={x.id} tekst={x.tekst} paa={x.ferdig} trykk={() => kryss(liste, x)} str={p.stor ? 19 : 17} hoyre={p.stor ? <Kn ikon="xmark" navn={`Ta bort ${x.tekst}`} trykk={() => l.gjor(`${x.tekst} er tatt bort`, (v) => ({ ...v, [liste]: uten(v[liste], x.id) }))} /> : undefined} />;
  const legg = (liste: 'steg' | 'varer', hint: string) => <Felt hint={hint} ferdig={(t) => l.gjor(`${t} er lagt til`, (v) => ({ ...v, [liste]: [...v[liste], { id: nyId(), tekst: t, ferdig: false }] }))} />;
  const prosent = `${Math.round(andel * 100)} %`, status = neste ? `Neste: ${neste.tekst}` : 'Ferdig. Ut i sola!';
  const sommer = valgt(p, 'ferdig', ''), igjen = sommer ? dagerFra(na, sommer) : 0;
  const tegn = (b: number) => <Hopp ved={gjort}><Tegning andel={andel} b={b} /></Hopp>;
  return (
    <Ramme p={p} farge="#3F5F2A" til="#6B7F36" ikon="hammer.fill" tittel="Plattingen" g={g}>
      {valgt(p, 'utseende', 'tegning') === 'plakat' && !p.stor ? (
        <Plakat p={p} bilde={(b) => <Ring andel={andel} str={b} tykk={b * 0.1} farge="#D8A163"><Ikon navn="hammer.fill" str={b * 0.38} /></Ring>} over="Neste steg" stort={neste?.tekst ?? 'Ferdig!'} under={`${gjort} av ${steg.length} er gjort`} knapp={neste ? <Kn gjort sterk ikon="checkmark" tekst="Gjort" navn={`${neste.tekst} er gjort`} trykk={() => kryss('steg', neste)} /> : undefined} />
      ) : f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 12 }}>{tegn(150)}<View style={{ flex: 1 }}><Tx str={32} vekt="800">{prosent}</Tx><Tx str={16}>{status}</Tx></View></Rad>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 20 }}>{tegn(200)}<View style={{ flex: 0.8 }}><Tx str={36} vekt="800">{prosent}</Tx>{spart != null ? <Tx str={16} svak>{`${Math.round(spart * 100)} % spart`}</Tx> : null}</View><View style={{ flex: 1.6 }}>{steg.filter((x) => !x.ferdig).slice(0, 2).map(rad('steg'))}</View></Rad>
      ) : f === 'stor' ? (
        <Kolonner>
          <Kolonne del={1.2}>
            <View style={{ alignItems: 'center' }}>{tegn(346)}</View>
            <Rad stil={{ gap: 16 }}><Tx str={54} vekt="800">{prosent}</Tx><Tx str={21} style={{ flex: 1 }}>{status}</Tx></Rad>
            {spart != null ? <Kort><Tx str={17}>{`${Math.round(spart * 100)} % er spart`}</Tx><Stolpe andel={spart} farge="#FFD166" /></Kort> : null}
            {igjen > 0 ? <Tx str={18} svak>{`${igjen} dager til ${naar(sommer, na)}`}</Tx> : null}
            {dager.length ? <><Tx str={16} svak>Tørt og varmt nok til å jobbe ute</Tx><Rad stil={{ gap: 6 }}>{dager.slice(0, 7).map((d) => { const ok = torre.includes(d); return <View key={d.dato} style={{ flex: 1, alignItems: 'center', gap: 4, paddingVertical: 8, borderRadius: 14, backgroundColor: ok ? '#C5F277' : 'rgba(0,0,0,.18)' }}><Tx str={14} vekt="700" style={{ color: ok ? '#1C1C1E' : '#fff' }}>{['Søn', 'Man', 'Tir', 'Ons', 'Tor', 'Fre', 'Lør'][new Date(`${d.dato}T12:00`).getDay()]}</Tx><Ikon navn={ok ? 'hammer.fill' : d.maks < 5 ? 'snowflake' : 'cloud.rain.fill'} str={20} farge={ok ? '#1C1C1E' : '#fff'} /></View>; })}</Rad></> : null}
          </Kolonne>
          <Kolonne tittel={`Steg, ${gjort} av ${steg.length}`}>{steg.map(rad('steg'))}{legg('steg', 'Nytt steg')}</Kolonne>
          <Kolonne tittel="Materialer">
            {varer.map(rad('varer'))}{legg('varer', 'Noe som må kjøpes')}
            {varer.some((x) => !x.ferdig) ? <Kn ikon="cart.fill" tekst="Legg på handlelista" trykk={() => { g.kjor('Materialene er på handlelista', 'handleliste.leggTil', { tekster: varer.filter((x) => !x.ferdig).map((x) => x.tekst) }); }} /> : null}
            <Kan navn="kamera.ta"><Kn ikon="camera.fill" tekst="Nytt bilde" trykk={async () => { const k = await g.kjor('', 'kamera.ta', {}), adresse = (k as { adresse?: string }).adresse; if (k.ok && !k.avbrutt && k.id) l.gjor('Bildet er lagt til', (x) => ({ ...x, bilder: [{ id: k.id!, adresse: adresse ?? k.id!, dato: isoDag(Date.now()) }, ...x.bilder] })); }} /></Kan>
            {bilder.map((x) => <View key={x.id} style={{ gap: 4 }}><Filbilde id={x.id} adresse={x.adresse} style={{ width: '100%', aspectRatio: 1.5, borderRadius: 16 }} /><Tx str={15} svak>{Stor(naar(x.dato, na))}</Tx></View>)}
          </Kolonne>
        </Kolonner>
      ) : f === 'midt' ? (
        <Delt venstre={<><View style={{ alignItems: 'center' }}>{tegn(310)}</View><Rad stil={{ gap: 14 }}><Tx str={42} vekt="800">{prosent}</Tx><View style={{ flex: 1 }}>{spart != null ? <Tx str={16}>{`${Math.round(spart * 100)} % spart`}</Tx> : null}{torre.length ? <Tx str={16} svak>{`Tørt nok ute ${naar(torre[0].dato, na)}`}</Tx> : null}</View></Rad></>} hoyre={<Rader p={p} rader={steg.filter((x) => !x.ferdig).map((x) => ({ id: x.id, rad: rad('steg')(x) }))} />} />
      ) : (
        <><View style={{ alignItems: 'center' }}>{tegn(Math.min(p.bredde - 40, p.h > 2 ? 420 : 250))}</View><Rad stil={{ gap: 12 }}><Tx str={34} vekt="800">{prosent}</Tx><Tx str={16} style={{ flex: 1 }}>{torre.length ? `Tørt nok til å jobbe ute ${naar(torre[0].dato, na)}` : status}</Tx></Rad><Rader p={p} rader={steg.filter((x) => !x.ferdig).map((x) => ({ id: x.id, rad: rad('steg')(x) }))} /></>
      )}
    </Ramme>
  );
}

export const platting: FlisType = {
  type: 'platting', navn: 'Plattingen', ikon: 'hammer.fill', farge: '#3F5F2A', under: 'Legges planke for planke når stegene er gjort', kategori: 'Prosjekter', b: 1, h: 2, populær: 76, kilder: ['lager.platting'],
  valg: [utseende(['tegning', 'Tegning'], ['plakat', 'Neste steg, stort']), { id: 'ferdig', navn: 'Ferdig til', slag: 'dato' }, { id: 'sparemal', navn: 'Sparemål', slag: 'fra', kilde: 'penger' }], Flis,
};
