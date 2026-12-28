import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { Image } from 'expo-image';
import { type Flis, les, velgDato } from '../bro';
import { type Hendelse, useKilde, utfor } from '../fliser/data';
import { husMulige } from '../fliser/hus-krok';
import type { FlisType, Valg } from '../fliser/typer';
import { Ikon } from '../felles';
import { boble } from './butikk';
import { Ark, Brikke, Brikker, Bryterrad, Dager, Fargevalg, Gruppe, KlRad, Lenke, Rad, Segment, st, Stepper, Tekstfelt, Tk, tikk, useFarger, useNav } from './deler';
import { bareProfil, finnType, populaere } from './katalog';
import { NAARLAAST, naarLaast, useAapen } from './laast';
import { SmartValg } from '../smart/SmartValg';
import { useLager } from './lager';
import { erListe } from './rull';
import { Forhaandsvisning } from './RNFlis';
import { dagord, kl } from './tid';
import { byttUt, delBunke, fliser, hendelseNaa, katalogFor, kopierTil, lagBunke, lagreMinStandard, navnPaa, settValg, stemninger, tilbakestill, valgFor, visPaa } from './vegg';

// Blyanten (Tor 28.12.2026): utseendene som bilder og høyst fem valg først. Alt annet ligger under «Flere valg», og har en standard som virker.

const FORST = 5;
/** Tegnes likt for alle flisene under «Flere valg», også når flisa har dem i sin egen liste */
const FELLESVALG = new Set(['navn', 'ikon', 'farge', 'skrift', 'visTittel', 'naarLaast', 'naarBesok', 'hvem', 'trykk', 'hold', 'tom', 'rull']);
const UTSEENDE = new Set(['utseende', 'stil', 'form', 'visning']);
export const SYMBOLER = ['star.fill', 'heart.fill', 'house.fill', 'tram.fill', 'car.fill', 'airplane', 'cart.fill', 'fork.knife', 'cup.and.saucer.fill', 'pawprint.fill', 'leaf.fill', 'snowflake', 'sun.max.fill', 'moon.fill', 'music.note', 'film.fill', 'gamecontroller.fill', 'figure.run', 'dumbbell.fill', 'hammer.fill', 'lightbulb.fill', 'bed.double.fill', 'gift.fill', 'calendar', 'checklist', 'book.fill', 'camera.fill', 'person.2.fill'];

export function Endre({ f, lukk, aapne }: { f: Flis; lukk: () => void; /** Åpner flisa stor: egne fliser endres der */ aapne?: (id: string) => void }) {
  const t = finnType(f.type);
  if (!t) return null;
  return <Ark tittel={navnPaa(f)} lukk={lukk}><Flisvalg f={f} t={t} lukk={lukk} lagEgen={aapne && ((x) => { lukk(); aapne(x.id); })} /></Ark>;
}

