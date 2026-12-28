import { createContext, useContext, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { bryter, Data, ett, FELLESVALG, FYLL, farger, FLISFARGE, flertall, kl, Laast, liste, merInnhold, midnatt, MND, type Props, type Rad, Rader, Ramme, Sym, Tx, useAngre, useSynlig, v } from './deler-kjente1';
import { type Post, useKilde, utfor } from './data';
import type { FlisType } from './typer';

/** Felt broen kan sende i tillegg til avtalen */
type Brev = Post & { vedlegg?: boolean; venterSvar?: boolean };
const FARGE = ['#2F7DE1', '#D9527F', '#2E9E5B', '#8B55CF', '#D9822B', '#1E9AA8'];
const farge = (s: string) => FARGE[[...s].reduce((n, c) => n + c.charCodeAt(0), 0) % FARGE.length];
const naar = (b: Brev, na: number) => (midnatt(b.tid) === midnatt(na) ? kl(b.tid) : `${new Date(b.tid).getDate()}. ${MND[new Date(b.tid).getMonth()].slice(0, 3)}`);
const Aapne = createContext<(b: Brev) => void>(() => {});

function Merke({ navn, str, antall }: { navn: string; str: number; antall?: number }) {
  return (
    <View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: farge(navn), alignItems: 'center', justifyContent: 'center', borderWidth: 1, borderColor: 'rgba(255,255,255,.35)' }}>
      <Tx s={str * 0.46} w="700" fast farge="#fff">{navn.slice(0, 1).toUpperCase()}</Tx>
      {antall && antall > 1 ? <View style={{ position: 'absolute', right: -5, top: -4, minWidth: 22, height: 22, borderRadius: 11, paddingHorizontal: 5, alignItems: 'center', justifyContent: 'center', backgroundColor: '#fff', borderWidth: 1, borderColor: 'rgba(15,84,168,.35)' }}><Tx s={13} w="800" fast farge="#0F54A8">{antall}</Tx></View> : null}
    </View>
  );
}

function Brevrad({ b, na, linjer, emne, stor }: { b: Brev; na: number; linjer: number; emne: boolean; stor?: boolean }) {
  const aapne = useContext(Aapne);
  return (
    <Pressable onPress={() => aapne(b)} accessibilityRole="button" accessibilityLabel={`${b.fra}: ${emne ? b.emne : 'åpne'}`} accessibilityHint="Åpner e-posten i Brev" style={({ pressed }) => [{ flexDirection: 'row', gap: 11, minHeight: 44, alignItems: emne ? 'flex-start' : 'center' }, pressed && { opacity: 0.6 }]}>
      <Merke navn={b.fra} str={stor ? 42 : 32} />
      <View style={{ flex: 1 }}>
        <View style={{ flexDirection: 'row', alignItems: 'baseline', gap: 6 }}>
          <Tx s={stor ? 20 : 16} w="700" numberOfLines={1} style={{ flex: 1 }}>{b.fra}</Tx>{b.vedlegg ? <Sym navn="paperclip" str={13} /> : null}<Tx s={stor ? 16 : 13} svak>{naar(b, na)}</Tx>
        </View>
        {emne ? <Tx s={stor ? 18 : 15} w="500" numberOfLines={1}>{b.emne}</Tx> : null}
        {emne && linjer && b.utdrag ? <Tx s={stor ? 16 : 14} svak numberOfLines={linjer}>{b.utdrag}</Tx> : null}
      </View>
    </Pressable>
  );
}

const Antall = ({ n, lav, under }: { n: number; lav: boolean; under?: string }) => (
  <View style={{ flex: 1, flexDirection: lav ? 'row' : 'column', alignItems: 'center', justifyContent: 'center', gap: lav ? 16 : 4 }}>
    <Tx s={lav ? 78 : 120} w="800" fast style={{ lineHeight: lav ? 84 : 126 }}>{n}</Tx>
    <View style={{ flexShrink: 1 }}><Tx s={lav ? 21 : 23} w="700" style={{ textAlign: lav ? 'left' : 'center' }}>{n === 1 ? 'ulest e-post' : 'uleste e-poster'}</Tx>{under ? <Tx s={16} svak style={{ textAlign: lav ? 'left' : 'center' }}>{under}</Tx> : null}</View>
  </View>
);

