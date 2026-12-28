import { type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Pressable, ScrollView, View } from 'react-native';
import { useRolig } from '../bevegelse';
import { useTilstand } from '../bro';
import { draAktiv } from '../dra/dra';
import { Knp, Ramme, TarTrykk, Tx, useToner } from '../egne/deler';
import { MedKilder } from '../egne/tegner';
import { Ikon } from '../felles';
import { type Kilde, useKilde, utfor } from '../fliser/data';
import type { FlisProps, FlisType } from '../fliser/typer';
import { boble } from '../meny/butikk';
import { bareProfil, finnType } from '../meny/katalog';
import { useAapen } from '../meny/laast';
import { useLager } from '../meny/lager';
import { erSpolt } from '../meny/tid';
import { erTillatt, katalogFor, profil } from '../meny/vegg';
import { useNa } from '../nyeFliser';
import { Kortflis } from './Kortet';
import { alleGivere, erHelseflis, giver, type Kort, type Kortinnhold, samle, situasjonen } from './kort';
import './kjente';
import { kiValg, laert, likte, meldKort, minnet, regien, settMinne, visSjeldnere } from './lager';
import { rekkefolge, steg, tell, type Valgt } from './motor';
import { lesOppsett, passer, regelgrunn, type SmartOppsett } from './regler';

// Smartflisa: én flis som viser det som passer nå. På veggen ser den ut som en helt vanlig flis (Tor 28.12.2026 kl. 12.30).
// Hvorfor, «Fest dette» og «Vis sjeldnere» står bare i den store visningen og bak blyanten.

/** Aldri med fra start: post, penger, helse og alt som er Elisabeths. Han kan slå på post, penger og helse selv. */
const UTE = new Set(['brev', 'epost', 'sparemal', 'formue', 'budsjett', 'kasserer', 'smart', 'bunke', 'moduser', 'egen', 'profil']);
export const erElisabeths = (type: string) => /^e-|elisabeth|vaner|symptom/i.test(type);
/** Flisene som kan være med, og om de er det */
export function kanVaereMed(oppsett: SmartOppsett): string[] {
  return [...new Set([...alleGivere().map((g) => g.flis), ...oppsett.regler.map((r) => r.flis), oppsett.ellers])].filter((t) => t && erTillatt(t) && !erElisabeths(t) && !['smart', 'bunke', 'profil'].includes(t) && (giver(t) || finnType(t)));
}
export const erMed = (valg: Record<string, unknown>, type: string) => { const m = valg.med as Record<string, boolean> | undefined, v = m && typeof m === 'object' ? m[type] : undefined; return typeof v === 'boolean' ? v : !UTE.has(type) && !erHelseflis(type, finnType(type)?.kilder); };

/** Kortene fra reglene hans: hele flisa, som i Swift. Den øverste teller mest. */
function regelkort(o: SmartOppsett, d: Record<string, Kilde<unknown>>, naa: number): Kort[] {
  const antall = (k: string, f: (x: any) => boolean) => (Array.isArray(d[k]?.data) ? (d[k].data as any[]).filter(f).length : 0);
  const t = { naa, vakter: (d.vakter?.data as any[] | undefined) ?? [], spiller: !!(d.musikk?.data as { spiller?: boolean } | undefined)?.spiller, antall: { handle: antall('handleliste', (x) => !x.ferdig), huske: antall('huskeliste', (x) => !x.ferdig), beskjed: antall('beskjeder', (x) => !x.sett) } };
  const navn = (f: string) => finnType(f)?.navn ?? giver(f)?.navn ?? f;
  // Har flisa egne kort, er regelen en grunn til å løfte dem, ikke enda et kort
  const ut = o.regler.flatMap((r, i): Kort[] => (!finnType(r.flis) || giver(r.flis) || !passer(r, t) ? [] : [{ id: `flis:${r.flis}`, flis: r.flis, tittel: navn(r.flis), vekt: Math.max(40, 68 - i * 5), grunn: regelgrunn(r, navn(r.flis)), naer: !!finnType(r.flis)?.kunNaer, heleFlisa: true, send: erHelseflis(r.flis, finnType(r.flis)?.kilder) ? undefined : { emne: navn(r.flis), status: r.naar === 'spiller' ? 'musikken er på' : r.naar === 'liste' ? 'det står noe der' : '' } }]));
  if (finnType(o.ellers) && !ut.some((k) => k.flis === o.ellers)) ut.push({ id: `flis:${o.ellers}`, flis: o.ellers, tittel: navn(o.ellers), vekt: 20, grunn: 'Ingenting annet er viktigere akkurat nå.', naer: !!finnType(o.ellers)?.kunNaer, heleFlisa: true });
  return ut;
}
/** Regler på fliser som har egne kort: løfter alle kortene derfra litt mens regelen passer */
function medRegler(l: Kort[], o: SmartOppsett, naa: number, vakter: any[], spiller: boolean): Kort[] {
  const loft = new Map(o.regler.map((r, i) => [r.flis, passer(r, { naa, vakter, spiller, antall: {} }) ? Math.max(4, 12 - i * 2) : 0] as const));
  return l.map((k) => (k.vekt < 90 && loft.get(k.flis) ? { ...k, vekt: Math.min(89, k.vekt + loft.get(k.flis)!) } : k));
}