/** Alle valgene for én flis, uten arket rundt. Flisa trenger ikke å stå på en vegg: valgene ligger på id-en. */
export function Flisvalg({ f, t, lukk, lagEgen, kladd }: { /** En kladd på telefonen, ikke på en vegg ennå */ kladd?: boolean; f: Flis; t: FlisType; lukk: () => void; lagEgen?: (f: Flis) => void }) {
  useLager();
  const nav = useNav(), valg = valgFor(f), [flere, settFlere] = useState(false);
  const sett = (v: { id: string; navn: string; slag: string }, x: unknown) => { const a = settValg(f, { [v.id]: x }); if (v.slag !== 'tekst') boble(`${v.navn} er endret`, a); };
  const mine = t.valg.filter((v) => !FELLESVALG.has(v.id)), bilder = mine.filter((v) => v.slag === 'ett' && UTSEENDE.has(v.id)), andre = mine.filter((v) => !bilder.includes(v)), forst = andre.slice(0, FORST - bilder.length), rest = andre.slice(FORST - bilder.length);
  // «Vis bare når …» i en egen flis: han velger selv hva som skal stå der ellers
  const visNaar = !!((valg.beskrivelse as { vis?: unknown[] } | undefined)?.vis?.length);
  return (
    <>
      {bilder.length ? null : <View style={{ alignItems: 'center' }}><Forhaandsvisning t={t} b={f.b} h={f.h} valg={valg} bredde={Math.min(420, nav.bredde - 32)} hoyde={210} /></View>}
      {bilder.map((v) => <Utseender key={v.id} v={v as Valg & { slag: 'ett' }} f={f} t={t} valg={valg} sett={(x) => sett(v, x)} />)}
      {f.type === 'smart' ? <SmartValg f={f} /> : null}
      <Gruppe>
        {forst.map((v) => <Valgrad key={v.id} v={v} verdi={valg[v.id]} sett={(x) => sett(v, x)} />)}
        {visNaar ? <Tomvalg key="tom" f={f} t={t} valg={valg} sett={sett} navn="Når den ikke skal vises" staar="Bare navnet" /> : null}
        {f.type === 'egen' && lagEgen ? <Lenke tekst="Bygg om flisa" ikon="wand.and.stars" trykk={() => lagEgen(f)} /> : null}
        {!mine.length ? <Felles f={f} t={t} valg={valg} hva="farge" sett={sett} /> : null}
        <Lenke tekst={flere ? 'Vis færre valg' : 'Flere valg'} ikon={flere ? 'chevron.up' : 'chevron.down'} trykk={() => settFlere(!flere)} />
      </Gruppe>
      {flere ? (
        <>
          {rest.length ? <Gruppe>{rest.map((v) => <Valgrad key={v.id} v={v} verdi={valg[v.id]} sett={(x) => sett(v, x)} />)}</Gruppe> : null}
          <Gruppe>{SIDER.map((s) => <Rad key={s.id} ikon={s.ikon} farge={s.farge} navn={s.navn} under={s.under} pil trykk={() => nav.aapne(s.navn, <Fellesside f={f} t={t} hva={s.id} />)} />)}</Gruppe>
          {kladd ? null : <Steder f={f} t={t} lukk={lukk} />}
        </>
      ) : null}
    </>
  );
}

/** Utseendene som levende bilder. Ett trykk bytter. */
function Utseender({ v, f, t, valg, sett }: { v: Valg & { slag: 'ett' }; f: Flis; t: FlisType; valg: Record<string, unknown>; sett: (x: string) => void }) {
  const nav = useNav(), c = useFarger(), n = v.mulige.length === 2 ? 2 : 3, b = (nav.bredde - 32 - (n - 1) * 12) / n, naa = (valg[v.id] as string) ?? v.standard;
  if (nav.bredde < 50) return null;
  return (
    <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }} accessibilityLabel={v.navn}>
      {v.mulige.map((m) => (
        <Pressable key={m.v} onPress={() => { tikk(); sett(m.v); }} accessibilityRole="button" accessibilityLabel={m.navn} accessibilityState={{ selected: naa === m.v }} style={({ pressed }) => [{ width: b, borderRadius: 24, backgroundColor: c.rad, padding: 9, alignItems: 'center', gap: 8, borderWidth: 3, borderColor: naa === m.v ? c.bla : 'transparent' }, pressed && { opacity: 0.6 }]}>
          <View style={{ height: 150, justifyContent: 'center' }}><Forhaandsvisning t={t} b={f.b} h={f.h} valg={{ ...valg, [v.id]: m.v }} bredde={b - 24} hoyde={150} /></View>
          <Tk s={16} fet={naa === m.v} style={{ textAlign: 'center' }}>{m.navn}</Tk>
        </Pressable>
      ))}
    </View>
  );
}

