import { createContext, memo, type ReactNode, type Ref, useContext, useEffect, useImperativeHandle, useMemo, useRef, useState } from 'react';
import { FlatList, Pressable, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { blandet, DAG, Knapp, heleOrd, useAngre, dagerMellom, dagnavn, gjennomsiktig, kl, liste, mandag, midnatt, MND, om, type Props, type Rad, Stor, Sym, TIME, Tx, UKEDAG, ukenr, useTema, v, VAKTFARGE, VAKTNAVN } from './deler-kjente1';
import { type Hendelse, useKilde, useHar, utfor, type Vaersted, type Vakt } from './data';
import { grad, sfSymbol } from './vaerdeler-kjente1';

// Det Almanakk- og Kalender-flisa deler: utvalget av hendelser, månedsruta, tidslinja og listene.

export const BLAA = '#2173F2', ROD = '#FF453A';
export type KalenderInfo = { id: string; navn: string; farge?: string; felles?: boolean };
/** Vakter i jobbkalenderen: samme regel som i Almanakk */
export const erJobb = (h: Hendelse) => /jobb/i.test(h.kalender);
/** «Kveld (fuel)» blir «Kveld» i måneden */
const kort = (h: Hendelse) => (erJobb(h) ? h.tittel.replace(/\s*\([^()]*\)$/, '') || h.tittel : h.tittel);
export const erNattevakt = (h: Hendelse) => !h.heldag && h.slutt - h.start < 20 * TIME && midnatt(h.start) !== midnatt(h.slutt - 1);
/** Hendelsen finnes på dagen. En nattevakt står bare på dagen den starter. */
export const paaDag = (h: Hendelse, dag: number) => {
  const neste = midnatt(dag, 1);
  return erNattevakt(h) ? h.start >= dag && h.start < neste : h.start < neste && h.slutt > dag;
};
export const sorter = (a: Hendelse, b: Hendelse) => (a.heldag === b.heldag ? a.start - b.start : a.heldag ? -1 : 1);
export const aapne = (h: Hendelse) => { void utfor('kalender.aapne', { id: h.id }); };
/** Det samme skjemaet som i Almanakk, foreslått på dagen */
export const nyHendelse = (dag: number) => { void utfor('kalender.ny', { dag }); };

/** Felt broen kan sende i tillegg: rettigheter, digitalt møte og vakt endret i TPO */
export type Avtale = Hendelse & { kanEndres?: boolean; kanFlyttes?: boolean; andresJobb?: boolean; digital?: boolean; alarmSatt?: boolean; endret?: boolean };
const Hold = createContext<((h: Hendelse) => void) | undefined>(undefined);

/** Hold på en hendelse: de samme valgene som i Almanakk, som en linje i flisa i stedet for en meny */
export function Hendelsevalg({ children }: { children: ReactNode }) {
  const [valgt, sett] = useState<Avtale | null>(null), angre = useAngre(), h = valgt;
  const gjor = (handling: string, tekst?: string) => { if (!h) return; sett(null); if (tekst) void angre.gjor(handling, { id: h.id }, tekst); else void utfor(handling, { id: h.id }).then((s) => { if (!s.ok) angre.sett({ tekst: s.feil ?? 'Det gikk ikke' }); }); };
  return (
    <Hold.Provider value={(x) => { angre.sett(null); sett(x); }}>
      {children}
      {h ? (
        <Pressable onPress={() => sett(null)} accessibilityLabel="Lukk valgene" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, zIndex: 4, justifyContent: 'flex-end', padding: 8, backgroundColor: 'rgba(0,0,0,.25)' }}>
          <Panel h={h}>
            <Knapp ikon="info.circle" tekst="Åpne" trykk={() => gjor('kalender.aapne')} />
            {h.andresJobb ? null : <>
              {h.kanEndres ? <Knapp ikon="pencil" tekst="Rediger" trykk={() => gjor('kalender.rediger')} /> : null}
              {h.kanFlyttes ? <Knapp ikon="arrow.turn.up.right" tekst="Til dagen etter" trykk={() => gjor('kalender.flyttDagEtter', `${h.tittel} er flyttet`)} /> : null}
              <Knapp ikon="plus.square.on.square" tekst="Dupliser" trykk={() => gjor('kalender.dupliser')} />
              <Knapp ikon="square.and.arrow.up" tekst="Del" trykk={() => gjor('kalender.del')} />
              {h.kanEndres ? <Knapp ikon="trash" tekst="Slett" trykk={() => gjor('kalender.slett', `${h.tittel} er slettet`)} /> : null}
            </>}
          </Panel>
        </Pressable>
      ) : null}
      {angre.vis}
    </Hold.Provider>
  );
}
function Panel({ h, children }: { h: Hendelse; children: ReactNode }) {
  const t = useTema();
  return <View style={{ borderRadius: 22, padding: 14, gap: 10, backgroundColor: t.mork ? '#2C2C2E' : '#fff' }}><Tx s={18} w="700">{h.tittel}</Tx><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>{children}</View></View>;
}

