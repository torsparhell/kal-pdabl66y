import { type ReactNode, useEffect, useRef, useState } from 'react';
import { ScrollView, View } from 'react-native';
import Svg, { Circle } from 'react-native-svg';
import { utfor } from './data';
import type { FlisProps, FlisType } from './typer';
import { Timeglass } from './nedtelling';
import { erMer, FELLES_VALG, Felt, FYLL, Ikon, Kn, nedtelling as klokka, passe, Ramme, Skjold, st, tekstValg, tone, Tx, useAngre, useBlekk, useNa } from './kjente2/verktoy';

type T = { id: string; navn: string; lengde: number; slutt?: number | null; igjen?: number | null };
const FARGE = '#A8432A', PRIKK = ['#FFD66B', '#7BE3A5', '#8CC8FF', '#FFA8D9', '#D9B3FF', '#FFB27A'];
const HURTIG = 'Egg 6, Te 4, Pizza 12, Pasta 10';
const gaar = (t: T) => t.slutt != null, brukt = (t: T) => gaar(t) || t.igjen != null;
const rest = (t: T, na: number) => (gaar(t) ? t.slutt! - na : t.igjen ?? t.lengde);
const tolkHurtig = (s: string) => s.split(/[,\n]/).map((x) => /^\s*(.+?)\s+(\d+(?:\.\d+)?)\s*(?:min)?\s*$/.exec(x)).filter((m) => !!m).map((m) => ({ navn: m[1], min: Number(m[2]) }));
const Prikk = ({ f }: { f: string }) => <View style={{ width: 10, height: 10, borderRadius: 5, backgroundColor: f }} />;

/** Timerflisene som er tegnet nå */
const framme = new Map<string, number>();
export const timerFramme = (id: string) => (framme.get(id) ?? 0) > 0;

