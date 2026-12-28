import { View } from 'react-native';
import { Bygger, type Ferdig, Ingen, kortDag, Maal, medHelse } from './helse-felles';
import { nb, type Ringdag, sisteDager } from './helse-regn';
import { form, Ikon, Kolonne, Kolonner, naar, Rad, Stolpe, Stor, Symbolet, Tx, utseende, valgt } from './nye-felles';
import type { FlisType } from './typer';

// Tallene fra aktivitetsringene, tegnet som glass som fylles. Apple ber om at de ikke vises i andre ringer enn deres egne.
const U = { farge: '#17324D', til: '#25516B', ikon: 'figure.mixed.cardio', tittel: 'Aktivitet' };
const TRE: { a: keyof Ringdag; m: keyof Ringdag; navn: string; enhet: string; ikon: string; farge: string }[] = [
  { a: 'energi', m: 'energiMaal', navn: 'Bevegelse', enhet: 'kcal', ikon: 'flame.fill', farge: '#FFC078' }, { a: 'trening', m: 'treningMaal', navn: 'Trening', enhet: 'min', ikon: 'figure.run', farge: '#A5E887' }, { a: 'staa', m: 'staaMaal', navn: 'Stå', enhet: 't', ikon: 'figure.stand', farge: '#8EDCF5' }];
const andel = (d: Ringdag | undefined, x: (typeof TRE)[number]) => (d?.[x.m] ? (d[x.a] ?? 0) / d[x.m]! : 0);

function Glass({ d, x, b, h }: { d?: Ringdag; x: (typeof TRE)[number]; b: number; h: number }) {
  const a = Math.min(1, andel(d, x)), r = Math.min(b / 2, 26);
  return <View style={{ width: b, height: h, borderRadius: r, backgroundColor: 'rgba(255,255,255,.14)', overflow: 'hidden', justifyContent: 'flex-end' }}>{a > 0 ? <View style={{ height: Math.max(6, h * a), backgroundColor: x.farge }} /> : null}{b > 34 && h > 50 ? <View style={{ position: 'absolute', left: 0, right: 0, bottom: 8, alignItems: 'center' }}><Symbolet navn={andel(d, x) >= 1 ? 'checkmark' : x.ikon} str={Math.min(b * 0.5, 34)} farge={a * h > 40 ? '#17324D' : '#fff'} /></View> : null}</View>;
}

