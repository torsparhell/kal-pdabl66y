import { useEffect, useState } from 'react';
import { Pressable, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { Data, ett, FELLESVALG, FYLL, gjennomsiktig, Knapp, langDato, mandag, merInnhold, midnatt, MND, Passer, type Props, Rader, Ramme, Tx, UKEDAG, ukenr, useTema, v, VAKTFARGE } from './deler-kjente1';
import type { Hendelse, Vakt } from './data';
import { KALENDERVALG } from './kalender';
import { dagsrader, Hendelsesrad, Hendelsevalg, Neste, nyHendelse, paaDag, ROD, sorter, Tidslinje, Ukedager, useHendelser } from './kalenderdeler-kjente1';
import type { FlisType } from './typer';

function Rute({ dag, na, hendelser, utenfor, str, valgt, velg, vakt }: { dag: number; na: number; hendelser: Hendelse[]; utenfor: boolean; str: number; valgt?: boolean; velg?: (d: number) => void; vakt?: Vakt }) {
  const t = useTema(), idag = dag === midnatt(na), her = hendelser.filter((x) => paaDag(x, dag)).slice(0, 3);
  const inni = (
    <>
      <View style={{ width: str, height: str, borderRadius: str / 2, alignItems: 'center', justifyContent: 'center', backgroundColor: idag ? ROD : valgt ? t.strek : vakt ? gjennomsiktig(VAKTFARGE[vakt.slag][1], 0.4) : undefined }}>
        <Tx s={str * 0.62} w={idag ? '700' : '400'} fast farge={idag ? '#fff' : utenfor ? t.svak : t.tekst}>{new Date(dag).getDate()}</Tx>
      </View>
      <View style={{ flexDirection: 'row', gap: 2, height: str / 5, marginTop: 1 }}>{her.map((x) => <View key={x.id} style={{ width: str / 5, height: str / 5, borderRadius: str / 10, backgroundColor: x.farge }} />)}</View>
    </>
  );
  return velg ? <Pressable onPress={() => velg(dag)} accessibilityRole="button" accessibilityLabel={langDato(dag)} accessibilityState={{ selected: valgt }} style={({ pressed }) => [{ flex: 1, alignItems: 'center' }, pressed && { opacity: 0.6 }]}>{inni}</Pressable> : <View style={{ flex: 1, alignItems: 'center' }}>{inni}</View>;
}

function Uker({ forste, uker, maaned, ...r }: { forste: number; uker: number; maaned: number; na: number; hendelser: Hendelse[]; str: number; valgt?: number; velg?: (d: number) => void; vakter?: Vakt[]; mellom?: number }) {
  return (
    <View style={{ gap: r.mellom ?? 3 }}>
      <Ukedager str={r.str > 34 ? 16 : 12} />
      {Array.from({ length: uker }, (_, u) => <View key={u} style={{ flexDirection: 'row' }}>{Array.from({ length: 7 }, (_, i) => { const d = midnatt(forste, u * 7 + i); return <Rute key={i} dag={d} na={r.na} hendelser={r.hendelser} str={r.str} utenfor={new Date(d).getMonth() !== maaned} valgt={r.valgt === d} velg={r.velg} vakt={r.vakter?.find((x) => midnatt(x.start) === d)} />; })}</View>)}
    </View>
  );
}

/** Den neste avtalen på én rad, bare når hele raden får plass */
function Forste({ hendelser, na, relativ }: { hendelser: Hendelse[]; na: number; relativ: boolean }) {
  const h = hendelser.find((x) => !x.heldag && x.start > na);
  return h ? <Rader rader={[{ id: h.id, rad: <Hendelsesrad h={h} dag={midnatt(h.start)} na={na} relativ={relativ} enkel str={16} /> }]} /> : null;
}

const antallUker = (m: number) => { const s = mandag(m), e = new Date(new Date(m).getFullYear(), new Date(m).getMonth() + 1, 1).getTime(); let n = 0; while (midnatt(s, n * 7) < e) n++; return n; };

function Prikkalender(p: Props) {
  const na = useNa(60000), { k, hendelser, vakter } = useHendelser(p), t0 = midnatt(na), d = new Date(na), m0 = new Date(d.getFullYear(), d.getMonth(), 1).getTime();
  const [flytt, settFlytt] = useState(0), [valgt, settValgt] = useState(t0);
  useEffect(() => { settFlytt(0); settValgt(t0); }, [t0, p.stor]);
  const stil = v(p, 'stil', 'maaned'), relativ = v(p, 'relativ', false), vk = v(p, 'vaktstripe', false) ? vakter : undefined, W = p.bredde - 32, H = p.hoyde - 32, lav = p.h === 1 && !p.stor;
  const felles = { na, hendelser, vakter: vk, maaned: d.getMonth() };
  const rader = dagsrader(hendelser, na, relativ, { enkel: true, dager: 3 });
  const lavTopp = <Tx s={18} w="700" farge={ROD}>{`${UKEDAG[d.getDay()]} ${d.getDate()}. ${MND[d.getMonth()]}`}</Tx>;
  const stort = <View><Tx s={14} w="700" farge={ROD}>{UKEDAG[d.getDay()].toUpperCase()}</Tx><Tx s={36} w="300" fast>{d.getDate()}</Tx><Tx s={18} w="600" farge={ROD}>{`${MND[d.getMonth()]} ${d.getFullYear()}`}</Tx></View>;
  const full = <Uker forste={mandag(m0)} uker={antallUker(m0)} str={26} {...felles} />, uke = <Uker forste={mandag(na)} uker={1} str={28} {...felles} />;
  // Som i Swift: stor dato, så lav dato, så bare denne uka. Aldri en halv uke.
  const maaned = <Passer utgaver={[[stort, full], [lavTopp, full], [lavTopp, uke]].map(([a, b], i) => <View key={i} style={{ gap: 8 }}>{a}{b}</View>)} />;

  const innhold = () => {
    if (p.stor) {
      const m = new Date(d.getFullYear(), d.getMonth() + flytt, 1).getTime(), n = antallUker(m), mm = new Date(m), h = hendelser.filter((x) => paaDag(x, valgt)).sort(sorter);
      return (
        <View style={{ flex: 1, flexDirection: 'row', gap: 44 }}>
          <View style={{ width: W * 0.55, gap: 10 }}>
            <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Tx s={32} w="700" farge={ROD} style={{ flex: 1 }}>{`${MND[mm.getMonth()]} ${mm.getFullYear()}`}</Tx><Knapp ikon="chevron.left" navn="Forrige måned" trykk={() => settFlytt(flytt - 1)} /><Knapp tekst="I dag" trykk={() => { settFlytt(0); settValgt(t0); }} /><Knapp ikon="chevron.right" navn="Neste måned" trykk={() => settFlytt(flytt + 1)} /></View>
            <Uker forste={mandag(m)} uker={n} str={Math.min(66, (H - 100) / n / 1.35)} valgt={valgt} velg={settValgt} mellom={8} {...felles} maaned={mm.getMonth()} />
          </View>
          <View style={{ flex: 1, gap: 14, paddingTop: 4 }}>
            <View style={{ flexDirection: 'row', alignItems: 'center' }}><Tx s={26} w="700" style={{ flex: 1 }}>{langDato(valgt)}</Tx><Knapp ikon="plus" navn="Ny hendelse" sterk trykk={() => nyHendelse(valgt)} /></View>
            {h.length ? <Rader mellom={12} rader={h.map((x) => ({ id: x.id, rad: <Hendelsesrad h={x} dag={valgt} na={na} relativ={relativ} str={20} /> }))} /> : <Tx s={19} svak>Ingen avtaler denne dagen</Tx>}
            {valgt === t0 ? <View style={{ flex: 1.3 }}><Rader mellom={8} rader={dagsrader(hendelser.filter((x) => midnatt(x.start) > t0), na, relativ, { dager: 4, str: 18, luft: 10 })} /></View> : null}
          </View>
        </View>
      );
    }
    if (stil === 'blad') {
      const blad = (
        <View style={{ width: lav ? H * 0.95 : p.b > 1 ? W * 0.46 : undefined, height: lav || p.b > 1 ? H : Math.min(H * 0.55, 230), borderRadius: 18, overflow: 'hidden', backgroundColor: '#FCFBF7', borderWidth: 1, borderColor: 'rgba(0,0,0,.1)' }}>
          <View style={{ backgroundColor: ROD, alignItems: 'center', paddingVertical: lav ? 4 : 7 }}><Tx s={lav ? 15 : 19} w="700" fast farge="#fff">{MND[d.getMonth()]}</Tx></View>
          <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Tx s={lav ? 60 : 96} w="800" fast farge="#1A1A1C" style={{ lineHeight: lav ? 66 : 102 }}>{d.getDate()}</Tx><Tx s={lav ? 15 : 19} w="600" fast farge="#6A6A70">{`${UKEDAG[d.getDay()]}, uke ${ukenr(na)}`}</Tx></View>
        </View>
      );
      return <View style={{ flex: 1, flexDirection: lav || p.b > 1 ? 'row' : 'column', gap: p.b > 1 ? 24 : 14 }}>{blad}{rader.length ? <Rader rader={rader} mellom={6} /> : null}</View>;
    }
    if (stil === 'tidslinje' && !lav) return <View style={{ flex: 1, gap: 10 }}>{lavTopp}{uke}<Tidslinje hendelser={hendelser} dager={[t0]} b={W} h={H - 104} na={na} vakter={vakter} stripe={!!vk} /></View>;
    if (stil === 'neste') return <View style={{ flex: 1, gap: 20, flexDirection: p.b > 1 ? 'row' : 'column' }}><View style={{ flex: p.b > 1 ? 1 : undefined, justifyContent: 'center' }}><Neste hendelser={hendelser} na={na} liten={lav} /></View>{lav && p.b === 1 ? null : <View style={{ flex: p.b > 1 ? 1 : undefined, justifyContent: 'center' }}><Uker forste={mandag(na)} uker={lav ? 2 : p.h > 2 ? 5 : 3} str={p.b > 1 && !lav ? 36 : 28} mellom={p.h > 1 ? 7 : 3} {...felles} /></View>}</View>;
    const mer = merInnhold(p) || stil === 'uke';
    if (p.b > 1 && !lav && stil === 'uke') return <View style={{ flex: 1, gap: 14 }}>{lavTopp}<Uker forste={mandag(na)} uker={1} str={40} {...felles} /><Rader rader={rader} spalter={2} mellom={6} luft={24} /></View>;
    if (p.b > 1 && mer) return <View style={{ flex: 1, flexDirection: 'row', gap: 28 }}><View style={{ width: W * 0.48 }}>{stil === 'uke' || lav ? <View style={{ gap: 8 }}>{lavTopp}{uke}</View> : maaned}</View><Rader rader={rader} mellom={6} /></View>;
    if (stil === 'uke' || lav) return <View style={{ flex: 1, gap: 8 }}>{lavTopp}{uke}{lav && mer ? <Forste hendelser={hendelser} na={na} relativ={relativ} /> : !lav && rader.length ? <View style={{ flex: 1, marginTop: 10 }}><Rader rader={rader} mellom={6} /></View> : null}</View>;
    if (p.h < 3) return maaned;
    return <View style={{ flex: 1, gap: 8 }}>{stort}{full}{rader.length ? <View style={{ flex: 1, marginTop: 12 }}><Rader rader={rader} mellom={6} /></View> : null}</View>;
  };
  return (
    <Ramme p={{ ...p, visTittel: false }} farger={null} bunn="system" standard="tradisjonell" aksent={ROD}>
      <Data k={k} navn="kalender" p={p} ikon="calendar" viser="Måneden med prikker" koble="Kalenderen fra Google må kobles til flisa.">{() => <Hendelsevalg>{innhold()}</Hendelsevalg>}</Data>
    </Ramme>
  );
}

const flis: FlisType = {
  type: 'prikkalender', navn: 'Kalender', ikon: 'calendar.badge.clock', farge: '#D93A30', under: 'Måneden med prikker, som i Apples Kalender', kategori: 'Tid og vær', b: 1, h: 3, populær: 35, kunTor: true, kilder: ['kalender'],
  valg: [ett('stil', 'Utseende', 'maaned', [['maaned', 'Måned'], ['uke', 'Denne uka'], ['blad', 'Kalenderblad'], ['tidslinje', 'Uke og dag'], ['neste', 'Neste avtale størst']]), FYLL, ...KALENDERVALG, ...FELLESVALG],
  Flis: Prikkalender,
};
export default flis;
