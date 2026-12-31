import { utsatte } from '../fliser/utsatt';
import { type ReactNode, useEffect, useRef, useState, useLayoutEffect } from 'react';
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
import { naarLaast, useAapen } from '../meny/laast';
import { useLager } from '../meny/lager';
import { erSpolt } from '../meny/tid';
import { erTillatt, fliser, fliserUten, katalogFor, navnPaa, profil, valgFor } from '../meny/vegg';
import { useNa } from '../nyeFliser';
import { fordel, STREK } from './blanding';
import { Fest, festPaa } from './fest';
import { ENDER, Flere, maalFor, MotivCtx } from './Flere';
import { Kortflis, LenkeCtx, paaVeggen } from './Kortet';
import { alleGivere, erHelseflis, giver, type Kort, type Kortinnhold, type Lenke, samle, situasjonen } from './kort';
import { dagskort } from './kjente';
import './nye';
import { fraStart } from './variant';
import { kiValg, laert, likte, meldKort, minnet, regien, settMinne, visSjeldnere } from './lager';
import { rekkefolge, steg, stegFlere, tell, type Valgt } from './motor';
import { lesOppsett, passer, regelgrunn, type SmartOppsett } from './regler';

// Smartflisa: én flis som viser det som passer nå. På veggen ser den ut som en helt vanlig flis (Tor 28.12.2026 kl. 12.30).
// Hvorfor, «Fest dette» og «Vis sjeldnere» står bare i den store visningen og bak blyanten.

/** Aldri med fra start: post, penger, helse og alt som er Elisabeths. Han kan slå på post, penger og helse selv. */
const UTE = new Set(['brev', 'epost', 'sparemal', 'formue', 'budsjett', 'kasserer', 'smart', 'bunke', 'moduser', 'egen', 'profil']);
export const erElisabeths = (type: string) => /^e-|elisabeth|vaner|symptom/i.test(type);
/** Innholdet ligger på hver enkelt flis. De kan bare være med når de står på veggen, og da hver for seg: «liste#id». */
const EGET = new Set(['liste', 'notat', 'nedtelling', 'timer', 'egen', 'epost']);
export const typen = (n: string) => n.split('#')[0];
const idTil = (n: string): string | undefined => n.split('#')[1];
export const navnet = (n: string) => { const id = idTil(n); return id ? navnPaa({ id, type: typen(n) }) : giver(n)?.navn ?? finnType(n)?.navn ?? n; };
/** Flisene som alltid har kunnet være med: de har egne kort, eller står i reglene */
const faste = (o: SmartOppsett) => [...alleGivere().map((g) => g.flis), ...o.regler.map((r) => r.flis), o.ellers];
/** Alle flisene han kan huke av (Tor 28.12.2026: «det var veldig få fliser den kunne bruke») */
export function kanVaereMed(oppsett: SmartOppsett): string[] {
  const egne = [...new Map([...fliser(), ...fliserUten(true), ...fliserUten(false)].filter((f) => EGET.has(f.type)).map((f) => [f.id, f])).values()].map((f) => `${f.type}#${f.id}`);
  return [...new Set([...faste(oppsett), ...katalogFor().map((t) => t.type).filter((t) => !EGET.has(t)), ...egne])].filter((n) => { const t = typen(n), T = finnType(t); return !!t && erTillatt(t) && !erElisabeths(t) && !bareProfil(T) && !['smart', 'bunke'].includes(t) && !!(giver(t) || T); });
}
/** Uten eget valg er bare de faste med, og aldri post, penger, helse eller moduser */
export const erMed = (valg: Record<string, unknown>, n: string, o: SmartOppsett) => { const m = valg.med as Record<string, boolean> | undefined, v = m && typeof m === 'object' ? m[n] : undefined, t = typen(n); const f = fraStart(valg.std); return typeof v === 'boolean' ? v : f ? f.includes(n) : faste(o).includes(n) && !UTE.has(t) && !erHelseflis(t, finnType(t)?.kilder); };
/** Hele flisa er skjult når veggen er låst, om han ikke har valgt noe annet på den */
const skjultLaast = (type: string, id?: string) => { const f = paaVeggen(type, id); return naarLaast(f ? valgFor(f) : {}, finnType(type)?.kunNaer) !== 'alltid'; };
/** Flisene han har huket av, og som ikke har egne kort: da vises hele flisa. Mangler den data eller er tom, er den ikke med. */
function helefliser(med: string[], har: Set<string>, d: Record<string, Kilde<unknown>>): Kort[] {
  return med.flatMap((n): Kort[] => {
    const t = typen(n), T = finnType(t), id = idTil(n);
    if (!T || giver(t) || har.has(t)) return [];
    const k = T.kilder.map((x) => d[x]).filter((x) => !!x), tom = (x: Kilde<unknown>) => x.data == null || (Array.isArray(x.data) && !x.data.length);
    if (k.length && (k[0].status !== 'klar' || k.every(tom))) return [];
    return [{ id: `flis:${n}`, flis: t, flisId: id, tittel: navnet(n), vekt: 32, grunn: `Du har valgt at ${navnet(n)} er med.`, naer: skjultLaast(t, id), heleFlisa: true }];
  });
}

