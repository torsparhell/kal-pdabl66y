import { laasIkon } from '../bro';
import { useEffect, useRef, useState } from 'react';
import { Pressable, ScrollView, StyleSheet, View } from 'react-native';
import { LaastValg, TingKnapper, TittelFelt } from '../dra/fest';
import { festValg, fraPost, type NaarLaast } from '../dra/ting';
import { useVeggen } from '../dra/vegg';
import { Knp, Ramme, TarTrykk, Tx, useToner } from '../egne/deler';
import { naarTekst } from '../egne/regn';
import { Ikon } from '../felles';
import { useNa } from '../nyeFliser';
import { type Kilde, type Post, useKilde, utfor } from './data';
import type { FlisProps, FlisType } from './typer';

// Én e-post festet på veggen (Tor 28.12.2026). Lagrer bare id, konto, hans egen tittel og hva som vises når veggen er låst.
// Avsender, emne og tekst hentes hver gang og ligger aldri i databasen. Flisa svarer aldri og sender aldri noe.

const BLAA = '#1C5E9E';
type Festet = { id: string; konto: string };
type HelPost = Post & { tekst?: string };
const festet = (v: unknown): Festet | null => { const o = v as Festet | null; return o && typeof o.id === 'string' && o.id && typeof o.konto === 'string' ? { id: o.id, konto: o.konto } : null; };
const epostKilde = (p: Festet) => `epost:${p.konto}:${p.id}`;

function Epost(p: FlisProps) {
  const skjerm = useKilde('skjerm').data, post = festet(p.valg.post), livlig = p.valg.utseende !== 'tradisjonell';
  const naarLaast: NaarLaast = p.valg.naarLaast === 'alltid' || p.valg.naarLaast === 'litt' ? p.valg.naarLaast : 'skjul';
  const aapen = !!skjerm?.naer && !skjerm.besok, tittel = [p.valg.tittel, p.valg.navn].map((x) => (typeof x === 'string' ? x.trim() : '')).find(Boolean) ?? '';
  // Skjult: kilden spørres ikke engang, så innholdet finnes ikke i flisa
  if (!aapen && !(post && naarLaast === 'alltid')) return <Skjult p={p} livlig={livlig} navn={naarLaast === 'litt' && tittel ? tittel : null} besok={!!skjerm?.besok} />;
  return post ? <Vist key={epostKilde(post)} p={p} livlig={livlig} tittel={tittel} naarLaast={naarLaast} post={post} aapen={aapen} /> : <Velg p={p} livlig={livlig} />;
}

function Skjult({ p, livlig, navn, besok }: { p: FlisProps; livlig: boolean; navn: string | null; besok: boolean }) {
  return <Ramme farge={BLAA} livlig={livlig}><SkjultInni p={p} navn={navn} besok={besok} /></Ramme>;
}
/** Med besøk står det ikke at noe er skjult */
function SkjultInni({ p, navn, besok }: { p: FlisProps; navn: string | null; besok: boolean }) {
  const t = useToner(), lav = p.hoyde < 220, b = p.bredde - 32, fs = navn ? Math.max(20, Math.min(p.stor ? 60 : 34, (b * 1.5) / (navn.length * 0.56))) : 19;
  return (
    <View style={{ flex: 1, flexDirection: lav && navn ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: 12 }}>
      <Ikon navn={navn || besok ? 'envelope.fill' : 'lock.fill'} str={navn && lav ? 40 : Math.min(p.hoyde * 0.34, 110)} farge={t.sterk} />
      <Tx style={{ fontSize: fs, lineHeight: fs * 1.2, fontWeight: navn ? '800' : '600', flexShrink: 1, textAlign: lav && navn ? 'left' : 'center' }}>{navn ?? (besok ? 'E-post' : 'Festet e-post')}</Tx>
      {p.stor && !besok ? <Knp tekst="Lås opp" ikon={laasIkon()} sterk trykk={() => { utfor('skjerm.laasOpp'); }} /> : null}
    </View>
  );
}

type V = { p: FlisProps; livlig: boolean; tittel: string };
function Vist({ p, livlig, tittel, naarLaast, post, aapen }: V & { naarLaast: NaarLaast; post: Festet; aapen: boolean }) {
  const hel = useKilde(epostKilde(post)) as Kilde<HelPost>;
  const naa = useNa(60000), e = hel.data, borte = hel.status === 'klar' && !e;
  if (e && hel.status !== 'laast') return p.stor ? <Stor p={p} livlig={livlig} tittel={tittel} naarLaast={naarLaast} e={e} naa={naa} aapen={aapen} /> : <Liten p={p} livlig={livlig} tittel={tittel} e={e} naa={naa} />;
  const tekst = borte ? 'E-posten finnes ikke lenger' : hel.status === 'henter' ? 'Henter e-posten' : hel.status === 'laast' ? 'Vises når veggen er åpen' : hel.status === 'feil' ? 'Fikk ikke hentet e-posten' : 'Koble til e-posten i Brev';
  return <Ramme farge={BLAA} livlig={livlig} ikon="envelope.fill" tittel={tittel || (p.visTittel ? 'E-post' : undefined)}><View style={{ flex: 1, justifyContent: 'center', alignItems: 'flex-start', gap: 12 }}><Tx style={{ fontSize: 21, fontWeight: '600' }}>{tekst}</Tx>{borte && p.stor ? <TaBort p={p} /> : null}</View></Ramme>;
}