type Mulig = { v: string; navn: string };
/** Ett valg, uansett slag. Brukes både bak blyanten og i Innstillinger. */
export function Valgrad({ v, verdi, sett }: { v: Valg; verdi: unknown; sett: (x: unknown) => void }) {
  switch (v.slag) {
    case 'bryter': return <Bryterrad navn={v.navn} paa={typeof verdi === 'boolean' ? verdi : v.standard} sett={sett} />;
    case 'tall': return <View style={st.rad}><Tk style={{ flex: 1 }}>{v.navn}</Tk><Stepper verdi={typeof verdi === 'number' ? verdi : v.standard} min={v.min} maks={v.maks} steg={v.steg} vis={(n) => (v.enhet ? `${n} ${v.enhet}` : String(n))} sett={sett} /></View>;
    case 'tekst': return <Tekstfelt navn={v.navn} hint={v.hint} flere={v.flere} verdi={typeof verdi === 'string' ? verdi : v.standard ?? ''} sett={sett} />;
    case 'ett': return <EttValg navn={v.navn} mulige={v.mulige} valgt={typeof verdi === 'string' ? verdi : v.standard} sett={sett} />;
    case 'farge': return <View style={{ padding: 14, gap: 10 }}><Tk>{v.navn}</Tk><Fargevalg valgt={typeof verdi === 'string' ? verdi : v.standard} sett={sett} /></View>;
    case 'dato': return <Datorad navn={v.navn} verdi={typeof verdi === 'string' ? verdi : v.standard} sett={sett} />;
    case 'bilde': return <Bildevalg navn={v.navn} verdi={typeof verdi === 'string' ? verdi : undefined} sett={sett} />;
    case 'fra': return <FraKilde v={v} verdi={verdi} sett={sett} />;
  }
}
export function EttValg({ navn, mulige, valgt, sett }: { navn: string; mulige: Mulig[]; valgt: string; sett: (x: string) => void }) {
  const tegn = mulige.reduce((a, m) => a + m.navn.length, 0), smalt = useNav().bredde < 520;
  // Korte valg står på samme linje, lange som brikker under navnet
  if (mulige.length <= 4 && tegn <= (smalt ? 12 : 26) && navn.length < 26) return <View style={[st.rad, { paddingVertical: 4 }]}><Tk style={{ flex: 1 }}>{navn}</Tk><Segment mulige={mulige} valgt={valgt} sett={sett} stil={{ minWidth: Math.max(150, tegn * 8.6 + mulige.length * 26) }} /></View>;
  return <View style={{ padding: 14, gap: 10 }}><Tk>{navn}</Tk><Brikker>{mulige.map((m) => <Brikke key={m.v} navn={m.navn} valgt={valgt === m.v} trykk={() => sett(m.v)} />)}</Brikker></View>;
}
function Datorad({ navn, verdi, sett }: { navn: string; verdi?: string; sett: (x: string) => void }) {
  const d = verdi ? new Date(verdi + 'T12:00:00') : null;
  return <Rad navn={navn} verdi={d ? d.toLocaleDateString('nb-NO', { day: 'numeric', month: 'long', year: 'numeric' }) : 'Velg dato'} trykk={async () => { const x = new Date(await velgDato(d?.getTime() ?? Date.now())); sett(`${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}`); }} />;
}
export function Bildevalg({ navn, verdi, sett }: { navn: string; verdi?: string; sett: (x: string | null) => void }) {
  const k = useKilde('bilder'), c = useFarger(), [n, settN] = useState(8);
  return (
    <View style={{ padding: 14, gap: 10 }}>
      <Tk>{navn}</Tk>
      {k.data?.length ? <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 8 }}>{k.data.slice(0, n).map((x) => <Pressable key={x.id} onPress={() => { tikk(); sett(x.adresse); }} accessibilityRole="button" accessibilityLabel={x.sted ?? 'Bilde'} accessibilityState={{ selected: verdi === x.adresse }} style={{ borderRadius: 14, borderWidth: 3, borderColor: verdi === x.adresse ? c.bla : 'transparent' }}><Image source={x.adresse} style={{ width: 136, height: 92, borderRadius: 11 }} contentFit="cover" /></Pressable>)}</View>
        : <Tk s={15} svak>{k.status === 'henter' ? 'Henter bildene' : 'Ingen bilder her ennå. Velg et album i Bilder-flisa først.'}</Tk>}
      {(k.data?.length ?? 0) > n ? <Brikke navn="Vis flere" trykk={() => settN(n + 12)} /> : null}
    </View>
  );
}
function FraKilde({ v, verdi, sett }: { v: Valg & { slag: 'fra' }; verdi: unknown; sett: (x: unknown) => void }) {
  const egne = v.kilde === '§fliser' || v.kilde === 'moduser', husvalg = v.kilde.startsWith('hus.'), k = useKilde(egne ? '§' : husvalg ? 'hus' : v.kilde) as { status: string; data?: unknown }, [alle, settAlle] = useState(false);
  const l: Mulig[] = v.kilde === 'moduser' ? stemninger().map((m) => ({ v: m.id, navn: m.navn })) : egne ? [{ v: '', navn: 'Ingenting' }, ...populaere(katalogFor(), {}).map((t) => ({ v: t.type, navn: t.navn }))] : Array.isArray(k.data) ? (husvalg ? husMulige(v.kilde, k.data as Parameters<typeof husMulige>[1]) : k.data as unknown[]).map((x) => (typeof x === 'string' ? { v: x, navn: x } : { v: String((x as { id?: string }).id ?? ''), navn: String((x as { navn?: string }).navn ?? (x as { tittel?: string }).tittel ?? (x as { id?: string }).id ?? '') })).filter((x, i, a) => x.v && a.findIndex((y) => y.v === x.v) === i) : [];
  const valgt = v.flere ? (Array.isArray(verdi) ? (verdi as string[]) : []) : typeof verdi === 'string' ? verdi : '';
  return (
    <View style={{ padding: 14, gap: 10 }}>
      <Tk>{v.navn}</Tk>
      {l.length ? <Brikker>{(alle ? l : l.slice(0, 10)).map((m) => <Brikke key={m.v} navn={m.navn} valgt={v.flere ? valgt.includes(m.v) : valgt === m.v} trykk={() => sett(v.flere ? (valgt.includes(m.v) ? (valgt as string[]).filter((x) => x !== m.v) : [...valgt, m.v]) : m.v)} />)}{l.length > 10 ? <Brikke navn={alle ? 'Vis færre' : 'Vis flere'} ikon={alle ? 'chevron.up' : 'chevron.down'} trykk={() => settAlle(!alle)} /> : null}</Brikker>
        : <Tk s={15} svak>{k.status === 'henter' ? 'Henter' : 'Ikke koblet til ennå'}</Tk>}
    </View>
  );
}