/** «Husk alarm» på kommende digitale møter: åpner Klokke og merker alarmen som satt */
function Alarm({ h }: { h: Avtale }) {
  const har = useHar('kalender.alarm');
  const f = h.alarmSatt ? '#34C759' : '#FF9F0A';
  if (!har) return null;
  return <Pressable onPress={() => { void utfor('kalender.alarm', { id: h.id }); }} accessibilityRole="button" accessibilityLabel={h.alarmSatt ? 'Alarm satt. Åpne Klokke' : 'Husk alarm. Åpne Klokke'} style={({ pressed }) => [{ minWidth: 56, minHeight: 44, borderRadius: 10, paddingHorizontal: 8, alignItems: 'center', justifyContent: 'center', backgroundColor: gjennomsiktig(f, 0.16) }, pressed && { opacity: 0.6 }]}><Sym navn="alarm" str={18} farge={f} /><Tx s={11} w="600" fast farge={f}>{h.alarmSatt ? 'Satt' : 'Husk alarm'}</Tx></Pressable>;
}

/** Været den dagen, når varselet rekker så langt */
export function useDagsvaer() {
  const k = useKilde('vaer'), s = (k.data as Vaersted[] | undefined)?.[0];
  return useMemo(() => new Map((s?.dager ?? []).map((d) => { const [a, m, dd] = d.dato.split('-').map(Number); return [new Date(a, m - 1, dd).getTime(), d] as const; })), [s]);
}
export type Dagsvaer = ReturnType<typeof useDagsvaer>;
export function Vaerlinje({ vaer, dag }: { vaer: Dagsvaer; dag: number }) {
  const d = vaer.get(dag);
  return d ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Sym navn={sfSymbol(d.symbol)} str={20} flere /><Tx s={17} style={{ flex: 1 }}>{`${grad(d.min)} til ${grad(d.maks)}`}</Tx><Tx s={13} svak>Yr</Tx></View> : null;
}

/** Hendelsene flisa skal vise, etter valgene bak blyanten */
export function useHendelser(p: Props) {
  const k = useKilde('kalender'), info = useKilde('kalendere'), vk = useKilde('vakter');
  const vis = liste(p, 'kalendere'), skjulte = liste(p, 'skjulte'), felles = v(p, 'felles', false), utenJobb = v(p, 'skjulJobb', false), utenHeldag = v(p, 'skjulHeldag', false), vaktfarger = v(p, 'vaktfarger', false);
  const nokkel = JSON.stringify([vis, skjulte, felles, utenJobb, utenHeldag, vaktfarger]);
  const hendelser = useMemo(() => {
    const fellesId = new Set(((info.data ?? []) as KalenderInfo[]).filter((x) => x.felles).map((x) => x.id)), vakter: Vakt[] = vk.data ?? [];
    return (k.data ?? []).filter((h) => (!vis.length || vis.includes(h.kalenderId)) && (vis.length > 0 || !skjulte.includes(h.kalenderId)) && (!felles || fellesId.has(h.kalenderId)) && !(utenJobb && erJobb(h)) && !(utenHeldag && h.heldag))
      .map((h) => { const w = vaktfarger && erJobb(h) ? vakter.find((x) => Math.abs(x.start - h.start) < TIME) : undefined; return w ? { ...h, farge: VAKTFARGE[w.slag][1] } : h; }).sort((a, b) => a.start - b.start);
  }, [k.data, info.data, vk.data, nokkel]);
  return { k, hendelser, vakter: (vk.data ?? []) as Vakt[] };
}

