import { feir, Hake, PAUSE } from '../kryss';
import { createContext, type ReactNode, useContext } from 'react';
import { Pressable, useColorScheme, View } from 'react-native';
import { Knp, lys, Ramme, Tx, useToner } from '../egne/deler';
import { Ikon } from '../felles';
import type { FlisProps } from '../fliser/typer';
import { finnType } from '../meny/katalog';
import { Samleramme } from '../meny/RNFlis';
import { type Bit, type Maal, STREK } from './blanding';
import { giver, type Kort, type Kortinnhold } from './kort';
import { Aapner, Forstorret, Innhold, Kortflis, antallRader, Bytt, Husrader, radhoyde, useHuket } from './Kortet';
import { hent } from '../meny/lager';
import { Dagsmaal } from './Dagsmaal';
import { finnesMotiv, Motiv } from './motiver/Motiv';
import { motivFor } from './motiver/velg';

// Én samlet, rolig flis (Tor 29.12.2026, skisse 4A): det viktigste stort øverst, så én del for hver app med symbol, navn og strek imellom.
// Appene kjennes igjen på fargen på symbolet, også når temaet farger resten av veggen.

const FLATE = '#171C2B', KANT = 32, OPPE = 10, NEDE = 6, LUFTV = 11, HODE = 34, RADH = 32, KNAPP = 54, TIMER = 50, KRYSS = 44, BRED = 460, BOKSTAV = 0.58;
/** Det flisa bruker over den første og under den siste delen. Øverst er det plass til snøen fra temaet. */
export const ENDER = OPPE + NEDE;
const linjer = (t: string, fs: number, b: number) => Math.max(1, Math.ceil((t.length * fs * BOKSTAV) / b));
/** Så stor at den får plass på to linjer (korte: én), uten å dele ord */
function storskrift(t: string, b: number, maks = 54): number {
  const ord = Math.max(...t.split(/\s+/).map((o) => o.length));
  for (const fs of [96, 80, 66, 54, 46, 40, 34, 30, 26, 23]) if (fs <= maks && ord * fs * 0.6 <= b && linjer(t, fs, b) <= (t.length > 9 ? 2 : 1)) return fs;
  return 20;
}
/** Klokkeslett over et kort tall: «19:00» og «−1°» */
function korte(v: Kortinnhold, b: number) {
  const l = (v.punkter ?? []).flatMap((x) => { const n = x.hoyre?.split(',')[0]; return n && n.length <= 5 && x.tekst.length <= 5 ? [{ tekst: x.tekst, tall: n }] : []; });
  return l.length > 1 && l.length === v.punkter!.length ? l.slice(0, Math.max(2, Math.floor(b / 70))) : [];
}
const erKryss = (v: Kortinnhold) => v.handling?.navn === 'gjoremal.kryss';
/** Hva én del består av, og hvor høyt det er. Den øverste får stor skrift, resten er korte. */
function deler(v: Kortinnhold, bredde: number, forst: boolean) {
  const kryss = erKryss(v) && !v.oppgaver, b = bredde - (kryss ? KRYSS + 8 : 0), timer = korte(v, bredde), iHodet = !forst && timer.length > 0;
  // «10 dager til vakt» er én linje. «Nyttårsfest» og «Torsdag 12:00» er to.
  const sammen = !forst && !!v.enhet && /^[\d−]/.test(v.stort), tekst = sammen ? `${v.stort} ${v.enhet}` : v.stort, enhet = forst ? v.enhet : undefined;
  // «Kan tas når det passer» sier ikke noe nytt i en liten del
  const under = iHodet || (kryss && !forst) ? undefined : !forst && v.enhet && !sammen ? [v.enhet, v.under && v.under.charAt(0).toLowerCase() + v.under.slice(1)].filter(Boolean).join(', ') : v.under;
  const fs = forst ? storskrift(tekst, b) : 21, lh = Math.round(fs * (forst ? 1.14 : 1.25));
  const tekstH = iHodet || v.oppgaver ? 0 : linjer(tekst, fs, b) * lh + (enhet ? 26 : 0) + (under ? linjer(under, 17, b) * 23 : 0);
  return { kryss, b, timer, iHodet, tekst, enhet, under, fs, lh, hoved: Math.max(kryss ? KRYSS : 0, tekstH) + (timer.length ? TIMER : 0) + (v.oppgaver ? v.oppgaver.slice(0, 2).reduce((a, o) => a + radhoyde(o, bredde), 0) : 0), ekstra: v.oppgaver?.[2] ? radhoyde(v.oppgaver[2], bredde) : 0, rader: timer.length ? 0 : v.punkter?.length ?? 0, knapp: !!v.handling && !kryss };
}

