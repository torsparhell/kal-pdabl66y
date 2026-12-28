import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { utfor } from './data';
import { Bygger, type Ferdig, Ingen, Linje, look, maling, medHelse, Oppsett, Tallkort, vektpunkter, Valgene } from './helse-felles';
import { dagAv, nb, perUke, perUkeTekst, trendVed, vekttrend } from './helse-regn';
import { Felt, FLATE, Kn, Kolonne, Kolonner, naar, Rad, Symbolet, Tx, utseende, valgt } from './nye-felles';
import type { FlisType } from './typer';

// Hovedtallet er trenden, fordi vekta svinger fra dag til dag uten at det betyr noe.
const U = { farge: '#5E4413', til: '#80601E', ikon: 'scalemass.fill', tittel: 'Vekt' }, F = '#FFDC9A';
const PERIODER: [string, string, number][] = [['1', '1 måned', 31], ['3', '3 måneder', 92], ['12', '1 år', 366], ['alt', 'Alt', 99999]];
type Vis = 'trend' | 'ekte' | 'begge';
const VIS: { v: Vis; navn: string }[] = [{ v: 'trend', navn: 'Trend' }, { v: 'ekte', navn: 'Ekte vekt' }, { v: 'begge', navn: 'Begge' }];

function Innhold({ p, h, na, l, g }: Ferdig) {
  const m = maling('vekt', h, l, na, false), v = vekttrend(h.vekt), s = v[v.length - 1], [periode, settPeriode] = useState(valgt(p, 'periode', '3')), [endrer, settEndrer] = useState(false);
  if (!m || !s) return <Ingen p={p} ikon={U.ikon} hva="Ingen vekt å vise ennå" />;
  const uke = perUkeTekst(perUke(v)), dager = PERIODER.find((x) => x[0] === (p.stor ? periode : valgt(p, 'periode', '3')))?.[2] ?? 92, alle = vektpunkter(v, dager), pk = alle.length ? alle : vektpunkter(v, 99999).slice(-1), vis = valgt(p, p.stor ? 'visStor' : 'vis', p.stor ? 'begge' : 'trend') as Vis;
  const sist = `Sist målt ${nb(s.ekte, 1)}\u00a0kg ${naar(dagAv(s.t), na)}`, graf = <Linje key={periode + vis} punkter={pk} farge={F} linje={vis !== 'ekte'} ekte={vis !== 'trend'} des={1} myk maal={p.stor ? h.vektMaal : undefined} stor={p.stor} />;
  const merke = (b: number) => <View style={{ width: b, height: b, borderRadius: b * 0.3, backgroundColor: FLATE, borderWidth: b * 0.05, borderColor: 'rgba(255,255,255,.3)', alignItems: 'center', justifyContent: 'center' }}><Symbolet navn={U.ikon} str={b * 0.5} farge={F} /></View>;
  if (!p.stor) return <Oppsett p={p} look={look(p, 'graf')} bilde={merke} over="Trend" stort={m.verdi} under={sist} mer={uke || undefined} graf={graf} />;
  const for4 = v[0].t <= s.t - 27 * 86400000 ? s.trend - trendVed(v, s.t - 28 * 86400000) : undefined;
  const settMaal = async (kg: number | null, fra = h.vektMaal ?? null) => { const k = await utfor('helse.maal', { vekt: kg }); g.vis(k.ok ? { tekst: kg ? `Målet er ${nb(kg, 1)} kg` : 'Målet er tatt bort', angre: () => { settMaal(fra, kg); } } : { tekst: 'Målet ble ikke lagret på iPaden' }); };
  return (
    <Kolonner><Kolonne fast>
      <Rad stil={{ alignItems: 'flex-end', gap: 26 }}><View><Tx str={18} vekt="700" svak>Trend</Tx><Tx str={70} vekt="800">{m.verdi}</Tx><Tx str={19}>{sist}</Tx></View><View style={{ flex: 1 }} />
        <View style={{ alignItems: 'flex-end', gap: 10 }}><Valgene mulige={VIS.map((x) => [x.v, x.navn] as [Vis, string])} naa={vis} velg={(x) => p.settValg({ visStor: x })} /><Valgene mulige={PERIODER.map((x) => [x[0], x[1]] as [string, string])} naa={periode} velg={settPeriode} /></View></Rad>
      {graf}
      <Rad stil={{ gap: 20 }}>{vis !== 'ekte' ? <Rad><View style={{ width: 26, height: 6, borderRadius: 3, backgroundColor: F }} /><Tx str={16}>Trend</Tx></Rad> : null}{vis !== 'trend' ? <Rad><View style={{ width: 10, height: 10, borderRadius: 5, backgroundColor: 'rgba(255,255,255,.75)' }} /><Tx str={16}>Ekte vekt</Tx></Rad> : null}{h.vektMaal ? <Tx str={16}>{`Stiplet linje: målet ditt, ${nb(h.vektMaal, 1)} kg`}</Tx> : null}</Rad>
      <Rad stil={{ gap: 12, alignItems: 'stretch' }}><Tallkort navn="Per uke, av trenden" verdi={uke || 'Kommer etter to uker'} /><Tallkort navn="Mot for fire uker siden" verdi={for4 === undefined ? 'Kommer etter fire uker' : Math.abs(for4) < 0.05 ? 'Det samme' : `${nb(Math.abs(for4), 1)} kg ${for4 < 0 ? 'lavere' : 'høyere'}`} />
        <Pressable accessible={false} onPress={() => {}} style={{ flex: 1.2, backgroundColor: FLATE, borderRadius: 20, padding: 14, justifyContent: 'center' }}>{endrer ? <Felt hint="Eget mål i kilo" ikon="flag.checkered" ferdig={(t) => { settEndrer(false); const kg = Number(t.replace(/[^\d,.]/g, '').replace(',', '.')); if (kg >= 30 && kg <= 300) settMaal(kg); else g.vis({ tekst: 'Skriv et tall mellom 30 og 300' }); }} /> : <Rad stil={{ gap: 10 }}><Kn ikon="flag.checkered" tekst={h.vektMaal ? 'Endre målet' : 'Sett et eget mål'} trykk={() => settEndrer(true)} />{h.vektMaal ? <Kn ikon="xmark" navn="Ta bort målet" trykk={() => { settMaal(null); }} /> : null}</Rad>}</Pressable></Rad>
      <Bygger tekst="Trenden jevner ut svingninger fra dag til dag, og er regnet ut her. Dager uten måling gjør ingenting." />
    </Kolonne></Kolonner>
  );
}
export const vekt: FlisType = {
  type: 'helse-vekt', navn: 'Vekt', ikon: U.ikon, farge: U.farge, under: 'Rolig trend, med ekte vekt ved siden av', kategori: 'Hjemme', b: 1, h: 1, populær: 78, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['graf', 'Tall og graf'], ['merke', 'Stort tall']), { id: 'vis', navn: 'Graf på veggen', slag: 'ett', standard: 'trend', mulige: VIS }, { id: 'visStor', navn: 'Graf i stor visning', slag: 'ett', standard: 'begge', mulige: VIS }, { id: 'periode', navn: 'Periode', slag: 'ett', standard: '3', mulige: PERIODER.map(([v, navn]) => ({ v, navn })) }], Flis: medHelse(U, 'Vekta som rolig trend', Innhold),
};