function BrevFlis(p: Props) {
  const na = useNa(60000), k = useKilde('post'), teller = useKilde('postantall'), synlig = useSynlig(p, k), lav = p.h === 1 && !p.stor, [konto, settKonto] = useState<string | null>(null);
  const angre = useAngre(), aapne = (b: Brev) => { void utfor('post.aapne', { id: b.id }).then((s) => { if (!s.ok) angre.sett({ tekst: s.feil ?? 'Brev er ikke installert på denne skjermen' }); }); };
  const bare = liste(p, 'avsendere'), kontoer = liste(p, 'kontoer'), vedlegg = v(p, 'bareVedlegg', false), visVedlegg = v(p, 'visVedlegg', true);
  const post = ((k.data ?? []) as Brev[]).filter((b) => (!bare.length || bare.some((a) => b.fra.toLowerCase().includes(a.toLowerCase()))) && (!kontoer.length || kontoer.includes(b.konto)) && (!vedlegg || b.vedlegg)).map((b) => (visVedlegg ? b : { ...b, vedlegg: false })).sort((a, b) => b.tid - a.tid);
  const stil = v(p, 'stil', 'standard'), emne = !v(p, 'utenEmne', false), antall = (teller.data as { antall: number } | undefined)?.antall ?? k.data?.length;
  const etter = [...new Set(post.map((b) => b.fra))].map((fra) => ({ fra, b: post.filter((b) => b.fra === fra) }));

  const innhold = () => {
    if (!post.length) return <View style={{ flex: 1, justifyContent: 'center' }}><Tx s={20} w="600">Ingen uleste e-poster</Tx></View>;
    if (p.stor) {
      const k2 = [...new Set(post.map((b) => b.konto))], vis = konto ? post.filter((b) => b.konto === konto) : post;
      return (
        <View style={{ flex: 1, flexDirection: 'row', gap: 30 }}>
          <View style={{ width: '30%', gap: 18 }}>
            <View><Tx s={84} w="800" fast style={{ lineHeight: 90 }}>{vis.length}</Tx><Tx s={20} w="700">{vis.length === 1 ? 'ulest e-post' : 'uleste e-poster'}</Tx></View>
            {k2.length > 1 ? <View style={{ gap: 8 }}>{[null, ...k2].map((n) => <Pressable key={n ?? 'alle'} onPress={() => settKonto(n)} accessibilityRole="button" accessibilityState={{ selected: konto === n }} style={({ pressed }) => [{ minHeight: 48, borderRadius: 14, paddingHorizontal: 14, flexDirection: 'row', alignItems: 'center', backgroundColor: konto === n ? 'rgba(127,170,255,.42)' : 'rgba(127,127,140,.16)' }, pressed && { opacity: 0.6 }]}><Tx s={18} w="600" style={{ flex: 1 }}>{n ?? 'Alle kontoer'}</Tx><Tx s={18} w="700">{n ? post.filter((b) => b.konto === n).length : post.length}</Tx></Pressable>)}</View> : null}
            <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14 }}>{etter.slice(0, 8).map((e) => <Pressable key={e.fra} onPress={() => aapne(e.b[0])} accessibilityRole="button" accessibilityLabel={`${e.fra}, ${flertall(e.b.length, 'e-post', 'e-poster')}`}><Merke navn={e.fra} str={54} antall={e.b.length} /></Pressable>)}</View>
          </View>
          <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 20, paddingBottom: 12 }}>{vis.map((b) => <Brevrad key={b.id} b={b} na={na} linjer={3} emne={emne} stor />)}</ScrollView>
        </View>
      );
    }
    if (stil === 'antall') return <Antall n={post.length} lav={lav} under={`Sist fra ${post[0].fra}`} />;
    if (stil === 'bobler') {
      const str = lav ? 58 : p.b > 1 ? 74 : 66;
      return <View style={{ flex: 1, paddingTop: 6 }}><Rader midt={!lav} spalter={Math.max(2, Math.floor((p.bredde - 22) / (str + 34)))} mellom={14} luft={10} rader={etter.map((e): Rad => ({ id: e.fra, rad: <Pressable onPress={() => aapne(e.b[0])} accessibilityRole="button" accessibilityLabel={`${e.fra}, ${flertall(e.b.length, 'e-post', 'e-poster')}`} style={({ pressed }) => [{ alignItems: 'center', gap: 5, paddingTop: 5 }, pressed && { opacity: 0.6 }]}><Merke navn={e.fra} str={str} antall={e.b.length} /><Tx s={14} w="600" fast style={{ textAlign: 'center' }}>{e.fra.split(/[ ,@]/)[0]}</Tx></Pressable> }))} /></View>;
    }
    if (stil === 'ro') {
      const har = post.some((b) => b.venterSvar !== undefined), vis = har ? post.filter((b) => b.venterSvar) : post, ord = ['Ingenting', 'Én ting', 'To ting', 'Tre ting', 'Fire ting', 'Fem ting'][vis.length] ?? `${vis.length} ting`;
      return <View style={{ flex: 1, justifyContent: lav ? 'center' : 'flex-start', gap: lav ? 4 : 16 }}><Tx s={lav ? 27 : 32} w="800">{har ? `${ord} trenger deg` : `${ord} å lese`}</Tx>{lav ? <Tx s={17} svak>{vis.slice(0, 2).map((b) => b.fra).join(' og ') || 'Resten kan vente'}</Tx> : <Rader rader={vis.map((b) => ({ id: b.id, rad: <Brevrad b={b} na={na} linjer={vis.length < 4 ? 3 : 0} emne={emne} /> }))} mellom={16} />}</View>;
    }
    return <Standard post={post.slice(0, v(p, 'antall', 5))} na={na} emne={emne && stil !== 'navn'} spalter={p.b > 1 && merInnhold(p) ? 2 : 1} mer={merInnhold(p)} />;
  };
  return (
    <Aapne.Provider value={aapne}><Ramme p={p} tittel="Brev" ikon="envelope" farger={FLISFARGE.brev} standard="tradisjonell">
      {angre.vis}{synlig === 'alt' ? <Data k={k} navn="post" p={p} ikon="envelope" viser="Uleste e-poster" koble="Logg inn på e-posten i Brev, så kommer den hit.">{innhold}</Data>
        : synlig === 'litt' && antall !== undefined ? <Pressable style={{ flex: 1 }} onPress={() => { void utfor('skjerm.laasOpp'); }} accessibilityRole="button" accessibilityLabel={`${antall} uleste e-poster. Lås opp med fingeren`}><Antall n={antall} lav={lav} /></Pressable>
        : <Laast rader={lav ? 2 : 3} />}
    </Ramme></Aapne.Provider>
  );
}

