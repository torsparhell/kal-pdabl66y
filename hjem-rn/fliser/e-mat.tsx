import { ScrollView, View } from 'react-native';
import { form, type Gjor, Ikon, klokka, Kn, Kort, Pynteskalle, Rad, Rader, Rolig, Spalte, Spalter, tallTekst, Tx, useStil, valgt } from './elisabeth-felles';
import { type PrivatFlis, Privat, PYNT, TEMAVALG } from './e-felles';
import type { FlisProps } from './typer';

// Dagens måltider, og det hun spiser ofte med ett trykk. Kalorier finnes bare når hun selv har slått dem på i Mat, og flisa foreslår aldri et mål.
export type MatData = { dato: string; maaltider: { id: string; tid: number; tittel: string }[]; ofte: { id: string; tittel: string }[]; /** Det hun har valgt å se i appen, i hennes rekkefølge */ naering: { navn: string; sum: number; enhet: string; maal?: number; retning?: 'MINST' | 'UNDER' | 'RUNDT' }[] };
export const loggIgjen = (g: Gjor, id: string, tittel: string) => g.kjor(`${tittel} er lagret`, 'elisabeth.mat.igjen', { maaltid: id });
/** Navnet etter klokka, som i appen */
const naarPaaDagen = (t: number) => { const d = new Date(t), k = d.getHours() + d.getMinutes() / 60; return k < 4 ? 'Kveldsmat' : k < 10.5 ? 'Frokost' : k < 15 ? 'Lunsj' : k < 20 ? 'Middag' : 'Kveldsmat'; };

