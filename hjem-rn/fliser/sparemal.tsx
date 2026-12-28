import { useEffect, useRef, useState } from 'react';
import { View } from 'react-native';
import { bryter, Data, ett, FELLESVALG, FYLL, farger, FLISFARGE, Knapp, Konfettiregn, kr, krKort, liste, merInnhold, MND, OgFlere, type Props, Rader, Ramme, Stolpe, Sym, Tx, useSynlig, v } from './deler-kjente1';
import { useKilde, utfor } from './data';
import { andel, Form, Litt, type Post, pst, Soyler, symbol } from './pengedeler-kjente1';
import type { FlisType } from './typer';

const FORMER = ['ring', 'glass', 'termometer', 'fjell', 'planker'];

function Sparemal(p: Props) {
  const k = useKilde('penger'), framdrift = useKilde('pengeframdrift'), synlig = useSynlig(p, k), skjulte = liste(p, 'skjulte'), vis = liste(p, 'maal'), lav = p.h === 1 && !p.stor;
  const velg = (a: Post[]) => a.filter((m) => m.slag === 'sparemal' && !skjulte.includes(m.id) && (!vis.length || vis.includes(m.id)));
  const maal = velg((k.data ?? []) as Post[]);
  return (
    <Ramme p={p} tittel="Sparemål" ikon="target" farger={FLISFARGE.sparemal} standard="livlig">
      {synlig !== 'alt' ? <Litt poster={synlig === 'litt' ? velg((framdrift.data ?? k.data ?? []) as Post[]) : []} lav={lav} bred={p.b > 1} />
        : <Data k={k} navn="penger" p={p} ikon="target" viser="Sparemålene dine" koble="Sparing må kobles til flisa.">{() => (maal.length ? <Innhold p={p} maal={maal} lav={lav} /> : <View style={{ gap: 12, alignItems: 'flex-start' }}><Tx s={19} w="600">Ingen sparemål ennå</Tx><Knapp tekst="Lag sparemål" ikon="plus" trykk={() => { void utfor('sparing.aapne'); }} /></View>)}</Data>}
    </Ramme>
  );
}