export function maalFor(k: Kort, forst: boolean, p: FlisProps, motiver = true): Maal {
  const m = maalUten(k, forst, p), M = motiver && forst && k.vis && motivTil(k) ? motivH(p.bredde - KANT) + LUFTM : 0;
  return M ? { min: m.min, ideell: m.ideell + M, maks: m.maks + M } : m;
}
function maalUten(k: Kort, forst: boolean, p: FlisProps): Maal {
  if (k.heleFlisa) {
    const rute = p.hoyde / Math.max(1, p.h), h = Math.min(finnType(k.flis)?.h ?? 1, forst ? 4 : 2);
    return { min: rute, ideell: h * rute, maks: k.flis === 'bilder' ? Infinity : (h + 0.5) * rute };
  }
  if (k.vis?.maal) return { min: k.vis.maal.til ? 214 : 168, ideell: forst ? 250 : 226, maks: forst ? 340 : 280 };
  if (!k.vis) return { min: 190, ideell: 250, maks: 370 };
  if (p.bredde > BRED && forst) return { min: 190, ideell: 240, maks: 330 };
  const d = deler(k.vis, p.bredde - KANT, forst), min = LUFTV * 2 + HODE + d.hoved, ideell = min + d.ekstra + (d.rader ? 6 + d.rader * RADH : 0) + (d.knapp ? KNAPP : 0);
  return { min, ideell, maks: ideell + (forst && linjer(d.tekst, d.fs, d.b) === 1 ? 80 : 26) };
}

/** Tegningen til kortet, om det finnes en. Private ord ligger i raden smart.motivord. */
export function motivTil(k: Kort): { id: string; n?: number } | null {
  const id = k.motiv?.id ?? (k.motiv?.tittel ? motivFor(k.motiv.tittel, hent<Record<string, string>>('smart.motivord', {})) : null);
  return finnesMotiv(id) ? { id: id!, n: k.motiv?.n } : null;
}
/** Hvor høy tegningen er, med luft over */
const motivH = (b: number) => Math.round(Math.min(150, Math.min(b, 460) * 0.3)), LUFTM = 10;
export const MotivCtx = createContext(true);

type Handling = NonNullable<Kortinnhold['handling']>;
export function Flere({ biter, p, naa, livlig, trykk, rort }: { biter: Bit<Kort>[]; p: FlisProps; naa: number; livlig: boolean; trykk: (k: Kort, h: Handling) => void; /** Han tok på denne delen: blir flisa stor, er det dette som vises */ rort: (k: Kort) => void }) {
  const hoyde = Math.min(p.hoyde, ENDER + biter.reduce((a, x) => a + x.hoyde, 0) + Math.max(0, biter.length - 1) * STREK);
  return (
    <Samleramme hoyde={hoyde}>
      <Ramme farge={FLATE} livlig={livlig} stil={{ padding: 0, paddingTop: OPPE, paddingBottom: NEDE }}>
        {biter.map(({ kort: k, hoyde: h }, i) => (
          <View key={k.id}>
            {i ? <Strek /> : null}
            <View style={{ height: h }} onTouchStart={() => rort(k)}><Del k={k} h={h} forst={!i} p={p} naa={naa} livlig={livlig} trykk={(x) => trykk(k, x)} /></View>
          </View>
        ))}
      </Ramme>
    </Samleramme>
  );
}
function Strek() { const t = useToner(); return <View style={{ height: STREK, marginHorizontal: 16, backgroundColor: t.strek }} />; }