const tidTekst = (h: Hendelse, dag: number) => {
  if (h.heldag) { const n = dagerMellom(h.start, h.slutt - 1); return n > 0 ? `Hele dagen, til ${UKEDAG[new Date(h.slutt - 1).getDay()]} ${new Date(h.slutt - 1).getDate()}.` : 'Hele dagen'; }
  return h.start < dag ? `til ${kl(h.slutt)}` : `${kl(h.start)}–${kl(h.slutt)}`;
};

/** Én hendelse som i Almanakks dagsliste: fargestrek, tittel, tid og sted */
export function Hendelsesrad({ h, dag, na, relativ, str = 17, enkel }: { h: Hendelse; dag: number; na: number; relativ: boolean; str?: number; enkel?: boolean }) {
  const hold = useContext(Hold), a = h as Avtale;
  const nar = relativ && !h.heldag && h.slutt > na && h.start - na < DAG ? (h.start <= na ? `Pågår til ${kl(h.slutt)}` : om(h.start, na)) : tidTekst(h, dag);
  return (
    <Pressable onPress={() => aapne(h)} onLongPress={hold ? () => hold(h) : undefined} delayLongPress={450} accessibilityRole="button" accessibilityLabel={`${h.tittel}, ${nar}`} accessibilityHint="Hold for å redigere, dele eller slette" style={({ pressed }) => [{ flexDirection: 'row', gap: 10, minHeight: 44, paddingVertical: 2 }, pressed && { opacity: 0.6 }]}>
      <View style={{ width: enkel ? 5 : 4, borderRadius: 2, backgroundColor: h.farge }} />
      <View style={{ flex: 1, justifyContent: 'center' }}>
        <Tx s={str} w="600">{h.tittel}</Tx>
        <Tx s={str - 2} svak>{nar}</Tx>
        {h.sted && !enkel ? <View style={{ flexDirection: 'row', gap: 4, alignItems: 'center' }}><Sym navn="mappin.and.ellipse" str={12} farge="#8E8E93" /><Tx s={str - 4} svak style={{ flexShrink: 1 }}>{h.sted}</Tx></View> : null}
      </View>
      {a.digital && !h.heldag && h.start > na ? <Alarm h={a} /> : null}
    </Pressable>
  );
}

/** De neste dagene med innhold. Aldri «og N til»: det som ikke får plass helt, vises ikke. */
export function dagsrader(hendelser: Hendelse[], na: number, relativ: boolean, { dager = 3, str = 17, enkel = false, luft = 6, fraNa = na } = {}): Rad[] {
  const ut: Rad[] = [];
  let n = 0;
  for (let i = 0; i < 31 && n < dager; i++) {
    const dag = midnatt(na, i), h = hendelser.filter((x) => paaDag(x, dag) && (x.heldag || x.slutt > na)).concat(i ? [] : hendelser.filter((x) => erNattevakt(x) && x.start < dag && x.slutt > na)).sort(sorter);
    if (!h.length) continue;
    const plass = n;
    // Dagen og den første hendelsen hører sammen, så dagen aldri står alene
    h.forEach((x, j) => ut.push({ id: `${dag}${x.id}`, rad: (
      <View style={{ gap: 4, paddingTop: j === 0 && plass > 0 ? luft : 0 }}>{j === 0 ? <Tx s={str + 2} w="700">{dagnavn(dag, fraNa)}</Tx> : null}<Hendelsesrad h={x} dag={dag} na={fraNa} relativ={relativ} str={str} enkel={enkel} /></View>
    ) }));
    n++;
  }
  return ut;
}

type Baand = { h: Hendelse; fra: number; til: number; bane: number };
/** Båndene i én uke: heldags over flere dager, og nattevakter midtstilt over midnatt (Nattbaand i Swift) */
function baand(hendelser: Hendelse[], man: number): Baand[] {
  const slutt = midnatt(man, 7), ut: Baand[] = [];
  for (const h of hendelser) {
    if (h.slutt <= man - DAG || h.start >= slutt) continue;
    if (erNattevakt(h)) {
      const midt = ((h.start + h.slutt) / 2 - man) / DAG, fra = Math.max(0, midt - 0.68), til = Math.min(7, midt + 0.32);
      if (midt - 0.68 >= -0.01 && til > fra && fra < 7) ut.push({ h, fra, til, bane: 0 });
    } else if (h.heldag || midnatt(h.start) !== midnatt(h.slutt - 1)) {
      if (h.slutt <= man) continue;
      ut.push({ h, fra: Math.max(0, dagerMellom(man, h.start)), til: Math.min(7, dagerMellom(man, h.slutt - 1) + 1), bane: 0 });
    }
  }
  ut.sort((a, b) => a.fra - b.fra || b.til - b.fra - (a.til - a.fra));
  const ender: number[] = [];
  for (const b of ut) { let i = ender.findIndex((e) => e <= b.fra + 0.001); if (i < 0) i = ender.length; ender[i] = b.til; b.bane = i; }
  return ut;
}