/** `bare`: «Smart» som utseende på én flis. Da er det bare kortene derfra. */
export function SmartFlis({ p, bare }: { p: FlisProps; bare?: string }) {
  useLager();
  const o = lesOppsett(p.valg.smart), tor = profil() === 'Tor';
  const med = bare ? [bare] : kanVaereMed(o).filter((t) => erMed(p.valg, t) && (tor || (!giver(t)?.kunTor && !finnType(t)?.kunTor)));
  // Kildene til kortene, og de reglene trenger. Uten Claude hentes ikke noe for fliser som ikke er med.
  const kilder = [...new Set(['vakter', ...med.flatMap((t) => giver(t)?.kilder ?? []), ...(bare ? [] : o.regler.filter((r) => med.includes(r.flis)).flatMap((r) => (r.naar === 'spiller' ? ['musikk'] : r.flis === 'handle' ? ['handleliste'] : r.flis === 'huske' ? ['huskeliste'] : r.flis === 'beskjed' ? ['beskjeder'] : [])))])].sort();
  return <MedKilder key={kilder.join()} navn={kilder}>{(d) => <Motor p={p} bare={bare} med={med} o={{ regler: o.regler.filter((r) => med.includes(r.flis)), ellers: med.includes(o.ellers) ? o.ellers : '' }} d={d} />}</MedKilder>;
}