function Del({ k, h, forst, p, naa, livlig, trykk }: { k: Kort; h: number; forst: boolean; p: FlisProps; naa: number; livlig: boolean; trykk: (h: Handling) => void }) {
  const b = p.bredde - KANT, paa = useContext(MotivCtx), m = paa && forst && k.vis ? motivTil(k) : null, alt = h - LUFTV * 2 - HODE;
  // En hel flis har sin egen tittel og farge, og står med luft rundt
  if (k.heleFlisa) return <View style={{ flex: 1, paddingHorizontal: 10, paddingVertical: 8 }}><Kortflis k={k} p={{ ...p, bredde: p.bredde - 20, hoyde: h - 16, trang: true, h: Math.max(1, Math.round((h * p.h) / p.hoyde)) }} naa={naa} livlig={livlig} trykk={trykk} /></View>;
  if (k.vis?.maal) return <View style={{ flex: 1, paddingHorizontal: 10, paddingVertical: forst ? 2 : 8 }}><Dagsmaal k={k} b={p.bredde - 20} h={h - (forst ? 4 : 16)} /></View>;
  const d = k.vis ? deler(k.vis, b, forst) : null, mh = motivH(b);
  // Teksten går foran: er det for lite plass til den og et par linjer, kommer ikke tegningen med
  const visM = !!m && !!d && alt - mh - LUFTM >= d.hoved + Math.min(3, d.rader) * RADH + (d.rader ? 6 : 0), inni = visM ? alt - mh - LUFTM : alt;
  return (
    <View style={{ flex: 1, paddingHorizontal: 16, paddingVertical: LUFTV }}>
      <Hode k={k} livlig={livlig} hoyre={d?.iHodet ? k.vis!.stort : undefined} knapp={k.vis?.oppgaver && k.vis.flere ? <Bytt ids={k.vis.oppgaver.slice(0, antallRader(k.vis.oppgaver, b, inni)).map((o) => o.id)} /> : null} />
      {!k.vis || !d ? (k.tegn ? <Forstorret k={k} p={{ ...p, bredde: p.bredde, hoyde: inni }} naa={naa} /> : null)
        : p.bredde > BRED && forst && !k.vis.oppgaver ? <Innhold v={k.vis} b={b} h={inni} trykk={trykk} />
        : <Innmat v={k.vis} d={d} b={b} h={inni} forst={forst} trykk={trykk} />}
      {visM ? <View style={{ height: mh + LUFTM, paddingTop: LUFTM, alignItems: 'center' }}><Motiv id={m!.id} n={m!.n} bredde={Math.min(b, 460)} hoyde={mh} /></View> : null}
    </View>
  );
}

