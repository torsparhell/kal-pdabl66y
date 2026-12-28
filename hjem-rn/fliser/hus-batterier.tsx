import { useState } from 'react';
import { View } from 'react-native';
import { AltIOrden, bryter, FELLES, form, GOD, type HusEnhet, Kn, Kolonne, Kolonner, Kort, malere, Mangler, maalt, navnet, OBS, Rad, Rader, Ramme, svarer, SVARER_IKKE, tallvalg, tekstAttr, TOM, Tx, useGjor, useHus, valgt } from './hus-felles';
import type { FlisProps, FlisType } from './typer';

// Batterier som snart må byttes. Det som lades, er ikke med, og fulle batterier nevnes ikke.

const LADES = /phone|ipad|watch|mobil|telefon|klokke|macbook|laptop|nettbrett|tablet|vacuum|bilen|(^|[ ._])car([ ._]|$)/i;
export function batteriene(hus: HusEnhet[], medLadbare: boolean) {
  const stovsugere = hus.filter((e) => e.slag === 'stovsuger').map((e) => e.id.split('.')[1]);
  return malere(hus, 'battery').filter((e) => medLadbare || !(e.attr.lades === true || LADES.test(`${e.id} ${e.navn}`) || stovsugere.some((x) => e.id.includes(`.${x}_`))));
}
const navn = (e: HusEnhet) => navnet({ ...e, navn: e.navn.replace(/[\s:–-]*(batterinivå|batteri|battery( level)?)\s*$/i, '') || e.navn });
/** Målere som bare sier «lavt» gir ikke tall */
export const lavt = (e: HusEnhet, grense: number) => { const n = maalt(e); return n === undefined ? e.tilstand === 'on' || e.tilstand === 'low' : n <= grense; };
const Celle = ({ n, str }: { n?: number; str: number }) => (
  <View style={{ alignItems: 'center' }}><View style={{ width: str * 0.24, height: str * 0.08, borderTopLeftRadius: 4, borderTopRightRadius: 4, backgroundColor: 'rgba(255,255,255,.8)' }} />
    <View style={{ width: str * 0.58, height: str * 0.9, borderRadius: str * 0.14, borderWidth: Math.max(3, str * 0.05), borderColor: 'rgba(255,255,255,.8)', padding: str * 0.05, justifyContent: 'flex-end' }}><View style={{ height: `${Math.max(8, n ?? 8)}%`, borderRadius: str * 0.06, backgroundColor: (n ?? 0) > 20 ? GOD : OBS }} /></View></View>
);

