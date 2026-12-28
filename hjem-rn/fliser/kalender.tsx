import { useEffect, useRef, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { useNa } from '../nyeFliser';
import { bryter, Data, ett, FELLESVALG, FYLL, kl, Knapp, langDato, mandag, merInnhold, midnatt, MND, type Props, type Rad, Rader, Ramme, Stor, Sym, Tx, UKEDAG, useTema, v } from './deler-kjente1';
import { aapne, dagsrader, Hendelsesrad, Hendelsevalg, Maaned, type Maanedstyr, Neste, nyHendelse, paaDag, ROD, sorter, Tidslinje, Turnus, Ukedager, useDagsvaer, useHendelser, Vaerlinje } from './kalenderdeler-kjente1';
import { type Hendelse, utfor } from './data';
import type { FlisType } from './typer';

function Almanakk(p: Props) {
  const na = useNa(60000), { k, hendelser, vakter } = useHendelser(p), t0 = midnatt(na);
  const stil = v(p, 'stil', 'maaned'), relativ = v(p, 'relativ', false), stripe = v(p, 'vaktstripe', false);
  const [flytt, settFlytt] = useState(0), [valgt, settValgt] = useState(t0), [vistM, settVistM] = useState(midnatt(mandag(na), 3)), [linje, settLinje] = useState(false), styr = useRef<Maanedstyr>(null), onsket = useRef<number | null>(null), vaer = useDagsvaer(), mer = merInnhold(p);
  // Over midnatt følger dagen med, og en minimert flis går tilbake til i dag
  useEffect(() => { settValgt(p.stor && onsket.current ? onsket.current : t0); onsket.current = null; settFlytt(0); if (!p.stor) styr.current?.idag(); }, [t0, p.stor]);
  // Kalenderen henter måneden han ruller til
  const paaMaaned = (ms: number) => { settVistM(ms); void utfor('kalender.hentMaaned', { dag: ms }); };
  // Trykk på en dag i en mindre flis: kortet når dagen har én avtale, ellers dagen i stor visning, som i Almanakk
  const trykkDag = (dag: number) => { const h = hendelser.filter((x) => paaDag(x, dag)); if (h.length === 1) aapne(h[0]); else { onsket.current = dag; p.maksimer(); } };
  const W = p.bredde - 32, lav = p.h === 1 && !p.stor;
  // Måneden trenger høyde. På lave fliser vises de neste avtalene, som i dag.
  const maaned = p.stor || p.h >= 3 || (p.b >= 2 && p.h >= 2), harTittel = p.visTittel && !p.stor && !(maaned && stil === 'maaned');
  const H = p.hoyde - 32 - (harTittel ? 28 : 0), forste = midnatt(mandag(na), -7 + flytt * 28), vist = new Date(stil === 'turnus' ? midnatt(forste, 10) : vistM);

  const hode = (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: p.stor ? 48 : 30 }}>
      <Tx s={p.stor ? 30 : 22} w="700">{MND[vist.getMonth()]}</Tx><Tx s={p.stor ? 30 : 22} w="700" farge={ROD}>{vist.getFullYear()}</Tx>
      {p.stor ? <View style={{ flexDirection: 'row', gap: 8, marginLeft: 'auto' }}><Knapp ikon="chevron.left" navn="Fire uker tilbake" trykk={() => (stil === 'turnus' ? settFlytt(flytt - 1) : styr.current?.bla(-4))} /><Knapp tekst="I dag" trykk={() => { settFlytt(0); settValgt(t0); styr.current?.idag(); }} /><Knapp ikon="chevron.right" navn="Fire uker fram" trykk={() => (stil === 'turnus' ? settFlytt(flytt + 1) : styr.current?.bla(4))} /></View> : <View style={{ marginLeft: 'auto' }}><Pluss dag={t0} /></View>}
    </View>
  );
  const dagsliste = (dag: number, str: number) => {
    const h = hendelser.filter((x) => paaDag(x, dag)).sort(sorter), rad = (x: (typeof h)[number]) => <Hendelsesrad key={x.id} h={x} dag={dag} na={na} relativ={relativ} str={str} />;
    return (
      <View style={{ flex: 1, gap: 14, paddingTop: 6 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Tx s={str + 6} w="700" style={{ flex: 1 }}>{langDato(dag)}</Tx><Knapp ikon={linje ? 'list.bullet' : 'calendar.day.timeline.left'} navn={linje ? 'Vis som liste' : 'Vis som tidslinje'} trykk={() => settLinje(!linje)} /><Knapp ikon="plus" navn="Ny hendelse" sterk trykk={() => nyHendelse(dag)} /></View>
        <Vaerlinje vaer={vaer} dag={dag} />
        {linje ? <Tidslinje hendelser={hendelser} dager={[dag]} b={W - Math.round((W - 41) * 0.6) - 41} h={H - 110} na={na} vakter={vakter} stripe={stripe} /> : !h.length ? <Tx s={str} svak>Ingen avtaler denne dagen</Tx> : p.stor && h.length > 7 ? <ScrollView showsVerticalScrollIndicator={false} contentContainerStyle={{ gap: 14, paddingBottom: 12 }}>{h.map(rad)}</ScrollView> : p.stor ? <View style={{ gap: 14 }}>{h.map(rad)}</View> : <Rader mellom={12} rader={h.map((x) => ({ id: x.id, rad: rad(x) }))} />}
        {/* Er det plass, vises dagene etter også */}
        {p.stor && !linje && h.length < 6 ? <View style={{ flex: 1, marginTop: 10 }}><Rader mellom={8} rader={dagsrader(hendelser.filter((x) => x.start >= midnatt(Math.max(dag, t0), 1)), Math.max(na, midnatt(dag, 1)), relativ, { dager: 5, str: 18, luft: 10, fraNa: na })} /></View> : null}
      </View>
    );
  };

  const innhold = () => {
    if (p.stor || (p.b === 3 && maaned && stil === 'maaned')) {
      // Måneden til venstre og dagen til høyre, med god luft mellom (Tor 28.12.2026)
      const mb = Math.round((W - 41) * 0.6), str = p.stor ? 20 : 17, mh = H - (p.stor ? 48 : 30) - 34;
      const dager = stil === 'dag' ? [valgt] : stil === 'tre' ? [0, 1, 2].map((i) => midnatt(valgt, i)) : stil === 'uke' ? Array.from({ length: 7 }, (_, i) => midnatt(mandag(valgt), i)) : null;
      const steg = stil === 'uke' ? 7 : stil === 'tre' ? 3 : 1, forst = hendelser.find((x) => !x.heldag && x.slutt > na);
      const dagshode = <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, minHeight: 48 }}><Tx s={26} w="700" style={{ flex: 1 }}>{stil === 'uke' ? `${MND[new Date(valgt).getMonth()]} ${new Date(valgt).getFullYear()}` : langDato(valgt)}</Tx><Knapp ikon="chevron.left" navn="Tilbake" trykk={() => settValgt(midnatt(valgt, -steg))} /><Knapp tekst="I dag" trykk={() => settValgt(t0)} /><Knapp ikon="chevron.right" navn="Fram" trykk={() => settValgt(midnatt(valgt, steg))} /><Knapp ikon="plus" navn="Ny hendelse" sterk trykk={() => nyHendelse(valgt)} /></View>;
      return (
        <View style={{ flex: 1, flexDirection: 'row' }}>
          <View style={{ width: mb, gap: 8 }}>
            {dager ? dagshode : hode}
            {dager ? <Tidslinje hendelser={hendelser} dager={dager} b={mb} h={mh + 24} na={na} vakter={vakter} stripe={stripe} />
              : <><Ukedager str={13} />{stil === 'turnus' ? <Turnus vakter={vakter} forste={forste} uker={5} b={mb} h={mh} na={na} navn />
                : <Maaned styr={styr} utenIdag={p.stor} paaMaaned={paaMaaned} vaer={vaer} hendelser={hendelser} uker={p.stor ? 5 : Math.max(2, Math.min(5, Math.floor(mh / 76)))} b={mb} h={mh} na={na} valgt={valgt} velg={settValgt} vakter={vakter} stripe={stripe} />}</>}
          </View>
          <Skille />
          {dager || stil === 'turnus' || stil === 'neste' ? (
            <View style={{ flex: 1, gap: 22, paddingTop: 6 }}><Neste hendelser={hendelser} na={na} liten={false} /><Rader rader={dagsrader(hendelser.filter((x) => x !== forst), na, relativ, { dager: 6, str: 19, luft: 12 })} mellom={8} /></View>
          ) : dagsliste(valgt, str)}
        </View>
      );
    }
    if (stil === 'dag' && !lav) return <Tidslinje hendelser={hendelser} dager={[t0]} b={W} h={H} na={na} vakter={vakter} stripe={stripe} />;
    if ((stil === 'tre' || stil === 'uke' || (mer && (stil === 'maaned' || stil === 'dag'))) && lav && p.b > 1) return <View style={{ flex: 1, flexDirection: 'row', gap: 18 }}>{Array.from({ length: p.b + 1 }, (_, i) => <Kolonne key={i} dag={midnatt(t0, i)} hendelser={hendelser} na={na} relativ={relativ} />)}</View>;
    if ((stil === 'tre' || stil === 'uke') && !lav) {
      const n = stil === 'tre' ? 3 : 7;
      if (n === 3 || p.b > 1) return <Tidslinje hendelser={hendelser} dager={Array.from({ length: n }, (_, i) => midnatt(n === 3 ? t0 : mandag(na), i))} b={W} h={H} na={na} vakter={vakter} stripe={stripe} />;
      return <Rader mellom={4} rader={Array.from({ length: 7 }, (_, i): Rad => { const d = midnatt(t0, i), h = hendelser.filter((x) => paaDag(x, d) && x.slutt > na).sort(sorter)[0]; return { id: String(d), rad: <Dagsrad dag={d} na={na} tekst={h ? `${h.heldag ? '' : kl(h.start) + ' '}${h.tittel}` : 'Ingen avtaler'} farge={h?.farge} /> }; })} />;
    }
    if (stil === 'turnus') return <View style={{ gap: 6 }}><Ukedager str={13} /><Turnus vakter={vakter} forste={mandag(na)} uker={lav ? 2 : p.h >= 3 ? 5 : 3} b={W} h={H - 24} na={na} /></View>;
    if (stil === 'neste') {
      const forst = hendelser.find((x) => !x.heldag && x.slutt > na);
      return <View style={{ flex: 1, gap: p.b > 1 ? 28 : 16, flexDirection: p.b > 1 ? 'row' : 'column' }}><View style={{ flex: p.b > 1 ? 1 : undefined, justifyContent: 'center' }}><Neste hendelser={hendelser} na={na} liten={lav} /></View>{lav && p.b === 1 ? null : <Rader rader={dagsrader(hendelser.filter((x) => x !== forst), na, relativ, { dager: 4 })} />}</View>;
    }
    if (maaned && stil === 'maaned') {
      const mh = H - 30 - 22;
      return <View style={{ gap: 4 }}>{hode}<Ukedager /><Maaned styr={styr} paaMaaned={paaMaaned} vaer={vaer} velg={trykkDag} hendelser={hendelser} uker={Math.max(3, Math.min(6, Math.round(mh / 88)))} b={W} h={mh} na={na} vakter={vakter} stripe={stripe} /></View>;
    }
    const rader = dagsrader(hendelser, na, relativ, { dager: lav ? 1 : 3 });
    if (!rader.length) return <Tx s={20} w="600">Ingen avtaler de neste 30 dagene</Tx>;
    return <NesteDager rader={rader} idag={hendelser.filter((x) => paaDag(x, t0) && (x.heldag || x.slutt > na)).length} spalter={1} />;
  };
  return (
    <Ramme hoyre={<Pluss dag={t0} />} p={harTittel ? p : { ...p, visTittel: false }} tittel="Almanakk" ikon="calendar" farger={null} bunn="system" standard="tradisjonell" aksent="#2173F2">
      <Data k={k} navn="kalender" p={p} ikon="calendar" viser="Avtalene dine" koble="Kalenderen fra Google må kobles til flisa.">{() => <Hendelsevalg>{innhold()}</Hendelsevalg>}</Data>
    </Ramme>
  );
}

