import { useState } from 'react';
import { Pressable, View } from 'react-native';
import { nyId } from '../bro';
import { Ikon } from '../felles';
import { useKilde } from '../fliser/data';
import { TEMAER } from '../tema/temaer';
import { boble } from './butikk';
import { Brikke, Brikker, Bryterrad, Dager, Gruppe, KlRad, Lenke, Merke, Rad, st, Stepper, Tekstfelt, Tk, tikk, useFarger, useNav } from './deler';
import { EttValg } from './Endre';
import { katalog } from './katalog';
import { useLager } from './lager';
import { type Felt, FORSLAG, NAAR, type Naar, type Regel, regler, SAA, type Saa, settRegler, standardV, type Verdier } from './regler';
import { fliser, lagrede, stemninger, veggId } from './vegg';

// «Når – så»-reglene. Ingen er på før han slår dem på, og veggen forklarer alltid hvorfor den byttet noe.

const setning = (r: Pick<Regel, 'naar' | 'naarV' | 'saa' | 'saaV'>) => [`Når ${NAAR.find((n) => n.id === r.naar)?.tekst(r.naarV) ?? ''}`, SAA.find((s) => s.id === r.saa)?.tekst(r.saaV) ?? ''];

export function Regelside() {
  useLager();
  const nav = useNav(), mine = regler().filter((r) => r.vegg === veggId()), finnes = (t: string) => katalog().some((x) => x.type === t) || fliser().some((f) => f.type === t);
  const like = (f: (typeof FORSLAG)[number]) => mine.some((r) => r.naar === f.naar && r.saa === f.saa), forslag = FORSLAG.filter((f) => !like(f) && (!f.saaV.flis || finnes(f.saaV.flis)));
  const ny = (r: Omit<Regel, 'id' | 'vegg'>) => { const for_ = regler(), n = { ...r, id: nyId(), vegg: veggId() }; settRegler([...for_, n]); if (n.paa) boble('Regelen er på', () => settRegler(for_)); return n.id; };
  return (
    <>
      {mine.length ? <Gruppe navn="Mine regler">{mine.map((r) => <Regelrad key={r.id} r={r} trykk={() => nav.aapne('Regel', <Rediger id={r.id} />)} />)}</Gruppe>
        : <Tk svak style={{ paddingHorizontal: 16 }}>Veggen endrer seg aldri av seg selv før du slår på en regel her.</Tk>}
      <Gruppe><Lenke tekst="Ny regel" ikon="plus.circle.fill" trykk={() => nav.aapne('Når', <VelgNaar ny={(n) => { const s = SAA[0], id = ny({ paa: false, naar: n.id, naarV: standardV(n.felt), saa: s.id, saaV: standardV(s.felt), tilbake: true }); nav.tilbake(); nav.aapne('Så', <VelgSaa velg={(x) => { settRegler(regler().map((r) => (r.id === id ? { ...r, paa: true, saa: x.id, saaV: standardV(x.felt) } : r))); boble('Regelen er på', () => settRegler(regler().filter((r) => r.id !== id))); nav.tilbake(); nav.aapne('Regel', <Rediger id={id} />); }} />); }} />)} /></Gruppe>
      {forslag.length ? <Gruppe navn="Ideer" fot="Ett trykk slår på.">{forslag.map((f, i) => { const [a, b] = setning(f); return <Rad key={i} ikon={SAA.find((s) => s.id === f.saa)!.ikon} farge={SAA.find((s) => s.id === f.saa)!.farge} navn={`${a},`} under={b} trykk={() => { tikk(); ny({ ...f, paa: true }); }} hoyre={<Ikon navn="plus.circle.fill" str={24} farge="#4193FF" />} />; })}</Gruppe> : null}
    </>
  );
}
function Regelrad({ r, trykk }: { r: Regel; trykk: () => void }) {
  const s = SAA.find((x) => x.id === r.saa), [a, b] = setning(r), f = useFarger();
  return (
    <View style={[st.rad, { minHeight: 64 }]}>
      <Pressable onPress={trykk} accessibilityRole="button" style={({ pressed }) => [st.radInni, pressed && { opacity: 0.5 }]}><Merke ikon={s?.ikon ?? 'bolt.fill'} farge={r.paa ? s?.farge : '#8E8E93'} /><View style={{ flex: 1, paddingVertical: 8 }}><Tk>{a},</Tk><Tk s={16} fet style={{ color: r.paa ? f.bla : f.svak }}>{b}</Tk></View></Pressable>
      <Bryterrad navn="" paa={r.paa} sett={(x) => settRegler(regler().map((y) => (y.id === r.id ? { ...y, paa: x } : y)))} />
    </View>
  );
}
function Rutevalg<T extends { id: string; navn: string; ikon: string; farge: string }>({ l, velg }: { l: T[]; velg: (t: T) => void }) {
  const nav = useNav(), n = nav.bredde > 560 ? 3 : 2, b = (nav.bredde - 32 - (n - 1) * 12) / n;
  return <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 12 }}>{l.map((x) => <Pressable key={x.id} onPress={() => { tikk(); velg(x); }} accessibilityRole="button" style={({ pressed }) => [{ width: b, minHeight: 92, borderRadius: 22, borderCurve: 'continuous', backgroundColor: x.farge, padding: 14, gap: 8, justifyContent: 'space-between' }, pressed && { opacity: 0.6 }]}><Ikon navn={x.ikon} str={26} /><Tk fet style={{ color: '#fff' }}>{x.navn}</Tk></Pressable>)}</View>;
}
const VelgNaar = ({ ny }: { ny: (n: Naar) => void }) => { const k = useKilde('broen').data as { kan?: string[] } | undefined; return <Rutevalg l={NAAR.filter((n) => n.id !== 'tast' || k?.kan?.includes('tastatur'))} velg={ny} />; };
const VelgSaa = ({ velg }: { velg: (s: Saa) => void }) => <Rutevalg l={SAA} velg={velg} />;

