import { View } from 'react-native';
import Svg, { Line, Rect } from 'react-native-svg';
import { Bygger, type Ferdig, Ingen, kortDag, look, Maal, maling, medHelse, nattNaar, Oppsett, Soyler, Valgene, vakter } from './helse-felles';
import { type Fase, jevnhet, median, type Natt, nb, siste, sisteDager, somKlokke, sovnpoeng, tt } from './helse-regn';
import { FLATE, klokka, Kn, Kolonne, Kolonner, Rad, Ring, Stolpe, Symbolet, Tx, utseende } from './nye-felles';
import type { FlisType } from './typer';
import { useState } from 'react';

const U = { farge: '#2C2F7E', til: '#4C46A6', ikon: 'bed.double.fill', tittel: 'Søvn' }, F = '#C3CEFF';
const FASER: [Fase, string, string][] = [['vaaken', 'Våken', '#FFE3A8'], ['rem', 'REM', '#8FE3E0'], ['kjerne', 'Kjerne', '#C3CEFF'], ['dyp', 'Dyp', '#8D93FF']];

/** Natta fra du sovnet til du våknet, én rad for hver fase */
function Nattlinje({ n }: { n: Natt }) {
  return <Maal>{(b, h) => { const v = 76, bunn = 26, rh = (h - bunn) / 4, x = (t: number) => v + ((t - n.fra) / (n.til - n.fra)) * (b - v), timer: number[] = []; for (let t = Math.ceil(n.fra / 3600000) * 3600000; t < n.til; t += 7200000) timer.push(t);
    return <View style={{ width: b, height: h }}><Svg width={b} height={h} style={{ position: 'absolute' }}>
      {timer.map((t) => <Line key={t} x1={x(t)} x2={x(t)} y1={0} y2={h - bunn} stroke="#fff" strokeOpacity={0.14} />)}
      {FASER.map(([f, , c], i) => n.biter.filter((q) => q.fase === f).map((q) => <Rect key={f + q.fra} x={x(Math.max(q.fra, n.fra))} width={Math.max(3, x(Math.min(q.til, n.til)) - x(Math.max(q.fra, n.fra)))} y={i * rh + rh * 0.14} height={rh * 0.72} rx={5} fill={c} />))}
    </Svg>{FASER.map(([f, navn], i) => <View key={f} style={{ position: 'absolute', top: i * rh, height: rh, justifyContent: 'center' }}><Tx str={16} vekt="600">{navn}</Tx></View>)}
      {timer.filter((t) => x(t) < b - 20).map((t) => <View key={t} style={{ position: 'absolute', bottom: 0, width: 60, left: x(t) - 30 }}><Tx str={15} svak midt>{klokka(t)}</Tx></View>)}</View>; }}</Maal>;
}
/** Når du sov, dag for dag, på samme klokke. Bare mønsteret, ingen dom. */
function Tider({ l, na, antall }: { l: Natt[]; na: number; antall: number }) {
  const dager = sisteDager(na, antall).reverse();
  return <Maal>{(b, h) => { const v = 40, topp = 24, rh = (h - topp) / antall, x = (t: number, iso: string) => { const [a, m, d] = iso.split('-').map(Number), start = new Date(a, m - 1, d - 1, 18).getTime(); return v + Math.max(0, Math.min(1, (t - start) / 86400000)) * (b - v); };
    return <View style={{ width: b, height: h }}><Svg width={b} height={h} style={{ position: 'absolute' }}>{[0, 0.25, 0.5, 0.75, 1].map((a) => <Line key={a} x1={v + a * (b - v)} x2={v + a * (b - v)} y1={topp} y2={h} stroke="#fff" strokeOpacity={0.14} />)}
      {dager.flatMap((d, i) => { const n = l.find((q) => q.dato === d); return n ? [n, ...n.lurer].map((q) => <Rect key={d + q.fra} x={x(q.fra, d)} width={Math.max(4, x(q.til, d) - x(q.fra, d))} y={topp + i * rh + rh * 0.18} height={rh * 0.64} rx={Math.min(8, rh * 0.3)} fill={F} opacity={i ? 0.65 : 1} />) : []; })}</Svg>
      {['18', '00', '06', '12'].map((t, i) => <View key={t} style={{ position: 'absolute', top: 0, width: 40, left: v + i * 0.25 * (b - v) - (i ? 20 : 0) }}><Tx str={15} svak style={{ textAlign: i ? 'center' : 'left' }}>{t}</Tx></View>)}
      {dager.map((d, i) => <View key={d} style={{ position: 'absolute', top: topp + i * rh, height: rh, justifyContent: 'center' }}><Tx str={15} svak>{kortDag(d)}</Tx></View>)}</View>; }}</Maal>;
}