function Flis(p: FlisProps) {
  const hus = useHus(), g = useGjor(hus.kilde.data), f = form(p), grense = tallvalg(p, 'grense', 15), [paaLista, settPaaLista] = useState<string[]>([]);
  const alle = batteriene(hus.alle, bryter(p, 'ladbare', false)), virker = alle.filter(svarer).sort((a, b) => (maalt(a) ?? 0) - (maalt(b) ?? 0)), maa = virker.filter((e) => lavt(e, grense)), stille = alle.filter((e): boolean => !svarer(e));
  if (virker.length && !maa.length && !p.stor && valgt<string>(p, 'tom', 'staa') === 'skjul') return null;
  const type = (e: HusEnhet) => tekstAttr(e, 'batteritype'), pst = (e: HusEnhet) => (maalt(e) === undefined ? 'Lavt' : `${Math.round(maalt(e)!)} %`);
  const handle = (e: HusEnhet) => { const tekst = type(e) ? `Batteri ${type(e)}` : `Batteri til ${navn(e).toLowerCase()}`; settPaaLista((l) => [...l, e.id]); g.kjor(`${tekst} står på handlelista`, 'handleliste.leggTil', { tekst }).then((k) => { if (!k.ok) settPaaLista((l) => l.filter((x) => x !== e.id)); }); };
  const kjop = (e: HusEnhet, liten?: boolean) => (paaLista.includes(e.id) ? <Rad><Tx str={16} vekt="700" style={{ color: GOD }}>På lista</Tx></Rad> : <Kn ikon="cart.fill" tekst={liten ? undefined : 'Til lista'} navn={`Sett batteri til ${navn(e)} på handlelista`} trykk={() => handle(e)} />);
  const rad = (e: HusEnhet) => ({ id: e.id, rad: <Rad stil={{ minHeight: 48, gap: 12 }}><Celle n={maalt(e)} str={36} /><View style={{ flex: 1 }}><Tx str={18} vekt="700">{navn(e)}</Tx>{type(e) ? <Tx str={15} svak>{type(e)}</Tx> : null}</View><Tx str={20} vekt="800" style={{ color: OBS }}>{pst(e)}</Tx>{kjop(e, p.b === 1)}</Rad> });
  const bra = (e: HusEnhet) => <Rad stil={{ minHeight: 40, gap: 12 }}><Celle n={maalt(e) ?? 100} str={28} /><Tx str={18} vekt="600" style={{ flex: 1 }}>{navn(e)}</Tx><Tx str={18} vekt="700">{maalt(e) === undefined ? 'Bra' : pst(e)}</Tx></Rad>;
  const ok = virker[0] ? `Lavest er ${navn(virker[0]).toLowerCase()}, ${pst(virker[0])}` : '';
  const inni = !alle.length ? <Mangler p={p} hus={hus} ikon="battery.75percent" hva="Batterier som snart må byttes" finner="Fant ingen batterier i Home Assistant" /> : !virker.length ? <Mangler p={p} hus={hus} ikon="battery.75percent" hva={SVARER_IKKE} finner="Ingen av målerne har kontakt" />
    : p.stor ? <Kolonner><Kolonne tittel={maa.length ? 'Bytt snart' : 'Nå'}>{maa.length ? maa.map((e) => <Kort key={e.id}>{rad(e).rad}</Kort>) : <View style={{ height: 300 }}><AltIOrden p={p} under={ok} ikon="battery.75percent" /></View>}</Kolonne>
      <Kolonne tittel="Resten">{virker.filter((e) => !maa.includes(e)).map((e) => <View key={e.id}>{bra(e)}</View>)}{stille.length ? <><Tx str={18} vekt="700" svak style={{ marginTop: 10 }}>Svarer ikke nå</Tx><Tx str={15} svak>Det kan være tomt for batteri.</Tx>{stille.map((e) => <Tx key={e.id} str={18} vekt="600">{navn(e)}</Tx>)}</> : null}</Kolonne></Kolonner>
    : !maa.length ? (p.h === 1 ? <AltIOrden p={p} under={ok} ikon="battery.75percent" /> : <><View style={{ height: 92 }}><AltIOrden p={{ ...p, h: 1 }} under={ok} ikon="battery.75percent" /></View><Rader p={p} rader={virker.map((e) => ({ id: e.id, rad: bra(e) }))} /></>)
    : f === 'liten' ? <Rad stil={{ flex: 1, gap: 16 }}><Celle n={maalt(maa[0])} str={96} /><View style={{ flex: 1, gap: 6 }}><Rad stil={{ alignItems: 'baseline' }}><Tx str={30} vekt="800" style={{ color: OBS }}>{pst(maa[0])}</Tx>{type(maa[0]) ? <Tx str={15} svak>{type(maa[0])}</Tx> : null}</Rad><Tx str={18} vekt="700">{navn(maa[0])}</Tx><Rad>{kjop(maa[0], maa.length > 1)}{maa.length > 1 ? <Kn tekst={`og ${maa.length - 1} til`} trykk={p.maksimer} /> : null}</Rad></View></Rad>
    : <Rader p={p} rader={[...maa.map(rad), ...(p.h > 1 ? virker.filter((e) => !maa.includes(e)).map((e) => ({ id: e.id, rad: bra(e) })) : [])]} />;
  return <Ramme p={p} farge={maa.length ? '#6E5516' : '#2C5F3E'} til={maa.length ? '#A07A1F' : '#3F8757'} ikon="battery.75percent" tittel="Batterier" g={g}>{inni}</Ramme>;
}

export const batterier: FlisType = {
  type: 'batterier', navn: 'Batterier', ikon: 'battery.75percent', farge: '#2C5F3E', under: 'Bare de som snart må byttes', kategori: 'Hjemme', b: 1, h: 1, populær: 55, kilder: ['hus'], Flis,
  valg: [TOM, { id: 'grense', navn: 'Si fra når det er igjen', slag: 'tall', min: 5, maks: 50, steg: 5, enhet: '%', standard: 15 }, { id: 'ladbare', navn: 'Ta med det som lades', slag: 'bryter', standard: false }, ...FELLES],
};