/** Kortene fra reglene hans: hele flisa, som i Swift. Den øverste teller mest. */
function regelkort(o: SmartOppsett, d: Record<string, Kilde<unknown>>, naa: number): Kort[] {
  const antall = (k: string, f: (x: any) => boolean) => (Array.isArray(d[k]?.data) ? (d[k].data as any[]).filter(f).length : 0);
  const t = { naa, vakter: (d.vakter?.data as any[] | undefined) ?? [], spiller: !!(d.musikk?.data as { spiller?: boolean } | undefined)?.spiller, antall: { handle: antall('handleliste', (x) => !x.ferdig), huske: antall('huskeliste', (x) => !x.ferdig), beskjed: antall('beskjeder', (x) => !x.sett) } };
  const navn = (f: string) => finnType(f)?.navn ?? giver(f)?.navn ?? f;
  // Har flisa egne kort, er regelen en grunn til å løfte dem, ikke enda et kort
  const ut = o.regler.flatMap((r, i): Kort[] => (!finnType(r.flis) || giver(r.flis) || !passer(r, t) ? [] : [{ id: `flis:${r.flis}`, flis: r.flis, tittel: navn(r.flis), vekt: Math.max(40, 68 - i * 5), grunn: regelgrunn(r, navn(r.flis)), naer: skjultLaast(r.flis), heleFlisa: true, send: erHelseflis(r.flis, finnType(r.flis)?.kilder) ? undefined : { emne: navn(r.flis), status: r.naar === 'spiller' ? 'musikken er på' : r.naar === 'liste' ? 'det står noe der' : '' } }]));
  if (finnType(o.ellers) && !ut.some((k) => k.flis === o.ellers)) ut.push({ id: `flis:${o.ellers}`, flis: o.ellers, tittel: navn(o.ellers), vekt: 20, grunn: 'Ingenting annet er viktigere akkurat nå.', naer: skjultLaast(o.ellers), heleFlisa: true });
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
  // Festmodus til 1.1 kl. 15 (Tor 31.12.2026). Veggen er den samme på iPad og iPhone Duo (fast regel 28.12), så ingen sjekk av enhet.
  const naaFest = useNa(60000), fest = !bare && festPaa(naaFest);
  const o = lesOppsett(p.valg.smart), tor = profil() === 'Tor';
  const med = bare ? [bare] : kanVaereMed(o).filter((t) => erMed(p.valg, t, o) && (tor || (!giver(t)?.kunTor && !finnType(typen(t))?.kunTor)));
  // Kildene til kortene, og de reglene trenger. Uten Claude hentes ikke noe for fliser som ikke er med.
  const kilder = [...new Set(['vakter', ...med.flatMap((t) => giver(t)?.kilder ?? (faste(o).includes(t) ? [] : finnType(typen(t))?.kilder ?? [])), ...(bare ? [] : o.regler.filter((r) => med.includes(r.flis)).flatMap((r) => (r.naar === 'spiller' ? ['musikk'] : r.flis === 'handle' ? ['handleliste'] : r.flis === 'huske' ? ['huskeliste'] : r.flis === 'beskjed' ? ['beskjeder'] : [])))])].sort();
  if (fest) return <Fest />;
  return <MedKilder key={kilder.join()} navn={kilder}>{(d) => <Motor p={p} bare={bare} med={med} o={{ regler: o.regler.filter((r) => med.includes(r.flis)), ellers: med.includes(o.ellers) ? o.ellers : '' }} d={d} />}</MedKilder>;
}

