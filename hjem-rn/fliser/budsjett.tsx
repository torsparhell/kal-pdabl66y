import { View } from 'react-native';
import { useNa } from '../nyeFliser';
import { bryter, dagerMellom, Data, ett, FELLESVALG, FYLL, farger, FLISFARGE, kr, liste, merInnhold, midnatt, OgFlere, type Props, type Rad, Rader, Ramme, Ring, Stolpe, Sym, Tx, useSynlig, useTema, v } from './deler-kjente1';
import { useKilde } from './data';
import { andel, Form, Litt, PENGEFARGE, type Post, pst, Soyler, symbol } from './pengedeler-kjente1';
import type { FlisType } from './typer';

const STANDARD = ['Dagligvarer', 'Diverse', 'Strøm'];

function Budsjett(p: Props) {
  const k = useKilde('penger'), framdrift = useKilde('pengeframdrift'), synlig = useSynlig(p, k), lav = p.h === 1 && !p.stor, na = useNa(60000);
  const valgte = liste(p, 'poster').length ? liste(p, 'poster') : STANDARD, visning = v(p, 'visning', 'igjen'), i = (m: Post) => valgte.findIndex((q) => q === m.navn || q === m.id), plass = (m: Post) => (i(m) < 0 ? 99 : i(m));
  // Finnes ingen av postene i dette budsjettet, vises de første, så flisa aldri står tom
  const velg = (a: Post[]) => { const alle = a.filter((m) => m.slag === 'budsjett'), treff = alle.filter((m) => i(m) >= 0); return (p.stor || !treff.length ? [...alle] : treff).sort((x, y) => plass(x) - plass(y)); };
  const poster = velg((k.data ?? []) as Post[]);
  return (
    <Ramme p={p} tittel={visning === 'igjen' ? 'Igjen denne måneden' : 'Budsjett denne måneden'} ikon="creditcard" farger={FLISFARGE.budsjett} standard="tradisjonell">
      {synlig !== 'alt' ? <Litt poster={synlig === 'litt' ? velg((framdrift.data ?? k.data ?? []) as Post[]) : []} lav={lav} bred={p.b > 1} />
        : <Data k={k} navn="penger" p={p} ikon="creditcard" viser="Hva du har igjen" koble="Budsjett må kobles til flisa.">{() => (poster.length ? <Innhold p={p} poster={poster} lav={lav} visning={visning} na={na} /> : <Tx s={18} w="600">Ingen poster i budsjettet denne måneden.</Tx>)}</Data>}
    </Ramme>
  );
}