/** Én dag som en smal spalte: dagen og de hele avtalene som får plass */
function Kolonne({ dag, hendelser, na, relativ }: { dag: number; hendelser: Hendelse[]; na: number; relativ: boolean }) {
  const h = hendelser.filter((x) => paaDag(x, dag) && x.slutt > na).sort(sorter);
  return <View style={{ flex: 1, gap: 6 }}><Tx s={17} w="700" farge={dag === midnatt(na) ? '#2173F2' : undefined}>{dag === midnatt(na) ? 'I dag' : dag === midnatt(na, 1) ? 'I morgen' : Stor(UKEDAG[new Date(dag).getDay()])}</Tx>{h.length ? <Rader mellom={4} rest={dag === midnatt(na) && h.length > 1 ? (n) => (n > 0 && n < h.length ? <Tx s={14} w="600" svak>{`${n} til i dag`}</Tx> : null) : undefined} rader={h.map((x) => ({ id: x.id, rad: <Hendelsesrad h={x} dag={dag} na={na} relativ={relativ} enkel str={16} /> }))} /> : <Tx s={16} svak>Ingen avtaler</Tx>}</View>;
}

/** Ny hendelse, øverst til høyre. Trykkflaten er 44, men linja blir ikke høyere. */
function Pluss({ dag }: { dag: number }) {
  return <Pressable onPress={() => nyHendelse(dag)} accessibilityRole="button" accessibilityLabel="Ny hendelse" style={({ pressed }) => [{ width: 44, height: 44, margin: -12, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.6 }]}><Sym navn="plus" str={21} farge="#2173F2" /></Pressable>;
}