// ---------- Valgene alle flisene har ----------
const TRYKK: Mulig[] = [{ v: '', navn: 'Gjør den stor' }, { v: 'app', navn: 'Åpne appen' }, { v: 'favoritt', navn: 'Favoritten' }, { v: 'ingen', navn: 'Ingenting' }];
const HOLD: Mulig[] = [{ v: '', navn: 'Rediger' }, ...TRYKK.slice(1), { v: 'stor', navn: 'Gjør den stor' }];
/** Flisene som har en app å åpne, og hva favoritten gjør. Andre får ikke valget. */
export const APPER: Record<string, string> = { gjoremal: 'gjoreliste', husarbeid: 'gjoreliste', kalender: 'almanakk', prikkalender: 'almanakk', brev: 'brev', jobb: 'jobb', budsjett: 'budsjett', formue: 'budsjett', sparemal: 'budsjett', mote: 'moter', kasserer: 'regnskap', trening: 'loft' };
export const FAVORITT: Record<string, { navn: string; handling: string; data?: Record<string, unknown> }> = {
  spotify: { navn: 'Spill eller pause', handling: 'musikk.bytt' }, musikk: { navn: 'Spill eller pause', handling: 'musikk.bytt' }, smarthus: { navn: 'Alle lys av', handling: 'hus.lysAv' }, bilen: { navn: 'Varm opp bilen', handling: 'bil.varme', data: { paa: true } }, stovsuger: { navn: 'Start støvsugeren', handling: 'hus.stovsuger', data: { gjor: 'start' } },
};
type Hva = 'farge' | 'utseende' | 'vises' | 'trykk' | 'stor' | 'nytt';
const SIDER: { id: Hva; navn: string; under: string; ikon: string; farge: string }[] = [
  { id: 'utseende', navn: 'Utseende', under: 'Navn, farge, skrift og lister', ikon: 'paintpalette.fill', farge: '#7A2B5C' },
  { id: 'vises', navn: 'Når den vises', under: 'Låst, besøk, hvem, tider og slutt', ikon: 'eye', farge: '#1C4E80' },
  { id: 'trykk', navn: 'Trykk og plass', under: 'Hva et trykk gjør, og lås plassen', ikon: 'hand.tap.fill', farge: '#0F6E6E' },
  { id: 'stor', navn: 'Når den er stor', under: 'Hvor lenge, og hva den viser', ikon: 'arrow.up.left.and.arrow.down.right', farge: '#5E3AA8' },
  { id: 'nytt', navn: 'Når noe er nytt', under: 'Glød, lyd eller ingenting', ikon: 'sparkle', farge: '#8A6A00' },
];
/** Side for seg, så den leser valgene på nytt når noe endres */
function Fellesside({ f, t, hva }: { f: Flis; t: FlisType; hva: Hva }) {
  useLager();
  return <Felles f={f} t={t} valg={valgFor(f)} hva={hva} sett={(v, x) => { const a = settValg(f, { [v.id]: x }); if (v.slag !== 'tekst') boble(`${v.navn} er endret`, a); }} />;
}
type Sett = (v: { id: string; navn: string; slag: string }, x: unknown) => void;

