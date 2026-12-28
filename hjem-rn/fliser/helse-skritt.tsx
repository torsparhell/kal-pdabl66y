import { View } from 'react-native';
import { Bygger, type Ferdig, Ingen, look, maling, medHelse, Oppsett, Soyler, Tallkort, Valgene } from './helse-felles';
import { nb, siste, sisteDager, snitt } from './helse-regn';
import { Kn, Kolonne, Kolonner, Rad, Ring, Symbolet, tall, Tx, utseende } from './nye-felles';
import type { FlisType } from './typer';
import { useState } from 'react';

const U = { farge: '#0B5D46', til: '#187A55', ikon: 'figure.walk', tittel: 'Skritt' }, F = '#8FE3B0';

function Innhold({ p, h, na, l, g }: Ferdig) {
  const m = maling('skritt', h, l, na, false), x = siste(h.dag.skritt, na), maal = tall(p, 'maal', 8000), [n, sett] = useState<'7' | '14' | '30'>('14');
  if (!m || !x) return <Ingen p={p} ikon={U.ikon} hva="Ingen skritt å vise ennå" />;
  const ring = (s: number) => <Ring andel={x.v / maal} str={s} tykk={s * 0.11} farge={F}><Symbolet navn={x.v >= maal ? 'checkmark' : U.ikon} str={s * 0.42} /></Ring>;
  const uka = sisteDager(na, 7), v7 = uka.map((d) => h.dag.skritt?.[d]), under = x.v >= maal ? `Dagsmålet på ${nb(maal)} er nådd` : `av ${nb(maal)} skritt`, dag = m.naar === 'I dag' ? undefined : m.naar;
  const hele = (dager: number, fra = 1) => { const l = sisteDager(na, dager + fra).slice(0, dager).map((d) => h.dag.skritt?.[d]).filter((v): v is number => v !== undefined); return l.length ? nb(Math.round(snitt(l) / 10) * 10) : 'Ikke målt'; };
  if (!p.stor) return <Oppsett p={p} look={look(p, 'merke')} bilde={ring} over={dag} stort={m.verdi} under={under} mer={`Snitt siste uke: ${hele(7)}`} graf={<Soyler dager={uka} verdier={v7} farge={F} maal={maal} tekst={p.h > 1 && p.b > 1 ? (v) => nb(v) : undefined} />} />;
  const dager = sisteDager(na, Number(n)), nytt = (d: number) => { p.settValg({ maal: maal + d }); g.vis({ tekst: `Dagsmålet er ${nb(maal + d)} skritt`, angre: () => p.settValg({ maal }) }); };
  return (
    <Kolonner>
      <Kolonne fast><Rad stil={{ justifyContent: 'center', gap: 14 }}><Kn ikon="minus" navn="Lavere dagsmål" av={maal <= 1000} trykk={() => nytt(-500)} /><Tx str={19} vekt="700">{`Mål ${nb(maal)}`}</Tx><Kn ikon="plus" navn="Høyere dagsmål" av={maal >= 40000} trykk={() => nytt(500)} /></Rad><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 12 }}>{ring(270)}<Tx str={70} vekt="800">{m.verdi}</Tx><Tx str={21} midt>{dag ? `${dag}. ${under}` : under}</Tx></View></Kolonne>
      <Kolonne fast del={2}>
        <Valgene mulige={[['7', '7 dager'], ['14', '14 dager'], ['30', '30 dager']]} naa={n} velg={sett} />
        <Soyler key={n} dager={dager} verdier={dager.map((d) => h.dag.skritt?.[d])} farge={F} maal={maal} stor tekst={nb} />
        <Rad stil={{ gap: 12, alignItems: 'stretch' }}><Tallkort navn="Snitt siste uke" verdi={hele(7)} /><Tallkort navn="Snitt siste 30 dager" verdi={hele(30)} />{h.dag.distanse?.[x.dato] !== undefined ? <Tallkort navn="Gått og løpt" verdi={`${nb(h.dag.distanse[x.dato], 1)} km`} /> : null}</Rad>
        <Bygger tekst={`${m.bygger} Snittene er av hele dager.`} />
      </Kolonne>
    </Kolonner>
  );
}
export const skritt: FlisType = {
  type: 'helse-skritt', navn: 'Skritt', ikon: U.ikon, farge: U.farge, under: 'Dagens skritt og uka', kategori: 'Hjemme', b: 1, h: 1, populær: 80, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['merke', 'Ring'], ['graf', 'Tall og uka']), { id: 'maal', navn: 'Dagsmål', slag: 'tall', min: 1000, maks: 40000, steg: 500, enhet: 'skritt', standard: 8000 }], Flis: medHelse(U, 'Dagens skritt', Innhold),
};
