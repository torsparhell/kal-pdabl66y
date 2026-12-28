import type { ReactNode } from 'react';
import { View } from 'react-native';
import { endringTekst, kg, Kropp, Kurve, LOFT } from './loft-deler';
import { type Loft, type LoftOvelse, MUSKLER } from './loft-regn';
import { dato, Ikon, isoDag, naar, Plakat, Rad, Stor, Tx } from './nye-felles';
import type { FlisProps } from './typer';

// Kortene til den smarte Løft-flisa. Motoren (gruppe «smart») spør `passer` for hvert kort og tegner det beste med `Kort`.
//   passer  -> null når kortet ikke har noe å si. Ellers poeng 0–100, `hvorfor` i vanlige ord, `nokkel` (samme innhold = samme nøkkel) og dataene.
//   Kort    tegner innholdet uten ramme og tittel, i alle størrelser. Motoren tegner rammen.
// Rådene er reglene i Løft: rekordReps, restitusjon og forslag fra appen, og «flere reps, så 2,5 kg mer» fra coachen.
export type Treff<D> = { poeng: number; hvorfor: string; nokkel: string; data: D };
export type LoftKort<D = any> = { id: string; navn: string; ikon: string; passer: (l: Loft, na: number) => Treff<D> | null; Kort: (a: { p: FlisProps; d: D; na: number }) => ReactNode };
const DAG = 86400000, dager = (a: number, na: number) => Math.floor((na - a) / DAG);
const lag = <D,>(k: LoftKort<D>) => k;
const gjelder = (l: Loft, na: number) => l.ovelser.filter((o) => o.beste.kg > 0 && dager(o.sist.dato, na) < 45);
const kurve = (o: LoftOvelse) => (b: number) => <View style={{ width: b, height: b * 0.7 }}><Kurve ganger={o.ganger.slice(-12)} verdi={(g) => Math.round(g.e1rm)} b={b} h={b * 0.7} /></View>;

/** Øvelsen med kurven. I den brede, lave flisa står teksten til venstre og kurven fyller hele høyre halvdel. */
function MedKurve({ p, d, over, stort, under }: { p: FlisProps; d: LoftOvelse; over: string; stort: string; under?: string }) {
  if (p.stor || p.h > 1 || p.b === 1) return <Plakat p={p} bilde={kurve(d)} over={over} stort={stort} under={under} />;
  const b = Math.floor((p.bredde - 28) * 0.5), str = Math.min(46, (p.bredde - 48 - b) / (stort.length * 0.58)), h = Math.max(60, p.hoyde - 28 - (p.visTittel ? 30 : 0) - 24), g = d.ganger.slice(-12);
  return (
    <Rad stil={{ flex: 1, gap: 20 }}>
      <View style={{ flex: 1, minWidth: 0 }}><Tx str={18} vekt="700">{over}</Tx><Tx str={str} vekt="800">{stort}</Tx>{under ? <Tx str={under.length > 60 ? 15 : 17}>{under}</Tx> : null}</View>
      <View style={{ width: b }}>
        <Kurve ganger={g} verdi={(x) => Math.round(x.e1rm)} b={b} h={h} />
        {g.length > 1 ? <Rad stil={{ justifyContent: 'space-between' }}><Tx str={15} svak>{dato(isoDag(g[0].dato))}</Tx><Tx str={15} svak>{dato(isoDag(g[g.length - 1].dato))}</Tx></Rad> : null}
      </View>
    </Rad>
  );
}