function Felles({ f, t, valg, hva, sett }: { f: Flis; t: FlisType; valg: Record<string, unknown>; hva: Hva; sett: Sett }) {
  const c = useFarger(), aapen = useAapen(), kalender = useKilde(hva === 'vises' ? 'kalender' : '§').data as Hendelse[] | undefined, eget = (id: string) => !FELLESVALG.has(id) && t.valg.some((v) => v.id === id), s = (id: string, navn: string, x: unknown, slag = 'ett') => sett({ id, navn, slag }, x);
  const str = (id: string, std = '') => (typeof valg[id] === 'string' ? (valg[id] as string) : std), tall = (id: string) => (typeof valg[id] === 'number' ? (valg[id] as number) : undefined);
  const ett = (id: string, navn: string, mulige: Mulig[], std = '') => (eget(id) ? null : <EttValg key={id} navn={navn} mulige={mulige} valgt={str(id, std)} sett={(x) => s(id, navn, x)} />);
  const farge = eget('farge') ? null : <View key="farge" style={{ padding: 14, gap: 10 }}><Tk>Farge</Tk><Fargevalg tom="Fra temaet" valgt={str('farge') || undefined} sett={(x) => s('farge', 'Farge', x)} /></View>;
  if (hva === 'farge') return farge;
  const naa = Date.now(), h = hendelseNaa(kalender), slutt = tall('visSlutt'), kveld = new Date().setHours(23, 0, 0, 0), helg = (() => { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate() + ((7 - d.getDay()) % 7), 23).getTime(); })();
  const tider = tall('visFra') !== undefined, apper = APPER[t.type], fav = FAVORITT[t.type], trykk = (l: Mulig[]) => l.filter((x) => (x.v !== 'app' || apper) && (x.v !== 'favoritt' || fav)).map((x) => (x.v === 'favoritt' ? { ...x, navn: fav.navn } : x));
  const andreFliser = [{ v: 'tom', navn: 'Tom plass' }, ...(valg.forrige ? [{ v: 'for', navn: 'Den som var der før' }] : []), ...erstatninger(t)];
  if (hva === 'utseende') return (
      <Gruppe>
        {eget('navn') ? null : <Tekstfelt key="navn" navn="Navn" hint={t.navn} verdi={str('navn')} sett={(x) => s('navn', 'Navn', x, 'tekst')} />}
        {farge}
        {ett('skrift', 'Skrift', [{ v: 'liten', navn: 'Liten' }, { v: 'vanlig', navn: 'Vanlig' }, { v: 'stor', navn: 'Stor' }], 'vanlig')}
        {eget('visTittel') ? null : <Bryterrad key="vt" navn="Vis tittelen" paa={valg.visTittel !== false} sett={(x) => s('visTittel', 'Tittelen', x)} />}
        {erListe(t) ? <EttValg key="rull" navn="Rull i lista" mulige={[{ v: '', navn: 'Som i Innstillinger' }, { v: 'paa', navn: 'På' }, { v: 'av', navn: 'Av' }]} valgt={str('rull')} sett={(x) => s('rull', 'Rull i lista', x || null)} /> : null}
        <View key="symbol" style={{ padding: 14, gap: 10 }}><Tk>Symbol</Tk><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 6 }}>{[t.ikon, ...SYMBOLER.filter((x) => x !== t.ikon)].map((x) => { const p = (str('ikon') || t.ikon) === x; return <Pressable key={x} onPress={() => { tikk(); s('ikon', 'Symbol', x === t.ikon ? null : x); }} accessibilityRole="button" accessibilityLabel={x} accessibilityState={{ selected: p }} style={{ width: 44, height: 44, borderRadius: 12, alignItems: 'center', justifyContent: 'center', backgroundColor: p ? c.bla : c.fyll }}><Ikon navn={x} str={20} farge={p ? '#fff' : c.tekst} /></Pressable>; })}</View></View>
      </Gruppe>
  );
  const privat = !!bareProfil(t);
  if (hva === 'vises') return (
      <Gruppe fot={aapen || privat ? undefined : 'Åpne veggen for å endre hva som vises når den er låst.'}>
        {privat && !/\.(vann|dagen)$/.test(t.kilder[0] ?? '') ? <PrivatLaast key="pl" id={f.id} kilde={t.kilder[0] ?? ''} /> : null}
        {privat ? null : aapen ? <EttValg key="l" navn="Når veggen er låst" mulige={NAARLAAST} valgt={naarLaast(valg, t.kunNaer)} sett={(x) => s('naarLaast', 'Når veggen er låst', x)} /> : <Rad key="l" navn="Når veggen er låst" verdi={NAARLAAST.find((x) => x.v === naarLaast(valg, t.kunNaer))!.navn} dempet />}
        {aapen && !privat ? <EttValg key="b" navn="Når vi har besøk" mulige={[{ v: '', navn: 'Som låst' }, ...NAARLAAST]} valgt={str('naarBesok')} sett={(x) => s('naarBesok', 'Når vi har besøk', x || null)} /> : null}
        {privat ? null : <EttValg key="hv" navn="Vises for" mulige={[{ v: 'alle', navn: 'Alle' }, { v: 'Tor', navn: 'Tor' }, { v: 'Elisabeth', navn: 'Elisabeth' }, { v: 'begge', navn: 'Oss to' }, { v: 'Gjest', navn: 'Gjester' }]} valgt={str('hvem', t.kunTor ? 'Tor' : 'alle')} sett={(x) => s('hvem', 'Vises for', x)} />}
        <EttValg key="vt" navn="Vis til" mulige={[{ v: '', navn: 'Alltid' }, ...(h ? [{ v: 'h', navn: `Avtalen er over, ${kl(h.slutt)}` }] : []), { v: 'k', navn: 'Kl. 23 i kveld' }, { v: 'u', navn: 'Uka er over' }, ...(slutt && slutt > naa && ![kveld, helg, h?.slutt].includes(slutt) ? [{ v: 'n', navn: `${dagord(slutt)} ${kl(slutt)}` }] : []), { v: 'd', navn: 'Velg dato' }]} valgt={!slutt || slutt < naa ? '' : slutt === h?.slutt ? 'h' : slutt === kveld ? 'k' : slutt === helg ? 'u' : 'n'}
          sett={async (x) => { const nyTid = x === 'h' ? h!.slutt : x === 'k' ? kveld : x === 'u' ? helg : x === 'd' ? new Date(await velgDato(naa)).setHours(23, 0, 0, 0) : x === 'n' ? slutt! : null; const a = settValg(f, { visSlutt: nyTid, visHendelse: x === 'h' ? h!.id : null }); boble(nyTid ? `Vises til ${dagord(nyTid)} ${kl(nyTid)}` : 'Vises alltid', a); }} />
        <Bryterrad key="t" navn="Bare til bestemte tider" paa={tider} sett={(x) => { const a = settValg(f, x ? { visFra: 6, visTil: 10 } : { visFra: null, visTil: null, visDager: null }); boble('Tidene er endret', a); }} />
        {tider ? <KlRad key="tf" navn="Fra" verdi={tall('visFra')!} sett={(x) => s('visFra', 'Tiden', x)} /> : null}
        {tider ? <KlRad key="tt" navn="Til" verdi={tall('visTil') ?? 10} sett={(x) => s('visTil', 'Tiden', x)} /> : null}
        {tider ? <View key="td" style={{ padding: 14 }}><Dager valgt={(valg.visDager as number[]) ?? []} sett={(x) => s('visDager', 'Dagene', x)} /></View> : null}
        {slutt || tider ? <EttValg key="i" navn="Hva kommer i stedet" mulige={andreFliser} valgt={str('istedet', valg.forrige ? 'for' : 'tom')} sett={(x) => s('istedet', 'Det som kommer i stedet', x)} /> : null}
        {t.kilder.length ? <Tomvalg key="tom" f={f} t={t} valg={valg} sett={sett} navn="Når den er tom" staar="Blir stående" /> : null}
      </Gruppe>
  );
  if (hva === 'trykk') return (
      <Gruppe>
        <EttValg key="tr" navn="Et trykk" mulige={trykk(TRYKK)} valgt={str('trykk')} sett={(x) => s('trykk', 'Et trykk', x)} />
        <EttValg key="ho" navn="Hold inne" mulige={trykk(HOLD)} valgt={str('hold')} sett={(x) => s('hold', 'Hold inne', x)} />
        <Bryterrad key="fa" navn="Lås plass og størrelse" paa={!!valg.fast} sett={(x) => s('fast', 'Plassen', x)} />
      </Gruppe>
  );
  if (hva === 'stor') return (
      <Gruppe>
        <EttValg key="st" navn="Blir liten igjen etter" mulige={[{ v: '', navn: 'Som veggen' }, { v: '5', navn: '5 min' }, { v: '15', navn: '15 min' }, { v: '60', navn: '1 time' }, { v: '0', navn: 'Når jeg lukker' }]} valgt={tall('storTid') === undefined ? '' : String(tall('storTid'))} sett={(x) => s('storTid', 'Tiden', x === '' ? null : Number(x))} />
        <EttValg key="sv" navn="Den store viser" mulige={[{ v: '', navn: 'Den samme' }, ...andreFliser.filter((x) => x.v !== 'tom' && x.v !== 'for').slice(0, 6)]} valgt={str('storVisning')} sett={(x) => s('storVisning', 'Den store', x || null)} />
      </Gruppe>
  );
  return (
      <Gruppe>
        <EttValg key="si" navn="Si fra med" mulige={[{ v: '', navn: 'Som veggen' }, { v: 'ingen', navn: 'Ingenting' }, { v: 'glod', navn: 'Svak glød' }, { v: 'lyd', navn: 'Glød og lyd' }, { v: 'stor', navn: 'Blir stor' }]} valgt={str('sier')} sett={(x) => s('sier', 'Si fra', x || null)} />
        <Bryterrad key="sb" navn="Bare til bestemte tider" paa={tall('sierFra') !== undefined} sett={(x) => { const a = settValg(f, x ? { sierFra: 7, sierTil: 22 } : { sierFra: null, sierTil: null }); boble('Tidene er endret', a); }} />
        {tall('sierFra') !== undefined ? <KlRad key="sf" navn="Fra" verdi={tall('sierFra')!} sett={(x) => s('sierFra', 'Tiden', x)} /> : null}
        {tall('sierFra') !== undefined ? <KlRad key="sti" navn="Til" verdi={tall('sierTil') ?? 22} sett={(x) => s('sierTil', 'Tiden', x)} /> : null}
      </Gruppe>
  );
}

