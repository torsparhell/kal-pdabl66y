import { type ReactNode, useEffect, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import type { FlisProps, FlisType } from './typer';
import { SKREVNE, skrevet } from './huske';
import { dagnokkel, FELLES_VALG, Felt, glod, HeleRader, iKolonner, Ikon, Kn, paa, Person, Ramme, Skjold, type Stil, st, Symbolknapp, tekstValg, tone, trykkLett, Tx, UKEDAG, useAngre, useBlekk, useNa } from './kjente2/verktoy';

type Rad = { id: string; tekst: string; ferdig: boolean; hvem?: string };
const FARGE = '#1F7A4D';
const nyId = () => Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
const MALER: { navn: string; ikon: string; punkter: string[] }[] = [
  { navn: 'Pakkeliste', ikon: 'airplane', punkter: ['Lader', 'Tannbørste', 'Undertøy', 'Ytterjakke', 'Bok', 'Medisiner'] },
  { navn: 'Husarbeid', ikon: 'sparkles', punkter: ['Støvsuge', 'Vaske badet', 'Rydde kjøkkenet', 'Ta ut søppel'] },
  { navn: 'Før gjester', ikon: 'person.2.fill', punkter: ['Rydde gangen', 'Rene håndklær', 'Kaffe og te', 'Kjøle drikke'] },
  { navn: 'Før vi reiser bort', ikon: 'house.fill', punkter: ['Slå av lys', 'Senke varmen', 'Tømme søppel', 'Mat til Monster'] },
];
/** Nøkkelen for dagen eller uka vi er i. Uka begynner på dagen han har valgt. */
function periode(na: number, slag: string, start: number) {
  const d = new Date(na);
  if (slag === 'uke') d.setDate(d.getDate() - ((d.getDay() - start + 7) % 7));
  return dagnokkel(d);
}

function Liste(p: FlisProps) {
  const rader = (Array.isArray(p.valg.rader) ? p.valg.rader : []) as Rad[];
  const { vis, bobla } = useAngre();
  const [ny, settNy] = useState(''), [skriver, settSkriver] = useState(false);
  const na = useNa(60000);
  const look = tekstValg(p.valg.utseende, 'farge'), f = tekstValg(p.valg.farge, FARGE), hvem = paa(p.valg.hvem);
  const lagre = (r: Rad[]) => p.settValg({ rader: r });
  // Lista begynner på nytt av seg selv. Samme svar på alle skjermene, så det gjør ikke noe om to gjør det samtidig.
  const nullstill = tekstValg(p.valg.nullstill, 'aldri'), naa = nullstill === 'aldri' ? '' : periode(na, nullstill, Number(tekstValg(p.valg.ukestart, '1')));
  useEffect(() => { if (naa && naa !== p.valg.nullstilt) p.settValg({ nullstilt: naa, ...(p.valg.nullstilt ? { rader: rader.map((r) => ({ ...r, ferdig: false })) } : {}) }); }, [naa]);
  const leggTil = () => { const t = ny.trim(); settNy(''); if (t) lagre([...rader, { id: nyId(), tekst: t, ferdig: false }]); };
  const kryss = (r: Rad) => { trykkLett(); lagre(rader.map((x) => (x.id === r.id ? { ...x, ferdig: !x.ferdig } : x))); };
  const slett = (r: Rad) => { lagre(rader.filter((x) => x.id !== r.id)); vis(`${r.tekst} er slettet`, () => lagre(rader)); };
  const HVEM = ['', 'Tor', 'Elisabeth'];
  const bytt = (r: Rad) => lagre(rader.map((x) => (x.id === r.id ? { ...x, hvem: HVEM[(HVEM.indexOf(x.hvem ?? '') + 1) % 3] || undefined } : x)));
  const stil: Stil = skrevet(look) ?? (look === 'tradisjonell' ? { slag: 'system' } : { slag: 'farge', farger: [f, tone(f, 1.12, 14)] });
  const igjen = rader.filter((r) => !r.ferdig).length;
  const rad = (r: Rad, str = 21) => <Punkt r={r} str={str} hvem={hvem} stor={p.stor} neon={look === 'neon'} kryss={() => kryss(r)} slett={() => slett(r)} bytt={() => bytt(r)} />;
  // Lav flis har ikke plass til både rader og felt: der åpner pluss feltet
  const kol = p.b > 1 && rader.length > 1 ? 2 : 1, visFelt = p.stor || p.h > 1 || skriver || !rader.length;
  const punkter = iKolonner(rader, kol, (r) => rad(r));
  if (rader.length && !igjen && p.h > 1) punkter.push({ id: 'ferdig', rad: <Tx str={20} v="700" stil={{ paddingTop: 6 }}>Alt er gjort!</Tx> });
  const hoy = p.h > 1 || p.stor;
  const maler = (
    <View style={{ gap: 8, flex: 1 }}><Tx str={18} svak>{hoy ? 'Begynn med en ferdig liste, eller skriv din egen' : 'Skriv det første punktet'}</Tx>
      {hoy ? <View style={st.brikker}>{MALER.map((m) => <Kn key={m.navn} tekst={m.navn} ikon={m.ikon} trykk={() => p.settValg({ rader: m.punkter.map((tekst, i) => ({ id: nyId() + i, tekst, ferdig: false })), ...(tekstValg(p.valg.navn) ? {} : { navn: m.navn }) })} />)}</View> : null}
    </View>
  );
  const halv = Math.max(4, Math.ceil(rader.length / 2));
  return (
    <Ramme p={p} stil={stil} aksent={look === 'tradisjonell' ? f : undefined} ikon="checklist" tittel="Liste" under={bobla} luft={look === 'tavle' ? 20 : 16}
      hoyre={rader.length ? <View style={[st.rad, { gap: 18 }]}><Tx str={16} v="700" svak tall>{`${rader.length - igjen} av ${rader.length}`}</Tx>{visFelt && !skriver ? null : <View style={{ paddingRight: 6 }}><Symbolknapp ikon={skriver ? 'checkmark' : 'plus'} navn={skriver ? 'Ferdig' : 'Legg til'} trykk={() => { leggTil(); settSkriver(!skriver); }} /></View>}</View> : undefined}>
      {!rader.length ? maler : p.stor ? (
        <ScrollView style={{ flex: 1 }} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
          <Framdrift andel={(rader.length - igjen) / rader.length} />
          <View style={{ flexDirection: 'row', gap: 30, paddingTop: 10 }}>{[0, 1].map((i) => <View key={i} style={{ flex: 1 }}>{rader.slice(i * halv, i ? undefined : halv).map((r) => <View key={r.id}>{rad(r, rader.length < 13 ? 30 : 23)}</View>)}</View>)}</View>
          {!igjen ? <Tx str={28} v="800" stil={{ paddingTop: 10 }}>Alt er gjort!</Tx> : null}
        </ScrollView>
      ) : skriver && p.h === 1 ? <View style={{ flex: 1 }} /> : <HeleRader rader={punkter} maksimer={p.maksimer} resten={(n) => `og ${Math.max(1, rader.length - (punkter.length - n) * kol)} til`} />}
      {visFelt ? <Skjold stil={st.rad}>
        <Felt value={ny} onChangeText={settNy} onSubmitEditing={leggTil} onBlur={leggTil} submitBehavior="submit" placeholder="Legg til" autoFocus={skriver} returnKeyType="done" accessibilityLabel="Legg til i lista" style={{ flex: 1 }} />
        {p.stor && rader.some((r) => r.ferdig) ? <Kn tekst="Fjern kryssene" ikon="arrow.counterclockwise" trykk={() => { lagre(rader.map((r) => ({ ...r, ferdig: false }))); vis('Alle kryssene er borte', () => lagre(rader)); }} /> : null}
      </Skjold> : null}
    </Ramme>
  );
}

function Framdrift({ andel }: { andel: number }) { const b = useBlekk(); return <View style={{ height: 10, borderRadius: 5, backgroundColor: b.felt, overflow: 'hidden' }}><View style={{ width: `${andel * 100}%`, height: 10, borderRadius: 5, backgroundColor: b.mork ? '#7BE3A5' : '#2E9E4F' }} /></View>; }

function Punkt({ r, str, hvem, stor, neon, kryss, slett, bytt }: { r: Rad; str: number; hvem: boolean; stor: boolean; neon: boolean; kryss: () => void; slett: () => void; bytt: () => void }) {
  const b = useBlekk();
  return (
    <View style={st.rad}>
      <Pressable accessibilityRole="checkbox" accessibilityState={{ checked: r.ferdig }} accessibilityLabel={r.tekst} onPress={kryss} style={({ pressed }) => [{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44, paddingVertical: 3 }, pressed && { opacity: 0.6 }]}>
        <Ikon navn={r.ferdig ? 'checkmark.circle.fill' : 'circle'} str={str * 1.22} farge={r.ferdig ? b.svak : neon ? b.aksent : b.blekk} />
        <Tx str={str} stil={[{ flex: 1 }, r.ferdig && { textDecorationLine: 'line-through' }, neon && !r.ferdig && glod(b.aksent)]} svak={r.ferdig}>{r.tekst}</Tx>
      </Pressable>
      {stor && hvem ? <Pressable onPress={bytt} accessibilityRole="button" accessibilityLabel={`Bytt hvem som gjør ${r.tekst}`} style={{ width: 44, height: 44, alignItems: 'center', justifyContent: 'center' }}>{r.hvem ? <Person navn={r.hvem} str={32} /> : <Ikon navn="person.crop.circle" str={28} farge={b.svak} />}</Pressable> : hvem && r.hvem ? <Person navn={r.hvem} /> : null}
      {stor ? <View style={{ paddingHorizontal: 8 }}><Symbolknapp ikon="minus.circle" navn={`Slett ${r.tekst}`} farge={b.svak} trykk={slett} /></View> : null}
    </View>
  );
}

export const liste: FlisType = {
  type: 'liste', navn: 'Liste', ikon: 'checklist', farge: FARGE, under: 'Egen liste med ferdige maler', kategori: 'Mat og lister', b: 1, h: 3, populær: 80,
  kilder: [], Flis: Liste,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'farge', mulige: [{ v: 'farge', navn: 'Farget' }, { v: 'tradisjonell', navn: 'Rolig' }, ...SKREVNE] },
    { id: 'nullstill', navn: 'Begynn på nytt', slag: 'ett', standard: 'aldri', mulige: [{ v: 'aldri', navn: 'Aldri' }, { v: 'dag', navn: 'Hver dag' }, { v: 'uke', navn: 'Hver uke' }] },
    { id: 'ukestart', navn: 'Uka begynner på', slag: 'ett', standard: '1', mulige: [1, 2, 3, 4, 5, 6, 0].map((n) => ({ v: String(n), navn: UKEDAG[n] })) },
    { id: 'hvem', navn: 'Hvem gjør hva', slag: 'bryter', standard: false },
    ...FELLES_VALG,
  ],
};