function Timer(p: FlisProps) {
  const look = tekstValg(p.valg.utseende, 'tall'), f = tekstValg(p.valg.farge, FARGE);
  // Den første bruker de gamle feltene, så en timer som går når koden byttes, går videre
  const hoved: T = { id: 'hoved', navn: tekstValg(p.valg.navn, 'Timer'), lengde: Number(p.valg.lengde) || 12 * 60000, slutt: p.valg.slutt as number | null, igjen: p.valg.igjen as number | null };
  const flere = (Array.isArray(p.valg.flere) ? p.valg.flere : []) as T[], alle = [hoved, ...flere];
  const tikk = useNa(1000, alle.some(gaar)), na = Math.max(tikk, Date.now());
  const { vis, bobla } = useAngre();
  const [navn, settNavn] = useState(''), [min, settMin] = useState(5);
  const ringt = useRef(0), lyd = tekstValg(p.valg.lyd, 'ring');
  // Ringer i et halvt minutt, bare på skjermer som er framme når tida går ut
  const ringer = alle.some((t) => gaar(t) && rest(t, na) <= 0 && rest(t, na) > -30000);
  useEffect(() => { if (ringer && lyd !== 'stille' && ringt.current !== tikk) { ringt.current = tikk; utfor('lyd', { navn: lyd }); } }, [tikk, ringer]);
  // Så lenge flisa er framme, ringer den selv. Ellers gjør Timere i App.tsx det.
  useEffect(() => { if (p.id === 'prov') return; framme.set(p.id, (framme.get(p.id) ?? 0) + 1); return () => { framme.set(p.id, (framme.get(p.id) ?? 1) - 1); }; }, [p.id]);
  const sett = (t: T, e: Partial<T>) => { if (t.id === 'hoved') p.settValg(e); else p.settValg({ flere: flere.map((x) => (x.id === t.id ? { ...x, ...e } : x)) }); };
  const H: Handtak = {
    start: (t) => sett(t, { slutt: Date.now() + (t.igjen ?? t.lengde), igjen: null }),
    pause: (t) => sett(t, { slutt: null, igjen: Math.max(1000, t.slutt! - Date.now()) }),
    juster: (t, m) => sett(t, gaar(t) ? { slutt: Math.max(Date.now() + 1000, Math.max(Date.now(), t.slutt!) + m * 60000) } : t.igjen != null ? { igjen: Math.max(60000, t.igjen + m * 60000) } : { lengde: Math.max(60000, t.lengde + m * 60000) }),
    stopp: (t) => {
      if (t.id === 'hoved') { p.settValg({ slutt: null, igjen: null }); vis('Timeren er nullstilt', () => p.settValg({ slutt: t.slutt ?? null, igjen: t.igjen ?? null })); }
      else { p.settValg({ flere: flere.filter((x) => x.id !== t.id) }); vis(`${t.navn} er tatt bort`, () => p.settValg({ flere })); }
    },
  };
  const ny = (n: string, m: number) => p.settValg({ flere: [...flere, { id: Date.now().toString(36), navn: n, lengde: m * 60000, slutt: Date.now() + m * 60000, igjen: null }] });
  const hurtig = tolkHurtig(tekstValg(p.valg.hurtig, HURTIG));
  const brikker = (n: number) => <View style={st.brikker}>{hurtig.slice(0, n).map((x) => <Kn key={x.navn} tekst={`${x.navn} ${x.min}`} ikon="play.fill" trykk={() => ny(x.navn, x.min)} />)}</View>;
  const farge = (t: T) => PRIKK[alle.indexOf(t) % PRIKK.length];
  const ramme = { stil: { slag: 'farge' as const, farger: [f, tone(f, 1.12, 14)] as [string, string] }, ikon: 'timer', under: bobla, p: { ...p, valg: { ...p.valg, navn: '' } } };

  // Som før: én timer, tallet øverst og knappene under. Setter han i gang flere fra den store flisa, trengs plassen til dem.
  if (!erMer(p, ['tall']) && !flere.length) {
    const r = rest(hoved, na), ferdig = gaar(hoved) && r <= 0;
    return <Ramme {...ramme} tittel={tekstValg(p.valg.navn, 'Kjøkkentimer')}><Tx str={Math.min(64, p.bredde / 4.6)} v="800" tall stil={{ lineHeight: Math.min(64, p.bredde / 4.6) * 1.04 }}>{ferdig ? 'Ferdig!' : klokka(r)}</Tx><Knapper t={hoved} na={na} H={H} for_ hoy={p.hoyde >= 220} /></Ramme>;
  }
  const kortB = (p.bredde - 32 - (Math.min(alle.length, 3) - 1) * 14) / Math.min(alle.length, 3), kortH = alle.length > 3 ? 280 : p.hoyde - 32 - 28 - 158;
  if (p.stor) return (
    <Ramme {...ramme} tittel="Kjøkkentimer" gap={12}>
      <ScrollView style={{ flex: 1 }} showsVerticalScrollIndicator={false}><View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 14 }}>{alle.map((t) => <Kort key={t.id} t={t} na={na} farge={farge(t)} b={kortB} h={kortH} H={H} sand={look === 'sand'} />)}</View></ScrollView>
      <Skjold stil={{ gap: 10 }}>
        <Tx str={17} v="700" svak>Ny timer</Tx>
        {brikker(8)}
        <View style={st.rad}>
          <Felt value={navn} onChangeText={settNavn} placeholder="Navn, for eksempel Poteter" accessibilityLabel="Navn på timeren" style={{ flex: 1 }} />
          <Kn tekst="−1" trykk={() => settMin(Math.max(1, min - 1))} /><Tx str={24} v="800" tall midt stil={{ width: 92 }}>{`${min} min`}</Tx><Kn tekst="+1" trykk={() => settMin(min + 1)} /><Kn tekst="+5" trykk={() => settMin(min + 5)} />
          <Kn tekst="Start" ikon="play.fill" sterk trykk={() => { ny(navn.trim() || `${min} minutter`, min); settNavn(''); }} />
        </View>
      </Skjold>
    </Ramme>
  );

  // Det som haster mest, står stort
  const forst = [...alle].sort((a, b) => Number(gaar(b)) - Number(gaar(a)) || Number(brukt(b)) - Number(brukt(a)) || rest(a, na) - rest(b, na))[0];
  const andre = alle.filter((t) => t !== forst && brukt(t)).sort((a, b) => Number(gaar(b)) - Number(gaar(a)) || rest(a, na) - rest(b, na));
  const r = rest(forst, na), ferdig = gaar(forst) && r <= 0, lav = p.hoyde < 220, B = p.bredde - 32;
  const tekst = ferdig ? 'Ferdig!' : klokka(r), visFigur = look !== 'tall', figur = lav ? 96 : Math.min(p.hoyde - 190, B * 0.6, 190);
  const andel = Math.max(0, Math.min(1, r / Math.max(forst.lengde, r)));
  const kort = (t: T) => <View key={t.id} style={[st.rad, { gap: 6 }]}><Prikk f={farge(t)} /><Tx str={16} v="600">{t.navn}</Tx><Tx str={16} v="800" tall>{gaar(t) && rest(t, na) <= 0 ? 'ferdig' : klokka(rest(t, na))}</Tx></View>;
  const chips = andre.length ? <View style={[st.brikker, { gap: 14 }]}>{andre.slice(0, p.b > 1 ? 4 : 2).map(kort)}</View> : null;
  const str = visFigur ? passe(tekst, lav ? Math.min(230, B - figur - 16) : look === 'sand' ? B - figur * 0.62 - 14 : figur * 0.74, 60, 24) : Math.min(lav ? 64 : 104, passe(tekst, lav ? 300 : B, 104));
  const tallet = <Tx str={str} v="800" tall stil={{ lineHeight: str * 1.08 }}>{tekst}</Tx>;
  const figuren = look === 'sand' ? <Timeglass andel={andel} b={figur * 0.62} h={figur} /> : <Ringen andel={andel} d={figur} farge={farge(forst)}>{lav ? <Ikon navn={ferdig ? 'bell.fill' : 'timer'} str={32} /> : tallet}</Ringen>;
  return (
    <Ramme {...ramme} tittel={forst.id === 'hoved' ? tekstValg(p.valg.navn, 'Kjøkkentimer') : forst.navn} gap={lav ? 4 : 10} hoyre={lav && p.b === 1 && andre.length ? kort(andre[0]) : undefined}>
      {lav ? (
        <View style={{ flex: 1, flexDirection: 'row', gap: 16, alignItems: 'center' }}>
          {visFigur ? figuren : null}
          <View style={{ flex: 1, justifyContent: 'center', gap: 4 }}>{tallet}<Knapper t={forst} na={na} H={H} smal={visFigur && p.b === 1} /></View>
          {p.b > 1 ? <View style={{ flex: 1, gap: 10, justifyContent: 'center' }}>{chips}{brikker(chips ? 2 : 4)}</View> : null}
        </View>
      ) : p.b > 1 ? (
        <View style={{ flex: 1, flexDirection: 'row', gap: 26 }}>
          <View style={{ flex: 1, gap: 12 }}><View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', flexDirection: look === 'sand' ? 'row' : 'column', gap: 16 }}>{visFigur ? figuren : null}{!visFigur || look === 'sand' ? tallet : null}</View><Knapper t={forst} na={na} H={H} /></View>
          <View style={{ flex: 1, gap: 14, justifyContent: 'center' }}>
            {andre.slice(0, 3).map((t) => <View key={t.id} style={st.rad}><Prikk f={farge(t)} /><Tx str={24} v="600" stil={{ flex: 1 }}>{t.navn}</Tx><Tx str={28} v="800" tall>{gaar(t) && rest(t, na) <= 0 ? 'ferdig' : klokka(rest(t, na))}</Tx></View>)}
            <Tx str={16} v="700" svak>Start en til</Tx>{brikker(4)}
          </View>
        </View>
      ) : (
        <>
          <View style={{ flex: 1, justifyContent: 'center', alignItems: visFigur ? 'center' : 'flex-start', flexDirection: look === 'sand' ? 'row' : 'column', gap: 14 }}>{visFigur ? figuren : null}{!visFigur || look === 'sand' ? <View style={{ justifyContent: 'center', alignSelf: look === 'sand' ? 'center' : undefined }}>{tallet}</View> : null}</View>
          {chips}<Knapper t={forst} na={na} H={H} />{brikker(p.h > 2 ? 4 : 2)}
        </>
      )}
    </Ramme>
  );
}