const erstatninger = (t: FlisType): Mulig[] => populaere(katalogFor().filter((x) => x.type !== t.type && x.type !== 'bunke' && x.type !== 'egen' && x.type !== 'epost'), {}).slice(0, 8).map((x) => ({ v: x.type, navn: x.navn }));
/** Hva som står på plassen når flisa ikke har noe å vise. Aldri et hull han ikke har valgt. */
function Tomvalg({ t, valg, sett, navn, staar }: { f: Flis; t: FlisType; valg: Record<string, unknown>; sett: Sett; navn: string; staar: string }) {
  const naa = (valg.tom as string) || '', l = erstatninger(t);
  return <View><EttValg navn={navn} mulige={[{ v: '', navn: staar }, { v: 'annen', navn: 'Vis en annen flis' }, { v: 'skjul', navn: 'Gi plassen til naboene' }]} valgt={naa} sett={(x) => { sett({ id: 'tom', navn, slag: 'ett' }, x || null); if (x === 'annen' && !valg.tomFlis) sett({ id: 'tomFlis', navn: 'Flisa som vises i stedet', slag: 'ett' }, l[0]?.v); }} />{naa === 'annen' ? <EttValg navn="Hva skal vises i stedet" mulige={l} valgt={(valg.tomFlis as string) || ''} sett={(x) => sett({ id: 'tomFlis', navn: 'Flisa som vises i stedet', slag: 'ett' }, x)} /> : null}</View>;
}