/** Kildene kommer én etter én når skjermen starter. Så lenge velges det på nytt for hver, ellers ble det første stående i 20 minutter. */
const START = 60000;
function Motor({ p, bare, med, o, d }: { p: FlisProps; bare?: string; med: string[]; o: SmartOppsett; d: Record<string, Kilde<unknown>> }) {
  const naa = useNa(60000), aapen = useAapen(), skjerm = useKilde('skjerm').data, rolig = useRolig(), rort = useRef(0), oppe = useRef(Date.now()), t = useTilstand();
  const vakter = d.vakter?.data as any[] | undefined, fest = typeof p.valg.festKort === 'string' ? p.valg.festKort : null;
  const inn = (tid: number) => {
    const s = situasjonen(tid, vakter);
    // Bare kalenderen er valgt: vis dagene som kommer, ikke bare den neste avtalen
    if (!bare && med.length === 1 && med[0] === 'kalender') return { kort: dagskort(d.kalender?.data as Parameters<typeof dagskort>[0], s), s, laert: laert(), minne: minnet(p.id), regi: null, aapen, fest };
    const kort = [...medRegler(samle(med, d, s), o, tid, vakter ?? [], !!(d.musikk?.data as { spiller?: boolean } | undefined)?.spiller), ...(bare ? [] : regelkort(o, d, tid))];
    if (!bare) kort.push(...helefliser(med, new Set(kort.map((k) => k.flis)), d));
    return { kort, s, laert: laert(), minne: minnet(p.id), regi: regien(tid), aapen, fest };
  };
  // Flere kort under hverandre når ramma er høy nok. Stor visning og «Smart» på én flis viser ett.
  const flere = !bare && !p.stor && p.hoyde >= 300, fast = p.valg.fastStr === true;
  // Blir det bare litt igjen nederst, fylles ramma helt (Tor 29.12.2026: «for kort?»). Er det lite å vise, er flisa lav.
  const motiver = p.valg.motiver !== false;
  const biter = (l: Kort[]) => {
    const del = (hel: boolean) => fordel(l, p.hoyde - ENDER, (k) => maalFor(k, k === l[0], p, motiver), hel, STREK, 5), ut = del(fast);
    return fast || ENDER + ut.reduce((a, b) => a + b.hoyde + STREK, 0) < p.hoyde * 0.7 ? ut : del(true);
  };
  const ta = (i: ReturnType<typeof inn>, o: { roligSiden: number; stor?: boolean; straks?: boolean }) => {
    if (!flere) { const r = steg(i, o); return { ...r, kort: r.valgt ? [r.valgt.kort] : [] }; }
    let kort: Kort[] = [];
    const r = stegFlere(i, { ...o, paaVeggen: new Set(fliser().filter((f) => f.id !== p.id).map((f) => f.type)), plass: (l) => { kort = biter(l.map((v) => v.kort)).map((b) => b.kort); return kort.map((k) => k.id); } });
    return { ...r, kort };
  };
  const [vist, settVist] = useState<{ valgt: Valgt | null; kort: Kort[] }>(() => { const r = ta(inn(Date.now()), { roligSiden: 0 }); return { valgt: r.valgt, kort: r.kort }; });
  const viser = vist.valgt, trykket = useRef<Kort | null>(null), /** Kortet han trykket på, mens flisa er stor. Rekkefølgen i flisa er den samme etterpå. */ storKort = useRef<string | null>(null);
  const finn = (i: ReturnType<typeof inn>, id: string) => rekkefolge({ ...i, fest: null }).find((x) => x.kort.id === id);
  const vurder = (straks = false) => {
    // Er flisa nettopp lagt til, skal den vise noe med en gang, også mens han redigerer
    if (erSpolt() || (t.rediger && viser) || draAktiv()) return;
    const i = inn(Date.now()), eget = p.stor && storKort.current ? finn(i, storKort.current) : undefined;
    if (eget) { settVist({ valgt: eget, kort: [eget.kort] }); return; }
    const r = ta(i, { roligSiden: Math.max(rort.current, skjerm?.sistRort ?? 0), stor: p.stor, straks: straks || (!p.stor && Date.now() - oppe.current < START && Date.now() - rort.current > 5000) });
    if (JSON.stringify(r.minne) !== JSON.stringify(i.minne)) settMinne(p.id, r.minne);
    settVist({ valgt: r.valgt, kort: r.kort });
  };
  const v = useRef(vurder); v.current = vurder;
  const utsatt = JSON.stringify(utsatte());
  useEffect(() => { v.current(true); }, [utsatt]);
  const merke = Object.entries(d).map(([k, x]) => `${k}${x.status}${x.hentet ?? ''}${Array.isArray(x.data) ? x.data.length : ''}`).join();
  useEffect(() => { v.current(); }, [naa, merke, aapen, fest, p.stor, fast, Math.round(p.hoyde), Math.round(p.bredde), JSON.stringify(p.valg.med), JSON.stringify(p.valg.smart)]);
  // Lista til Claude, bare når det er slått på. Den er den samme fra alle smartflisene.
  useEffect(() => { if (!bare && !erSpolt()) meldKort(d, situasjonen(Date.now(), vakter), katalogFor().filter((x) => !bareProfil(x)).map((x) => x.type)); }, [naa, merke, kiValg().paa]);
  // Å gjøre kortet stort er et tegn på at han liker det
  const sist = useRef(p.stor);
  useEffect(() => {
    if (p.stor && !sist.current && viser) { const k = trykket.current; const v = k && k.id !== viser.kort.id ? finn(inn(Date.now()), k.id) : undefined; if (v) { storKort.current = v.kort.id; settVist({ valgt: v, kort: [v.kort] }); } likte((v ?? viser).kort.id); }
    if (!p.stor) storKort.current = null;
    trykket.current = null; sist.current = p.stor;
  }, [p.stor]);
  const brukt = async (k: Kort, h: NonNullable<Kortinnhold['handling']>) => { likte(k.id); const s = await utfor(h.navn, h.data); boble(s.ok ? (h.navn === 'app.aapne' ? 'Åpner appen' : 'Gjort') : s.feil ?? 'Det gikk ikke', s.ok ? s.angre : undefined); };
  // Bobla kommer bare når det ikke gikk. «Et trykk gjør ingenting» på flisa gjelder også linjene.
  const aapne = async (l: Lenke) => { rort.current = Date.now(); const s = await utfor(l.navn, l.data); if (!s.ok) boble(s.feil ?? 'Det gikk ikke å åpne'); };
  const bytt = (id: string) => { const i = inn(Date.now()), k = finn(i, id); if (!k) return; storKort.current = null; settMinne(p.id, { ...tell(i.minne, i.s.naa), viser: id, siden: i.s.naa }); settVist({ valgt: k, kort: [k.kort] }); likte(id); };
  const livlig = p.valg.utseende !== 'tradisjonell';
  return (
    <LenkeCtx.Provider value={p.valg.trykk === 'ingen' ? null : aapne}>
    <View style={{ flex: 1 }} onTouchStart={() => { rort.current = Date.now(); }}>
      {!viser ? <Tom livlig={livlig} />
        : p.stor ? <Stor p={p} v={viser} alle={rekkefolge(inn(naa))} naa={naa} livlig={livlig} brukt={brukt} bytt={bytt} neste={() => v.current(true)} />
        : flere ? <Toning nokkel={vist.kort.map((k) => k.id).join()} rolig={rolig}><MotivCtx.Provider value={motiver}><Flere biter={biter(vist.kort)} p={p} naa={naa} livlig={livlig} trykk={brukt} rort={(k) => { trykket.current = k; }} /></MotivCtx.Provider></Toning>
        : <Toning nokkel={viser.kort.id} rolig={rolig}><Kortflis k={viser.kort} p={p} naa={naa} livlig={livlig} trykk={(h) => brukt(viser.kort, h)} /></Toning>}
    </View>
    </LenkeCtx.Provider>
  );
}