type Handtak = { start: (t: T) => void; pause: (t: T) => void; juster: (t: T, m: number) => void; stopp: (t: T) => void };
function Knapper({ t, na, H, smal, for_, hoy }: { t: T; na: number; H: Handtak; smal?: boolean; for_?: boolean; hoy?: boolean }) {
  if (gaar(t) && rest(t, na) <= 0) return <View style={st.rad}><Kn tekst="Stopp" ikon="bell.slash.fill" sterk trykk={() => H.stopp(t)} /><Kn tekst="+1" trykk={() => H.juster(t, 1)} /></View>;
  return (
    <View style={[st.rad, { gap: 6 }, for_ && { gap: 8, flexWrap: 'wrap' }]}>
      {gaar(t) ? <Kn tekst={smal ? undefined : 'Pause'} navn="Pause" ikon="pause.fill" sterk trykk={() => H.pause(t)} /> : <Kn tekst={smal ? undefined : 'Start'} navn="Start" ikon="play.fill" sterk trykk={() => H.start(t)} />}
      {/* Én rad: «−1» viker for «Nullstill» når timeren er i bruk */}
      {brukt(t) && !hoy ? null : <Kn tekst="−1" trykk={() => H.juster(t, -1)} />}
      <Kn tekst="+1" trykk={() => H.juster(t, 1)} />{smal && !brukt(t) ? null : <Kn tekst="+5" trykk={() => H.juster(t, 5)} />}
      {brukt(t) && hoy ? <Kn tekst="Nullstill" trykk={() => H.stopp(t)} /> : brukt(t) ? <Kn ikon="arrow.counterclockwise" navn="Nullstill" trykk={() => H.stopp(t)} /> : null}
    </View>
  );
}

