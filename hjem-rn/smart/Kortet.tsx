import { feir, GlidUt, Hake, useMyktVed, useSenere, UT_TID } from '../kryss';
import { utsett } from '../fliser/utsatt';
import { createContext, type ReactNode, useContext, useEffect, useState } from 'react';
import { Pressable, type StyleProp, View, type ViewStyle } from 'react-native';
import Svg, { Circle, Path } from 'react-native-svg';
import { Knp, lys, Ramme, Tx, useToner } from '../egne/deler';
import { Ikon } from '../felles';
import type { FlisProps } from '../fliser/typer';
import { fliser, fliserUten } from '../meny/vegg';
import { RNFlis } from '../meny/RNFlis';
import { Dagsmaal } from './Dagsmaal';
import { giver, type Kort, type Kortinnhold, type Lenke } from './kort';

// Tegner ett kort som en helt vanlig flis: ramme, tittel og innhold. Ingen merker, prikker eller knapper for selve smartheten.

/** Bytter ut alle som står framme */
export function Bytt({ ids }: { ids: string[] }) {
  return (
    <Pressable onPress={() => utsett(ids)} accessibilityRole="button" accessibilityLabel="Vis noe annet" hitSlop={10} style={({ pressed }) => [{ width: 34, height: 30, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}>
      <Ikon navn="arrow.triangle.2.circlepath" str={22} />
    </Pressable>
  );
}
type Oppg = NonNullable<Kortinnhold['oppgaver']>;
/** Høyden på én oppgave: en lang tittel går over to linjer, bonusen får en egen */
export const radhoyde = (o: Oppg[number], b: number) => Math.max(46, Math.max(1, Math.ceil((o.tekst.length * 19 * 0.56) / Math.max(80, b - 46 - (o.bonus ? 40 : 0)))) * 23 + (o.bonus?.tekst ? 19 : 0) + 8);
/** Så mange som får plass, minst to */
export function antallRader(l: Oppg, b: number, h: number) {
  let n = 0;
  for (let sum = 0; n < l.length && (n < 2 || sum + radhoyde(l[n], b) <= h); n++) sum += radhoyde(l[n], b);
  return n;
}
/** Et lite øyeblikk med haken før oppgaven er borte. Kom den ikke bort (gikk ikke, eller han angret), er sirkelen tilbake. */
export function useHuket() {
  const [paa, sett] = useState(false);
  useEffect(() => { if (!paa) return; const u = setTimeout(() => sett(false), 4000); return () => clearTimeout(u); }, [paa]);
  return [paa, sett] as const;
}
function Husrad({ o, b, trykk }: { o: Oppg[number]; b: number; trykk: (h: NonNullable<Kortinnhold['handling']>) => void }) {
  const [paa, sett] = useHuket(), senere = useSenere();
  return (
    <GlidUt ut={paa}>
      <View style={{ minHeight: radhoyde(o, b), flexDirection: 'row', alignItems: 'center', gap: 8 }}>
        <Pressable onPress={(e) => { if (paa) return; feir(e); sett(true); senere.ta(o.id, () => trykk({ tekst: 'Gjort', ikon: 'checkmark', navn: 'gjoremal.kryss', data: { id: o.id } }), UT_TID, 2500); }} accessibilityRole="button" accessibilityLabel={`Kryss av ${o.tekst}`} hitSlop={4} style={({ pressed }) => [{ width: 40, height: 44, marginLeft: -5, alignItems: 'center', justifyContent: 'center' }, pressed && { opacity: 0.5 }]}><Hake paa={paa}><Ikon navn={paa ? 'checkmark.circle.fill' : 'circle'} str={28} farge={paa ? '#34C759' : lys('#1F7A4D')} /></Hake></Pressable>
        <Aapner lenke={o.lenke} navn={o.tekst} stil={{ flex: 1 }}>
          <Tx maxFontSizeMultiplier={1} style={{ fontSize: 19, lineHeight: 23, fontWeight: '700' }}>{o.tekst}</Tx>
          {o.bonus?.tekst ? <Tx maxFontSizeMultiplier={1} svak style={{ fontSize: 14, lineHeight: 19 }}>{o.bonus.tekst}</Tx> : null}
        </Aapner>
        {o.bonus ? <Tx maxFontSizeMultiplier={1} style={{ fontSize: 18, fontWeight: '800', color: '#FFD257' }}>{`+${o.bonus.poeng}`}</Tx> : null}
      </View>
    </GlidUt>
  );
}
export function Husrader({ v, b, h, trykk, medBytt }: { v: Kortinnhold; b: number; h: number; trykk: (h: NonNullable<Kortinnhold['handling']>) => void; medBytt?: boolean }) {
  const vis = v.oppgaver!.slice(0, antallRader(v.oppgaver!, b, h - (medBytt ? 30 : 0)));
  useMyktVed(vis.map((o) => o.id).join());
  return (
    <View>
      {vis.map((o) => <Husrad key={o.id} o={o} b={b} trykk={trykk} />)}
      {medBytt && v.flere ? <View style={{ alignItems: 'flex-end' }}><Bytt ids={vis.map((o) => o.id)} /></View> : null}
    </View>
  );
}

/** Flisa slik den står på veggen, i det oppsettet som vises eller i det andre */
export const paaVeggen = (type: string, id?: string) => [...fliser(), ...fliserUten(true), ...fliserUten(false)].find((x) => x.type === type && (!id || x.id === id));

/** Et trykk på en linje åpner akkurat det (Tor 29.12.2026). Resten av flisa gjør den stor, som før. */
export const LenkeCtx = createContext<((l: Lenke) => void) | null>(null);
export function Aapner({ lenke, navn, stil, children }: { lenke?: Lenke; navn: string; stil?: StyleProp<ViewStyle>; children: ReactNode }) {
  const aapne = useContext(LenkeCtx);
  if (!lenke || !aapne) return <View style={stil}>{children}</View>;
  return <Pressable onPress={() => aapne(lenke)} accessibilityRole="button" accessibilityLabel={`Åpne ${navn}`} style={({ pressed }) => [stil, pressed && { opacity: 0.5 }]}>{children}</Pressable>;
}

const BOKSTAV = 0.56;
export function Kortflis({ k, p, naa, trykk, livlig = true }: { k: Kort; p: FlisProps; naa: number; /** Han brukte knappen på kortet */ trykk: (h: NonNullable<Kortinnhold['handling']>) => void; livlig?: boolean }) {
  if (k.heleFlisa) {
    // Flisa slik den er på veggen, med hans valg. Står den ikke der, med standarden.
    const f = paaVeggen(k.flis, k.flisId) ?? { id: k.flis, type: k.flis, x: 0, y: 0, b: p.b, h: p.h };
    return <RNFlis f={{ ...f, b: p.b, h: p.h }} b={p.bredde} h={p.hoyde} stor={p.stor} maksimer={p.maksimer} />;
  }
  if (k.vis?.maal) return <Dagsmaal k={k} b={p.bredde} h={p.hoyde} hjorne={0} />;
  const g = giver(k.flis);
  return (
    <Ramme farge={g?.farge ?? '#3A3A3C'} livlig={livlig} ikon={k.vis?.ikon ?? g?.ikon} tittel={p.visTittel ? k.tittel : undefined}>
      {k.tegn ? <Forstorret k={k} p={p} naa={naa} /> : k.vis ? <Innhold v={k.vis} b={p.bredde - 32} h={p.hoyde - 32 - (p.visTittel ? 36 : 0)} trykk={trykk} /> : null}
    </Ramme>
  );
}

/** Kort som tegner seg selv, er laget for vanlige fliser. I de største får de samme form, bare større, så flata ikke blir tom. */
export function Forstorret({ k, p, naa }: { k: Kort; p: FlisProps; naa: number }) {
  const z = p.bredde > 460 && p.hoyde > 300 ? Math.max(1, Math.min(2.2, p.bredde / 530, p.hoyde / 230)) : 1, [m, settM] = useState<{ b: number; h: number } | null>(null);
  if (z === 1) return <>{k.tegn!(p, naa)}</>;
  return (
    <View style={{ flex: 1 }} onLayout={(e) => settM({ b: e.nativeEvent.layout.width, h: e.nativeEvent.layout.height })}>
      {m ? <View style={{ position: 'absolute', width: m.b / z, height: m.h / z, left: (m.b - m.b / z) / 2, top: (m.h - m.h / z) / 2, transform: [{ scale: z }] }}>{k.tegn!({ ...p, bredde: p.bredde / z, hoyde: p.hoyde / z, b: 2, h: 2, stor: false }, naa)}</View> : null}
    </View>
  );
}

/** Så stor skrift at hele teksten får plass, uten å dele ord */
function passe(tekst: string, b: number, h: number, maks: number): number {
  const lengst = Math.max(...tekst.split(/\s+/).map((o) => o.length));
  for (const fs of [220, 190, 170, 150, 134, 118, 104, 96, 80, 66, 56, 46, 38, 32, 27, 23, 20]) if (fs <= maks && lengst * fs * 0.6 <= b && Math.ceil((tekst.length * fs * BOKSTAV) / b) * fs * 1.12 <= h) return fs;
  return 18;
}

export function Innhold({ v, b, h, trykk }: { v: Kortinnhold; b: number; h: number; trykk: (h: NonNullable<Kortinnhold['handling']>) => void }) {
  if (v.oppgaver) return <Husrader v={v} b={b} h={h} trykk={trykk} medBytt />;
  // Ved siden av hverandre når flata er lav og bred, ellers det store øverst og resten under
  const lav = h < 190, bred = b > 460 && h < 230, z = b > 800 ? 1.5 : h > 400 ? 1.3 : 1, harSide = !!(v.punkter?.length || (v.serie?.length ?? 0) > 1);
  const hb = bred && harSide ? b * 0.44 : b, sb = bred ? b - hb - 24 : b;
  // I den laveste flisa er det hovedsaken som teller
  const knapp = v.handling && (!lav || bred) ? v.handling : undefined, kh = knapp ? 44 * Math.min(z, 1.3) + 10 : 0;
  const under = v.under ? Math.ceil((v.under.length * 18 * z * BOKSTAV) / hb) * 24 * z : 0, enhet = v.enhet ? 27 * z : 0;
  const plass = bred || lav || !harSide ? 0 : 12 + Math.max(((v.serie?.length ?? 0) > 1 ? 110 : 0) + Math.min(v.punkter?.length ?? 0, h > 400 ? 5 : 2) * 32 * z, h * 0.25);
  const hovedH = h - under - enhet - plass - (lav && bred && harSide ? 0 : kh);
  const fs = passe(v.stort, hb, Math.max(24, hovedH), lav ? 66 : 220), sideKnapp = lav && bred && harSide;
  const hoved = (
    <View style={{ width: hb, justifyContent: 'center', ...(bred || !harSide || lav ? { flex: bred ? undefined : 1, height: bred ? h : undefined } : {}) }}>
      <Aapner lenke={v.lenke} navn={v.stort}>
      <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.12, fontWeight: '800', fontVariant: ['tabular-nums'] }}>{v.stort}</Tx>
      {v.enhet ? <Tx style={{ fontSize: 20 * z, lineHeight: 27 * z, fontWeight: '700' }}>{v.enhet}</Tx> : null}
      {v.under ? <Tx svak style={{ fontSize: 18 * z, lineHeight: 24 * z, fontWeight: '500' }}>{v.under}</Tx> : null}
      </Aapner>
      {knapp && !sideKnapp && bred ? <Knapperad v={knapp} trykk={trykk} z={z} /> : null}
    </View>
  );
  if (!harSide || (lav && !bred)) return <View style={{ flex: 1 }}>{hoved}{knapp && !bred ? <Knapperad v={knapp} trykk={trykk} z={z} /> : null}</View>;
  const sh = bred ? h : h - fs * 1.12 * Math.ceil((v.stort.length * fs * BOKSTAV) / hb) - under - enhet - kh - 12;
  const side = <Side v={v} b={sb} h={sh} z={z} />;
  return bred ? <View style={{ flex: 1, flexDirection: 'row', gap: 24 }}>{hoved}<View style={{ width: sb, justifyContent: 'center' }}>{side}</View></View>
    : <View style={{ flex: 1, gap: 12 }}>{hoved}<View style={{ flex: 1 }}>{side}</View>{knapp ? <Knapperad v={knapp} trykk={trykk} z={z} /> : null}</View>;
}
function Knapperad({ v, trykk, z }: { v: NonNullable<Kortinnhold['handling']>; trykk: (h: NonNullable<Kortinnhold['handling']>) => void; z: number }) {
  return <View style={{ flexDirection: 'row', marginTop: 10 }}><Knp tekst={v.tekst} ikon={v.ikon} sterk str={17 * Math.min(z, 1.3)} stil={{ minHeight: 44 * Math.min(z, 1.3) }} trykk={() => trykk(v)} /></View>;
}
function Side({ v, b, h, z }: { v: Kortinnhold; b: number; h: number; z: number }) {
  const t = useToner(), rh = 32 * z, serie = v.serie && v.serie.length > 1 ? v.serie : null;
  // Grafen får det meste når den er alene, ellers to femdeler
  const gh = serie ? Math.min(v.punkter?.length ? h * 0.42 : h, 260) : 0, visGraf = gh >= 44;
  const alle = v.punkter ?? [], n = Math.max(0, Math.floor((h - (visGraf ? gh + 10 : 0)) / rh)), rader = alle.slice(0, n), luft = Math.min(30, rader.length ? (h - (visGraf ? gh + 10 : 0) - rader.length * rh) / rader.length : 0);
  return (
    <View style={{ height: h, justifyContent: 'center', gap: 10 }}>
      {visGraf ? <Kurve v={serie!} b={b} h={gh} farge={t.sterk} bunn={t.bunn} /> : null}
      {rader.length ? <View>{rader.map((r, i) => (
        <Aapner key={i} lenke={r.lenke} navn={r.tekst} stil={{ minHeight: rh + luft, flexDirection: 'row', alignItems: 'center', gap: 12 }}>
          <Tx numberOfLines={1} adjustsFontSizeToFit minimumFontScale={0.7} /* krymper, kuttes ikke */ style={{ flex: 1, fontSize: 18 * z, fontWeight: '600' }}>{r.tekst}</Tx>
          {r.hoyre ? <Tx svak style={{ fontSize: 17 * z, fontWeight: '600', fontVariant: ['tabular-nums'] }}>{r.hoyre}</Tx> : null}
        </Aapner>))}</View> : null}
    </View>
  );
}
function Kurve({ v, b, h, farge, bunn }: { v: number[]; b: number; h: number; farge: string; bunn: string }) {
  const min = Math.min(...v), maks = Math.max(...v), s = maks - min || 1, p = v.map((y, i) => [6 + (i / (v.length - 1)) * (b - 12), 8 + (1 - (y - min) / s) * (h - 20)]), d = p.map(([x, y], i) => `${i ? 'L' : 'M'}${x.toFixed(1)} ${y.toFixed(1)}`).join(''), sist = p[p.length - 1];
  return <Svg width={b} height={h} accessibilityLabel="Kurve"><Path d={`${d}L${b - 6} ${h}L6 ${h}Z`} fill={bunn} /><Path d={d} stroke={farge} strokeWidth={3.5} fill="none" strokeLinejoin="round" strokeLinecap="round" /><Circle cx={sist[0]} cy={sist[1]} r={5.5} fill={farge} /></Svg>;
}