/** Nytt innhold toner rolig inn og siger på plass, det gamle toner bort under (Tor 30.12.2026: «litt jarring»). Byttet gjøres
 *  mens skjermen tegnes: fra en effekt rakk det nye å vises i full styrke et øyeblikk før toningen startet. */
function Toning({ nokkel, rolig, children }: { nokkel: string; rolig: boolean; children: ReactNode }) {
  const sist = useRef<ReactNode>(children);
  const [s, settS] = useState(() => ({ nokkel, gammel: null as ReactNode, v: new Animated.Value(1) }));
  if (s.nokkel !== nokkel) settS({ nokkel, gammel: rolig ? null : sist.current, v: new Animated.Value(rolig ? 1 : 0) });
  else sist.current = children;
  useLayoutEffect(() => {
    if (!s.gammel) return;
    const a = Animated.timing(s.v, { toValue: 1, duration: 900, easing: Easing.inOut(Easing.cubic), useNativeDriver: true });
    a.start(({ finished }) => { if (finished) settS((x) => ({ ...x, gammel: null })); });
    return () => a.stop();
  }, [s.v]);
  const ut = s.v.interpolate({ inputRange: [0, 0.35, 1], outputRange: [1, 0.85, 0] }), inn = s.v.interpolate({ inputRange: [0, 0.15, 1], outputRange: [0, 0, 1] });
  return (
    <View style={{ flex: 1 }}>
      {s.gammel ? <Animated.View pointerEvents="none" style={{ position: 'absolute', left: 0, right: 0, top: 0, bottom: 0, opacity: ut }}>{s.gammel}</Animated.View> : null}
      <Animated.View style={{ flex: 1, opacity: inn, transform: [{ translateY: s.v.interpolate({ inputRange: [0, 1], outputRange: [12, 0] }) }] }}>{children}</Animated.View>
    </View>
  );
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
  type: 'smart', navn: 'Smartflis', ikon: 'sparkles', farge: '#33305C', under: 'Viser det som passer nå, fra flere fliser', kategori: 'Hjemme', b: 1, h: 2, populær: 95, kilder: [],
  valg: [{ id: 'utseende', navn: 'Utseende', slag: 'ett', mulige: [{ v: 'livlig', navn: 'Livlig' }, { v: 'tradisjonell', navn: 'Tradisjonell' }], standard: 'livlig' }],
  Flis: (p) => <SmartFlis p={p} />,
};