function Skille() {
  const t = useTema();
  return <View style={{ width: 1, marginHorizontal: 20, backgroundColor: t.strek }} />;
}

function Dagsrad({ dag, na, tekst, farge }: { dag: number; na: number; tekst: string; farge?: string }) {
  const t = useTema(), d = new Date(dag), idag = midnatt(na) === dag;
  return (
    <View style={{ flexDirection: 'row', gap: 12, alignItems: 'center', minHeight: 44 }}>
      <View style={{ width: 40, height: 40, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: idag ? '#2173F2' : t.flate }}><Tx s={18} w="700" fast farge={idag ? '#fff' : undefined}>{d.getDate()}</Tx></View>
      {farge ? <View style={{ width: 4, height: 28, borderRadius: 2, backgroundColor: farge }} /> : null}
      <Tx s={16} w={farge ? '600' : '400'} svak={!farge} style={{ flex: 1 }}>{tekst}</Tx>
    </View>
  );
}

/** De neste avtalene, hele. Får ikke alle i dag plass, står «2 til i dag» – aldri noe tall for andre dager (Tor 28.12.2026). */
function NesteDager({ rader, idag, spalter }: { rader: Rad[]; idag: number; spalter: number }) {
  const [vist, settVist] = useState(rader.length), igjen = idag - vist;
  return <Rader rader={rader} spalter={spalter} mellom={6} antall={settVist} rest={idag > 1 ? () => (igjen > 0 ? <Tx s={15} w="600" svak>{`${igjen} til i dag`}</Tx> : null) : undefined} />;
}