function Bokstav({ fra, str }: { fra: string; str: number }) {
  const t = useToner();
  return <View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: t.sterk, alignItems: 'center', justifyContent: 'center' }}><Tx maxFontSizeMultiplier={1} style={{ fontSize: str * 0.5, fontWeight: '800', color: t.sterk === '#fff' ? BLAA : t.paaSterk }}>{(fra.trim()[0] ?? '?').toUpperCase()}</Tx></View>;
}

const hoyden = (tekst: string, fs: number, b: number, lh = 1.2) => Math.ceil((tekst.length * fs * 0.56) / b) * fs * lh;
function Liten({ p, livlig, tittel, e, naa }: V & { e: HelPost; naa: number }) {
  const b = p.bredde - 32, h = p.hoyde - 32, lav = h < 200, str = lav ? 38 : 52;
  const hoved = tittel || e.emne || 'Uten emne', under = tittel ? e.emne : '';
  const rest = h - Math.max(str, 44) - 10;
  // Emnet får så stor skrift at hele står der
  const fs = [34, 30, 26, 22, 19, 17].find((s) => hoyden(hoved, s, b) <= rest * (lav ? 1 : 0.5)) ?? 16;
  const underH = under ? hoyden(under, 17, b, 1.3) + 6 : 0, etter = rest - hoyden(hoved, fs, b), visUnder = !!under && underH <= etter;
  // Utdraget vokser når flisa har plass
  const plass = etter - (visUnder ? underH : 0) - 8, us = [28, 25, 22, 20].find((s) => hoyden(e.utdrag ?? '', s, b, 1.35) <= plass) ?? 18, linjer = Math.floor(plass / (us * 1.35));
  return (
    <Ramme farge={BLAA} livlig={livlig}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 10, marginBottom: 10 }}>
        <Bokstav fra={e.fra} str={str} />
        <View style={{ flex: 1 }}><Tx style={{ fontSize: lav ? 18 : 21, lineHeight: lav ? 22 : 26, fontWeight: '700' }}>{e.fra}</Tx><Tx svak style={{ fontSize: 15, lineHeight: 20 }}>{naarTekst(e.tid, naa)}</Tx></View>
        <Ikon navn="pin.fill" str={18} farge={livlig ? 'rgba(255,255,255,.75)' : BLAA} />
      </View>
      <Tx style={{ fontSize: fs, lineHeight: fs * 1.2, fontWeight: '800' }}>{hoved}</Tx>
      {visUnder ? <Tx style={{ fontSize: 17, lineHeight: 22, marginTop: 6, fontWeight: '600' }}>{under}</Tx> : null}
      {linjer > 0 && e.utdrag ? <Tx svak numberOfLines={linjer} /* kutt-ok: forhåndsvisning av e-post, som i Mail */ style={{ fontSize: us, lineHeight: us * 1.35, marginTop: 8 }}>{e.utdrag}</Tx> : null}
    </Ramme>
  );
}

function TaBort({ p }: { p: FlisProps }) { const v = useVeggen(); return v ? <Knp tekst="Ta bort" ikon="pin.slash" trykk={() => v.taBort(p.id)} /> : null; }

