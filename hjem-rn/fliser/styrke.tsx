import { useState } from 'react';
import { type LayoutChangeEvent, Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { endringTekst, kg, Kurve, LOFT, LoftTom, useLoft } from './loft-deler';
import type { LoftOvelse } from './loft-regn';
import { Delt, FLATE, form, isoDag, Kn, Knapper, Kolonne, Kolonner, naar, Plakat, Rad, Ramme, Stor, Tx, useGjor, utseende, valgt } from './nye-felles';
import type { FlisProps, FlisType } from './typer';

// Styrke: framgangen i hver øvelse, med samme tall som «Estimert 1RM» i Løft. Uten valg vises øvelsen han gjør oftest.
const PERIODER: [string, string, number][] = [['1', '1 måned', 31], ['3', '3 måneder', 92], ['12', '1 år', 366]];

/** Kurven i den plassen som er igjen */
function Maalt({ o, dager, na, tyngst, stor }: { o: LoftOvelse; dager: number; na: number; tyngst?: boolean; stor?: boolean }) {
  const [m, sett] = useState({ b: 0, h: 0 }), alle = o.ganger.filter((g) => g.dato > na - dager * 86400000), g = alle.length ? alle : o.ganger.slice(-1);
  return <View style={{ flex: 1, minHeight: 0 }} onLayout={(e: LayoutChangeEvent) => sett({ b: Math.floor(e.nativeEvent.layout.width), h: Math.floor(e.nativeEvent.layout.height) })}><View style={{ position: 'absolute' }}><Kurve ganger={g} verdi={(x) => (tyngst ? x.tyngst : Math.round(x.e1rm))} b={m.b} h={m.h} stor={stor} /></View></View>;
}
export const maksTekst = (o: LoftOvelse) => `${Math.round(o.beste.e1rm)} kg`;

function Flis(p: FlisProps) {
  const na = useNa(600000), g = useGjor(), f = form(p), { l } = useLoft(), [aktiv, velg] = useState<string | null>(null), [periode, settPeriode] = useState(valgt(p, 'periode', '3')), [maal, settMaal] = useState<'maks' | 'tyngst'>('maks');
  const med = l?.ovelser.filter((o) => o.beste.kg > 0) ?? [], fast = valgt(p, 'ovelse', '').toLowerCase(), o = med.find((x) => x.navn === aktiv) ?? med.find((x) => x.navn.toLowerCase() === fast) ?? med[0], dager = PERIODER.find((x) => x[0] === periode)?.[2] ?? 92;
  const aapne = () => { g.kjor('Åpner Løft', 'app.aapne', { app: 'loft' }); };
  if (!o) return <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="chart.line.uptrend.xyaxis" tittel="Styrke" g={g}><LoftTom p={p} ikon="chart.line.uptrend.xyaxis" hva="Se at du blir sterkere" aapne={aapne} /></Ramme>;
  const endring = endringTekst(o.endring), rekord = o.rekord ? `Ny rekord med ${kg(o.rekord.kg)} kg × ${o.rekord.reps}` : '';
  return (
    <Ramme p={p} farge={LOFT.farge} til={LOFT.til} ikon="chart.line.uptrend.xyaxis" tittel={p.stor || !p.visTittel ? 'Styrke' : o.navn} g={g}>
      {valgt(p, 'utseende', 'kurve') === 'plakat' && !p.stor ? <Plakat p={p} bilde={(b) => <View style={{ width: b, height: b * 0.7 }}><Maalt o={o} dager={dager} na={na} /></View>} over={p.visTittel ? 'Beregnet maks' : o.navn} stort={maksTekst(o)} under={endring || undefined} />
        : f === 'liten' ? <Rad stil={{ flex: 1, gap: 12, alignItems: 'stretch' }}><View style={{ justifyContent: 'center', maxWidth: 150 }}><Tx str={34} vekt="800">{maksTekst(o)}</Tx><Tx str={15}>{endring || `${o.ganger.length} ganger`}</Tx></View><Maalt o={o} dager={dager} na={na} /></Rad>
        : f === 'bred' ? <Rad stil={{ flex: 1, gap: 18, alignItems: 'stretch' }}><View style={{ justifyContent: 'center', width: 210 }}><Tx str={44} vekt="800">{maksTekst(o)}</Tx><Tx str={17}>{endring || 'Beregnet maks'}</Tx></View><Maalt o={o} dager={dager} na={na} /></Rad>
        : f === 'midt' ? <Delt venstre={<><Tx str={20} vekt="700" svak>Beregnet maks</Tx><Tx str={76} vekt="800">{maksTekst(o)}</Tx><Tx str={20}>{endring}</Tx>{rekord ? <Tx str={18} vekt="700" style={{ color: LOFT.rekord }}>{rekord}</Tx> : null}</>} hoyre={<Maalt o={o} dager={dager} na={na} />} del={0.8} />
        : f === 'hoy' ? <><Tx str={48} vekt="800">{maksTekst(o)}</Tx><Tx str={17}>{endring || 'Beregnet maks'}</Tx><Maalt o={o} dager={dager} na={na} />{rekord ? <Tx str={16} vekt="700" style={{ color: LOFT.rekord }}>{rekord}</Tx> : null}</>
        : (
          <Kolonner>
            <Kolonne tittel="Øvelsene">
              {med.map((x) => (
                <Pressable key={x.navn} onPress={() => velg(x.navn)} accessibilityRole="button" accessibilityState={{ selected: x === o }} style={{ minHeight: 52, borderRadius: 16, paddingHorizontal: 14, paddingVertical: 8, flexDirection: 'row', alignItems: 'center', gap: 10, backgroundColor: x === o ? 'rgba(255,255,255,.28)' : FLATE }}>
                  <View style={{ flex: 1 }}><Tx str={18} vekt="700">{x.navn}</Tx><Tx str={15} svak>{Stor(naar(isoDag(x.sist.dato), na))}</Tx></View>
                  <View style={{ alignItems: 'flex-end' }}><Tx str={19} vekt="800">{maksTekst(x)}</Tx>{x.endring ? <Tx str={15}>{x.endring > 0 ? `+${x.endring}` : `−${-x.endring}`}</Tx> : null}</View>
                </Pressable>
              ))}
            </Kolonne>
            <Kolonne del={1.9} fast>
              <Rad stil={{ alignItems: 'flex-end', gap: 18 }}><View style={{ flex: 1 }}><Tx str={24} vekt="700">{o.navn}</Tx><Tx str={64} vekt="800">{maal === 'maks' ? maksTekst(o) : `${kg(Math.max(...o.ganger.map((x) => x.tyngst)))} kg`}</Tx></View><View style={{ alignItems: 'flex-end', paddingBottom: 8 }}><Tx str={19} vekt="700">{endring}</Tx><Tx str={16} svak>{`Best ${kg(o.beste.kg)} kg × ${o.beste.reps}`}</Tx></View></Rad>
              <Knapper>{PERIODER.map(([v, navn]) => <Kn key={v} tekst={navn} paa={v === periode} trykk={() => settPeriode(v)} />)}<View style={{ width: 12 }} /><Kn tekst="Beregnet maks" paa={maal === 'maks'} trykk={() => settMaal('maks')} /><Kn tekst="Tyngste" paa={maal === 'tyngst'} trykk={() => settMaal('tyngst')} /></Knapper>
              <Maalt key={o.navn + periode + maal} o={o} dager={dager} na={na} tyngst={maal === 'tyngst'} stor />
              <Rad stil={{ gap: 14 }}><View style={{ width: 14, height: 14, borderRadius: 7, backgroundColor: LOFT.rekord }} /><Tx str={17} style={{ flex: 1 }}>{rekord ? `Rekord. ${rekord}` : 'Rekord'}</Tx><Kn ikon="arrow.up.forward.app.fill" tekst="Åpne Løft" trykk={aapne} /></Rad>
            </Kolonne>
          </Kolonner>
        )}
    </Ramme>
  );
}

export const styrke: FlisType = {
  type: 'styrke', navn: 'Styrke', ikon: 'chart.line.uptrend.xyaxis', farge: LOFT.farge, under: 'Framgangen i øvelsene, med rekorder', kategori: 'Hjemme', b: 1, h: 1, populær: 83, kunTor: true, kilder: ['loft'],
  valg: [utseende(['kurve', 'Tall og kurve'], ['plakat', 'Stort tall']), { id: 'ovelse', navn: 'Øvelse', slag: 'fra', kilde: 'loft.ovelser' }, { id: 'periode', navn: 'Periode', slag: 'ett', standard: '3', mulige: PERIODER.map(([v, navn]) => ({ v, navn })) }], Flis,
};
