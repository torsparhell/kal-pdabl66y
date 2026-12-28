import { type ReactNode, useEffect, useRef, useState } from 'react';
import { ActivityIndicator, Pressable, ScrollView, StyleSheet, TextInput, View } from 'react-native';
import { Ikon } from '../felles';
import { Knp, Rund, TarTrykk, Tx, useToner } from './deler';
import { forslag, useKI } from './ki';
import { MALER } from './maler';
import { type Beskrivelse, FARGENAVN, SYMBOLER } from './skjema/skjema';
import { Tegner } from './tegner';

// «Lag din egen flis»: si eller skriv, velg mellom to levende forslag, og juster med ord etterpå. Står inne i den store flisa.
// En ferdig flis legges rett inn med ett trykk.

export const EKSEMPLER = ['Dager siden vi vasket fontenen', 'Tell turene mine i uka', 'Husarbeidet på kjøkkenet'];

/** En levende forhåndsvisning. Trykk i den rører bare forhåndsvisningen. */
function Prove({ bs, b, h, stor, livlig, skala = 1, minne }: { minne?: Record<string, unknown>; bs: Beskrivelse; b: number; h: number; stor?: boolean; livlig: boolean; skala?: number }) {
  const [valg, sett] = useState<Record<string, unknown>>(minne ?? {});
  return (
    <View style={{ width: b * skala, height: h * skala, overflow: 'hidden', borderRadius: 28 * skala }}>
      <View style={{ width: b, height: h, transform: [{ scale: skala }], transformOrigin: 'top left' }}>
        <Tegner bs={bs} bredde={b} hoyde={h} stor={!!stor} livlig={livlig} valg={valg} settValg={(e) => sett((v) => ({ ...v, ...e }))} visTittel prove />
      </View>
    </View>
  );
}