function Motor({ p, bare, med, o, d }: { p: FlisProps; bare?: string; med: string[]; o: SmartOppsett; d: Record<string, Kilde<unknown>> }) {
  const naa = useNa(60000), aapen = useAapen(), skjerm = useKilde('skjerm').data, rolig = useRolig(), rort = useRef(0), t = useTilstand();
  const vakter = d.vakter?.data as any[] | undefined, fest = typeof p.valg.festKort === 'string' ? p.valg.festKort : null;
  const inn = (tid: number) => {
    const s = situasjonen(tid, vakter);
    const kort = [...medRegler(samle(med, d, s), o, tid, vakter ?? [], !!(d.musikk?.data as { spiller?: boolean } | undefined)?.spiller), ...(bare ? [] : regelkort(o, d, tid))];
    return { kort, s, laert: laert(), minne: minnet(p.id), regi: regien(tid), aapen, fest };
  };
  const [viser, settViser] = useState<Valgt | null>(() => steg(inn(Date.now()), { roligSiden: 0 }).valgt);
  const vurder = (straks = false) => {
    if (erSpolt() || t.rediger || draAktiv()) return;
    const i = inn(Date.now()), r = steg(i, { roligSiden: Math.max(rort.current, skjerm?.sistRort ?? 0), stor: p.stor, straks });
    if (r.minne !== i.minne) settMinne(p.id, r.minne);
    settViser(r.valgt);
  };
  const v = useRef(vurder); v.current = vurder;
  const merke = Object.entries(d).map(([k, x]) => `${k}${x.status}${x.hentet ?? ''}${Array.isArray(x.data) ? x.data.length : ''}`).join();
  useEffect(() => { v.current(); }, [naa, merke, aapen, fest, p.stor, JSON.stringify(p.valg.med), JSON.stringify(p.valg.smart)]);
  // Lista til Claude, bare når det er slått på. Den er den samme fra alle smartflisene.
  useEffect(() => { if (!bare && !erSpolt()) meldKort(d, situasjonen(Date.now(), vakter), katalogFor().filter((x) => !bareProfil(x)).map((x) => x.type)); }, [naa, merke, kiValg().paa]);
  // Å gjøre kortet stort er et tegn på at han liker det
  const sist = useRef(p.stor);
  useEffect(() => { if (p.stor && !sist.current && viser) likte(viser.kort.id); sist.current = p.stor; }, [p.stor]);
  const brukt = async (k: Kort, h: NonNullable<Kortinnhold['handling']>) => { likte(k.id); const s = await utfor(h.navn, h.data); boble(s.ok ? (h.navn === 'app.aapne' ? 'Åpner appen' : 'Gjort') : s.feil ?? 'Det gikk ikke', s.ok ? s.angre : undefined); };
  const bytt = (id: string) => { const i = inn(Date.now()), k = rekkefolge({ ...i, fest: null }).find((x) => x.kort.id === id); if (!k) return; settMinne(p.id, { ...tell(i.minne, i.s.naa), viser: id, siden: i.s.naa }); settViser(k); likte(id); };
  const livlig = p.valg.utseende !== 'tradisjonell';
  return (
    <View style={{ flex: 1 }} onTouchStart={() => { rort.current = Date.now(); }}>
      {!viser ? <Tom livlig={livlig} />
        : p.stor ? <Stor p={p} v={viser} alle={rekkefolge(inn(naa))} naa={naa} livlig={livlig} brukt={brukt} bytt={bytt} neste={() => v.current(true)} />
        : <Toning nokkel={viser.kort.id} rolig={rolig}><Kortflis k={viser.kort} p={p} naa={naa} livlig={livlig} trykk={(h) => brukt(viser.kort, h)} /></Toning>}
    </View>
  );
}

/** Det gamle blir stående under mens det nye toner inn, så flisa aldri blinker */
function Toning({ nokkel, rolig, children }: { nokkel: string; rolig: boolean; children: ReactNode }) {
  const naa = useRef({ nokkel, el: children }), [gammel, settGammel] = useState<ReactNode>(null), v = useMemo(() => new Animated.Value(1), []);
  if (naa.current.nokkel === nokkel) naa.current.el = children;
  useEffect(() => {
    if (naa.current.nokkel === nokkel) return;
    const for_ = naa.current.el;
    naa.current = { nokkel, el: children };
    if (rolig) return;
    settGammel(for_); v.setValue(0);
    const a = Animated.timing(v, { toValue: 1, duration: 700, easing: Easing.inOut(Easing.quad), useNativeDriver: true });
    a.start(() => settGammel(null));
    return () => a.stop();
  }, [nokkel]);
  return <View style={{ flex: 1 }}>{gammel ? <View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0 }}>{gammel}</View> : null}<Animated.View style={{ flex: 1, opacity: v }}>{children}</Animated.View></View>;
}

function Tom({ livlig }: { livlig: boolean }) {
  return <Ramme farge="#33305C" livlig={livlig} ikon="sparkles" tittel="Smartflis"><View style={{ flex: 1, justifyContent: 'center', gap: 6 }}><Tx style={{ fontSize: 24, fontWeight: '800' }}>Ingenting nå</Tx><Tx svak style={{ fontSize: 17 }}>Den viser noe når det passer</Tx></View></Ramme>;
}