function Innhold({ p, h, na }: Ferdig) {
  const dag = Object.keys(h.ringer ?? {}).sort().pop(), d = dag ? h.ringer![dag] : undefined, f = form(p);
  if (!dag || !d || dag < sisteDager(na, 4)[0]) return <Ingen p={p} ikon={U.ikon} hva="Ingen aktivitet å vise ennå" />;
  const tekst = (x: (typeof TRE)[number]) => `${nb(d[x.a] ?? 0)}\u00a0${x.enhet}`, av = (x: (typeof TRE)[number]) => (d[x.m] ? `av ${nb(d[x.m]!)}\u00a0${x.enhet}` : ''), uka = sisteDager(na, 7), idag = naar(dag, na);
  const glass = (ekstra: boolean) => <View style={{ flex: 1, flexDirection: 'row', gap: f === 'liten' ? 10 : 16 }}>{TRE.map((x) => <View key={x.a} style={{ flex: 1, gap: 4 }}><Maal>{(b, hh) => <Glass d={d} x={x} b={b} h={hh} />}</Maal><Tx str={p.stor ? 26 : p.b > 1 ? 22 : 17} vekt="800" midt>{tekst(x)}</Tx>{ekstra ? <><Tx str={p.stor ? 18 : 15} vekt="700" midt>{x.navn}</Tx><Tx str={p.stor ? 17 : 15} svak midt>{av(x) || ' '}</Tx></> : null}</View>)}</View>;
  const striper = (stor: boolean) => <View style={{ flex: 1, justifyContent: 'space-evenly' }}>{TRE.map((x) => <View key={x.a} style={{ gap: stor ? 8 : 3 }}><Rad><Ikon navn={x.ikon} str={stor ? 26 : 16} farge={x.farge} />{f === 'liten' ? null : <Tx str={stor && p.stor ? 20 : 17} vekt="700">{x.navn}</Tx>}<View style={{ flex: 1 }} /><Tx str={p.stor ? 24 : stor ? 19 : 16} vekt="800">{tekst(x)}</Tx>{f === 'liten' || !d[x.m] ? null : <Tx str={p.stor ? 17 : 15} svak>{av(x)}</Tx>}</Rad><Stolpe andel={andel(d, x)} farge={x.farge} tykk={stor ? 18 : 9} /></View>)}</View>;
  const ukeglass = (stor: boolean) => <View style={{ flex: 1, flexDirection: 'row', gap: stor ? 14 : 8 }}>{uka.map((u) => <View key={u} style={{ flex: 1, gap: 4 }}><Maal>{(b, hh) => <View style={{ flexDirection: 'row', gap: 3 }}>{TRE.map((x) => <Glass key={x.a} d={h.ringer?.[u]} x={x} b={Math.min(33, (b - 6) / 3)} h={hh} />)}</View>}</Maal><Tx str={stor ? 17 : 14} svak midt>{kortDag(u)}</Tx></View>)}</View>;
  const dagen = idag === 'i dag' ? null : <Tx str={15} svak>{Stor(idag)}</Tx>, linjer = valgt(p, 'utseende', 'glass') === 'striper', A = linjer ? striper(p.h > 1) : glass(p.h > 1);
  if (p.stor) return <Kolonner><Kolonne fast><Tx str={22} vekt="700">{Stor(idag)}</Tx>{linjer ? striper(true) : glass(true)}</Kolonne><Kolonne fast del={1.3} tittel="Siste uke">{ukeglass(true)}<View style={{ gap: 8 }}>{TRE.map((x) => { const n = uka.filter((u) => andel(h.ringer?.[u], x) >= 1).length; return <Rad key={x.a} stil={{ gap: 12 }}><Ikon navn={x.ikon} str={26} farge={x.farge} /><Tx str={20} vekt="700" style={{ flex: 1 }}>{x.navn}</Tx><Tx str={19}>{n ? `Fylt ${n} ${n === 1 ? 'dag' : 'dager'}` : 'På vei'}</Tx></Rad>; })}</View><Bygger tekst="Tallene og målene er de samme som i aktivitetsringene på klokka." /></Kolonne></Kolonner>;
  if (f === 'liten') return <>{dagen}{A}</>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 24, alignItems: 'stretch' }}><View style={{ flex: 1 }}>{dagen}{A}</View><View style={{ flex: 1 }}>{ukeglass(false)}</View></Rad>;
  if (f === 'midt') return <Rad stil={{ flex: 1, gap: 28, alignItems: 'stretch' }}><View style={{ flex: 1.1 }}>{dagen}{A}</View><View style={{ flex: 1, gap: 8 }}><Tx str={17} vekt="700" svak>Siste uke</Tx>{ukeglass(false)}</View></Rad>;
  return <>{dagen}<View style={{ flex: 1.6 }}>{A}</View>{p.h > 2 ? <View style={{ flex: 1, gap: 6 }}><Tx str={16} vekt="700" svak>Siste uke</Tx>{ukeglass(false)}</View> : null}</>;
}
export const aktivitet: FlisType = {
  type: 'helse-aktivitet', navn: 'Aktivitet', ikon: U.ikon, farge: U.farge, under: 'Bevegelse, trening og ståtid, samme tall som ringene', kategori: 'Hjemme', b: 1, h: 1, populær: 72, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['glass', 'Tre glass'], ['striper', 'Tre striper'])], Flis: medHelse(U, 'Bevegelse, trening og ståtid', Innhold),
};
