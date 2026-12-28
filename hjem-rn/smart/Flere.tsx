import { View } from 'react-native';
import { Knp, Ramme, TITTEL, Tx, useToner } from '../egne/deler';
import { Ikon } from '../felles';
import type { FlisProps } from '../fliser/typer';
import { finnType } from '../meny/katalog';
import { Kortramme } from '../meny/RNFlis';
import { type Bit, LUFT, type Maal } from './blanding';
import { giver, type Kort, type Kortinnhold } from './kort';
import { Kortflis } from './Kortet';

// Flere kort under hverandre i samme Smartflis (Tor 28.12.2026, skisse C). Hvert kort er en helt vanlig flis i sin egen farge.

const BOKSTAV = 0.58, KANT = 32, RADH = 32, KNAPP = 54, LAVH = 92, BRED = 460;
const linjer = (t: string, fs: number, b: number) => Math.max(1, Math.ceil((t.length * fs * BOKSTAV) / b));
/** Så stor at den får plass på to linjer (korte: én), uten å dele ord */
function storskrift(t: string, b: number, maks = 54): number {
  const ord = Math.max(...t.split(/\s+/).map((o) => o.length));
  for (const fs of [96, 80, 66, 54, 46, 40, 34, 30, 26, 23]) if (fs <= maks && ord * fs * 0.6 <= b && linjer(t, fs, b) <= (t.length > 9 ? 2 : 1)) return fs;
  return 20;
}
function deler(v: Kortinnhold, b: number) {
  const fs = storskrift(v.stort, b), storH = linjer(v.stort, fs, b) * fs * 1.14;
  return { fs, hoved: storH + (v.enhet ? 24 : 0) + (v.under ? linjer(v.under, 17, b) * 23 : 0), rader: v.punkter?.length ?? 0 };
}

export function maalFor(k: Kort, forst: boolean, p: FlisProps): Maal {
  const topp = p.visTittel ? TITTEL : 0;
  if (k.heleFlisa) {
    const rute = (p.hoyde + LUFT) / Math.max(1, p.h), h = Math.min(finnType(k.flis)?.h ?? 1, forst ? 4 : 2);
    return { min: rute - LUFT, ideell: h * rute - LUFT, maks: k.flis === 'bilder' ? Infinity : (h + 0.5) * rute - LUFT };
  }
  if (!k.vis) return { min: 170, ideell: 230, maks: 350 };
  if (k.lav && !forst) return { min: LAVH, ideell: LAVH, maks: LAVH + 24 };
  if (p.bredde > BRED) return { min: 150, ideell: 200, maks: 290 };
  const d = deler(k.vis, p.bredde - KANT), min = KANT + topp + d.hoved, ideell = min + (d.rader ? 8 + d.rader * RADH : 0) + (k.vis.handling ? KNAPP : 0);
  return { min, ideell, maks: ideell + 70 };
}

type Handling = NonNullable<Kortinnhold['handling']>;
export function Flere({ biter, p, naa, livlig, trykk, rort }: { biter: Bit<Kort>[]; p: FlisProps; naa: number; livlig: boolean; trykk: (k: Kort, h: Handling) => void; /** Han tok på dette kortet: blir flisa stor, er det dette som vises */ rort: (k: Kort) => void }) {
  const rute = (p.hoyde + LUFT) / Math.max(1, p.h);
  return (
    <View style={{ flex: 1, gap: LUFT }} pointerEvents="box-none">
      {biter.map(({ kort: k, hoyde }, i) => (
        <View key={k.id} style={{ height: hoyde }} onTouchStart={() => rort(k)}>
          <Kortramme farge={giver(k.flis)?.farge ?? finnType(k.flis)?.farge}>
            {!k.vis || k.heleFlisa || (p.bredde > BRED && !(k.lav && i)) ? <Kortflis k={k} p={{ ...p, hoyde, h: Math.max(1, Math.round((hoyde + LUFT) / rute)) }} naa={naa} livlig={livlig} trykk={(h) => trykk(k, h)} />
              : k.lav && i ? <Lavt k={k} v={k.vis} b={p.bredde - KANT} livlig={livlig} />
              : <Smalt k={k} v={k.vis} b={p.bredde - KANT} h={hoyde - KANT - (p.visTittel ? TITTEL : 0)} tittel={p.visTittel} livlig={livlig} trykk={(h) => trykk(k, h)} />}
          </Kortramme>
        </View>
      ))}
    </View>
  );
}

