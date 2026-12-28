import { useEffect, useRef, useState } from 'react';
import { ScrollView } from 'react-native';
import type { FlisProps, FlisType } from './typer';
import { NEON, SKREVNE, skrevet } from './huske';
import { Bakbilde, FELLES_VALG, Felt, FONT, glod, Kn, Krymp, Ramme, Skjold, type Stil, tekstValg, tone, Tx } from './kjente2/verktoy';

const FARGE = '#8A6A00';

function Notat(p: FlisProps) {
  const tekst = tekstValg(p.valg.tekst), look = tekstValg(p.valg.utseende, 'farge'), f = tekstValg(p.valg.farge, FARGE), bilde = tekstValg(p.valg.bilde);
  // Et tomt notat er et skrivefelt med en gang. Det blir stående åpent til han er ferdig, også når lagringen har kommet.
  const [skriver, settSkriver] = useState(!tekst);
  const venter = useRef<string | null>(null), ur = useRef<ReturnType<typeof setTimeout>>(undefined), lagre = useRef(p.settValg);
  lagre.current = p.settValg;
  const skyll = () => { clearTimeout(ur.current); if (venter.current !== null) { lagre.current({ tekst: venter.current }); venter.current = null; } };
  const ferdig = () => { const v = venter.current ?? tekst; skyll(); settSkriver(!v.trim()); };
  useEffect(() => skyll, []);
  useEffect(() => { ferdig(); }, [p.stor]);
  const skriften = { hand: FONT.hand, serif: FONT.serif, maskin: FONT.maskin }[tekstValg(p.valg.skriften)];
  const stil: Stil = skrevet(look) ?? (look === 'tradisjonell' ? { slag: 'system' } : look === 'lapp' ? { slag: 'papir', farge: '#FFF08A' } : { slag: 'farge', farger: [f, tone(f, 1.12, 14)] });
  const neon = look === 'neon' ? glod(NEON) : undefined, v = look === 'farge' || look === 'tradisjonell' ? '500' : '600';
  return (
    <Ramme p={p} stil={stil} aksent={look === 'tradisjonell' ? f : undefined} ikon="note.text" tittel="Notat" skrift={skriften} luft={look === 'tavle' ? 20 : 16} bak={bilde ? <Bakbilde adresse={bilde} mork={0.55} /> : undefined}
      hoyre={p.stor ? <Kn tekst={skriver ? 'Ferdig' : 'Skriv'} ikon={skriver ? 'checkmark' : 'pencil'} sterk trykk={() => { if (skriver) ferdig(); else settSkriver(true); }} /> : undefined}>
      {skriver ? (
        <Skjold stil={{ flex: 1 }}><Felt str={p.stor ? 32 : 21} multiline autoFocus={p.stor && !!tekst} defaultValue={tekst} placeholder="Skriv noe her" accessibilityLabel="Notatet" onBlur={ferdig} onChangeText={(x) => { venter.current = x; clearTimeout(ur.current); ur.current = setTimeout(skyll, 500); }} style={{ flex: 1, textAlignVertical: 'top', padding: p.stor ? 18 : 12 }} /></Skjold>
      ) : p.stor ? <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ paddingVertical: 10 }}><Tx str={tekst.length < 160 ? 46 : 30} v={v} stil={neon}>{tekst}</Tx></ScrollView>
        : <Krymp tekst={tekst} storrelser={p.h > 1 || p.b > 1 ? [44, 36, 30, 26, 22, 19, 17] : [30, 26, 22, 19, 17]} v={v} stil={neon} maksimer={p.maksimer} />}
    </Ramme>
  );
}

export const notat: FlisType = {
  type: 'notat', navn: 'Notat', ikon: 'note.text', farge: FARGE, under: 'En tekst som blir stående', kategori: 'Mat og lister', b: 1, h: 1, populær: 74,
  kilder: [], Flis: Notat,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'farge', mulige: [{ v: 'farge', navn: 'Farget' }, { v: 'tradisjonell', navn: 'Rolig' }, { v: 'lapp', navn: 'Gul lapp' }, ...SKREVNE] },
    { id: 'tekst', navn: 'Tekst', slag: 'tekst', hint: 'Skriv her', flere: true },
    { id: 'skriften', navn: 'Skrifttype', slag: 'ett', standard: '', mulige: [{ v: '', navn: 'Som utseendet' }, { v: 'hand', navn: 'Håndskrift' }, { v: 'serif', navn: 'Bok' }, { v: 'maskin', navn: 'Skrivemaskin' }] },
    { id: 'bilde', navn: 'Bilde bak', slag: 'bilde' },
    ...FELLES_VALG,
  ],
};
