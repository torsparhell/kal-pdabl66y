import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { useKilde } from './data';
import { dagerFra, dato, form, Ikon, isoDag, klokka, Kn, Knapper, KobleTil, Kolonne, Kolonner, Kort, lengde, naar, pluss, Rad, Rader, Ramme, statusTekst, Stor, tall, Tx, ukedag, useGjor, useK, useLager, valgt } from './nye-felles';
import { dogn, Dognring, fase, nesteVakt, REISE, SOVN, VAKTFARGE, VAKTNAVN } from './nye-vakt';
import { useReise } from './sporing';
import type { FlisProps, FlisType } from './typer';

// Vaktdøgnet: neste vakt regnet baklengs fra oppmøte. Når han må legge seg, opp og gå, og hvilen mellom vaktene.
const MIN = 60000, TIME = 60 * MIN;

function Flis(p: FlisProps) {
  const na = useNa(60000), g = useGjor(), f = form(p), k = useKilde('vakter'), hus = useKilde('hus'), styrBil = useKilde('bil.styring').data?.tilstand === 'godkjent';
  const l = useLager<{ flytt: Record<string, number> }>('vaktdogn', { flytt: {} }, g), sover = useLager<{ til?: number; fra?: number; hvem?: string }>('sover', {}, g);
  const vakter = [...(k.data ?? [])].sort((a, b) => a.start - b.start), v = nesteVakt(vakter, na);
  const o = { sovn: tall(p, 'sovn', 8), klar: tall(p, 'klar', 45), reise: useReise(p).min };
  const kk = useK(), farge = '#2C2470', til = '#4A3AA3';
  if (!v) {
    return (
      <Ramme p={p} farge={farge} til={til} ikon="moon.stars.fill" tittel="Vaktdøgnet">
        <KobleTil p={p} ikon={k.status === 'klar' ? 'sun.max.fill' : 'moon.zzz.fill'} hva={k.status === 'klar' ? 'Ingen vakter framover' : 'Når du må legge deg, opp og gå'} hvordan={k.status === 'klar' ? 'Nye vakter kommer hit fra Jobb.' : statusTekst(k, 'Vaktene hentes fra Jobb.')} />
      </Ramme>
    );
  }
  const flytt = l.v.flytt[v.id] ?? 0, d = dogn(v, { ...o, flytt }), iso = isoDag(v.start), n = fase(d, na);
  // Er det lenge til, er vakta viktigere enn leggetida
  const lenge = n.til - na > 8 * TIME && na < d.start;
  const hode = lenge ? `${Stor(naar(iso, na))} ${klokka(v.start)}` : lengde(n.til - na), over = lenge ? 'Neste vakt' : n.hva;
  const under = lenge ? `Legg deg ${dagerFra(na, isoDag(d.legg)) === 0 ? '' : `${naar(isoDag(d.legg), na)} `}${klokka(d.legg)}` : na < d.start ? `Vakta begynner ${klokka(v.start)}` : `Hjemme ca. ${klokka(d.hjemme)}`;
  const etter = vakter.find((x) => x.start >= v.slutt), hvile = etter ? etter.start - v.slutt : 0;
  const tider: [string, number, string, string][] = [['Legg deg', d.legg, 'moon.zzz.fill', SOVN], ['Opp', d.opp, 'alarm.fill', '#fff'], ['Gå hjemmefra', d.gaa, 'figure.walk', REISE], [VAKTNAVN[v.slag], v.start, 'tram.fill', VAKTFARGE[v.slag]], ['Ferdig', v.slutt, 'flag.checkered', VAKTFARGE[v.slag]], ['Hjemme', d.hjemme, 'house.fill', REISE], ...(d.hvilTil ? [['Sov til', d.hvilTil, 'moon.zzz.fill', SOVN] as [string, number, string, string]] : [])];
  const tidrad = ([navn, tid, ikon, fg]: (typeof tider)[number]) => (
    <Rad stil={{ minHeight: (p.stor ? 46 : 28) * kk, gap: 10, opacity: tid < na ? 0.65 : 1 }}>
      <Ikon navn={ikon} str={p.stor ? 24 : 18} farge={fg} />
      <Tx str={p.stor ? 22 : 17} style={{ flex: 1 }}>{navn}</Tx>
      {p.stor && navn === 'Opp' ? <><Kn tekst="−15" navn="Opp 15 minutter før" trykk={() => l.gjor('Opp 15 minutter før', (x) => ({ ...x, flytt: { ...x.flytt, [v.id]: flytt - 15 } }))} /><Kn tekst="+15" navn="Opp 15 minutter seinere" trykk={() => l.gjor('Opp 15 minutter seinere', (x) => ({ ...x, flytt: { ...x.flytt, [v.id]: flytt + 15 } }))} /></> : null}
      <Tx str={p.stor ? 24 : 18} vekt="800">{klokka(tid)}</Tx>
    </Rad>
  );
  const uke = Array.from({ length: 7 }, (_, i) => pluss(isoDag(na), i)).map((dag) => ({ dag, v: vakter.filter((x) => isoDag(x.start) === dag) }));
  const siste = vakter.length ? isoDag(vakter[vakter.length - 1].start) : '';
  const dager = (stor: boolean) => uke.map(({ dag, v: vs }) => ({ id: dag, rad: (
    <Rad stil={{ minHeight: (stor ? 48 : 30) * kk, gap: 10 }}>
      <Tx str={stor ? 19 : 16} vekt="700" style={{ width: (stor ? 104 : 86) * kk }}>{Stor(dagerFra(na, dag) === 0 ? 'i dag' : ukedag(dag))}</Tx>
      {vs.length ? vs.map((x) => <View key={x.id} style={{ flex: 1, backgroundColor: VAKTFARGE[x.slag], borderRadius: 12, paddingHorizontal: 10, paddingVertical: stor ? 8 : 3 }}><Tx str={stor ? 18 : 16} vekt="800" style={{ color: '#1C1C1E' }}>{`${klokka(x.start)}–${klokka(x.slutt)}`}</Tx></View>)
        : <Tx str={stor ? 18 : 16} svak style={{ flex: 1 }}>{dag > siste ? 'Ikke hentet ennå' : 'Fri'}</Tx>}
    </Rad>
  ) }));
  const varm = hus.data?.find((x) => x.slag === 'bil' && x.kan.includes('varme') && x.attr.varm !== true);
  const ring = (str: number) => (
    <Dognring d={d} na={na} str={str} tykk={str > 300 ? 30 : str > 150 ? 18 : 11}>
      {str > 150 ? <View style={{ alignItems: 'center', maxWidth: str * 0.66 }}><Tx str={str > 300 ? 22 : 16} vekt="700" svak midt>{over}</Tx><Tx str={str > 300 ? 44 : str < 200 ? 22 : 27} vekt="800" midt>{hode}</Tx></View> : <Ikon navn={n.ikon} str={str * 0.3} />}
    </Dognring>
  );
  return (
    <Ramme p={p} farge={farge} til={til} ikon="moon.stars.fill" tittel="Vaktdøgnet" g={g}>
      {f === 'liten' ? (
        <Rad stil={{ flex: 1, gap: 12 }}>
          {valgt(p, 'utseende', 'ring') === 'ring' ? ring(p.visTittel ? 96 : 116) : null}
          <View style={{ flex: 1 }}><Tx str={16} vekt="700" svak>{over}</Tx><Tx str={lenge ? 24 : 30} vekt="800">{hode}</Tx><Tx str={16}>{under}</Tx></View>
        </Rad>
      ) : f === 'bred' ? (
        <Rad stil={{ flex: 1, gap: 16 }}>
          {ring(p.visTittel ? 96 : 116)}
          <View style={{ flex: 1 }}><Tx str={16} vekt="700" svak>{over}</Tx><Tx str={30} vekt="800">{hode}</Tx><Tx str={16}>{under}</Tx></View>
          <View style={{ flex: 1 }}>{tider.slice(1, 5).map((x) => <View key={x[0]}>{tidrad(x)}</View>)}</View>
        </Rad>
      ) : f === 'hoy' ? (
        valgt(p, 'utseende', 'ring') === 'uke' ? <><Tx str={24} vekt="800">{`${over}: ${hode}`}</Tx><Rader p={p} rader={dager(false)} /></> : (
          <><View style={{ alignItems: 'center' }}>{ring(p.h > 2 ? 230 : 172)}</View><Rader p={p} luft={0} rader={tider.filter((x) => x[1] > na || p.h > 2).map((x) => ({ id: x[0], rad: tidrad(x) }))} /></>
        )
      ) : f === 'midt' ? (
        <Rad stil={{ flex: 1, gap: 20 }}>{ring(Math.min(p.hoyde - 70, p.bredde * 0.42))}<View style={{ flex: 1, alignSelf: 'stretch', justifyContent: 'center' }}>{tider.map((x) => <View key={x[0]}>{tidrad(x)}</View>)}</View></Rad>
      ) : (
        <Kolonner>
          <Kolonne del={1.3}>
            <View style={{ alignItems: 'center' }}>{ring(372)}</View>
            <Tx str={20} midt>{`${VAKTNAVN[v.slag]} ${naar(iso, na)}, ${klokka(v.start)}–${klokka(v.slutt)}`}</Tx>
            <Knapper>
              <Kn sterk ikon="moon.fill" tekst="Sover nå" trykk={() => sover.gjor('Stille til du skal opp', () => ({ fra: Date.now(), til: d.opp > na ? d.opp : na + o.sovn * TIME, hvem: 'Tor' }))} />
              {varm && styrBil && d.gaa > na && d.gaa - na < TIME ? <Kn ikon="thermometer.sun.fill" tekst="Varm bilen" trykk={() => { g.kjor('Bilen varmes opp', 'bil.varme', { id: varm.id, paa: true }); }} /> : null}
            </Knapper>
          </Kolonne>
          <Kolonne tittel="Fram til du er hjemme igjen">
            {tider.map((x) => <View key={x[0]}>{tidrad(x)}</View>)}
            {etter ? <Kort><Tx str={18}>{`${lengde(hvile)} hvile til neste vakt, ${naar(isoDag(etter.start), na)} ${klokka(etter.start)}.`}</Tx></Kort> : null}
          </Kolonne>
          <Kolonne tittel={`Uka fra ${dato(isoDag(na))}`}>{dager(true).map((x) => <View key={x.id}>{x.rad}</View>)}</Kolonne>
        </Kolonner>
      )}
    </Ramme>
  );
}

export const vaktdogn: FlisType = {
  type: 'vaktdogn', navn: 'Vaktdøgnet', ikon: 'moon.stars.fill', farge: '#2C2470', under: 'Neste vakt, og når du må legge deg, opp og gå', kategori: 'Jobb og reise', b: 1, h: 2, populær: 95, kunTor: true, kilder: ['vakter'],
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'ring', mulige: [{ v: 'ring', navn: 'Døgnring' }, { v: 'tall', navn: 'Bare tall' }, { v: 'uke', navn: 'Uka' }] },
    { id: 'sovn', navn: 'Søvn', slag: 'tall', min: 4, maks: 10, steg: 0.5, enhet: 'timer', standard: 8 },
    { id: 'klar', navn: 'Fra vekking til du går', slag: 'tall', min: 10, maks: 120, steg: 5, enhet: 'min', standard: 45 },
    { id: 'reise', navn: 'Reisetid (0 regner den ut)', slag: 'tall', min: 0, maks: 180, steg: 5, enhet: 'min', standard: 0 },
  ],
  Flis,
};