function Smalt({ k, v, b, h, tittel, livlig, trykk }: { k: Kort; v: Kortinnhold; b: number; h: number; tittel: boolean; livlig: boolean; trykk: (h: Handling) => void }) {
  const d = deler(v, b);
  let igjen = h - d.hoved;
  const knapp = v.handling && igjen >= KNAPP ? v.handling : undefined;
  if (knapp) igjen -= KNAPP;
  const n = Math.min(d.rader, Math.max(0, Math.floor((igjen - 8) / RADH)));
  igjen -= n ? 8 + n * RADH : 0;
  // Er det plass igjen, blir hovedsaken større før det blir luft
  const fs = linjer(v.stort, d.fs, b) === 1 ? Math.max(d.fs, storskrift(v.stort, b, d.fs + igjen * 0.7)) : d.fs, luft = Math.max(0, igjen - (fs - d.fs) * 1.14);
  return (
    <Ramme farge={giver(k.flis)?.farge ?? '#3A3A3C'} livlig={livlig} ikon={v.ikon} tittel={tittel ? k.tittel : undefined}>
      <View style={{ flex: 1, justifyContent: 'center', gap: Math.min(14, luft / 3) }}>
        <View>
          <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.14, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{v.stort}</Tx>
          {v.enhet ? <Tx style={{ fontSize: 18, lineHeight: 24, fontWeight: '700' }}>{v.enhet}</Tx> : null}
          {v.under ? <Tx svak style={{ fontSize: 17, lineHeight: 23, fontWeight: '500' }}>{v.under}</Tx> : null}
        </View>
        {n ? <View style={{ paddingTop: 8 }}>{v.punkter!.slice(0, n).map((r, i) => (
          <View key={i} style={{ height: RADH, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
            <Tx numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.7} /* krymper, kuttes ikke */ style={{ flex: 1, fontSize: 17, fontWeight: '600' }}>{r.tekst}</Tx>
            {r.hoyre ? <Tx svak style={{ fontSize: 17, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{r.hoyre}</Tx> : null}
          </View>))}</View> : null}
        {knapp ? <View style={{ paddingTop: 10, alignItems: 'flex-start' }}><Knp tekst={knapp.tekst} ikon={knapp.ikon} trykk={() => trykk(knapp)} /></View> : null}
      </View>
    </Ramme>
  );
}

/** Én lav rad: symbol, tallet, og det som kommer til høyre. Uten tittel, for tallet sier det selv. */
function Lavt({ k, v, b, livlig }: { k: Kort; v: Kortinnhold; b: number; livlig: boolean }) {
  return <Ramme farge={giver(k.flis)?.farge ?? '#3A3A3C'} livlig={livlig}><Lavinnhold k={k} v={v} b={b} /></Ramme>;
}
function Lavinnhold({ k, v, b }: { k: Kort; v: Kortinnhold; b: number }) {
  const t = useToner(), fs = storskrift(v.stort, Math.max(96, b * 0.42), 40), sb = v.stort.length * fs * BOKSTAV;
  // Klokkeslett over et kort tall: «15:00» og «2°»
  const korte = (v.punkter ?? []).flatMap((x) => { const n = x.hoyre?.split(',')[0]; return n && n.length <= 5 && x.tekst.length <= 5 ? [{ tekst: x.tekst, tall: n }] : []; }).slice(0, Math.max(0, Math.floor((b - 28 - 12 - sb - 12) / 58)));
  return (
    <View accessible accessibilityLabel={[k.tittel, v.stort, v.enhet, v.under].filter(Boolean).join(', ')} style={{ flex: 1, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
      <Ikon navn={v.ikon} str={26} farge={t.sterk} />
      <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.14, fontWeight: '800', fontVariant: ['tabular-nums'], maxWidth: b * 0.5 }}>{v.stort}</Tx>
      {korte.length ? <View style={{ flex: 1, flexDirection: 'row', justifyContent: 'space-around' }}>{korte.map((x) => <View key={x.tekst} style={{ alignItems: 'center' }}><Tx svak style={{ fontSize: 14, lineHeight: 18, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{x.tekst}</Tx><Tx style={{ fontSize: 19, lineHeight: 24, fontWeight: '700', fontVariant: ['tabular-nums'] }}>{x.tall}</Tx></View>)}</View>
        : <Tx numberOfLines={2} adjustsFontSizeToFit minimumFontScale={0.75} /* krymper, kuttes ikke */ style={{ flex: 1, fontSize: 17, lineHeight: 22, fontWeight: '600' }}>{[v.enhet, v.under].filter(Boolean).join('. ')}</Tx>}
    </View>
  );
}
