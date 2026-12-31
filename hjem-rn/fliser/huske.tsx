import { feir, GlidUt, Hake } from '../kryss';
import type { ReactNode } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { type Punkt, useKilde } from './data';
import { RULLVALG, useRull } from './rulleliste';
import type { FlisProps, FlisType } from './typer';
import { dagerMellom, dagnokkel, erMer, FELLES_VALG, fristTekst, FYLL, glod, iKolonner, Ikon, Liste, paa, Person, Ramme, type Stil, Symbolknapp, tekstValg, Tomt, Tx, useAngre, useBlekk, useBorte, useNa, Vent } from './kjente2/verktoy';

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
  const rader = alle.map((r, i) => ({ r, i })).sort((a, b) => (a.r.frist ?? '9').localeCompare(b.r.frist ?? '9') || a.i - b.i).map((x) => x.r)
    .filter((r) => p.stor || vis === 'alle' || (!!r.frist && dagerMellom(idag, r.frist) <= (vis === 'idag' ? 0 : 6)));
  const vist = borte.vis(rader, 'vist');
  const mer = erMer(p, ['tradisjonell', 'livlig']);
  const rull = useRull(p.valg);
  const kryss = async (r: Husk) => { if (!borte.ta(r.id)) return; const s = await gjor('huskeliste.kryss', { id: r.id }, 'Krysset av'); if (!s.ok) borte.tilbake(r.id); };
  const stil: Stil = skrevet(look) ?? (look === 'livlig' ? { slag: 'farge', farger: ['#244057', '#40708C'] } : { slag: 'system' });
  const rad = (r: Husk, str = 22) => <Rad ut={borte.erPaa(r.id)} r={r} lav={mer && p.h === 1 && !p.stor} str={str} idag={idag} hvem={paa(p.valg.hvem)} trykk={() => kryss(r)} neon={look === 'neon'} />;
  const tom = vis === 'alle' || p.stor ? 'Ingenting å huske.' : vis === 'idag' ? 'Ingenting å huske i dag.' : 'Ingenting å huske denne uka.';
  let inni: ReactNode;
  if (k.status !== 'klar') inni = <Vent kilde={k} navn="huskelista" koble="huskeliste" ikon="pin.fill" tekst="Det dere må huske, det som haster øverst" p={p} />;
  else if (!vist.length) inni = <Tomt tekst={tom} />;
  else if (p.stor) inni = <Stor rader={vist} idag={idag} rad={rad} h={p.hoyde - 60} />;
  else {
    inni = <Liste rader={iKolonner(vist, p.b > 1 && mer ? 2 : 1, (r) => rad(r))} rull={rull} />;
  }
  return (
    <Ramme p={p} stil={stil} aksent={look === 'tradisjonell' ? '#8E8E93' : undefined} ikon="pin.fill" tittel={rader.length ? `Huskeliste · ${rader.length}` : 'Huskeliste'} under={bobla} luft={look === 'tavle' ? 20 : 16}
      hoyre={k.status === 'klar' ? <Symbolknapp ikon="plus" navn="Legg til noe å huske" trykk={() => gjor('huskeliste.ny', {})} /> : undefined}>
      {inni}
    </Ramme>
  );
}

function Rad({ r, lav, str, idag, hvem, trykk, neon, ut }: { ut: boolean; r: Husk; lav: boolean; str: number; idag: string; hvem: boolean; trykk: () => void; neon: boolean }) {
  const b = useBlekk();
  const sen = !!r.frist && r.frist < idag;
  const under = [r.frist && r.frist !== idag ? fristTekst(r.frist, idag) : '', r.gjentas ?? ''].filter(Boolean).join(' · ');
  return (
    <GlidUt ut={ut}><Pressable onPress={(e) => { if (!ut) feir(e); trykk(); }} accessibilityRole="checkbox" accessibilityState={{ checked: ut }} accessibilityLabel={`Kryss av ${r.tekst}`}
      style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44, paddingVertical: 2 }, pressed && { opacity: 0.5 }]}>
      <Hake paa={ut}><Ikon navn={ut ? 'checkmark.circle.fill' : 'circle'} str={str * 1.08} farge={ut ? '#34C759' : neon ? NEON : b.svak} /></Hake>
      <View style={{ flex: 1 }}>
        <Tx str={str} v="500" stil={neon ? glod(NEON) : undefined}>{r.tekst}</Tx>
        {under && !lav ? <Tx str={15} v="500" svak={!sen} farge={sen ? (b.mork ? '#FFB340' : '#B25E00') : undefined}>{under}</Tx> : null}
      </View>
      {/* Lav flis: datoen på samme linje, så to rader får plass */}
      {r.frist && r.frist !== idag && lav ? <Tx str={15} v="600" svak={!sen} farge={sen ? (b.mork ? '#FFB340' : '#B25E00') : undefined}>{fristTekst(r.frist, idag)}</Tx> : null}
      {hvem && r.av ? <Person navn={r.av} /> : null}
    </Pressable></GlidUt>
  );
}

/** Maksimert: bolker etter når det skal skje. De deler hele flata, og skriften vokser med plassen. */
function Stor({ rader, idag, rad, h }: { rader: Husk[]; idag: string; rad: (r: Husk, str?: number) => ReactNode; h: number }) {
  const b = useBlekk(), n = (r: Husk) => (r.frist ? dagerMellom(idag, r.frist) : Infinity);
  const deler = [
    { navn: 'I dag', ikon: 'sun.max.fill', rader: rader.filter((r) => n(r) <= 0) }, { navn: 'De neste dagene', ikon: 'calendar', rader: rader.filter((r) => n(r) > 0 && n(r) < 7) },
    { navn: 'Senere', ikon: 'clock.fill', rader: rader.filter((r) => n(r) >= 7 && n(r) < Infinity) }, { navn: 'Uten dato', ikon: 'pin.fill', rader: rader.filter((r) => n(r) === Infinity) },
  ].filter((d) => d.rader.length), rekker = Array.from({ length: Math.ceil(deler.length / 2) }, (_, i) => deler.slice(i * 2, i * 2 + 2)), bh = (h - (rekker.length - 1) * 14) / rekker.length;
  return (
    <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false} contentContainerStyle={{ minHeight: h, gap: 14 }}>
      {rekker.map((r, i) => <View key={i} style={{ flexGrow: 1, minHeight: bh, flexDirection: 'row', gap: 14 }}>{r.map((d) => { const m = Math.max(...r.map((x) => x.rader.length)), str = Math.max(22, Math.min(38, (bh - 80) / m / 1.75)); return (
        <View key={d.navn} style={{ flex: 1, backgroundColor: b.felt, borderRadius: 22, borderCurve: 'continuous', padding: 18, gap: 10 }}>
          <View style={{ flexDirection: 'row', gap: 10, alignItems: 'center' }}><Ikon navn={d.ikon} str={24} farge={b.blekk} /><Tx str={26} v="800">{d.navn}</Tx></View>
          {d.rader.map((x) => <View key={x.id}>{rad(x, str)}</View>)}
        </View>
      ); })}</View>)}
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
    RULLVALG, FYLL, ...FELLES_VALG,
  ],
};