export const LOFTKORT: LoftKort[] = [
  lag<LoftOvelse>({
    id: 'framgang', navn: 'Øvelse med framgang', ikon: 'chart.line.uptrend.xyaxis',
    passer: (l, na) => { const o = gjelder(l, na).filter((x) => (x.endring ?? 0) > 0).sort((a, b) => b.endring! / b.beste.e1rm - a.endring! / a.beste.e1rm)[0]; return o ? { poeng: Math.min(85, 50 + Math.round((o.endring! / o.beste.e1rm) * 300)), hvorfor: `Du har økt ${o.endring} kg i ${o.navn.toLowerCase()} siste måned`, nokkel: `framgang:${o.navn}:${Math.round(o.beste.e1rm)}`, data: o } : null; },
    Kort: ({ p, d }) => <MedKurve p={p} d={d} over={d.navn} stort={`${Math.round(d.beste.e1rm)} kg`} under={endringTekst(d.endring)} />,
  }),
  lag<LoftOvelse>({
    id: 'rekord', navn: 'Rekord innen rekkevidde', ikon: 'trophy.fill',
    // Høyst to reps mer enn han klarte sist, og uthvilt nok til å prøve
    passer: (l, na) => { const o = gjelder(l, na).filter((x) => { const s = x.sist.sett.filter((y) => y.kg === x.rekord?.kg); return !!x.rekord && s.length > 0 && x.rekord.reps - Math.max(...s.map((y) => y.reps)) <= 2 && (l.klarhet[x.muskler[0]] ?? 100) >= 80; })[0]; return o ? { poeng: 72, hvorfor: `Du er nær rekorden i ${o.navn.toLowerCase()}, og ${o.muskler[0] ?? 'kroppen'} er uthvilt`, nokkel: `rekord:${o.navn}:${o.rekord!.kg}x${o.rekord!.reps}`, data: o } : null; },
    Kort: ({ p, d }) => <Plakat p={p} bilde={(b) => <Ikon navn="trophy.fill" str={b * 0.8} farge={LOFT.rekord} />} over={`Rekord i ${d.navn.toLowerCase()}`} stort={`${kg(d.rekord!.kg)} kg × ${d.rekord!.reps}`} under={`Sist klarte du ${Math.max(...d.sist.sett.filter((s) => s.kg === d.rekord!.kg).map((s) => s.reps))} reps`} />,
  }),
  lag<LoftOvelse>({
    id: 'stille', navn: 'Øvelse som har stått stille', ikon: 'arrow.up.right',
    passer: (l, na) => { const o = gjelder(l, na).filter((x) => x.stille).sort((a, b) => b.stille!.ganger - a.stille!.ganger)[0]; return o ? { poeng: 46, hvorfor: `${o.navn} har ligget jevnt de siste ${o.stille!.ganger} gangene. Her er et lite steg videre`, nokkel: `stille:${o.navn}:${o.sist.dato}`, data: o } : null; },
    Kort: ({ p, d }) => <MedKurve p={p} d={d} over={`Neste steg i ${d.navn.toLowerCase()}`} stort={d.neste.kg ? `${kg(d.neste.kg)} kg × ${d.neste.reps}` : `${d.neste.reps} reps`} under={d.neste.hvorfor} />,
  }),
  lag<{ navn: string; hvorfor: string; muskler: string[]; ovelser: LoftOvelse[] }>({
    id: 'forslag', navn: 'Forslag til økt', ikon: 'dumbbell.fill',
    // Passer best når det er et par dager siden sist (appen legger neste trening to dager etter økta)
    passer: (l, na) => { if (!l.okter) return null; const sist = Math.max(...l.ovelser.map((o) => o.sist.dato)), d = dager(sist, na), ov = l.ovelser.filter((o) => l.forslag.muskler.includes(o.muskler[0])).slice(0, 4); return ov.length && d >= 1 ? { poeng: d >= 2 ? 78 : 40, hvorfor: d >= 2 ? `Det er ${d} dager siden sist, og ${l.forslag.navn === 'Hele kroppen' ? 'hele kroppen' : l.forslag.muskler.join(', ')} er uthvilt` : `${l.forslag.hvorfor}`, nokkel: `forslag:${l.forslag.navn}:${isoDag(na)}`, data: { ...l.forslag, ovelser: ov } } : null; },
    Kort: ({ p, d }) => p.h === 1 && p.b === 1 ? <Plakat p={p} bilde={(b) => <Ikon navn="dumbbell.fill" str={b * 0.8} farge={LOFT.kurve} />} stort={d.navn} under={d.ovelser.slice(0, 2).map((o) => o.navn).join(', ')} /> : (
      <View style={{ flex: 1, justifyContent: 'center', gap: p.h === 1 ? 2 : 10, flexDirection: p.b > 1 ? 'row' : 'column', alignItems: p.b > 1 ? 'center' : undefined }}>
        <View style={{ flex: p.b > 1 ? 1 : undefined }}><Tx str={p.b > 1 && p.h > 1 ? 38 : 30} vekt="800">{d.navn}</Tx><Tx str={17}>{d.hvorfor}</Tx></View>
        <View style={{ flex: p.b > 1 ? 1.2 : undefined, gap: p.h === 1 ? 2 : 8 }}>{d.ovelser.slice(0, p.h === 1 ? 3 : 4).map((o) => <Rad key={o.navn} stil={{ minHeight: p.h === 1 ? 26 : 34 }}><Tx str={17} vekt="700" style={{ flex: 1 }}>{o.navn}</Tx><Tx str={17} vekt="800" style={{ color: LOFT.kurve }}>{o.neste.kg ? `${kg(o.neste.kg)} kg × ${o.neste.reps}` : `${o.neste.reps} reps`}</Tx></Rad>)}</View>
      </View>
    ),
  }),
  lag<{ muskel: string; sist: number | null; ovelser: string[] }>({
    id: 'mangler', navn: 'Muskelgruppe som mangler', ikon: 'figure.arms.open',
    // Bare noe han pleier å trene. Aldri «du har glemt».
    passer: (l, na) => { const m = MUSKLER.filter((x) => l.sistTrent[x] && dager(l.sistTrent[x], na) >= 8).sort((a, b) => l.sistTrent[a] - l.sistTrent[b])[0]; return m ? { poeng: 58, hvorfor: `${Stor(m)} har fått god hvile, sist ${naar(isoDag(l.sistTrent[m]), na)}`, nokkel: `mangler:${m}:${isoDag(l.sistTrent[m])}`, data: { muskel: m, sist: l.sistTrent[m], ovelser: l.ovelser.filter((o) => o.muskler[0] === m).slice(0, 2).map((o) => o.navn) } } : null; },
    Kort: ({ p, d }) => <Plakat p={p} bilde={(b) => <Kropp str={b * 0.9} farge={(m) => (m === d.muskel ? '#9CF5D8' : LOFT.svak)} />} over="Uthvilt og klar" stort={Stor(d.muskel)} under={d.ovelser.join(' eller ') || undefined} />,
  }),
];

/** Alle kortene som passer nå, best først. Uten motor kan flisa bare vise det første. */
export const loftTreff = (l: Loft, na: number) => LOFTKORT.flatMap((k) => { const t = k.passer(l, na); return t ? [{ kort: k, ...t }] : []; }).sort((a, b) => b.poeng - a.poeng);