function Ringen({ andel, d, farge, children }: { andel: number; d: number; farge: string; children: ReactNode }) {
  const b = useBlekk(), w = Math.max(8, d * 0.075), r = d / 2 - w / 2, o = 2 * Math.PI * r;
  return <View style={{ width: d, height: d, alignItems: 'center', justifyContent: 'center' }}><Svg width={d} height={d} style={{ position: 'absolute' }}><Circle cx={d / 2} cy={d / 2} r={r} stroke={b.felt} strokeWidth={w} fill="none" /><Circle cx={d / 2} cy={d / 2} r={r} stroke={farge} strokeWidth={w} strokeLinecap="round" fill="none" strokeDasharray={`${o * andel} ${o}`} transform={`rotate(-90 ${d / 2} ${d / 2})`} /></Svg>{children}</View>;
}

function Kort({ t, na, farge, b, h, H, sand }: { t: T; na: number; farge: string; b: number; h: number; H: Handtak; sand: boolean }) {
  const f = useBlekk(), r = rest(t, na), tekst = gaar(t) && r <= 0 ? 'Ferdig!' : klokka(r), andel = Math.max(0, Math.min(1, r / Math.max(t.lengde, r))), d = Math.min(b - 40, h - 146), bred = b > 600;
  const figur = sand ? <Timeglass andel={andel} b={d * 0.6} h={d} sand={farge} /> : <Ringen andel={andel} d={d} farge={farge}><Tx str={passe(tekst, d * 0.74, 96)} v="800" tall>{tekst}</Tx></Ringen>;
  return (
    <View style={{ width: b, height: h, borderRadius: 24, borderCurve: 'continuous', backgroundColor: f.felt, padding: 14, gap: 12, alignItems: 'center', justifyContent: 'space-evenly' }}>
      <Tx str={passe(t.navn, b - 30, h > 340 ? 34 : 26)} v="700">{t.navn}</Tx>
      {sand ? <View style={{ flexDirection: bred ? 'row' : 'column', alignItems: 'center', gap: bred ? 40 : 6 }}>{bred ? figur : <Timeglass andel={andel} b={(d - 60) * 0.6} h={d - 60} sand={farge} />}<Tx str={bred ? 120 : 46} v="800" tall>{tekst}</Tx></View> : figur}
      <Knapper t={t} na={na} H={H} />
    </View>
  );
}

export const timer: FlisType = {
  type: 'timer', navn: 'Kjøkkentimer', ikon: 'timer', farge: FARGE, under: 'Flere timere samtidig, med navn', kategori: 'Mat og lister', b: 1, h: 1, populær: 92,
  kilder: [], Flis: Timer,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tall', mulige: [{ v: 'tall', navn: 'Stort tall' }, { v: 'ring', navn: 'Ring som tømmes' }, { v: 'sand', navn: 'Timeglass' }] },
    { id: 'hurtig', navn: 'Hurtigvalg', slag: 'tekst', hint: HURTIG, standard: HURTIG },
    { id: 'lyd', navn: 'Lyd', slag: 'ett', standard: 'ring', mulige: [{ v: 'ring', navn: 'Ring' }, { v: 'pling', navn: 'Pling' }, { v: 'ferdig', navn: 'Fanfare' }, { v: 'stille', navn: 'Stille' }] },
    FYLL, ...FELLES_VALG,
  ],
};