const HODE = 28, LINJE = 16;
type Ukerad = { man: number; hendelser: Hendelse[]; maaned: number; b: number; h: number; na: number; valgt?: number; velg?: (dag: number) => void; vakter?: Vakt[]; stripe?: boolean; vaer?: Dagsvaer };

/** Én uke. Titlene deles bare mellom ord, og går over to linjer når dagen har plass. */
const Uke = memo(function Uke({ man, hendelser, maaned, b, h, na, valgt, velg, vakter, stripe, vaer }: Ukerad) {
  const t = useTema(), hold = useContext(Hold), cb = b / 7, linjer = Math.max(0, Math.floor((h - HODE - 1) / LINJE)), bd = baand(hendelser, man);
  return (
    <View style={{ height: h, width: b, flexDirection: 'row', borderTopWidth: 0.5, borderColor: t.strek }}>
      {Array.from({ length: 7 }, (_, i) => {
        const dag = midnatt(man, i), d = new Date(dag), idag = dag === midnatt(na), inne = d.getMonth() === maaned;
        const baner = bd.filter((x) => x.fra < i + 1 && x.til > i).reduce((m, x) => Math.max(m, x.bane + 1), 0), fri = Math.max(0, linjer - baner);
        const egne = hendelser.filter((x) => !x.heldag && !erNattevakt(x) && midnatt(x.start) === midnatt(x.slutt - 1) && paaDag(x, dag));
        const vis = egne.length > fri ? egne.slice(0, Math.max(0, fri - 1)) : egne, prikker = [...bd.filter((x) => x.bane >= linjer && x.fra < i + 1 && x.til > i).map((x) => x.h), ...egne.slice(vis.length)];
        let ekstra = Math.max(0, fri - egne.length);
        const vakt = stripe ? vakter?.find((x) => midnatt(x.start) === dag) : undefined, v = cb >= 44 ? vaer?.get(dag) : undefined;
        const rute = (
          <View style={{ flex: 1, overflow: 'hidden', borderLeftWidth: i ? 0.5 : 0, borderColor: t.strek, backgroundColor: valgt === dag ? gjennomsiktig(BLAA, 0.2) : vakt ? gjennomsiktig(VAKTFARGE[vakt.slag][1], 0.24) : inne ? undefined : t.flate }}>
            <View style={{ height: HODE, paddingTop: 3, paddingHorizontal: 3, flexDirection: 'row' }}>
              {i === 0 ? <Tx s={10} w="700" fast farge={man === mandag(na) ? BLAA : undefined} svak>{ukenr(dag)}</Tx> : null}
              <View style={{ flex: 1 }} />
              {v && !(d.getDate() === 1 && cb < 70) && !(i === 0 && cb < 54) ? <View style={{ paddingTop: 5, paddingRight: 2 }}><Sym navn={sfSymbol(v.symbol)} str={11} farge="#8E8E93" /></View> : null}
              <View style={{ minWidth: 22, height: 22, paddingHorizontal: d.getDate() === 1 ? 5 : 0, borderRadius: 11, alignItems: 'center', justifyContent: 'center', backgroundColor: idag ? BLAA : d.getDate() === 1 ? '#8E8E93' : undefined }}>
                <Tx s={d.getDate() === 1 ? 10 : 13} w={idag ? '700' : '500'} fast farge={idag || d.getDate() === 1 ? '#fff' : inne ? t.tekst : t.svak}>{d.getDate() === 1 ? `1. ${MND[d.getMonth()].slice(0, 3)}` : d.getDate()}</Tx>
              </View>
            </View>
            <View style={{ height: Math.min(baner, linjer) * LINJE }} />
            {vis.map((x) => {
              const endret = (x as Avtale).endret, en = heleOrd(kort(x), cb - 15, 11), to = !en.hel && ekstra > 0 && cb >= 60 ? heleOrd(kort(x), cb - 15, 11, 2) : en;
              if (to.linjer.length > 1) ekstra--;
              return (
                <View key={x.id} style={{ height: LINJE * to.linjer.length, flexDirection: 'row', gap: 3, paddingLeft: 3, overflow: 'hidden' }}>
                  <View style={{ height: LINJE, justifyContent: 'center' }}>{endret ? <Sym navn="exclamationmark.triangle.fill" str={9} farge="#FF9F0A" /> : <View style={{ width: 7, height: 7, borderRadius: 4, backgroundColor: x.farge }} />}</View>
                  <Tx s={to.str} w={endret ? '600' : undefined} farge={endret ? '#FF9F0A' : undefined} fast numberOfLines={to.linjer.length} ellipsizeMode="clip" style={{ width: 400, lineHeight: LINJE }}>{to.linjer.join('\n')}</Tx>
                </View>
              );
            })}
            {prikker.length ? <View style={{ flexDirection: 'row', gap: 3, paddingLeft: 3, paddingTop: fri > 0 ? 4 : 0, position: fri > 0 ? 'relative' : 'absolute', bottom: fri > 0 ? undefined : 2 }}>{prikker.slice(0, 4).map((x) => <View key={x.id} style={{ width: 6, height: 6, borderRadius: 3, backgroundColor: x.farge }} />)}</View> : null}
          </View>
        );
        return velg ? <Pressable key={i} onPress={() => velg(dag)} accessibilityRole="button" accessibilityState={{ selected: valgt === dag }} accessibilityLabel={`${dagnavn(dag, na)}, ${egne.length + baner} hendelser`} style={({ pressed }) => [{ flex: 1 }, pressed && { opacity: 0.6 }]}>{rute}</Pressable>
          : <View key={i} style={{ flex: 1 }}>{rute}</View>;
      })}
      {bd.filter((x) => x.bane < linjer).map((x) => {
        const endret = (x.h as Avtale).endret, f = endret ? '#FF9F0A' : x.h.farge, bb = (x.til - x.fra) * cb - 3;
        return (
          <Pressable key={x.h.id} onPress={() => aapne(x.h)} onLongPress={hold ? () => hold(x.h) : undefined} delayLongPress={450} hitSlop={4} accessibilityRole="button" accessibilityLabel={x.h.tittel}
            style={({ pressed }) => [{ position: 'absolute', left: x.fra * cb + 1.5, width: bb, top: HODE + x.bane * LINJE, height: 15, borderRadius: 3, paddingHorizontal: 4, overflow: 'hidden', backgroundColor: gjennomsiktig(f, t.mork ? 0.42 : 0.22), borderWidth: endret ? 1.5 : t.mork ? 0.75 : 0, borderColor: gjennomsiktig(f, endret ? 1 : 0.75) }, pressed && { opacity: 0.55 }]}>
            <Tx s={heleOrd(kort(x.h), bb - 8, 11).str} w="600" fast farge={endret ? '#FF9F0A' : undefined} numberOfLines={1} ellipsizeMode="clip" style={{ width: 600, lineHeight: 14 }}>{(endret ? '⚠ ' : '') + heleOrd(kort(x.h), bb - 8, 11).linjer[0]}</Tx>
          </Pressable>
        );
      })}
    </View>
  );
});