function Stor({ p, livlig, tittel, naarLaast, e, naa, aapen }: V & { naarLaast: NaarLaast; e: HelPost; naa: number; aapen: boolean }) {
  const [feil, settFeil] = useState<string | null>(null), [navn, settNavn] = useState(tittel), bred = p.bredde > 760;
  const r = useRef({ navn, tittel, sett: p.settValg });
  r.current = { navn, tittel, sett: p.settValg };
  const lagre = () => { const n = r.current.navn.trim(); if (n !== r.current.tittel) r.current.sett({ tittel: n }); };
  useEffect(() => { const u = setTimeout(lagre, 600); return () => clearTimeout(u); }, [navn]);
  useEffect(() => lagre, []);
  const aapne = async () => { const s = await utfor('brev.aapne', { id: e.id, konto: e.konto }); settFeil(s.ok ? null : s.feil ?? 'Fikk ikke åpnet Brev'); };
  return (
    <Ramme farge={BLAA} livlig={livlig}>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', alignItems: 'center', gap: 14, marginBottom: 12 }}>
        <Bokstav fra={e.fra} str={56} />
        <View style={{ flexGrow: 1, flexShrink: 1, flexBasis: 200 }}><Tx style={{ fontSize: 22, fontWeight: '700' }}>{e.fra}</Tx><Tx svak style={{ fontSize: 17 }}>{naarTekst(e.tid, naa)}</Tx></View>
        {aapen ? <TingKnapper ting={{ ...fraPost(e), ...(tittel ? { tekst: tittel } : {}) }} festetAlt foran={<Knp tekst="Åpne i Brev" ikon="envelope.open.fill" sterk trykk={aapne} />} etter={<TaBort p={p} />} /> : null}
      </View>
      {feil ? <Tx style={{ fontSize: 17, fontWeight: '600', marginBottom: 8 }}>{feil}</Tx> : null}
      <Tx style={{ fontSize: 30, lineHeight: 37, fontWeight: '800', marginBottom: 12 }}>{e.emne || 'Uten emne'}</Tx>
      <ScrollView style={{ flex: 1 }} contentContainerStyle={{ paddingBottom: 12 }}><Tx style={{ fontSize: 20, lineHeight: 29, maxWidth: 860 }}>{e.tekst || e.utdrag || 'E-posten har ingen tekst'}</Tx></ScrollView>
      {aapen ? (
        <TarTrykk stil={{ flexDirection: bred ? 'row' : 'column', gap: 14, paddingTop: 12, alignItems: bred ? 'flex-end' : 'stretch' }}>
          <View style={bred ? { flex: 1 } : null}><TittelFelt verdi={navn} sett={settNavn} ferdig={lagre} /></View>
          <LaastValg valgt={naarLaast} velg={(v) => p.settValg({ naarLaast: v })} />
        </TarTrykk>
      ) : null}
    </Ramme>
  );
}

/** Lagt til uten e-post: ett trykk fester en av de nyeste */
function Velg({ p, livlig }: { p: FlisProps; livlig: boolean }) {
  const k = useKilde('post'), naa = useNa(60000), alle = k.data ?? [];
  const tekst = alle.length ? 'Trykk for å velge hvilken' : k.data ? 'Ingen uleste e-poster' : k.status === 'feil' ? 'Fikk ikke hentet e-posten' : k.status === 'henter' ? 'Henter e-posten' : 'Koble til e-posten i Brev';
  if (!p.stor || !alle.length) return <Ramme farge={BLAA} livlig={livlig}><View style={{ flex: 1, justifyContent: 'center', gap: 6 }}><Ikon navn="envelope.badge.fill" str={Math.min(56, p.hoyde * 0.28)} farge={livlig ? '#fff' : BLAA} /><Tx style={{ fontSize: 23, fontWeight: '800' }}>Fest en e-post</Tx><Tx svak style={{ fontSize: 17 }}>{tekst}</Tx></View></Ramme>;
  return (
    <Ramme farge={BLAA} livlig={livlig} ikon="pin.fill" tittel="Hvilken e-post skal stå her?">
      <ScrollView showsVerticalScrollIndicator={false}>
        {alle.map((e) => (
          <Pressable key={e.konto + e.id} onPress={() => p.settValg({ ...festValg(fraPost(e)), ...(p.valg.naarLaast ? { naarLaast: p.valg.naarLaast } : {}) })} accessibilityRole="button" style={({ pressed }) => [st.rad, pressed && { opacity: 0.6 }]}>
            <Bokstav fra={e.fra} str={42} />
            <View style={{ flex: 1 }}><Tx svak style={{ fontSize: 16 }}>{e.fra}</Tx><Tx style={{ fontSize: 20, fontWeight: '700' }}>{e.emne || 'Uten emne'}</Tx></View>
            <Tx svak style={{ fontSize: 16 }}>{naarTekst(e.tid, naa)}</Tx>
          </Pressable>
        ))}
      </ScrollView>
    </Ramme>
  );
}

export const epost: FlisType = {
  type: 'epost', navn: 'Festet e-post', ikon: 'pin.fill', farge: BLAA, under: 'Én e-post som blir stående på veggen', kategori: 'Penger og post', b: 1, h: 1, populær: 2, kunTor: true, kilder: ['post'],
  valg: [{ id: 'tittel', navn: 'Egen tittel', slag: 'tekst', hint: 'Dine ord, hvis du vil' }, { id: 'utseende', navn: 'Utseende', slag: 'ett', mulige: [{ v: 'livlig', navn: 'Livlig' }, { v: 'tradisjonell', navn: 'Tradisjonell' }], standard: 'livlig' }],
  Flis: (p) => <Epost {...p} />,
};
const st = StyleSheet.create({ rad: { flexDirection: 'row', alignItems: 'center', gap: 14, minHeight: 64, paddingVertical: 8 } });