function Innhold({ p, poster, lav, visning, na }: { p: Props; poster: Post[]; lav: boolean; visning: string; na: number }) {
  const t = useTema(), stil = v(p, 'stil', 'stor'), kompakt = stil === 'kompakt', W = p.bredde - 32, utenKroner = v(p, 'retning', false);
  // `naa` er det som er igjen av posten, og `mal` det som er satt av
  const tekst = (m: Post) => {
    const satt = m.mal ?? 0, brukt = satt - m.naa;
    if (utenKroner) return visning === 'igjen' ? (m.naa < 0 ? 'Brukt opp' : `${pst(andel(m))} igjen`) : `${pst(satt ? brukt / satt : 0)} brukt`;
    return visning === 'brukt' ? `${kr(brukt)} av ${kr(satt)}` : visning === 'prosent' ? (satt ? `${pst(brukt / satt)} brukt` : kr(brukt)) : m.naa < -0.5 ? `${kr(-m.naa)} over` : kr(m.naa);
  };
  const farge = (m: Post, i: number) => (andel(m) < 0.1 ? '#FF9F40' : t.tekst === '#fff' ? PENGEFARGE[i % PENGEFARGE.length] : ['#1E9E63', '#2374D9', '#8A4FD0', '#148F8F', '#C9417D', '#B07A00'][i % 6]);
  const ring = (m: Post, i: number, str: number) => <Ring str={str} andel={andel(m)} farge={farge(m, i)} tykk={str / 8}><Sym navn={symbol(m.navn, m.slag)} str={str * 0.36} farge={farge(m, i)} /></Ring>;
  const per = (p.hoyde - 60) / Math.ceil(poster.length / (p.b > 1 ? 2 : 1)), mer = merInnhold(p), stort = kompakt ? 34 : !mer ? 50 : Math.round(Math.min(104, Math.max(50, per * 0.62)));
  const liten = (m: Post, i: number) => <View key={m.id} style={{ flex: 1, alignItems: 'center', gap: 4 }}>{ring(m, i, 50)}<Tx s={16} w="700" fast numberOfLines={1} adjustsFontSizeToFit style={{ textAlign: 'center' }}>{tekst(m)}</Tx><Tx s={13} svak fast style={{ textAlign: 'center' }}>{m.navn}</Tx></View>;
  const rad = (m: Post, i: number, str = stort): Rad => ({ id: m.id, rad: <View style={{ flexDirection: 'row', alignItems: 'center', gap: kompakt ? 9 : 13 }}>{ring(m, i, str)}<View style={{ flex: 1 }}><Tx s={kompakt ? 17 : Math.min(38, 23 + (str - 50) * 0.3)} w="800" fast numberOfLines={1} adjustsFontSizeToFit style={{ fontVariant: ['tabular-nums'] }}>{tekst(m)}</Tx><Tx s={str > 54 ? 17 : 14} svak>{Math.abs(m.naa) < 0.5 ? `${m.navn} · brukt opp` : m.navn}</Tx></View></View> });
  // Dager til lønn: er lønnsdagen passert, gjelder neste måned. Helg flytter den til fredagen før.
  let lonn: string | null = null;
  if (v(p, 'lonn', false)) {
    const d = new Date(na), dag = v(p, 'lonnsdag', 12), finn = (m: number) => { const s = new Date(d.getFullYear(), m + 1, 0).getDate(), x = new Date(d.getFullYear(), m, Math.min(dag, s)); return midnatt(x.getTime(), x.getDay() === 6 ? -1 : x.getDay() === 0 ? -2 : 0); }, n0 = finn(d.getMonth()), n = dagerMellom(na, n0 >= midnatt(na) ? n0 : finn(d.getMonth() + 1));
    lonn = n === 0 ? 'Lønn i dag' : n === 1 ? 'Lønn i morgen' : `${n} dager til lønn`;
  }
  const lonnRad = lonn ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Sym navn="calendar.badge.clock" str={17} farge={t.svak} /><Tx s={16} w="600" svak>{lonn}</Tx></View> : null;
  const flere = (n: number) => <OgFlere n={n} trykk={p.maksimer} />, H = p.hoyde - 32 - (p.visTittel ? 28 : 0) - (lonn && !lav ? 32 : 0);
  if (p.stor) {
    const med = poster.filter((m) => m.mal), satt = med.reduce((s, m) => s + (m.mal ?? 0), 0), igjen = med.reduce((s, m) => s + m.naa, 0), d = new Date(na), dager = new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate(), gaatt = (d.getDate() - 1) / dager;
    return (
      <View style={{ flex: 1, gap: 18 }}>
        <View style={{ flexDirection: 'row', gap: 24, alignItems: 'flex-end' }}><View style={{ flex: 1 }}><Tx s={58} w="800" fast>{utenKroner ? pst(satt ? igjen / satt : 0) : kr(igjen)}</Tx><Tx s={18} svak>{`igjen i alt, og ${dager - d.getDate() + 1 === 1 ? 'siste dag' : `${dager - d.getDate() + 1} dager`} av måneden`}</Tx></View>{lonnRad}</View>
        <View style={{ gap: 8 }}><Stolpe andel={satt ? 1 - igjen / satt : 0} hoyde={16} /><View style={{ position: 'absolute', left: `${gaatt * 100}%`, top: -4, width: 4, height: 24, borderRadius: 2, backgroundColor: '#FF9F0A' }} /><Tx s={15} svak>Streken viser hvor langt måneden er kommet</Tx></View>
        <Rader rader={poster.map((m, i) => ({ id: m.id, rad: <View style={{ gap: 6 }}>{rad(m, i, poster.length > 9 ? 62 : 96).rad}{utenKroner || !m.mal ? null : <Tx s={16} svak>{`Brukt ${kr(m.mal - m.naa)} av ${kr(m.mal)}`}</Tx>}</View> }))} spalter={3} luft={30} mellom={20} fyll />
      </View>
    );
  }
  if (stil === 'soyler') return <>{lav ? null : lonnRad}<Soyler poster={poster.slice(0, p.b > 1 ? 7 : 4)} h={H} tekst={(m) => (utenKroner ? pst(andel(m)) : visning === 'prosent' ? pst(1 - andel(m)) : kr(m.naa))} farge={farge} /></>;
  if (stil === 'glass' || stil === 'termometer') {
    const n = Math.min(poster.length, p.b > 1 ? 6 : 3), str = Math.min((W / n) * 1.05, H - 52);
    return <>{lav ? null : lonnRad}<View style={{ flex: 1, flexDirection: 'row', alignItems: 'center' }}>{poster.slice(0, n).map((m, i) => <View key={m.id} style={{ flex: 1, alignItems: 'center', gap: 5 }}><Form form={stil} a={andel(m)} str={str} farge={farge(m, i)} ikon="" /><Tx s={16} w="700" fast numberOfLines={1} adjustsFontSizeToFit>{tekst(m)}</Tx><Tx s={13} svak fast style={{ textAlign: 'center' }}>{m.navn}</Tx></View>)}</View></>;
  }
  if (stil === 'ett') {
    const [m, ...resten] = poster;
    return <View style={{ flex: 1, gap: 14 }}><View style={{ gap: 5 }}><Tx s={lav ? 42 : 60} w="800" fast numberOfLines={1} adjustsFontSizeToFit>{tekst(m)}</Tx><Tx s={lav ? 17 : 19} w="700">{m.navn}</Tx><Stolpe andel={andel(m)} hoyde={14} farge={farge(m, 0)} /></View>{lav ? null : <Rader rader={resten.map((q, i) => ({ id: q.id, rad: <View style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}><Sym navn={symbol(q.navn, q.slag)} str={16} farge={farge(q, i + 1)} /><Tx s={16} w="600" style={{ flex: 1 }}>{q.navn}</Tx><Tx s={16} w="700">{tekst(q)}</Tx></View> }))} rest={flere} mellom={10} />}{lav ? null : lonnRad}</View>;
  }
  if (lav || (kompakt && p.b > 1)) return <><View style={{ flex: 1, flexDirection: 'row', gap: 8, alignItems: 'center' }}>{poster.slice(0, 3 * p.b).map(liten)}</View>{lav ? null : lonnRad}</>;
  return <><Rader rader={poster.map((m, i) => rad(m, i))} spalter={p.b > 1 ? 2 : 1} mellom={kompakt ? 9 : 15} rest={flere} fyll={mer} />{lonnRad}</>;
}

const flis: FlisType = {
  type: 'budsjett', navn: 'Budsjett', ikon: 'creditcard.fill', farge: '#7554CC', under: 'Hva du har igjen denne måneden', kategori: 'Penger og post', b: 1, h: 2, populær: 30, kunTor: true, kunNaer: true, kilder: ['penger'],
  valg: [
    ett('stil', 'Utseende', 'stor', [['stor', 'Stort'], ['kompakt', 'Kompakt'], ['glass', 'Glass'], ['termometer', 'Termometer'], ['soyler', 'Søyler'], ['ett', 'Én post stor']]), { id: 'poster', navn: 'Poster', slag: 'fra', kilde: 'budsjettposter', flere: true },
    ett('visning', 'Vis', 'igjen', [['igjen', 'Igjen'], ['brukt', 'Brukt av budsjett'], ['prosent', 'Prosent']]), bryter('lonn', 'Dager til lønn'), farger('tradisjonell'), FYLL, { id: 'lonnsdag', navn: 'Lønnsdag', slag: 'tall', min: 1, maks: 31, standard: 12 }, bryter('retning', 'Aldri beløp'), ...FELLESVALG,
  ],
  Flis: Budsjett,
};
export default flis;
