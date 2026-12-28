import type { ReactNode } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { type Punkt, useKilde } from './data';
import type { FlisProps, FlisType } from './typer';
import { dagerMellom, dagnokkel, FELLES_VALG, fristTekst, glod, HeleRader, Ikon, paa, Person, Ramme, type Stil, Symbolknapp, tekstValg, Tomt, Tx, useAngre, useBlekk, useBorte, useNa, Vent } from './kjente2/verktoy';

type Husk = Punkt & { gjentas?: string };
export const NEON = '#FF5FC1';
/** De fire skrevne utseendene er like på huskeliste, egne lister og notat */
export const skrevet = (look: string): Stil | null => (look === 'tavle' ? { slag: 'tavle' } : look === 'papir' ? { slag: 'papir', farge: '#FFF6D6' } : look === 'neon' ? { slag: 'neon', farge: NEON } : null);
export const SKREVNE = [{ v: 'tavle', navn: 'Tavle' }, { v: 'papir', navn: 'Papir' }, { v: 'neon', navn: 'Neonskilt' }];

function Huske(p: FlisProps) {
  const k = useKilde('huskeliste');
  const idag = dagnokkel(useNa(60000));
  const { gjor, bobla } = useAngre();
  const look = tekstValg(p.valg.utseende, 'tradisjonell');
  const alle = ((k.data ?? []) as Husk[]).filter((r) => !r.ferdig);
  const borte = useBorte(alle.map((r) => r.id));
  const vis = tekstValg(p.valg.vis, 'alle');
  const rader = alle.filter((r) => !borte.erBorte(r.id)).map((r, i) => ({ r, i })).sort((a, b) => (a.r.frist ?? '9').localeCompare(b.r.frist ?? '9') || a.i - b.i).map((x) => x.r)
    .filter((r) => p.stor || vis === 'alle' || (!!r.frist && dagerMellom(idag, r.frist) <= (vis === 'idag' ? 0 : 6)));
  const kryss = async (r: Husk) => { borte.ta(r.id); const s = await gjor('huskeliste.kryss', { id: r.id }, 'Krysset av'); if (!s.ok) borte.tilbake(r.id); };
  const stil: Stil = skrevet(look) ?? (look === 'livlig' ? { slag: 'farge', farger: ['#244057', '#40708C'] } : { slag: 'system' });
  const rad = (r: Husk, str = 22) => <Rad r={r} lav={p.h === 1 && !p.stor} str={str} idag={idag} hvem={paa(p.valg.hvem)} trykk={() => kryss(r)} neon={look === 'neon'} />;
  const tom = vis === 'alle' || p.stor ? 'Ingenting å huske.' : vis === 'idag' ? 'Ingenting å huske i dag.' : 'Ingenting å huske denne uka.';
  let inni: ReactNode;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="huskelista" koble="huskeliste" ikon="pin.fill" tekst="Det dere må huske, det som haster øverst" p={p} />;
  else if (!rader.length) inni = <Tomt tekst={tom} />;
  else if (p.stor) inni = <Stor rader={rader} idag={idag} rad={rad} />;
  else {
    const kol = p.b > 1 && rader.length > 1 ? 2 : 1, par = Array.from({ length: Math.ceil(rader.length / kol) }, (_, i) => rader.slice(i * kol, i * kol + kol));
    inni = <HeleRader maksimer={p.maksimer} resten={(n) => `og ${rader.length - (par.length - n) * kol} til`}
      rader={par.map((x) => ({ id: x[0].id, rad: <View style={{ flexDirection: 'row', gap: 16 }}>{x.map((r) => <View key={r.id} style={{ flex: 1 }}>{rad(r)}</View>)}{x.length < kol ? <View style={{ flex: 1 }} /> : null}</View> }))} />;
  }
  return (
    <Ramme p={p} stil={stil} aksent={look === 'tradisjonell' ? '#8E8E93' : undefined} ikon="pin.fill" tittel="Huskeliste" under={bobla} luft={look === 'tavle' ? 20 : 16}
      hoyre={k.status === 'klar' ? <Symbolknapp ikon="plus" navn="Legg til noe å huske" trykk={() => gjor('huskeliste.ny', {})} /> : undefined}>
      {inni}
    </Ramme>
  );
}