/** Gryta på bålet. En boble per måltid. */
function Gryte({ n, str }: { n: number; str: number }) {
  const s = useStil();
  return <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'flex-end' }} accessibilityLabel={`${n} måltider`}>
    <View style={{ flexDirection: 'row', gap: str * 0.03, marginBottom: str * 0.03, alignItems: 'flex-end', height: str * 0.3 }}>{Array.from({ length: Math.min(6, n) }, (_, i) => <View key={i} style={{ width: str * 0.11, height: str * 0.11, borderRadius: str, backgroundColor: i % 2 ? s.aksent2 : s.aksent, marginBottom: (i % 3) * str * 0.07 }} />)}</View>
    <View style={{ width: str * 0.9, height: str * 0.09, borderRadius: str, backgroundColor: s.dempet }} />
    <View style={{ width: str * 0.8, height: str * 0.46, borderBottomLeftRadius: str * 0.38, borderBottomRightRadius: str * 0.38, backgroundColor: s.mork ? s.kort2 : s.tekst, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="heart.fill" str={str * 0.2} farge={s.aksent} /></View>
  </View>;
}

function Inni({ p, d, g, kan }: { p: FlisProps; d: MatData; g: Gjor; kan: boolean }) {
  const f = form(p), s = useStil(), n = d.maaltider.length, l = [...d.maaltider].sort((a, b) => b.tid - a.tid), gryte = valgt(p, 'utseende', 'liste') === 'gryte', hode = n ? `${n} ${n === 1 ? 'måltid' : 'måltider'} i dag` : 'Ikke logget ennå';
  const rad = (m: MatData['maaltider'][0]) => <Rad stil={{ minHeight: p.stor ? 60 : p.h === 1 ? 38 : 46, borderBottomWidth: 1, borderColor: s.linje, gap: 12, paddingVertical: p.h === 1 && !p.stor ? 1 : 4 }}><View style={{ flex: 1 }}><Tx str={p.stor ? 22 : 17} vekt="600">{m.tittel}</Tx>{p.stor || p.b > 1 ? <Tx str={p.stor ? 17 : 14} svak>{naarPaaDagen(m.tid)}</Tx> : null}</View><Tx str={p.stor ? 20 : 16} svak>{klokka(m.tid)}</Tx></Rad>;
  const liste = <Rader p={p} luft={0} rader={l.map((m) => ({ id: m.id, rad: rad(m) }))} />, ofte = kan ? d.ofte : [], knapp = (m: MatData['ofte'][0]) => <Kn key={m.id} ikon="plus" tekst={m.tittel} trykk={() => loggIgjen(g, m.id, m.tittel)} stil={{ justifyContent: 'flex-start' }} />;
  const ofteListe = <Rader p={p} kol={1} rader={ofte.map((m) => ({ id: m.id, rad: knapp(m) }))} />;
  const tom = <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 10 }}><Pynteskalle str={p.stor ? 150 : 84} /><Tx str={17} svak midt>Bilde, skriv eller skann i appen Mat, når det passer deg.</Tx></View>;
  const naering = d.naering.length ? <View style={{ gap: 12 }}>{d.naering.map((x) => <View key={x.navn} style={{ gap: 5 }}><Rad><Tx str={p.stor ? 20 : 16} style={{ flex: 1 }}>{x.navn}</Tx><Tx str={p.stor ? 20 : 16} vekt="700">{x.maal ? `${tallTekst(x.sum)} av ${tallTekst(x.maal)} ${x.enhet}` : `${tallTekst(x.sum)} ${x.enhet}`}</Tx></Rad>{x.maal ? <View style={{ height: 9, borderRadius: 5, backgroundColor: s.kort2, overflow: 'hidden' }}><View style={{ height: 9, borderRadius: 5, width: `${Math.min(1, x.sum / x.maal) * 100}%`, backgroundColor: s.aksent2 }} /></View> : null}</View>)}</View> : null;
  if (f === 'liten') return gryte || !n ? <Rad stil={{ flex: 1, gap: 14 }}><Gryte n={n} str={100} /><View style={{ flex: 1, gap: 8 }}><Tx str={19} vekt="800">{hode}</Tx>{ofte[0] ? knapp(ofte[0]) : n ? null : <Tx str={15} svak>Logg i appen Mat.</Tx>}</View></Rad> : <><Tx str={18} vekt="800">{hode}</Tx>{liste}</>;
  if (!n && !ofte.length && !naering) return <Rolig p={p} bilde={<Gryte n={0} str={p.h === 1 && !p.stor ? 96 : 170} />} hode={hode} under="Bilde, skriv eller skann i appen Mat, når det passer deg." />;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 20, alignItems: 'stretch' }}><View style={{ flex: gryte ? 0.7 : 1, gap: 4, alignItems: gryte ? 'center' : undefined }}>{gryte ? <><Gryte n={n} str={86} /><Tx str={18} vekt="800">{hode}</Tx></> : <><Tx str={18} vekt="800">{hode}</Tx>{n ? liste : <Rad stil={{ flex: 1, gap: 12 }}><Pynteskalle str={64} /><Tx str={16} svak style={{ flex: 1 }}>Bilde, skriv eller skann i appen Mat.</Tx></Rad>}</>}</View><View style={{ flex: 1, gap: 4 }}><Tx str={15} vekt="700" svak>{ofte.length ? 'Spiser du ofte' : 'I dag'}</Tx>{ofte.length ? <Rader p={p} kol={1} rader={ofte.map((m) => ({ id: m.id, rad: knapp(m) }))} /> : naering}</View></Rad>;
  if (f === 'hoy') return <><Rad stil={{ gap: 12 }}>{gryte ? <Gryte n={n} str={84} /> : null}<Tx str={21} vekt="800" style={{ flex: 1 }}>{hode}</Tx></Rad>{n ? liste : tom}{ofte.length ? <><Tx str={15} vekt="700" svak>Spiser du ofte</Tx><View style={{ gap: 6 }}>{ofte.slice(0, p.h > 2 ? 3 : 1).map(knapp)}</View></> : null}{p.h > 2 ? naering : null}</>;
  if (f === 'midt') return <Spalter><Spalte><Rad stil={{ gap: 14 }}>{gryte ? <Gryte n={n} str={90} /> : null}<Tx str={24} vekt="800">{hode}</Tx></Rad>{n ? liste : tom}</Spalte><Spalte del={0.85}>{naering}{ofte.length ? <><Tx str={16} vekt="700" svak>Spiser du ofte</Tx>{ofteListe}</> : null}</Spalte></Spalter>;
  return <Spalter><Spalte del={1.15}><Rad stil={{ gap: 18 }}><Gryte n={n} str={120} /><Tx str={34} vekt="800">{hode}</Tx></Rad>{n ? liste : tom}</Spalte><Spalte>{naering ? <Kort>{naering}</Kort> : null}{ofte.length ? <><Tx str={20} vekt="700" svak>Spiser du ofte? Ett trykk lagrer det igjen</Tx><ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 10 }} showsVerticalScrollIndicator={false}>{ofte.map((m) => <Kn key={m.id} stor ikon="plus" tekst={m.tittel} trykk={() => loggIgjen(g, m.id, m.tittel)} stil={{ justifyContent: 'flex-start' }} />)}</ScrollView></> : null}</Spalte></Spalter>;
}

export const eMat: PrivatFlis = {
  type: 'e-mat', navn: 'Mat', ikon: 'fork.knife', farge: '#5A2E48', under: 'Dagens måltider, og det du spiser ofte', kategori: 'Mat og lister', b: 1, h: 2, populær: 61, kunNaer: true, naarLaast: 'skjul', bareProfil: 'Elisabeth', kilder: ['elisabeth.mat'],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'liste', mulige: [{ v: 'liste', navn: 'Liste' }, { v: 'gryte', navn: 'Heksegryte' }] }, TEMAVALG, PYNT],
  Flis: (p) => <Privat<MatData> p={p} app="mat" tittel="Mat" hva="Måltidene dine i dag">{(d, o) => <Inni p={p} d={d} {...o} />}</Privat>,
};