function Stor({ p, v, alle, naa, livlig, brukt, bytt, neste }: { p: FlisProps; v: Valgt; alle: Valgt[]; naa: number; livlig: boolean; brukt: (k: Kort, h: NonNullable<Kortinnhold['handling']>) => void; bytt: (id: string) => void; neste: () => void }) {
  const bred = p.bredde > 760, sb = bred ? 330 : p.bredde, kb = bred ? p.bredde - sb - 10 : p.bredde, kh = bred ? p.hoyde : p.hoyde * 0.46, festet = p.valg.festKort === v.kort.id;
  return (
    <View style={{ flex: 1, flexDirection: bred ? 'row' : 'column', gap: 10 }}>
      <View style={{ width: kb, height: kh }}><Kortflis k={v.kort} p={{ ...p, bredde: kb, hoyde: kh, stor: !!v.kort.heleFlisa, b: kb > 460 ? 2 : 1, h: 2 }} naa={naa} livlig={livlig} trykk={(h) => brukt(v.kort, h)} /></View>
      <View style={{ width: sb, flex: bred ? undefined : 1 }}>
        <Ramme farge="#33305C" livlig={livlig}>
          <Sidepanel v={v} alle={alle} festet={festet} bytt={bytt} fest={() => { const for_ = p.valg.festKort ?? null; p.settValg({ festKort: festet ? null : v.kort.id }); boble(festet ? 'Flisa bytter selv igjen' : `«${v.kort.tittel}» blir stående`, () => p.settValg({ festKort: for_ })); }} sjeldnere={() => { if (festet) p.settValg({ festKort: null }); visSjeldnere(v.kort); setTimeout(neste, 0); }} />
        </Ramme>
      </View>
    </View>
  );
}
function Sidepanel({ v, alle, festet, bytt, fest, sjeldnere }: { v: Valgt; alle: Valgt[]; festet: boolean; bytt: (id: string) => void; fest: () => void; sjeldnere: () => void }) {
  const t = useToner(), andre = alle.filter((x) => x.kort.id !== v.kort.id);
  return (
    <TarTrykk stil={{ flex: 1, gap: 14 }}>
      <View style={{ gap: 4 }}><Tx svak style={{ fontSize: 15, fontWeight: '700' }}>Hvorfor ser jeg dette?</Tx><Tx style={{ fontSize: 20, lineHeight: 26, fontWeight: '700' }}>{v.grunn}</Tx>{v.av === 'regi' ? <Tx svak style={{ fontSize: 15 }}>Rekkefølgen er valgt av Claude</Tx> : null}</View>
      <View style={{ gap: 8 }}><Knp tekst={festet ? 'La den bytte igjen' : 'Fest dette'} ikon={festet ? 'pin.slash' : 'pin.fill'} sterk={!festet} trykk={fest} /><Knp tekst="Vis sjeldnere" ikon="hand.thumbsdown" trykk={sjeldnere} /></View>
      {andre.length ? <Tx svak style={{ fontSize: 15, fontWeight: '700' }}>Passer også nå</Tx> : null}
      <ScrollView showsVerticalScrollIndicator={false}>
        {andre.map((x) => (
          <Pressable key={x.kort.id} onPress={() => bytt(x.kort.id)} accessibilityRole="button" accessibilityLabel={`Vis ${x.kort.tittel}`} style={({ pressed }) => [{ minHeight: 54, flexDirection: 'row', alignItems: 'center', gap: 12 }, pressed && { opacity: 0.6 }]}>
            <View style={{ width: 34, height: 34, borderRadius: 10, backgroundColor: giver(x.kort.flis)?.farge ?? finnType(x.kort.flis)?.farge ?? '#555', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={x.kort.vis?.ikon ?? giver(x.kort.flis)?.ikon ?? finnType(x.kort.flis)?.ikon ?? 'square'} str={18} /></View>
            <View style={{ flex: 1 }}><Tx style={{ fontSize: 17, fontWeight: '700' }}>{x.kort.tittel}</Tx><Tx svak style={{ fontSize: 15, color: t.svak }}>{x.kort.vis?.under ?? giver(x.kort.flis)?.navn ?? ''}</Tx></View>
          </Pressable>
        ))}
      </ScrollView>
    </TarTrykk>
  );
}

export const smart: FlisType = {
  type: 'smart', navn: 'Smartflis', ikon: 'sparkles', farge: '#33305C', under: 'Viser det som passer akkurat nå', kategori: 'Hjemme', b: 1, h: 2, populær: 95, kilder: [],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', mulige: [{ v: 'livlig', navn: 'Livlig' }, { v: 'tradisjonell', navn: 'Tradisjonell' }], standard: 'livlig' }],
  Flis: (p) => <SmartFlis p={p} />,
};