/** Valgene Almanakk og Kalender deler */
export const KALENDERVALG = [
  { id: 'kalendere', navn: 'Kalendere', slag: 'fra' as const, kilde: 'kalendere', flere: true }, bryter('relativ', '«Om 2 t 10 min» i stedet for klokkeslett'), bryter('felles', 'Bare felles avtaler'), bryter('skjulJobb', 'Skjul jobb'),
  bryter('skjulHeldag', 'Skjul heldagshendelser'), bryter('vaktfarger', 'Egen farge på tidlig, sen og natt'), bryter('vaktstripe', 'Vaktene som stripe bak dagene'),
];

const flis: FlisType = {
  type: 'kalender', navn: 'Almanakk', ikon: 'calendar', farge: '#2173F2', under: 'Måneden, dagen eller turnusen', kategori: 'Tid og vær', b: 1, h: 3, populær: 50, kunTor: true, kilder: ['kalender'],
  valg: [
    ett('stil', 'Utseende', 'maaned', [['maaned', 'Måned'], ['dag', 'Dagen som tidslinje'], ['tre', 'Tre dager'], ['uke', 'Uke'], ['turnus', 'Turnus i farger'], ['neste', 'Neste avtale størst']]), FYLL, ...KALENDERVALG, ...FELLESVALG,
  ],
  Flis: Almanakk,
};
export default flis;