function Rediger({ id }: { id: string }) {
  useLager();
  const nav = useNav(), r = regler().find((x) => x.id === id), f = useFarger();
  if (!r) return null;
  const n = NAAR.find((x) => x.id === r.naar)!, s = SAA.find((x) => x.id === r.saa)!, sett = (e: Partial<Regel>) => settRegler(regler().map((x) => (x.id === id ? { ...x, ...e } : x))), [a, b] = setning(r);
  return (
    <>
      <View style={{ padding: 18, borderRadius: 26, backgroundColor: s.farge, gap: 4 }}><Tk s={20} style={{ color: 'rgba(255,255,255,.9)' }}>{a},</Tk><Tk s={24} fet style={{ color: '#fff' }}>{b}</Tk></View>
      <Gruppe navn="Når"><Rad ikon={n.ikon} farge={n.farge} navn={n.navn} pil trykk={() => nav.aapne('Når', <VelgNaar ny={(x) => { sett({ naar: x.id, naarV: standardV(x.felt) }); nav.tilbake(); }} />)} />{n.felt.map((x) => <Feltrad key={n.id + x.id} f={x} v={r.naarV} sett={(v) => sett({ naarV: { ...r.naarV, ...v } })} />)}</Gruppe>
      <Gruppe navn="Så"><Rad ikon={s.ikon} farge={s.farge} navn={s.navn} pil trykk={() => nav.aapne('Så', <VelgSaa velg={(x) => { sett({ saa: x.id, saaV: standardV(x.felt) }); nav.tilbake(); }} />)} />{s.felt.map((x) => <Feltrad key={s.id + x.id} f={x} v={r.saaV} sett={(v) => sett({ saaV: { ...r.saaV, ...v } })} />)}</Gruppe>
      <Gruppe>
        <Bryterrad navn="Gå tilbake når det er over" paa={r.tilbake} sett={(x) => sett({ tilbake: x })} />
        <Bryterrad navn="Regelen er på" paa={r.paa} sett={(x) => sett({ paa: x })} />
        <Pressable onPress={() => { const for_ = regler(); settRegler(for_.filter((x) => x.id !== id)); boble('Regelen er slettet', () => settRegler(for_)); nav.tilbake(); }} accessibilityRole="button" style={st.rad}><Ikon navn="trash" str={19} farge={f.svak} /><Tk svak>Slett regelen</Tk></Pressable>
      </Gruppe>
    </>
  );
}
function Feltrad({ f, v, sett }: { f: Felt; v: Verdier; sett: (v: Verdier) => void }) {
  const lister = useKilde(f.slag === 'liste' ? 'spillelister' : '§').data ?? [], [alle, settAlle] = useState(false), x = v[f.id] ?? f.standard;
  if (f.slag === 'liste' && (v.gjor === 'pause' || !lister.length)) return null;
  switch (f.slag) {
    case 'ett': return <EttValg navn={f.navn} mulige={f.mulige!} valgt={x} sett={(n) => sett({ [f.id]: n })} />;
    case 'tall': return <View style={st.rad}><Tk style={{ flex: 1 }}>{f.navn}</Tk><Stepper verdi={x} min={f.min!} maks={f.maks!} steg={f.steg} vis={(n) => `${n} ${f.enhet ?? ''}`} sett={(n) => sett({ [f.id]: n })} /></View>;
    case 'kl': return <KlRad navn={f.navn} verdi={x} sett={(n) => sett({ [f.id]: n })} />;
    case 'dager': return <View style={{ padding: 14 }}><Dager valgt={x} sett={(n) => sett({ [f.id]: n })} /></View>;
    case 'tekst': return <Tekstfelt navn={f.navn} verdi={x} sett={(n) => sett({ [f.id]: n })} />;
    default: {
      const l: { v: string; navn: string; ikon?: string; farge?: string }[] = f.slag === 'flis' ? fliser().map((y) => { const t = katalog().find((k) => k.type === y.type); return { v: y.type, navn: t?.navn ?? y.type, ikon: t?.ikon, farge: t?.farge }; }).filter((y, i, a) => a.findIndex((z) => z.v === y.v) === i)
        : f.slag === 'stemning' ? stemninger().map((s) => ({ v: s.id, navn: s.navn, ikon: s.ikon, farge: s.farge })) : f.slag === 'tema' ? TEMAER.map((t) => ({ v: t.id, navn: t.navn, ikon: t.ikon })) : f.slag === 'oppsett' ? lagrede().map(([k, y]) => ({ v: 'lagret:' + k, navn: y.navn, ikon: y.ikon })) : (lister as { id: string; navn: string }[]).map((y) => ({ v: y.id, navn: y.navn }));
      return <View style={{ padding: 14, gap: 10 }}><Tk>{f.navn}</Tk>{l.length ? <Brikker>{(alle ? l : l.slice(0, 12)).map((y) => <Brikke key={y.v} navn={y.navn} ikon={y.ikon} valgt={x === y.v} farge={y.farge} trykk={() => sett({ [f.id]: y.v })} />)}{l.length > 12 ? <Brikke navn={alle ? 'Vis færre' : 'Vis flere'} trykk={() => settAlle(!alle)} /> : null}</Brikker> : <Tk s={15} svak>Lagre en vegg under «Lagrede vegger» først.</Tk>}</View>;
    }
  }
}
