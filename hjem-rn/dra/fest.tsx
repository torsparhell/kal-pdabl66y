import { type ReactNode, useEffect, useState, useSyncExternalStore } from 'react';
import { Pressable, StyleSheet, TextInput, View } from 'react-native';
import { Knp, TarTrykk, Tx, useToner } from '../egne/deler';
import { Ikon } from '../felles';
import { festEpost, lagGjoremal, lesFestet, lyttFestet, type NaarLaast, settFestet, type Ting } from './ting';
import { useVeggen, veggen } from './vegg';

const LAASTVALG: { v: NaarLaast; navn: string }[] = [{ v: 'skjul', navn: 'Skjul innholdet' }, { v: 'litt', navn: 'Vis bare tittelen min' }, { v: 'alltid', navn: 'Vis alltid' }];

/** Hva som vises når veggen er låst eller dere har besøk */
export function LaastValg({ valgt, velg }: { valgt: NaarLaast; velg: (v: NaarLaast) => void }) {
  const t = useToner();
  return (
    <View style={{ gap: 8 }}>
      <Tx svak style={{ fontSize: 16, fontWeight: '600' }}>Når veggen er låst eller dere har besøk</Tx>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>
        {LAASTVALG.map((l) => {
          const p = l.v === valgt;
          return (
            <Pressable key={l.v} onPress={() => velg(l.v)} accessibilityRole="radio" accessibilityState={{ selected: p }} accessibilityLabel={l.navn} style={({ pressed }) => [st.valg, { backgroundColor: p ? t.sterk : t.bunn }, pressed && { opacity: 0.6 }]}>
              {p ? <Ikon navn="checkmark" str={16} farge={t.paaSterk} /> : null}
              <Tx style={{ fontSize: 17, fontWeight: '600', color: p ? t.paaSterk : t.tekst }}>{l.navn}</Tx>
            </Pressable>
          );
        })}
      </View>
    </View>
  );
}
/** Tittelen Tor gir e-posten. Bare hans egne ord lagres, aldri emnet. */
export function TittelFelt({ verdi, sett, ferdig }: { verdi: string; sett: (s: string) => void; ferdig?: () => void }) {
  const t = useToner();
  return <TextInput value={verdi} onChangeText={sett} onBlur={ferdig} onSubmitEditing={ferdig} maxLength={60} placeholder="Egen tittel, hvis du vil" placeholderTextColor={t.svak} returnKeyType="done" accessibilityLabel="Egen tittel" style={[st.felt, { color: t.tekst, backgroundColor: t.bunn }]} />;
}

/** Etter at e-posten er festet: angre, og et valg han kan ta eller la være. Forsvinner av seg selv. */
export function FestetBoble() {
  const f = useSyncExternalStore(lyttFestet, lesFestet);
  return f ? <Boble key={f.id} id={f.id} angre={f.angre} /> : null;
}
function Boble({ id, angre }: { id: string; angre?: () => void }) {
  const [valgt, settValgt] = useState<NaarLaast>('skjul'), [tittel, settTittel] = useState('');
  const skriv = (s: string) => { settTittel(s); veggen()?.settValg(id, { tittel: s.trim() }); };
  // Hvert trykk gir ny tid. Mens tittelen skrives, står den lenger.
  useEffect(() => { const u = setTimeout(() => settFestet(null), valgt === 'litt' ? 20000 : 8000); return () => clearTimeout(u); }, [valgt, tittel]);
  return (
    <View style={st.boble}>
      <TarTrykk stil={{ gap: 12 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10 }}>
          <Ikon navn="pin.fill" str={18} /><Tx style={{ flex: 1, fontSize: 18, fontWeight: '700' }}>E-posten er festet på veggen</Tx>
          {angre ? <Knp tekst="Angre" ikon="arrow.uturn.backward" trykk={() => { angre(); settFestet(null); }} /> : null}
        </View>
        <LaastValg valgt={valgt} velg={(v) => { settValgt(v); veggen()?.settValg(id, { naarLaast: v }); }} />
        {valgt === 'litt' ? <TittelFelt verdi={tittel} sett={skriv} /> : null}
      </TarTrykk>
    </View>
  );
}

/** De samme handlingene som draging gir, som synlige knapper i den store visningen. Virker også når draging er av. */
export function TingKnapper({ ting, foran, etter, festetAlt }: { ting: Ting; foran?: ReactNode; etter?: ReactNode; festetAlt?: boolean }) {
  const vegg = useVeggen();
  const [svar, settSvar] = useState<{ tekst: string; angre?: () => void } | null>(null), [jobber, settJobber] = useState(false);
  useEffect(() => { if (!svar) return; const u = setTimeout(() => settSvar(null), 6000); return () => clearTimeout(u); }, [svar]);
  const gjoremal = async () => {
    settJobber(true);
    const s = await lagGjoremal(ting);
    settJobber(false);
    settSvar(s.ok ? { tekst: 'Ligger i Gjøreliste', angre: s.angre } : { tekst: s.feil ?? 'Det gikk ikke' });
  };
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 10 }}>
      {foran}
      {ting.slag !== 'epost' && ting.slag !== 'avtale' ? null : svar ? <><Tx style={{ fontSize: 17, fontWeight: '600' }}>{svar.tekst}</Tx>{svar.angre ? <Knp tekst="Angre" ikon="arrow.uturn.backward" trykk={() => { svar.angre?.(); settSvar(null); }} /> : null}</>
        : <Knp tekst="Lag gjøremål" ikon="checkmark.circle" av={jobber} trykk={gjoremal} />}
      {ting.slag === 'epost' && vegg && !festetAlt ? <Knp tekst="Fest på veggen" ikon="pin.fill" trykk={() => festEpost(ting)} /> : null}
      {etter}
    </View>
  );
}

const st = StyleSheet.create({
  valg: { flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 44, paddingHorizontal: 16, borderRadius: 22 },
  felt: { minHeight: 48, borderRadius: 18, paddingHorizontal: 16, fontSize: 19, fontFamily: 'ui-rounded' },
  boble: { position: 'absolute', bottom: 22, alignSelf: 'center', width: '92%', maxWidth: 600, padding: 16, borderRadius: 28, borderCurve: 'continuous', backgroundColor: 'rgba(44,44,46,.97)' },
});