function Innhold({ p, h, na, l, g }: Ferdig) {
  const med = vakter(p), m = maling('sovn', h, l, na, med), n = l[l.length - 1], [side, velg] = useState<'natt' | 'tider' | 'poeng'>('natt');
  if (!m || !n) return <Ingen p={p} ikon={U.ikon} hva="Ingen søvn å vise ennå" />;
  const po = sovnpoeng(l, n, med, h.dag.applePoeng), fjorten = l.filter((x) => x.til > na - 14 * 86400000), dager = sisteDager(na, p.b > 1 || p.stor ? 14 : 7), serie = dager.map((d) => { const x = l.find((q) => q.dato === d); return x && (po ? sovnpoeng(l, x, med, h.dag.applePoeng)?.sum : x.sover); });
  const ring = (s: number) => <Ring andel={po ? po.sum / 100 : n.sover / 480} str={s} tykk={s * 0.1} farge={F}>{po ? <Tx str={s * 0.36} vekt="800">{String(po.sum)}</Tx> : <Symbolet navn={U.ikon} str={s * 0.4} />}</Ring>;
  const naar = nattNaar(n, na), tider = `${klokka(n.fra)}–${klokka(n.til)}`, lur = n.lurer.reduce((a, x) => a + x.min, 0), lurTekst = lur ? `Pluss ${tt(lur)} på en annen tid` : '';
  if (!p.stor) {
    // I ringen står poenget. Ved siden av står timene, og i det andre utseendet står poenget stort.
    return look(p, 'merke') === 'merke' ? <Oppsett p={p} look="merke" bilde={ring} over={po ? `Søvnpoeng ${naar.toLowerCase()}` : naar} stort={tt(n.sover)} under={tider} mer={lurTekst || undefined} graf={<Tider l={l} na={na} antall={p.h === 1 ? 4 : p.b === 1 ? 5 : 7} />} />
      : <Oppsett p={p} look="graf" bilde={ring} over={`${m.navn} ${naar.toLowerCase()}`} stort={m.verdi} under={po ? `${tt(n.sover)} søvn` : tider} mer={lurTekst || tider} graf={<Soyler dager={dager} verdier={serie} farge={F} tekst={p.b > 1 && p.h > 1 ? (v) => (po ? String(v) : nb(v / 60, 1)) : undefined} />} />;
  }
  const jev = jevnhet(fjorten), del = (navn: string, v: number, av: number, hva: string) => <View key={navn} style={{ gap: 5 }}><Rad><Tx str={18} vekt="700" style={{ flex: 1 }}>{navn}</Tx><Tx str={18} vekt="700">{`${v} av ${av}`}</Tx></Rad><Stolpe andel={v / av} farge={F} tykk={9} /><Tx str={15} svak>{hva}</Tx></View>;
  const hrv = siste(h.dag.hrv, na, 1);
  return (
    <Kolonner>
      <Kolonne fast>
        <View style={{ alignItems: 'center', gap: 6 }}>{ring(178)}<Tx str={18} vekt="700" svak>{`${m.navn} ${naar.toLowerCase()}`}</Tx></View>
        {po && !po.fraApple ? <View style={{ gap: 10, flex: 1, justifyContent: 'space-evenly' }}>
          {del('Varighet', po.varighet!, 50, `Du sov ${tt(n.sover)}`)}{del('Leggetid', po.leggetid!, 30, med ? 'Mot netter med omtrent samme leggetid' : 'Hvor lik leggetiden er de siste 13 nettene')}{del('Avbrudd', po.avbrudd!, 20, n.oppvaak ? `Våken ${tt(n.vaaken)}, fordelt på ${n.oppvaak} ${n.oppvaak === 1 ? 'gang' : 'ganger'}` : 'Ingen avbrudd målt')}
        </View> : <View style={{ flex: 1 }} />}
        {po && !po.fraApple ? <Kn ikon={med ? 'checkmark.circle.fill' : 'circle'} paa={med} tekst="Ta hensyn til vakter" trykk={() => { p.settValg({ vakter: !med }); g.vis({ tekst: med ? 'Leggetid måles mot alle nettene' : 'Leggetid måles mot lignende netter', angre: () => p.settValg({ vakter: med }) }); }} /> : null}
        <Tx str={15} svak>{m.bygger}</Tx>
      </Kolonne>
      <Kolonne fast del={2.1}>
        <Rad stil={{ alignItems: 'flex-end', gap: 16 }}><View style={{ flex: 1 }}><Tx str={54} vekt="800">{tt(n.sover)}</Tx><Tx str={19}>{`Sovnet ${klokka(n.fra)}, våknet ${klokka(n.til)}${lurTekst ? `. ${lurTekst}` : ''}`}</Tx></View></Rad>
        <Valgene mulige={[['natt', naar], ['tider', 'Når du sov'], ['poeng', po ? 'Poeng i 14 dager' : 'Timer i 14 dager']]} naa={side} velg={velg} />
        {side === 'natt' ? n.faser ? <Nattlinje n={n} /> : <View style={{ flex: 1, justifyContent: 'center' }}><Tx str={22} midt>Søvnfasene er ikke målt denne gangen</Tx></View> : side === 'tider' ? <Tider l={l} na={na} antall={14} /> : <Soyler dager={dager} verdier={serie} farge={F} stor tekst={(v) => (po ? String(v) : nb(v / 60, 1))} />}
        {side === 'natt' && n.faser ? <Rad stil={{ gap: 10 }}>{FASER.map(([f, navn, c]) => { const v = f === 'vaaken' ? n.vaaken : n[f as 'dyp' | 'kjerne' | 'rem'], van = median(fjorten.filter((x) => x.faser && x !== n).map((x) => (f === 'vaaken' ? x.vaaken : x[f as 'dyp']))); return <View key={f} style={{ flex: 1, backgroundColor: FLATE, borderRadius: 16, padding: 12, gap: 1 }}><Rad stil={{ gap: 6 }}><View style={{ width: 12, height: 12, borderRadius: 6, backgroundColor: c }} /><Tx str={16} vekt="700" svak>{navn}</Tx></Rad><Tx str={20} vekt="800">{tt(v)}</Tx>{Number.isFinite(van) && fjorten.length > 7 ? <Tx str={14} svak>{`Vanlig ${tt(van)}`}</Tx> : null}</View>; })}</Rad>
          : side === 'tider' && jev ? <Tx str={19}>{jev.spredning > 75 ? 'Leggetiden varierer, slik den gjør med skift.' : `Du sovner oftest rundt ${somKlokke(jev.midt)}, pluss minus ${tt(Math.max(5, jev.spredning))}.`}</Tx> : null}
        <Bygger tekst={`Klokka anslår søvn og faser ut fra bevegelse og puls.${hrv ? ` Pulsvariasjon: ${nb(hrv.v)} ms.` : ''}`} />
      </Kolonne>
    </Kolonner>
  );
}
export const sovn: FlisType = {
  type: 'helse-sovn', navn: 'Søvn', ikon: U.ikon, farge: U.farge, under: 'Søvnpoeng, timer og faser', kategori: 'Hjemme', b: 1, h: 1, populær: 82, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['merke', 'Ring og timer'], ['graf', 'Poeng dag for dag']), { id: 'vakter', navn: 'Ta hensyn til vakter', slag: 'bryter', standard: false }], Flis: medHelse(U, 'Hvordan du sov', Innhold),
};
