import { useEffect, useMemo, useRef, useState } from 'react';
import { type GestureResponderEvent, PanResponder, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import Svg, { Rect } from 'react-native-svg';
import { type Flis, les, si, useTilstand } from '../bro';
import { Ikon } from '../felles';
import { useKilde, utfor, type Vakt } from '../fliser/data';
import { sol } from '../tema/himmel';
import { Motiv } from '../tema/motiv';
import { tema } from '../tema/temaer';
import { boble } from './butikk';
import { Tk, tikk, useFarger } from './deler';
import { finnType } from './katalog';
import { lagButikk, useLager } from './lager';
import { regler, slaaAvRegel } from './regler';
import { dagord, hurtigvalg, kl, LENGST, omord, spolTil, stor, tilbakeTilNaa, useSpol, visSpol } from './tid';
import { behold, fliserUten, flisStil, forHvem, forleng, historikk, kjorStemning, lagrede, prov, profil, settVisning, stemninger, stemningNaa, tilbake, useEgenProfil, valgFor, visning, visStil, type Visning } from './vegg';
import { hent } from './lager';
import { veggvalg } from './veggvalg';

// Det som ligger rundt flisene: stripa som forklarer, «Spol fram», hurtigraden, oversikten og bevegelsene.

const GUL = '#FFB84D';
function Liten({ tekst, ikon, trykk, sterk }: { tekst: string; ikon?: string; trykk: () => void; sterk?: boolean }) {
  return <Pressable onPress={() => { tikk(); trykk(); }} accessibilityRole="button" hitSlop={{ top: 6, bottom: 6 }} style={({ pressed }) => [s.liten, sterk && { backgroundColor: '#fff' }, pressed && { opacity: 0.6 }]}>{ikon ? <Ikon navn={ikon} str={14} farge={sterk ? '#000' : '#fff'} /> : null}<Text style={{ color: sterk ? '#000' : '#fff', fontSize: 15, fontWeight: '600' }}>{tekst}</Text></Pressable>;
}

// ---------- Hvorfor ser jeg dette? ----------
export const STRIPE = 48;
/** Det midlertidige som vises nå. Stripa tegnes bare i Rediger og når en flis er stor: forsiden skal være ren (Tor 28.12.2026 kl. 12.30). */
export function useStripe(): Visning | null { useLager(); return visning(); }
/** Én rolig linje: hva som vises, hvorfor, hvor lenge, og veien tilbake. Aldri en popup. */
export function Stripe() {
  const v = useStripe();
  if (!v) return null;
  const regel = v.fra.startsWith('regel:') ? v.fra.slice(6) : null, finnes = regel && regler().some((r) => r.id === regel);
  const tekst = v.grunn ?? v.navn, slutt = v.til ? `til ${dagord(v.til) === 'i dag' || v.til - Date.now() < 12 * 3600000 ? '' : dagord(v.til) + ' '}${kl(v.til)}` : '';
  return (
    <View style={s.stripe}>
      <Ikon navn={v.grunn ? 'info.circle.fill' : v.ikon} str={17} farge="rgba(255,255,255,.75)" />
      <Text style={{ color: '#fff', fontSize: 16, flex: 1 }}>{tekst}{slutt ? <Text style={{ color: 'rgba(255,255,255,.7)' }}>{`  ${slutt}`}</Text> : null}</Text>
      {v.til ? <Liten tekst="+1 time" trykk={() => forleng()} /> : null}
      {!v.grunn && v.fra !== 'sendt' && !v.fra.startsWith('stemning:') ? <Liten tekst="Behold" trykk={behold} /> : null}
      {finnes ? <Liten tekst="Slå av denne regelen" trykk={() => slaaAvRegel(regel!)} /> : null}
      <Liten tekst={v.grunn || v.for_ || !v.fra.startsWith('stemning:') ? 'Gå tilbake' : 'Avslutt'} ikon="arrow.uturn.backward" trykk={tilbake} />
    </View>
  );
}
/** Det samme for en flis som bytter innhold selv (Smartflis). Bare i den store flisa, aldri på veggen. Et lite tegn som bretter seg ut når han trykker. */
export function Hvorfor({ tekst, tilbake: til, slaaAv }: { tekst: string; tilbake?: () => void; slaaAv?: () => void }) {
  const [paa, sett] = useState(false);
  useEffect(() => { if (!paa) return; const u = setTimeout(() => sett(false), 12000); return () => clearTimeout(u); }, [paa]);
  if (!paa) return <Pressable onPress={() => sett(true)} accessibilityRole="button" accessibilityLabel="Hvorfor ser jeg dette?" hitSlop={8} style={{ width: 28, height: 28, borderRadius: 14, alignItems: 'center', justifyContent: 'center', backgroundColor: 'rgba(0,0,0,.18)' }}><Ikon navn="info" str={13} farge="rgba(255,255,255,.8)" /></Pressable>;
  return (
    <Pressable onPress={() => sett(false)} accessibilityLabel={tekst} style={{ backgroundColor: 'rgba(20,20,26,.82)', borderRadius: 18, padding: 12, gap: 10 }}>
      <Text style={{ color: '#fff', fontSize: 16 }}>{tekst}</Text>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>{til ? <Liten tekst="Gå tilbake" ikon="arrow.uturn.backward" trykk={til} /> : null}{slaaAv ? <Liten tekst="Slå av" trykk={slaaAv} /> : null}</View>
    </Pressable>
  );
}

// ---------- Spol fram ----------
export const SPOLHOYDE = 112;
const VAKTFARGE: Record<string, string> = { tidlig: '#F0A44B', dag: '#6FB58A', sen: '#8E7BE0', natt: '#5B7FD6', reserve: '#8FA0AC', annet: '#8FA0AC' };
export function SpolLinje() {
  const { paa, til } = useSpol();
  const vakter = useKilde(paa ? 'vakter' : '§').data as Vakt[] | undefined;
  const [b, settB] = useState(0), bredde = useRef(1), start = useMemo(() => Date.now(), [paa]), fra = useRef(0), sist = useRef(0);
  const pan = useMemo(() => {
    const g = (x: number) => { const t = start + Math.min(1, Math.max(0, x / bredde.current)) * LENGST, r = Math.round(t / 900000) * 900000; if (r !== sist.current) { if (new Date(r).getHours() !== new Date(sist.current).getHours()) tikk(); sist.current = r; spolTil(r); } };
    return PanResponder.create({ onStartShouldSetPanResponder: () => true, onMoveShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false, onPanResponderGrant: (e) => { fra.current = e.nativeEvent.locationX; g(fra.current); }, onPanResponderMove: (_, d) => g(fra.current + d.dx) });
  }, [start]);
  if (!paa) return null;
  const naa = til ?? start, x = ((naa - start) / LENGST) * b, pos = (t: number) => Math.min(b, Math.max(0, ((t - start) / LENGST) * b));
  const dager = Array.from({ length: 8 }, (_, i) => { const d = new Date(start); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + i).getTime(); });
  return (
    <View style={[s.spol, { borderColor: til ? GUL : 'transparent' }]}>
      <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}>
        <Ikon navn="clock.arrow.circlepath" str={20} farge={GUL} />
        <Text style={{ color: til ? GUL : '#fff', fontSize: 20, fontWeight: '700' }}>{til ? `${stor(dagord(til))} ${kl(til)}` : 'Nå'}</Text>
        <Text style={{ color: 'rgba(255,255,255,.7)', fontSize: 15, flex: 1 }}>{til ? omord(til) : 'Dra for å se framover'}</Text>
        {hurtigvalg(start, vakter).map((h) => <Liten key={h.navn} tekst={h.navn} ikon={h.ikon} trykk={() => spolTil(h.tid)} />)}
        <Liten tekst="Tilbake til nå" sterk trykk={tilbakeTilNaa} />
      </View>
      <View {...pan.panHandlers} onLayout={(e) => { settB(e.nativeEvent.layout.width); bredde.current = e.nativeEvent.layout.width; }} style={{ height: 52 }} accessibilityRole="adjustable" accessibilityLabel="Spol fram" accessibilityValue={{ text: til ? `${dagord(til)} ${kl(til)}` : 'nå' }}
        accessibilityActions={[{ name: 'increment' }, { name: 'decrement' }]} onAccessibilityAction={(e) => spolTil(naa + (e.nativeEvent.actionName === 'increment' ? 3600000 : -3600000))}>
        <View pointerEvents="none" style={StyleSheet.absoluteFill}>
          <View style={{ position: 'absolute', left: 0, right: 0, top: 8, height: 22, borderRadius: 11, overflow: 'hidden', backgroundColor: '#41618A' }}>
            {b ? <Svg width={b} height={22}>{Array.from({ length: 168 }, (_, i) => { const t = start + i * 3600000, h = sol(t).hoyde; return h < -6 ? <Rect key={i} x={pos(t)} width={b / 168 + 0.6} height={22} fill="#121A2C" /> : h < 2 ? <Rect key={i} x={pos(t)} width={b / 168 + 0.6} height={22} fill="#2A3A5C" /> : null; })}</Svg> : null}
          </View>
          {b ? vakter?.filter((v) => v.slutt > start && v.start < start + LENGST).map((v) => <View key={v.id} style={{ position: 'absolute', top: 13, height: 12, left: pos(v.start), width: Math.max(6, pos(v.slutt) - pos(v.start)), borderRadius: 6, backgroundColor: VAKTFARGE[v.slag] }} />) : null}
          {b ? dager.map((d, i) => { const l = pos(d), n = i + 1 < dager.length ? pos(dager[i + 1]) : b; return n - l < 46 ? null : <Text key={d} style={{ position: 'absolute', left: l + (i ? 6 : 0), top: 33, color: 'rgba(255,255,255,.7)', fontSize: 14 }}>{stor(dagord(d + 43200000, start))}</Text>; }) : null}
          {b ? dager.slice(1).map((d) => <View key={d} style={{ position: 'absolute', left: pos(d), top: 8, width: 1.5, height: 40, backgroundColor: 'rgba(255,255,255,.28)' }} />) : null}
          <View style={{ position: 'absolute', left: Math.min(b - 18, Math.max(-2, x - 9)), top: 0, width: 18, height: 38, borderRadius: 9, backgroundColor: GUL, borderWidth: 3, borderColor: '#fff' }} />
        </View>
      </View>
    </View>
  );
}
/** Ravgul kant rundt hele veggen, så det er tydelig at dette ikke er nå */
export function Spolramme() { const { til } = useSpol(); return til === null ? null : <View pointerEvents="none" style={[StyleSheet.absoluteFill, { borderWidth: 4, borderColor: GUL, borderRadius: 34, zIndex: 40 }]} />; }