/** Ti år hver vei. Bare ukene på skjermen tegnes. */
const FOR = 520, UKER = Array.from({ length: FOR * 2 }, (_, i) => i);
export type Maanedstyr = { idag: () => void; bla: (uker: number) => void };
/** Almanakks måned: hele uker som ruller loddrett, bånd og hendelser. Får ikke alt plass, blir resten prikker – aldri «N til». */
export function Maaned({ styr, paaMaaned, utenIdag, ...p }: Omit<Ukerad, 'man' | 'maaned' | 'h'> & { uker: number; h: number; styr?: Ref<Maanedstyr>; paaMaaned: (ms: number) => void; /** «I dag» står alt i hodet */ utenIdag?: boolean }) {
  const rh = p.h / p.uker, liste = useRef<FlatList<number>>(null), rolig = useRolig(), man0 = mandag(p.na), topp = useRef(FOR - 1), [vist, settVist] = useState(midnatt(man0, 3)), [retning, settRetning] = useState(0);
  const maaned = new Date(vist).getMonth(), gaa = (i: number) => liste.current?.scrollToOffset({ offset: Math.max(0, i) * rh, animated: !rolig && Math.abs(i - topp.current) < 9 });
  useImperativeHandle(styr, () => ({ idag: () => gaa(FOR - 1), bla: (n) => gaa(topp.current + n) }));
  // Ny høyde (maksimert eller minimert): den samme uka blir stående øverst
  useEffect(() => { liste.current?.scrollToOffset({ offset: topp.current * rh, animated: false }); }, [rh]);
  const rullet = (y: number) => {
    const i = Math.round(y / rh);
    if (i === topp.current) return;
    topp.current = i;
    const m = midnatt(man0, (i - FOR) * 7 + 10), r = i > FOR ? -1 : i + p.uker <= FOR ? 1 : 0;
    settRetning(r);
    if (new Date(m).getMonth() !== new Date(vist).getMonth() || new Date(m).getFullYear() !== new Date(vist).getFullYear()) { settVist(m); paaMaaned(m); }
  };
  return (
    <View style={{ width: p.b, height: p.h }}>
      <FlatList ref={liste} data={UKER} keyExtractor={String} getItemLayout={(_, i) => ({ length: rh, offset: rh * i, index: i })} initialScrollIndex={FOR - 1} initialNumToRender={p.uker + 1} windowSize={3} snapToInterval={rh} decelerationRate="fast" showsVerticalScrollIndicator={false} scrollsToTop={false}
        scrollEventThrottle={32} onScroll={(s) => rullet(s.nativeEvent.contentOffset.y)} extraData={[p, maaned]}
        renderItem={({ item }) => <Uke man={midnatt(man0, (item - FOR) * 7)} maaned={maaned} hendelser={p.hendelser} b={p.b} h={rh} na={p.na} valgt={p.valgt} velg={p.velg} vakter={p.vakter} stripe={p.stripe} vaer={p.vaer} />} />
      {retning && !utenIdag ? <View style={{ position: 'absolute', right: 6, bottom: 6 }}><Pressable onPress={() => gaa(FOR - 1)} accessibilityRole="button" accessibilityLabel="Gå til i dag" style={({ pressed }) => [{ minHeight: 44, borderRadius: 22, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center', gap: 6, backgroundColor: BLAA }, pressed && { opacity: 0.6 }]}><Tx s={15} w="600" fast farge="#fff">I dag</Tx><Sym navn={retning < 0 ? 'arrow.up' : 'arrow.down'} str={14} farge="#fff" /></Pressable></View> : null}
    </View>
  );
}

export function Ukedager({ str = 11 }: { str?: number }) {
  return <View style={{ flexDirection: 'row' }}>{['M', 'T', 'O', 'T', 'F', 'L', 'S'].map((x, i) => <View key={i} style={{ flex: 1, alignItems: 'center' }}><Tx s={str} w="600" svak fast>{x}</Tx></View>)}</View>;
}

/** Dagen, tre dager eller uka som tidslinje med nå-strek. En nattevakt går ut av den ene dagen og inn i den neste. */
export function Tidslinje({ hendelser, dager, b, h, na, vakter, stripe }: { hendelser: Hendelse[]; dager: number[]; b: number; h: number; na: number; vakter?: Vakt[]; stripe?: boolean }) {
  const hold = useContext(Hold);
  const t = useTema(), flere = dager.length > 1, topp = flere ? 26 : 0, venstre = 34;
  const inne = hendelser.filter((x) => !x.heldag && dager.some((d) => x.start < midnatt(d, 1) && x.slutt > d)), heldag = dager.map((d) => hendelser.filter((x) => x.heldag && paaDag(x, d)));
  const hel = Math.min(2, Math.max(0, ...heldag.map((x) => x.length))) * 22;
  // 7–22, og mer når hendelsene trenger det
  let fra = 7, til = 22;
  for (const d of dager) {
    for (const x of inne) if (x.slutt > d && x.start < midnatt(d, 1)) { fra = Math.min(fra, x.start <= d ? 0 : new Date(x.start).getHours()); til = Math.max(til, x.slutt >= midnatt(d, 1) ? 24 : Math.ceil((x.slutt - d) / TIME)); }
    if (midnatt(na) === d) { fra = Math.min(fra, new Date(na).getHours()); til = Math.max(til, new Date(na).getHours() + 1); }
  }
  const ph = (h - topp - hel - 8) / (til - fra), y = (ms: number, d: number) => (Math.min(til, Math.max(fra, (ms - d) / TIME)) - fra) * ph, kb = (b - venstre) / dager.length, steg = ph < 14 ? 4 : ph < 26 ? 2 : 1;
  return (
    <View style={{ width: b, height: h, overflow: 'hidden' }}>
      {flere ? <View style={{ flexDirection: 'row', height: topp, paddingLeft: venstre }}>{dager.map((d) => <View key={d} style={{ width: kb, alignItems: 'center' }}><Tx s={kb < 70 ? 13 : 15} w="700" fast farge={d === midnatt(na) ? BLAA : undefined}>{`${Stor(UKEDAG[new Date(d).getDay()]).slice(0, kb > 130 ? 9 : 3)} ${new Date(d).getDate()}.`}</Tx></View>)}</View> : null}
      {heldag.map((hs, i) => hs.slice(0, 2).map((x, j) => (
        <View key={x.id + i} style={{ position: 'absolute', left: venstre + i * kb + 2, width: kb - 4, top: topp + j * 22, height: 20, borderRadius: 5, paddingHorizontal: 6, overflow: 'hidden', backgroundColor: gjennomsiktig(x.farge, 0.4) }}><Tx s={13} w="600" fast numberOfLines={1} ellipsizeMode="clip" style={{ width: 600 }}>{heleOrd(x.tittel, kb - 18, 13).linjer[0]}</Tx></View>
      )))}
      <View style={{ position: 'absolute', left: 0, right: 0, top: topp + hel + 6, bottom: 0 }}>
        {Array.from({ length: til - fra + 1 }, (_, i) => fra + i).filter((x) => x % steg === 0).map((x) => (
          <View key={x} style={{ position: 'absolute', left: 0, right: 0, top: (x - fra) * ph, flexDirection: 'row' }}>
            <Tx s={12} svak fast style={{ width: venstre - 6, marginTop: x === fra ? -3 : -8, textAlign: 'right' }}>{x === til ? '' : String(x).padStart(2, '0')}</Tx>
            <View style={{ flex: 1, height: 0.5, marginLeft: 6, backgroundColor: t.strek }} />
          </View>
        ))}
        {dager.map((d, i) => {
          const her = inne.filter((x) => x.start < midnatt(d, 1) && x.slutt > d).sort((a, q) => a.start - q.start), spor: number[] = [];
          const plass = her.map((x) => { let s = spor.findIndex((e) => e <= x.start); if (s < 0) s = spor.length; spor[s] = x.slutt; return s; }), n = Math.max(1, spor.length);
          return (
            <View key={d} style={{ position: 'absolute', left: venstre + i * kb, width: kb, top: 0, bottom: 0, borderLeftWidth: i ? 0.5 : 0, borderColor: t.strek }}>
              {stripe ? vakter?.filter((x) => x.start < midnatt(d, 1) && x.slutt > d).map((x) => <View key={x.id} style={{ position: 'absolute', left: 0, right: 0, top: y(x.start, d), height: y(x.slutt, d) - y(x.start, d), backgroundColor: gjennomsiktig(VAKTFARGE[x.slag][1], 0.22) }} />) : null}
              {her.map((x, j) => {
                const y0 = y(x.start, d), hh = Math.max(20, y(x.slutt, d) - y0 - 2), bb = (kb - 4) / n, linjer = Math.floor((hh - 4) / 17), fortsetter = x.start < d;
                return (
                  <Pressable key={x.id} onPress={() => aapne(x)} onLongPress={hold ? () => hold(x) : undefined} delayLongPress={450} accessibilityRole="button" accessibilityLabel={`${x.tittel}, ${tidTekst(x, d)}`} hitSlop={{ top: 6, bottom: 6 }}
                    style={({ pressed }) => [{ position: 'absolute', left: 2 + plass[j] * bb, width: bb - 2, top: y0, height: hh, borderRadius: 7, borderTopLeftRadius: fortsetter ? 0 : 7, borderTopRightRadius: fortsetter ? 0 : 7, borderLeftWidth: 4, borderLeftColor: x.farge, backgroundColor: blandet(x.farge, t.mork ? '#1C1C1E' : '#FFFFFF', t.mork ? 0.45 : 0.25), paddingHorizontal: 5, paddingVertical: 1, overflow: 'hidden' }, pressed && { opacity: 0.6 }]}>
                    {bb > 44 ? <Tx s={bb > 120 ? 15 : 12} w="600" fast numberOfLines={Math.max(1, linjer)} ellipsizeMode="clip" style={{ lineHeight: 17 }}>{heleOrd(x.tittel, bb - 14, bb > 120 ? 15 : 12, Math.max(1, bb > 120 ? linjer - 1 : linjer)).linjer.join('\n')}</Tx> : null}
                    {bb > 120 && linjer > 1 ? <Tx s={13} svak fast>{tidTekst(x, d)}</Tx> : null}
                  </Pressable>
                );
              })}
              {d === midnatt(na) ? <View pointerEvents="none" style={{ position: 'absolute', left: -4, right: 0, top: y(na, d) - 1, height: 2, backgroundColor: '#FF9F0A' }}><View style={{ position: 'absolute', left: -1, top: -4, width: 10, height: 10, borderRadius: 5, backgroundColor: '#FF9F0A' }} /></View> : null}
            </View>
          );
        })}
      </View>
    </View>
  );
}

/** Turnusen som farger: tidlig, sen, natt og fri */
export function Turnus({ vakter, forste, uker, b, h, na, navn }: { vakter: Vakt[]; forste: number; uker: number; b: number; h: number; na: number; navn?: boolean }) {
  const t = useTema(), rh = h / uker, cb = b / 7;
  return (
    <View style={{ width: b, height: h }}>
      {Array.from({ length: uker }, (_, u) => (
        <View key={u} style={{ flexDirection: 'row', height: rh }}>
          {Array.from({ length: 7 }, (_, i) => {
            const dag = midnatt(forste, u * 7 + i), w = vakter.find((x) => midnatt(x.start) === dag), idag = dag === midnatt(na), stort = rh > 62 && cb > 60;
            return (
              <View key={i} accessibilityLabel={`${dagnavn(dag, na)}: ${w ? VAKTNAVN[w.slag] : 'ingen vakt'}`} style={{ width: cb - 4, height: rh - 4, margin: 2, borderRadius: Math.min(12, rh / 4), alignItems: 'center', justifyContent: 'center', backgroundColor: w ? VAKTFARGE[w.slag][1] : t.flate, borderWidth: idag ? 3 : 0, borderColor: t.tekst }}>
                <Tx s={stort ? 17 : Math.min(15, rh * 0.42)} w="700" fast farge={w ? '#fff' : t.svak}>{new Date(dag).getDate()}</Tx>
                {w && rh > 40 ? <Tx s={stort || navn ? 13 : 11} w="600" fast farge="#fff">{cb > 52 ? VAKTNAVN[w.slag] : VAKTNAVN[w.slag].slice(0, 1)}</Tx> : null}
                {w && stort && rh > 84 ? <Tx s={13} fast farge="rgba(255,255,255,.85)">{kl(w.start)}</Tx> : null}
              </View>
            );
          })}
        </View>
      ))}
    </View>
  );
}

/** Den neste avtalen størst */
export function Neste({ hendelser, na, liten }: { hendelser: Hendelse[]; na: number; liten: boolean }) {
  const h = hendelser.find((x) => !x.heldag && x.slutt > na);
  if (!h) return <Tx s={20} w="600">Ingen avtaler de neste ukene</Tx>;
  return (
    <Pressable onPress={() => aapne(h)} accessibilityRole="button" accessibilityLabel={`${h.tittel}, ${om(h.start, na)}`} style={({ pressed }) => [{ gap: 3 }, pressed && { opacity: 0.6 }]}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><View style={{ width: 12, height: 12, borderRadius: 6, backgroundColor: h.farge }} /><Tx s={liten ? 17 : 19} w="700" svak>{om(h.start, na)}</Tx></View>
      <Tx s={liten ? 25 : 32} w="800">{h.tittel}</Tx>
      <Tx s={liten ? 16 : 19} svak>{`${dagnavn(h.start, na)} ${kl(h.start)}–${kl(h.slutt)}${h.sted ? ` · ${h.sted}` : ''}`}</Tx>
    </Pressable>
  );
}