function Innhold({ p, maal, lav }: { p: Props; maal: Post[]; lav: boolean }) {
  const stil = v(p, 'stil', 'stor'), utenKroner = v(p, 'retning', false), belop = v(p, 'visning', 'prosent') === 'belop' && !utenKroner, W = p.bredde - 32, H = p.hoyde - 32 - (p.visTittel ? 28 : 0), kompakt = stil === 'kompakt';
  const tekst = (m: Post) => (belop ? `${krKort(m.naa)} av ${krKort(m.mal ?? 0)}` : pst(andel(m)));
  const igjen = (m: Post) => {
    if (!v(p, 'perManed', false) || utenKroner || andel(m) >= 1) return null;
    if (m.perManed) return `${kr(m.perManed)} i måneden igjen`;
    if (!m.dato || !m.mal) return null;
    const [a, mm] = m.dato.split('-').map(Number), n = new Date(), antall = Math.max(1, (a - n.getFullYear()) * 12 + mm - 1 - n.getMonth());
    return `${kr((m.mal - m.naa) / antall)} i måneden til ${MND[mm - 1]} ${a}`;
  };
  // Fest én gang når et mål blir nådd mens flisa er framme
  const nadd = maal.filter((m) => andel(m) >= 1).length, forrige = useRef(nadd), [fest, settFest] = useState(0);
  useEffect(() => { if (nadd > forrige.current && v(p, 'fest', true)) settFest((f) => f + 1); forrige.current = nadd; }, [nadd]);
  const konfetti = fest ? <Konfettiregn key={fest} b={W} h={p.hoyde} /> : null, flere = (n: number) => <OgFlere n={n} trykk={p.maksimer} />;
  // Få mål på en stor flis: større rader, fordelt utover
  const mer = merInnhold(p), romslig = mer && H / Math.ceil(maal.length / (p.b > 1 ? 2 : 1)) > 84;
  const rad = (m: Post) => {
    const str = kompakt ? 15 : romslig ? 22 : 18;
    return (
      <View style={{ gap: kompakt ? 3 : 7 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Sym navn={andel(m) >= 1 ? 'checkmark.seal.fill' : symbol(m.navn, m.slag)} str={str} /><Tx s={str} w="700" style={{ flex: 1 }}>{m.navn}</Tx><Tx s={str} w="700" style={{ fontVariant: ['tabular-nums'] }}>{tekst(m)}</Tx></View>
        <Stolpe andel={andel(m)} hoyde={kompakt ? 6 : romslig ? 20 : 13} />
        {!kompakt && igjen(m) ? <Tx s={14} svak>{igjen(m)}</Tx> : null}
      </View>
    );
  };
  const enhet = (m: Post, str: number, bred?: boolean) => (
    <View style={{ alignItems: 'center', gap: bred ? 16 : 5, flexDirection: bred ? 'row' : 'column' }}>
      <Form form={stil} a={andel(m)} str={str} ikon={symbol(m.navn, m.slag)} />
      <View style={{ alignItems: bred ? 'flex-start' : 'center', flex: bred ? 1 : undefined }}><Tx s={bred ? (p.b > 1 ? 26 : 34) : 21} w="800" fast numberOfLines={1} adjustsFontSizeToFit>{tekst(m)}</Tx><Tx s={bred ? 19 : 15} w="600" svak style={{ textAlign: bred ? 'left' : 'center' }}>{m.navn}</Tx>{bred && igjen(m) ? <Tx s={14} svak>{igjen(m)}</Tx> : null}</View>
    </View>
  );
  if (p.stor) {
    const form = FORMER.includes(stil) ? stil : 'ring', vist = maal.slice(0, 6), k = vist.length === 4 ? 4 : Math.min(3, vist.length);
    return <View style={{ flex: 1 }}><View style={{ flex: 1, flexDirection: 'row', flexWrap: 'wrap', alignContent: 'space-around', rowGap: 18 }}>{vist.map((m) => <View key={m.id} style={{ width: `${100 / k}%`, alignItems: 'center', gap: 6 }}><Form form={form} a={andel(m)} str={vist.length > 4 ? 165 : vist.length > 3 ? 215 : 290} ikon={symbol(m.navn, m.slag)} /><Tx s={30} w="800" fast>{pst(andel(m))}</Tx><Tx s={21} w="700">{m.navn}</Tx>{utenKroner ? null : <Tx s={17} svak>{`${kr(m.naa)} av ${kr(m.mal ?? 0)}`}</Tx>}{igjen(m) ? <Tx s={16} svak>{igjen(m)}</Tx> : null}</View>)}</View>{konfetti}</View>;
  }
  if (stil === 'soyler') return <><Soyler poster={maal.slice(0, p.b > 1 ? 7 : 4)} h={H} tekst={(m) => pst(andel(m))} />{konfetti}</>;
  if (stil === 'ett') {
    const [m, ...resten] = maal;
    return <View style={{ flex: 1, gap: 14 }}><View style={{ gap: 6 }}><Tx s={lav ? 46 : 74} w="800" fast numberOfLines={1} adjustsFontSizeToFit>{tekst(m)}</Tx><Tx s={lav ? 18 : 20} w="700">{m.navn}</Tx><Stolpe andel={andel(m)} hoyde={16} />{!lav && igjen(m) ? <Tx s={15} svak>{igjen(m)}</Tx> : null}</View>{lav ? null : <Rader rader={resten.map((q) => ({ id: q.id, rad: <View style={{ gap: 4 }}><View style={{ flexDirection: 'row' }}><Tx s={15} w="600" style={{ flex: 1 }}>{q.navn}</Tx><Tx s={15} w="700">{tekst(q)}</Tx></View><Stolpe andel={andel(q)} hoyde={6} /></View> }))} rest={flere} mellom={10} />}{konfetti}</View>;
  }
  if (FORMER.includes(stil)) {
    if (lav) return <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 14 }}>{maal.slice(0, p.b > 1 ? Math.min(3, maal.length) : 1).map((m) => <View key={m.id} style={{ flex: 1 }}>{enhet(m, Math.min(H, 112), true)}</View>)}{konfetti}</View>;
    const kol = p.b > 1 ? Math.min(maal.length, 4) : maal.length > 1 ? 2 : 1, rader = Math.max(1, Math.min(Math.ceil(maal.length / kol), Math.floor(H / 150)));
    return <><Rader spalter={kol} mellom={14} rader={maal.map((m) => ({ id: m.id, rad: enhet(m, Math.min((W / kol) * 0.86, H / rader - 66)) }))} midt />{konfetti}</>;
  }
  return <><Rader rader={maal.map((m) => ({ id: m.id, rad: rad(m) }))} spalter={p.b > 1 ? 2 : 1} mellom={kompakt ? 9 : 15} luft={24} rest={flere} fyll={mer && !lav} />{konfetti}</>;
}

const flis: FlisType = {
  type: 'sparemal', navn: 'Sparemål', ikon: 'target', farge: '#D94B4B', under: 'Se målene fylles opp', kategori: 'Penger og post', b: 1, h: 2, populær: 34, kunTor: true, kunNaer: true, kilder: ['penger'],
  valg: [
    ett('stil', 'Utseende', 'stor', [['stor', 'Stort'], ['kompakt', 'Kompakt'], ['ring', 'Ringer'], ['glass', 'Glass som fylles'], ['termometer', 'Termometer'], ['fjell', 'Fjell'], ['planker', 'Planke for planke'], ['soyler', 'Søyler'], ['ett', 'Ett mål stort']]),
    ett('visning', 'Vis', 'prosent', [['prosent', 'Prosent'], ['belop', 'Beløp']]), { id: 'maal', navn: 'Sparemål', slag: 'fra', kilde: 'sparemaal', flere: true }, bryter('perManed', 'Hvor mye i måneden som gjenstår'), farger('livlig'), FYLL,
    bryter('retning', 'Aldri beløp'), bryter('fest', 'Konfetti når målet er nådd', true), ...FELLESVALG,
  ],
  Flis: Sparemal,
};
export default flis;