function Rad({ r, lav, str, idag, hvem, trykk, neon }: { r: Husk; lav: boolean; str: number; idag: string; hvem: boolean; trykk: () => void; neon: boolean }) {
  const b = useBlekk();
  const sen = !!r.frist && r.frist < idag;
  const under = [r.frist && r.frist !== idag ? fristTekst(r.frist, idag) : '', r.gjentas ?? ''].filter(Boolean).join(' · ');
  return (
    <Pressable onPress={trykk} accessibilityRole="checkbox" accessibilityState={{ checked: false }} accessibilityLabel={`Kryss av ${r.tekst}`}
      style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44, paddingVertical: 2 }, pressed && { opacity: 0.5 }]}>
      <Ikon navn="circle" str={str * 1.08} farge={neon ? NEON : b.svak} />
      <View style={{ flex: 1 }}>
        <Tx str={str} v="500" stil={neon ? glod(NEON) : undefined}>{r.tekst}</Tx>
        {under && !lav ? <Tx str={15} v="500" svak={!sen} farge={sen ? (b.mork ? '#FFB340' : '#B25E00') : undefined}>{under}</Tx> : null}
      </View>
      {/* Lav flis: datoen på samme linje, så to rader får plass */}
      {r.frist && r.frist !== idag && lav ? <Tx str={15} v="600" svak={!sen} farge={sen ? (b.mork ? '#FFB340' : '#B25E00') : undefined}>{fristTekst(r.frist, idag)}</Tx> : null}
      {hvem && r.av ? <Person navn={r.av} /> : null}
    </Pressable>
  );
}

/** Maksimert: fire bolker etter når det skal skje */
function Stor({ rader, idag, rad }: { rader: Husk[]; idag: string; rad: (r: Husk, str?: number) => ReactNode }) {
  const b = useBlekk();
  const n = (r: Husk) => (r.frist ? dagerMellom(idag, r.frist) : Infinity);
  const deler = [
    { navn: 'I dag', ikon: 'sun.max.fill', rader: rader.filter((r) => n(r) <= 0) }, { navn: 'De neste dagene', ikon: 'calendar', rader: rader.filter((r) => n(r) > 0 && n(r) < 7) },
    { navn: 'Senere', ikon: 'clock.fill', rader: rader.filter((r) => n(r) >= 7 && n(r) < Infinity) }, { navn: 'Uten dato', ikon: 'pin.fill', rader: rader.filter((r) => n(r) === Infinity) },
  ].filter((d) => d.rader.length);
  return (
    <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14 }}>
        {deler.map((d) => (
          <View key={d.navn} style={{ flexGrow: 1, flexBasis: '46%', backgroundColor: b.felt, borderRadius: 20, borderCurve: 'continuous', padding: 18, gap: 8, minHeight: 240 }}>
            <View style={{ flexDirection: 'row', gap: 8, alignItems: 'center', paddingBottom: 4 }}><Ikon navn={d.ikon} str={20} farge={b.blekk} /><Tx str={22} v="700">{d.navn}</Tx></View>
            {d.rader.map((r) => <View key={r.id}>{rad(r, rader.length < 11 ? 30 : 24)}</View>)}
          </View>
        ))}
      </View>
    </ScrollView>
  );
}

export const huske: FlisType = {
  type: 'huske', navn: 'Huskeliste', ikon: 'pin.fill', farge: '#40708C', under: 'Det dere må huske, det som haster øverst', kategori: 'Mat og lister', b: 1, h: 2, populær: 84,
  kilder: ['huskeliste'], Flis: Huske,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tradisjonell', mulige: [{ v: 'tradisjonell', navn: 'Rolig' }, { v: 'livlig', navn: 'Farget' }, ...SKREVNE] },
    { id: 'vis', navn: 'Vis', slag: 'ett', standard: 'alle', mulige: [{ v: 'alle', navn: 'Alt' }, { v: 'uke', navn: 'Denne uka' }, { v: 'idag', navn: 'Bare i dag' }] },
    { id: 'hvem', navn: 'Vis hvem som skal gjøre det', slag: 'bryter', standard: false },
    ...FELLES_VALG,
  ],
};