export function LagFlis({ naa, bredde, hoyde, livlig, utkast, settUtkast, ferdig, minne }: { /** Det flisa husker, så forhåndsvisningen viser ekte tall */ minne?: Record<string, unknown>;
  /** Flisa slik den er. Uten den lages en ny. */ naa?: Beskrivelse; bredde: number; hoyde: number; livlig: boolean;
  utkast: string; settUtkast: (t: string) => void; ferdig: (b: Beskrivelse) => void;
}) {
  const t = useToner(), ki = useKI();
  const [tekst, settTekst] = useState(utkast);
  const [jobber, settJobber] = useState(false), [feil, settFeil] = useState<string | null>(null), [nye, settNye] = useState<Beskrivelse[]>([]);
  // Det han skriver, lagres mens han skriver, og med en gang siden lukkes
  const venter = useRef<string | null>(null), ur = useRef<ReturnType<typeof setTimeout>>(undefined), lagre = useRef(settUtkast), runde = useRef(0);
  lagre.current = settUtkast;
  const skyll = () => { clearTimeout(ur.current); if (venter.current !== null) { lagre.current(venter.current); venter.current = null; } };
  useEffect(() => () => { runde.current = -1; skyll(); }, []);
  const skriv = (s: string) => { settTekst(s); venter.current = s; clearTimeout(ur.current); ur.current = setTimeout(skyll, 600); };
  const spor = async (onske = tekst) => {
    const o = onske.trim();
    if (!ki || !o || jobber) return;
    const nr = ++runde.current;
    settJobber(true); settFeil(null); settNye([]);
    const s = await forslag(ki, { onske: o.slice(0, 400), ...(naa ? { naa } : {}) });
    if (runde.current !== nr) return;
    settJobber(false); settNye(s.forslag); settFeil(s.feil ?? null);
  };
  const velg = (b: Beskrivelse) => { clearTimeout(ur.current); venter.current = null; settTekst(''); settNye([]); ferdig(b); };
  const lytt = async () => { try { const s = await ki!.lytt!(); if (s) { skriv(s); spor(s); } } catch (e) { settFeil(e instanceof Error ? e.message : 'Hørte ikke noe'); } };

  const kol = bredde > 900 ? 3 : bredde > 600 ? 2 : 1, malB = Math.floor((bredde - (kol - 1) * 12) / kol);
  const kb = Math.floor(bredde > 600 ? (bredde - 16) / 2 : bredde);
  const kort = (navn: string, b: Beskrivelse, knapp: string, sterk: boolean, trykk: () => void): ReactNode => (
    <View key={navn} style={{ width: kb, gap: 10 }}>
      <View style={st.rad}><Tx style={{ fontSize: 19, fontWeight: '700', flex: 1 }}>{navn}</Tx><Knp tekst={knapp} ikon={sterk ? 'checkmark' : undefined} sterk={sterk} trykk={trykk} /></View>
      <Prove bs={b} b={Math.min(kb, 350)} h={170} livlig={livlig} minne={minne} />
      <Prove bs={b} b={1060} h={660} stor skala={kb / 1060} livlig={livlig} minne={minne} />
    </View>
  );

  return (
    <TarTrykk stil={{ width: bredde, height: hoyde, gap: 12 }}>
      {ki ? (
        <View style={st.rad}>
          <TextInput value={tekst} onChangeText={skriv} onBlur={skyll} onSubmitEditing={() => spor()} submitBehavior="blurAndSubmit" returnKeyType="go" maxLength={400} placeholder={naa ? 'Hva skal være annerledes?' : 'Hva vil du ha på veggen?'} placeholderTextColor={t.svak}
            maxFontSizeMultiplier={1.2} accessibilityLabel={naa ? 'Hva skal være annerledes?' : 'Hva vil du ha på veggen?'} style={[st.felt, { flex: 1, color: t.tekst, backgroundColor: t.bunn }]} />
          {ki.lytt ? <Rund ikon="mic.fill" navn="Si det i stedet" trykk={lytt} /> : null}
          <Knp tekst={naa ? 'Vis endringen' : 'Lag to forslag'} ikon="sparkles" sterk av={!tekst.trim() || jobber} trykk={() => spor()} />
        </View>
      ) : null}
      {feil ? <View style={st.rad}><Ikon navn="exclamationmark.bubble.fill" str={20} farge={t.svak} /><Tx style={{ fontSize: 17, flex: 1 }}>{feil}</Tx>{tekst.trim() ? <Knp tekst="Prøv igjen" trykk={() => spor()} /> : null}</View> : null}
      <ScrollView style={{ flex: 1 }} contentContainerStyle={{ gap: 14, paddingBottom: 12 }} keyboardShouldPersistTaps="handled" showsVerticalScrollIndicator={false}>
        {jobber ? (
          <View style={[st.rad, { justifyContent: 'center', minHeight: 200 }]}><ActivityIndicator color={t.tekst} /><Tx style={{ fontSize: 20, fontWeight: '600' }}>{naa ? 'Endrer flisa' : 'Lager to forslag'}</Tx></View>
        ) : nye.length ? (
          <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 16 }}>
            {naa ? [kort('Slik den er nå', naa, 'Behold den', false, () => settNye([])), kort('Slik den blir', nye[0], 'Bruk den nye', true, () => velg(nye[0]))]
              : nye.map((b, i) => kort(`${i + 1}. ${b.navn}`, b, 'Velg denne', true, () => velg(b)))}
          </View>
        ) : naa ? <Rett minne={minne} bs={naa} bredde={bredde} livlig={livlig} sett={ferdig} /> : (
          <>
            {ki ? <View style={[st.rad, { flexWrap: 'wrap' }]}>{EKSEMPLER.map((e) => <Knp key={e} tekst={e} trykk={() => { skriv(e); spor(e); }} />)}</View> : null}
            <Tx style={{ fontSize: 19, fontWeight: '700' }}>{ki ? 'Eller ta en ferdig' : 'Trykk på den du vil ha'}</Tx>
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>
              {MALER.map((b) => (
                <Pressable key={b.navn} onPress={() => velg(b)} accessibilityRole="button" accessibilityLabel={`Velg ${b.navn}`} style={({ pressed }) => pressed && { opacity: 0.6 }}>
                  <View pointerEvents="none" accessibilityElementsHidden importantForAccessibility="no-hide-descendants"><Prove bs={b} b={malB} h={170} livlig={livlig} /></View>
                </Pressable>
              ))}
            </View>
          </>
        )}
      </ScrollView>
    </TarTrykk>
  );
}