/** Så mange som valgt og som får plass. Plassen som er igjen, går til utdrag fra e-postene. Aldri «og N til». */
function Standard({ post, na, emne, spalter, mer }: { post: Brev[]; na: number; emne: boolean; spalter: number; mer: boolean }) {
  const [h, settH] = useState(0), rader = Math.ceil(post.length / spalter);
  // Linjene det er plass til utover avsender og emne, øverst først, høyst fire per e-post
  const linjer = Math.max(0, Math.floor((h - rader * 44 - (rader - 1) * 12) / 18)), til = (i: number) => { const r = Math.floor(i / spalter); return Math.min(mer ? 4 : post.length <= 4 ? 2 : 1, Math.floor(linjer / rader) + (r < linjer % rader ? 1 : 0)); };
  return <View style={{ flex: 1 }} onLayout={(e) => settH(e.nativeEvent.layout.height)}>{h ? <Rader spalter={spalter} luft={24} mellom={12} fyll={mer} rader={post.map((b, i) => ({ id: b.id, rad: <Brevrad b={b} na={na} linjer={til(i)} emne={emne} /> }))} /> : null}</View>;
}

const flis: FlisType = {
  type: 'brev', navn: 'Brev', ikon: 'envelope.fill', farge: '#1F87D1', under: 'Uleste e-poster', kategori: 'Penger og post', b: 1, h: 2, populær: 44, kunTor: true, kunNaer: true, kilder: ['post'],
  valg: [
    ett('stil', 'Utseende', 'standard', [['standard', 'Vanlig'], ['navn', 'Bare navn'], ['antall', 'Bare antall'], ['bobler', 'Avsendere som bobler'], ['ro', 'Ro']]), { id: 'antall', navn: 'Antall e-poster', slag: 'tall', min: 3, maks: 10, standard: 5 },
    { id: 'avsendere', navn: 'Bare fra disse', slag: 'fra', kilde: 'avsendere', flere: true }, { id: 'kontoer', navn: 'Kontoer', slag: 'fra', kilde: 'postkontoer', flere: true }, farger('tradisjonell'), FYLL,
    bryter('utenEmne', 'Skjul emne og innhold'), bryter('bareVedlegg', 'Bare med vedlegg'), bryter('visVedlegg', 'Merke på e-post med vedlegg', true), ...FELLESVALG,
  ],
  Flis: BrevFlis,
};
export default flis;