// ---------- Oversikten ----------
export const oversiktB = lagButikk(false);
/** En vegg i miniatyr: flisene i sine farger, med symbolene */
export function Miniatyr({ f, b, valgt, temaId }: { f: Flis[]; b: number; valgt?: boolean; temaId?: string }) {
  const c = useFarger(), h = b * 0.7, m = b * 0.02, cb = (b - 4 * m) / 3, ch = (h - 5 * m) / 4, v = visStil(), t = { ...v, tema: tema(temaId ?? v.tema).id };
  return (
    <View style={{ width: b, height: h, borderRadius: b * 0.05, overflow: 'hidden', backgroundColor: c.fyll, borderWidth: valgt ? 3 : 0, borderColor: c.bla }}>
      {t.tema !== 'vanlig' ? <View style={StyleSheet.absoluteFill}><Motiv t={tema(t.tema)} mork={c.mork} b={b} h={h} /></View> : null}
      {f.filter((x) => forHvem(x.type, valgFor(x))).map((x) => { const T = finnType(x.type), st = flisStil(x.type, valgFor(x), t), hh = x.h * ch + (x.h - 1) * m; return <View key={x.id} style={{ position: 'absolute', left: m + x.x * (cb + m), top: m + x.y * (ch + m), width: x.b * cb + (x.b - 1) * m, height: hh, borderRadius: Math.min(b * 0.03, st.hjorne * 0.4), backgroundColor: st.farge ?? T?.farge ?? '#55606C', alignItems: 'center', justifyContent: 'center' }}><Ikon navn={st.ikon ?? T?.ikon ?? 'square.fill'} str={Math.min(hh * 0.55, b * 0.09)} farge="rgba(255,255,255,.9)" /></View>; })}
    </View>
  );
}
function Kort({ navn, under, f, valgt, trykk, temaId, b = 190 }: { navn: string; under?: string; f: Flis[]; valgt?: boolean; trykk: () => void; temaId?: string; b?: number }) {
  return <Pressable onPress={() => { tikk(); trykk(); }} accessibilityRole="button" accessibilityLabel={navn} accessibilityState={{ selected: !!valgt }} style={({ pressed }) => [{ width: b, gap: 6 }, pressed && { opacity: 0.6 }]}><Miniatyr f={f} b={b} valgt={valgt} temaId={temaId} /><Text style={{ color: '#fff', fontSize: 17, fontWeight: '600' }}>{navn}</Text>{under ? <Text style={{ color: 'rgba(255,255,255,.65)', fontSize: 15 }}>{under}</Text> : null}</Pressable>;
}
/** Alle veggene, modusene og de lagrede veggene, små. Ett trykk viser dem. */
export function Oversikt() {
  const paa = oversiktB.bruk(), t = useTilstand() as ReturnType<typeof les> & { enhet?: string };
  useLager();
  const kalender = useKilde(paa ? 'kalender' : '§').data;
  if (!paa) return null;
  const lukk = () => oversiktB.sett(false), denne = t.vegg ?? 'gang', p = profil(), naa = stemningNaa(), i = visning();
  const andre = (t.vegger ?? []).filter((v) => v.id !== denne), l = lagrede();
  const gruppe = (navn: string, barn: React.ReactNode) => <View style={{ gap: 10 }}><Text style={{ color: 'rgba(255,255,255,.7)', fontSize: 16, fontWeight: '600' }}>{navn}</Text><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 18 }}>{barn}</View></View>;
  return (
    <Pressable onPress={lukk} accessibilityLabel="Lukk oversikten" style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(12,12,18,.94)', zIndex: 45 }]}>
      <ScrollView contentContainerStyle={{ padding: 28, gap: 26 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center' }}><Text style={{ color: '#fff', fontSize: 28, fontWeight: '700', flex: 1 }}>Veggene</Text><Liten tekst="Lukk" sterk trykk={lukk} /></View>
        {gruppe('Moduser', stemninger().map((m) => <Pressable key={m.id} accessibilityRole="button" accessibilityState={{ selected: naa === m.id }} onPress={() => { tikk(); lukk(); kjorStemning(m.id, { kalender }); }} style={({ pressed }) => [{ flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 52, paddingHorizontal: 18, borderRadius: 26, backgroundColor: m.farge, borderWidth: 3, borderColor: naa === m.id ? '#fff' : 'transparent' }, pressed && { opacity: 0.6 }]}><Ikon navn={m.ikon} str={20} /><Text style={{ color: '#fff', fontSize: 17, fontWeight: '600' }}>{m.navn}</Text></Pressable>))}
        {gruppe('Vegger', <><Kort navn={`${t.veggNavn || 'Denne'}`} under="Denne skjermen" f={fliserUten()} valgt={!i} trykk={() => { lukk(); if (i) tilbake(); }} />{andre.map((v) => { const f = hent<Flis[]>(`vegg.${v.id}.${p}.${p === 'Tor' && t.naer ? 'naer' : 'borte'}`, []); return <Kort key={v.id} navn={v.navn} under={t.enhet === 'iphone' ? undefined : 'Vis her i en time'} f={f} trykk={() => { lukk(); if (t.enhet === 'iphone') si({ type: 'velgVegg', id: v.id }); else prov({ navn: v.navn, fliser: f }, 1); }} />; })}</>)}
        {l.length ? gruppe('Lagret', l.map(([id, v]) => <Kort key={id} navn={v.navn} f={v.fliser} temaId={v.stil?.tema} valgt={i?.navn === v.navn && i.fra === 'lagret:' + id} trykk={() => { lukk(); const for_ = visning(); settVisning({ navn: v.navn, ikon: v.ikon, fliser: v.fliser, stil: v.stil, fra: 'lagret:' + id, for_ }); boble(v.navn, () => settVisning(for_)); }} />)) : null}
        {historikk().length ? gruppe('Slik veggen var', historikk().slice(0, 6).map((h) => <Kort key={h.tid} b={150} navn={`${stor(dagord(h.tid) === 'i dag' ? 'i dag' : new Date(h.tid).toLocaleDateString('nb-NO', { weekday: 'long', day: 'numeric', month: 'long' }))}`} under={kl(h.tid)} f={h.fliser} trykk={() => { lukk(); const for_ = visning(); settVisning({ navn: 'Slik veggen var', ikon: 'clock.arrow.circlepath', fliser: h.fliser, fra: 'historikk', for_ }); boble('Slik veggen var', () => settVisning(for_)); }} />)) : null}
      </ScrollView>
    </Pressable>
  );
}

// ---------- Det som passer nå ----------
export const hurtigB = lagButikk(false);
/** Hold på bakgrunnen: en rad nederst med det som er nyttig akkurat nå. Forsvinner av seg selv. */
export function Hurtigrad({ rediger }: { rediger: () => void }) {
  const paa = hurtigB.bruk(), t = useTilstand() as ReturnType<typeof les> & { aapen?: boolean };
  useLager();
  const kalender = useKilde(paa ? 'kalender' : '§').data;
  useEffect(() => { if (!paa) return; const u = setTimeout(() => hurtigB.sett(false), 9000); return () => clearTimeout(u); }, [paa]);
  if (!paa) return null;
  const h = new Date().getHours(), i = visning(), lukk = (f: () => void) => () => { hurtigB.sett(false); f(); };
  const modus = stemninger().filter((m) => m.id !== stemningNaa() && (h < 10 ? ['morgen'] : h >= 21 ? ['sen', 'film'] : h >= 16 ? ['film', 'gjester'] : ['gjester']).concat(stemninger().filter((x) => x.egen).map((x) => x.id)).includes(m.id)).slice(0, 2);
  const sendt = veggvalg().fortsett ? hent<{ flis: Flis; vegg: string; navn: string; tid: number } | null>('sist.stor', null) : null;
  const valg: { navn: string; ikon: string; gjor: () => void }[] = [
    ...(i ? [{ navn: 'Gå tilbake', ikon: 'arrow.uturn.backward', gjor: tilbake }] : []),
    ...(sendt && sendt.vegg !== (t.vegg ?? 'gang') && Date.now() - sendt.tid < 1800000 ? [{ navn: `Fortsett med ${sendt.navn}`, ikon: 'arrow.right.circle.fill', gjor: () => settVisning({ navn: sendt.navn, ikon: 'arrow.right.circle.fill', fliser: [{ ...sendt.flis, x: 0, y: 0, b: 3, h: 4 }], stor: sendt.flis.id, til: Date.now() + 900000, fra: 'sendt', for_: visning() }) }] : []),
    ...modus.map((m) => ({ navn: m.navn, ikon: m.ikon, gjor: () => { kjorStemning(m.id, { kalender }); } })),
    { navn: 'Spol fram', ikon: 'clock.arrow.circlepath', gjor: visSpol }, { navn: 'Alle veggene', ikon: 'square.grid.3x3.fill', gjor: () => oversiktB.sett(true) }, { navn: 'Rediger', ikon: 'square.grid.2x2', gjor: rediger },
  ];
  return (
    <View style={s.hurtig}>
      {i?.grunn ? <Text style={{ color: 'rgba(255,255,255,.8)', fontSize: 16, textAlign: 'center' }}>{i.grunn}</Text> : null}
      <View style={{ flexDirection: 'row', gap: 8, justifyContent: 'center', flexWrap: 'wrap' }}>{valg.slice(0, 6).map((v) => <Liten key={v.navn} tekst={v.navn} ikon={v.ikon} trykk={lukk(v.gjor)} />)}</View>
    </View>
  );
}

// ---------- Bevegelsene ----------
export async function gjorHandling(v: string) {
  if (v === 'oversikt') oversiktB.sett(!oversiktB.les());
  else if (v === 'laas') { si({ type: 'laas' }); boble('Veggen er låst'); }
  else if (v === 'spol') visSpol();
  else if (v === 'demp') { si({ type: 'lysstyrke', v: 0.15 }); const k = await utfor('hus.lysnivaa', { prosent: 10, varmt: true }); boble('Dempet', () => { si({ type: 'lysstyrke', v: 1 }); k.angre?.(); }); }
}
/** To fingre: knip sammen eller dra ned. Legges på roten, og tar bare over når det er akkurat to fingre. */
export function useFingre(gjor: (v: string) => void = gjorHandling) {
  const g = useRef(gjor); g.current = gjor;
  return useMemo(() => {
    let a: { avst: number; y: number } | null = null, ferdig = false;
    const to = (e: GestureResponderEvent) => { const [p, q] = e.nativeEvent.touches; return p && q && e.nativeEvent.touches.length === 2 ? { avst: Math.hypot(p.pageX - q.pageX, p.pageY - q.pageY), y: (p.pageY + q.pageY) / 2 } : null; };
    const paa = () => { const v = veggvalg(); return v.knip !== 'ingen' || v.toNed !== 'ingen'; };
    return PanResponder.create({
      onStartShouldSetPanResponderCapture: (e) => e.nativeEvent.touches.length === 2 && paa(), onMoveShouldSetPanResponderCapture: (e) => e.nativeEvent.touches.length === 2 && paa(),
      onPanResponderGrant: (e) => { a = to(e); ferdig = false; },
      onPanResponderMove: (e) => {
        const n = to(e);
        if (!n || ferdig) return;
        if (!a) { a = n; return; }
        const v = veggvalg();
        if (n.avst < a.avst * 0.7 && a.avst - n.avst > 60) { ferdig = true; g.current(v.knip); } else if (n.y - a.y > 110 && Math.abs(n.avst - a.avst) < 70) { ferdig = true; g.current(v.toNed); }
      },
      onPanResponderRelease: () => { a = null; }, onPanResponderTerminate: () => { a = null; },
    }).panHandlers;
  }, []);
}

/** «Hei, Tor», et øyeblikk når profilen byttes */
export function Hilsen() {
  useEgenProfil(); useLager();
  const t = useTilstand(), p = profil(), for_ = useRef<string | null>(null), [vis, sett] = useState<string | null>(null);
  useEffect(() => {
    if (!t.klar) return;
    if (for_.current !== null && for_.current !== p && p !== 'Oss') { const h = visStil().hilsen, k = new Date().getHours(); sett(h || `${k < 10 ? 'God morgen' : k < 18 ? 'Hei' : 'God kveld'}, ${p === 'Gjest' ? hent<string>('gjestenavn', '') || 'du' : p}`); }
    for_.current = p;
  }, [p, t.klar]);
  useEffect(() => { if (!vis) return; const u = setTimeout(() => sett(null), 2600); return () => clearTimeout(u); }, [vis]);
  if (!vis) return null;
  return <View pointerEvents="none" style={[StyleSheet.absoluteFill, { alignItems: 'center', justifyContent: 'center', zIndex: 41 }]}><View style={{ backgroundColor: 'rgba(20,20,28,.86)', borderRadius: 44, paddingHorizontal: 48, paddingVertical: 24 }}><Tk style={{ color: '#fff', fontSize: 48, fontWeight: '700', textAlign: 'center' }}>{vis}</Tk></View></View>;
}
const s = StyleSheet.create({
  liten: { flexDirection: 'row', alignItems: 'center', gap: 6, minHeight: 34, paddingHorizontal: 12, borderRadius: 17, backgroundColor: 'rgba(255,255,255,.17)' },
  stripe: { height: STRIPE - 8, marginHorizontal: 10, marginBottom: 8, borderRadius: 20, backgroundColor: 'rgba(38,38,46,.92)', flexDirection: 'row', alignItems: 'center', gap: 8, paddingLeft: 14, paddingRight: 4 },
  spol: { height: SPOLHOYDE - 8, marginHorizontal: 10, marginBottom: 8, borderRadius: 26, borderWidth: 2, backgroundColor: 'rgba(24,24,32,.97)', paddingHorizontal: 16, paddingTop: 8, gap: 2 },
  hurtig: { position: 'absolute', bottom: 18, alignSelf: 'center', gap: 8, padding: 10, borderRadius: 30, backgroundColor: 'rgba(24,24,32,.97)', zIndex: 42, maxWidth: '96%' },
});