/** Navn, farge og symbol rettes rett på flisa. Resten sier han med ord. */
function Rett({ bs, bredde, livlig, sett, minne }: { minne?: Record<string, unknown>; bs: Beskrivelse; bredde: number; livlig: boolean; sett: (b: Beskrivelse) => void }) {
  const t = useToner(), naa = useRef({ bs, sett }), navn = useRef(bs.navn);
  naa.current = { bs, sett };
  const lagre = () => { const n = navn.current.trim(); if (n && n !== naa.current.bs.navn) naa.current.sett({ ...naa.current.bs, navn: n }); };
  useEffect(() => lagre, []);
  const delt = bredde > 760;
  return (
    <View style={{ flexDirection: delt ? 'row' : 'column', gap: 16 }}>
      <View style={{ width: delt ? bredde - 366 : bredde, gap: 14 }}>
        <TextInput defaultValue={bs.navn} onChangeText={(s) => { navn.current = s; }} onBlur={lagre} onSubmitEditing={lagre} maxLength={40} accessibilityLabel="Navnet på flisa" style={[st.felt, { color: t.tekst, backgroundColor: t.bunn, fontWeight: '700' }]} />
        <View style={st.brikker}>
          {Object.entries(FARGENAVN).map(([n, f]) => (
            <Pressable key={n} onPress={() => sett({ ...bs, farge: n })} accessibilityRole="button" accessibilityLabel={`Fargen ${n}`} accessibilityState={{ selected: bs.farge === n }} style={[st.farge, { backgroundColor: f, borderColor: bs.farge === n ? t.tekst : t.strek }]}>
              {bs.farge === n ? <Ikon navn="checkmark" str={18} /> : null}
            </Pressable>
          ))}
        </View>
        <View style={st.brikker}>
          {Object.entries(SYMBOLER).map(([n, s]) => (
            <Pressable key={n} onPress={() => sett({ ...bs, symbol: n })} accessibilityRole="button" accessibilityLabel={`Symbolet ${n}`} accessibilityState={{ selected: bs.symbol === n }} style={[st.symbol, { backgroundColor: bs.symbol === n ? t.sterk : t.bunn }]}>
              <Ikon navn={s} str={20} farge={bs.symbol === n ? t.paaSterk : t.tekst} />
            </Pressable>
          ))}
        </View>
      </View>
      <View style={{ gap: 12 }}><Prove bs={bs} b={Math.min(350, bredde)} h={170} livlig={livlig} minne={minne} /><Prove bs={bs} b={Math.min(350, bredde)} h={350} livlig={livlig} minne={minne} /></View>
    </View>
  );
}

const st = StyleSheet.create({
  felt: { minHeight: 48, borderRadius: 20, paddingHorizontal: 18, fontSize: 20, fontFamily: 'ui-rounded' },
  rad: { flexDirection: 'row', alignItems: 'center', gap: 10 },
  brikker: { flexDirection: 'row', flexWrap: 'wrap', gap: 8 },
  farge: { width: 48, height: 48, borderRadius: 24, borderWidth: 3, alignItems: 'center', justifyContent: 'center' },
  symbol: { width: 46, height: 46, borderRadius: 14, alignItems: 'center', justifyContent: 'center' },
});
