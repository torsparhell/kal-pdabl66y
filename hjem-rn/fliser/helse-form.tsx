import { View } from 'react-native';
import { Bygger, type Ferdig, Ingen, look, medHelse } from './helse-felles';
import { type Form, form as regnForm, MOT, nb, tt, type Vanlig } from './helse-regn';
import { FLATE, form, Ikon, KobleTil, Kolonne, Kolonner, Rad, Symbolet, Tx, utseende } from './nye-felles';
import type { FlisType } from './typer';

const U = { farge: '#37551A', til: '#54752A', ikon: 'leaf.fill', tittel: 'Formen i dag' }, F = '#D8F09A';

/** Prikken er i dag, det lyse feltet er det vanlige for deg */
function Skala({ v, u, tykk }: { v: number; u?: Vanlig; tykk: number }) {
  if (!u) return null;
  const b = (u.til - u.midt) * 3, a = Math.max(0.03, Math.min(0.97, 0.5 + (v - u.midt) / (2 * b)));
  return <View style={{ height: tykk * 1.8, justifyContent: 'center' }}><View style={{ height: tykk, borderRadius: tykk / 2, backgroundColor: 'rgba(255,255,255,.18)' }}><View style={{ position: 'absolute', left: '33.3%', width: '33.4%', height: tykk, borderRadius: tykk / 2, backgroundColor: F, opacity: 0.5 }} /></View><View style={{ position: 'absolute', left: `${a * 100}%`, marginLeft: -tykk * 0.9, width: tykk * 1.8, height: tykk * 1.8, borderRadius: tykk, backgroundColor: '#fff' }} /></View>;
}
function Linje({ navn, ikon, verdi, d, stor, van }: { navn: string; ikon: string; verdi: string; d?: Form['sovn']; stor?: boolean; van?: string }) {
  return <View style={{ gap: stor ? 12 : 4 }}><Rad><Ikon navn={ikon} str={stor ? 28 : 18} farge={F} /><Tx str={stor ? 22 : 17} vekt="700" style={{ flex: 1 }}>{navn}</Tx><Tx str={stor ? 26 : 17} vekt="800">{verdi}</Tx></Rad>{d ? <Skala v={d.v} u={d.u} tykk={stor ? 18 : 10} /> : null}{stor && d ? <Tx str={18} svak>{d.m === undefined ? 'Det vanlige for deg kommer etter en uke' : `${navn === 'Søvn' ? ['Mindre enn du pleier', MOT[0], 'Mer enn du pleier'][d.m + 1] : MOT[d.m]}. Vanlig: ${van}`}</Tx> : null}</View>;
}

function Innhold({ p, h, na, l }: Ferdig) {
  const r = regnForm(h, l, na), f = form(p);
  if (!r) return h.dag.hvilepuls || l.length ? <KobleTil p={p} ikon={U.ikon} hva="Blir kjent med deg" hvordan="Setningen kommer når klokka har målt søvn og hvilepuls i en uke." /> : <Ingen p={p} ikon={U.ikon} hva="Ingen søvn eller puls ennå" />;
  const blad = (s: number) => <View style={{ width: s, height: s, borderRadius: s / 2, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Symbolet navn={U.ikon} str={s * 0.52} farge={F} /></View>;
  const to = (stor?: boolean) => <><Linje navn="Søvn" ikon="bed.double.fill" verdi={r.sovn ? tt(r.sovn.v) : 'Ikke målt'} d={r.sovn} van={r.sovn?.u && tt(r.sovn.u.midt)} stor={stor} /><Linje navn="Hvilepuls" ikon="heart.fill" verdi={r.puls ? `${nb(r.puls.v)}\u00a0slag/min` : 'Ikke målt'} d={r.puls} van={r.puls?.u && nb(r.puls.u.midt)} stor={stor} /></>;
  const skala = look(p, 'merke') === 'graf', kilde = <Tx str={15} svak>Bygger på klokka</Tx>;
  if (p.stor) return <Kolonner><Kolonne fast><View style={{ flex: 1, justifyContent: 'center', gap: 18 }}>{blad(150)}<Tx str={56} vekt="800">{r.kort}</Tx><Tx str={27}>{r.setning}</Tx></View></Kolonne><Kolonne fast del={1.2}><View style={{ flex: 1, justifyContent: 'space-evenly' }}>{to(true)}</View><Bygger tekst="Bygger bare på det klokka har målt, mot det vanlige for deg de siste fire ukene. Du kjenner best selv hvordan du har det." /></Kolonne></Kolonner>;
  if (f === 'liten') return skala ? <View style={{ flex: 1, justifyContent: 'space-evenly' }}>{to()}</View> : <Rad stil={{ flex: 1, gap: 12 }}>{blad(64)}<View style={{ flex: 1, gap: 1 }}><Tx str={21} vekt="800">{r.kort}</Tx><Tx str={15}>{r.setning}</Tx>{kilde}</View></Rad>;
  if (f === 'bred') return <Rad stil={{ flex: 1, gap: 22 }}>{skala ? null : blad(100)}<View style={{ flex: 1, gap: 3 }}><Tx str={28} vekt="800">{r.kort}</Tx><Tx str={17}>{r.setning}</Tx>{kilde}</View><View style={{ flex: 1, gap: 12 }}>{to()}</View></Rad>;
  if (f === 'midt') return <Rad stil={{ flex: 1, gap: 28 }}><View style={{ flex: 1, gap: 8 }}>{blad(100)}<Tx str={38} vekt="800">{r.kort}</Tx><Tx str={20}>{r.setning}</Tx>{kilde}</View><View style={{ flex: 1, gap: 34 }}>{skala ? to(true) : to()}</View></Rad>;
  return <View style={{ flex: 1, justifyContent: 'space-evenly', gap: 8 }}>{skala && p.h < 3 ? null : blad(p.h > 2 ? 130 : 60)}<View style={{ gap: 5 }}><Tx str={30} vekt="800">{r.kort}</Tx><Tx str={18}>{r.setning}</Tx>{kilde}</View><View style={{ gap: 14 }}>{to()}</View></View>;
}
export const formen: FlisType = {
  type: 'helse-form', navn: 'Formen i dag', ikon: U.ikon, farge: U.farge, under: 'Én rolig setning ut fra søvn og hvilepuls', kategori: 'Hjemme', b: 1, h: 1, populær: 64, kunTor: true, kunNaer: true, kilder: ['helse'],
  valg: [utseende(['merke', 'Setningen'], ['graf', 'Søvn og puls på skala'])], Flis: medHelse(U, 'Én rolig setning om dagen', Innhold),
};