/** Symbolet i appens farge og navnet på appen, likt i alle delene */
function Hode({ k, livlig, hoyre, knapp }: { k: Kort; livlig: boolean; hoyre?: string; knapp?: ReactNode }) {
  const mork = useColorScheme() === 'dark' || livlig, g = giver(k.flis), T = finnType(k.flis), farge = g?.farge ?? T?.farge ?? '#636366', navn = g?.navn ?? T?.navn ?? k.tittel;
  return (
    <View style={{ height: HODE, flexDirection: 'row', alignItems: 'flex-start', gap: 9 }}>
      <View style={{ width: 26, height: 26, borderRadius: 7, borderCurve: 'continuous', backgroundColor: farge, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={g?.ikon ?? T?.ikon ?? 'square.fill'} str={15} /></View>
      <Tx maxFontSizeMultiplier={1} style={{ flex: 1, fontSize: 16, lineHeight: 26, fontWeight: '700', color: mork ? lys(farge) : farge }}>{navn}</Tx>
      {hoyre ? <Tx maxFontSizeMultiplier={1} style={{ fontSize: 27, lineHeight: 29, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{hoyre}</Tx> : null}
      {knapp}
    </View>
  );
}

function Innmat({ v, d, b, h, forst, trykk }: { v: Kortinnhold; d: ReturnType<typeof deler>; b: number; h: number; forst: boolean; trykk: (h: Handling) => void }) {
  if (v.oppgaver) return <View style={{ flex: 1 }}><Husrader v={v} b={b} h={h} trykk={trykk} /></View>;
  let igjen = h - d.hoved;
  const knapp = d.knapp && igjen >= KNAPP ? v.handling : undefined;
  if (knapp) igjen -= KNAPP;
  const n = Math.min(d.rader, Math.max(0, Math.floor((igjen - 6) / RADH)));
  igjen -= n ? 6 + n * RADH : 0;
  // Er det plass igjen øverst, blir hovedsaken større før det blir luft
  const vokst = Math.min(forst ? 66 : 28, d.fs + igjen * (forst ? 0.7 : 0.3)), enLinje = linjer(d.tekst, d.fs, d.b) === 1;
  const fs = !enLinje ? d.fs : forst ? Math.max(d.fs, storskrift(d.tekst, d.b, vokst)) : Math.max(d.fs, Math.floor(Math.min(vokst, d.b / (d.tekst.length * BOKSTAV)))), lh = fs === d.fs ? d.lh : Math.round(fs * 1.18);
  const tekst: ReactNode = d.iHodet ? null : (
    <Aapner lenke={v.lenke} navn={d.tekst} stil={{ flex: 1 }}>
      <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: lh, fontWeight: forst ? '800' : '700', fontVariant: ['tabular-nums'] }}>{d.tekst}</Tx>
      {d.enhet ? <Tx maxFontSizeMultiplier={1} style={{ fontSize: 20, lineHeight: 26, fontWeight: '700' }}>{d.enhet}</Tx> : null}
      {d.under ? <Tx maxFontSizeMultiplier={1} svak style={{ fontSize: 17, lineHeight: 23, fontWeight: '500' }}>{d.under}</Tx> : null}
    </Aapner>
  );
  return (
    <View style={{ flex: 1 }}>
      {d.kryss ? <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8 }}><Kryss key={JSON.stringify(v.handling!.data)} navn={v.stort} trykk={() => trykk(v.handling!)} />{tekst}</View> : tekst ? <View style={{ flexDirection: 'row' }}>{tekst}</View> : null}
      {d.timer.length ? <View style={{ height: TIMER, flexDirection: 'row', alignItems: 'center' }}>{d.timer.map((x) => <View key={x.tekst} style={{ flex: 1, alignItems: 'center' }}><Tx maxFontSizeMultiplier={1} svak style={{ fontSize: 15, lineHeight: 19, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{x.tekst}</Tx><Tx maxFontSizeMultiplier={1} style={{ fontSize: 20, lineHeight: 26, fontWeight: '700', fontVariant: ['tabular-nums'] }}>{x.tall}</Tx></View>)}</View> : null}
      {n ? <View style={{ paddingTop: 6 }}>{v.punkter!.slice(0, n).map((r, i) => (
        <Aapner key={i} lenke={r.lenke} navn={r.tekst} stil={{ height: RADH, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
          {r.ferdig ? <Ikon navn="checkmark.circle.fill" str={20} farge="#34C759" /> : null}
          <Tx numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.7} /* krymper, kuttes ikke */ style={{ flex: 1, fontSize: 17, fontWeight: '600' }}>{r.tekst}</Tx>
          {r.hoyre ? <Tx svak style={{ fontSize: 17, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{r.hoyre}</Tx> : null}
        </Aapner>))}</View> : null}
      {knapp ? <View style={{ paddingTop: 10, alignItems: 'flex-start' }}><Knp tekst={knapp.tekst} ikon={knapp.ikon} trykk={() => trykk(knapp)} /></View> : null}
    </View>
  );
}
/** Sirkelen fra Gjøreliste: ett trykk er gjort, med Angre i bobla */
function Kryss({ navn, trykk }: { navn: string; trykk: () => void }) {
  const [paa, sett] = useHuket();
  return <Pressable onPress={(e) => { if (paa) return; feir(e); sett(true); setTimeout(trykk, PAUSE); }} accessibilityRole="button" accessibilityLabel={`Kryss av ${navn}`} hitSlop={6} style={({ pressed }) => [{ width: KRYSS, height: KRYSS, marginLeft: -6, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Hake paa={paa}><Ikon navn={paa ? 'checkmark.circle.fill' : 'circle'} str={30} farge={paa ? '#34C759' : lys('#1F7A4D')} /></Hake></Pressable>;
}