/** Andre vegger, bunker, bytte og standarder */
function Steder({ f, t, lukk }: { f: Flis; t: FlisType; lukk: () => void }) {
  const nav = useNav(), valg = valgFor(f), vegger = (les().vegger ?? []).filter((v) => v.id !== (les().vegg ?? 'gang')), andre = fliser().filter((x) => x.id !== f.id && finnType(x.type));
  return (
    <>
      {vegger.length ? (
        <Gruppe navn="Andre vegger">
          <EttValg key="lik" navn="Endringer gjelder" mulige={[{ v: '', navn: 'Bare denne' }, { v: 'alle', navn: 'Samme flis overalt' }]} valgt={valg.lik === 'alle' ? 'alle' : ''} sett={(x) => { const a = settValg(f, { lik: x || null }); boble('Endret', a); }} />
          {vegger.map((v) => <Rad key={v.id} navn={v.navn} hoyre={<View style={{ flexDirection: 'row', gap: 8 }}><Brikke navn="Vis der nå" trykk={() => visPaa(f, v.id)} /><Brikke navn="Legg en kopi" trykk={() => kopierTil(f, v.id)} /></View>} />)}
        </Gruppe>
      ) : null}
      <Gruppe>
        <Rad key="bytt" ikon="arrow.triangle.2.circlepath" farge="#1C4E80" navn="Bytt til en annen flis" pil trykk={() => nav.aapne('Bytt til', <Velgflis l={populaere(katalogFor().filter((x) => x.type !== t.type && x.type !== 'bunke'), {})} velg={(x) => { byttUt(f, x.type); lukk(); }} />)} />
        {t.type === 'bunke' ? <Rad key="del" ikon="square.stack.3d.up.slash.fill" farge="#5E5040" navn="Del bunken" trykk={() => { delBunke(f); lukk(); }} />
          : andre.length ? <Rad key="bunke" ikon="square.stack.3d.up.fill" farge="#5E3AA8" navn="Legg i bunke med" pil trykk={() => nav.aapne('Legg i bunke med', <Gruppe>{andre.map((x) => <Rad key={x.id} ikon={finnType(x.type)!.ikon} farge={finnType(x.type)!.farge} navn={navnPaa(x)} trykk={() => { lagBunke(f, x); lukk(); }} />)}</Gruppe>)} /> : null}
        <Rad key="std" ikon="bookmark.fill" farge="#1F7A4D" navn="Start nye fliser slik" under={`Gjelder ${t.navn}`} trykk={() => lagreMinStandard(f)} />
        <Rad key="ny" ikon="arrow.counterclockwise" farge="#636366" navn="Tilbakestill valgene" under="Det du har skrevet, blir stående" trykk={() => tilbakestill(f)} />
      </Gruppe>
    </>
  );
}
export function Velgflis({ l, velg }: { l: FlisType[]; velg: (t: FlisType) => void }) { return <Gruppe>{l.map((t) => <Rad key={t.type} ikon={t.ikon} farge={t.farge} navn={t.navn} under={t.under} trykk={() => velg(t)} />)}</Gruppe>; }

/** Elisabeth velger selv om flisa hennes også vises når veggen er låst (Tor 28.12.2026 kl. 13.43). Bare på profilen hennes. */
function PrivatLaast({ id, kilde }: { id: string; kilde: string }) {
  const laast = (useKilde('elisabeth').data as { laast?: string[] } | undefined)?.laast ?? [], paa = laast.includes(`${kilde}|${id}`);
  return <Bryterrad navn="Vis også når veggen er låst" under="Vises for alle som går forbi" paa={paa} sett={async (x) => { const k = await utfor('elisabeth.visLaast', { flis: id, kilde, paa: x }); boble(k.ok ? (x ? 'Vises også når veggen er låst' : 'Vises bare når veggen er åpen') : k.feil ?? 'Det gikk ikke', k.angre); }} />;
}
