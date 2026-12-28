import { type ReactNode, useEffect, useRef } from 'react';
import { Animated, Easing, View } from 'react-native';
import Svg, { Circle, Line } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { type Vakt, useKilde } from './data';
import { Boks, Fast, FLATE, Ikon, klokka, lengde, Rad, Stor, SVAK, tall, Tx } from './nye-felles';
import type { FlisProps } from './typer';

// Sporing til alle flisene (Tor 28.12.2026: «flekaibel nok til at jeg kan spore andre ting også i andre fliser»).
// Alt som har en posisjon, ligger i kilden «posisjoner». `slag` er fri tekst: et ukjent slag får egen farge og et kartmerke.
//   usePosisjoner()   alle tingene og hjemmet. Hver flis avgjør selv om stedet kan vises (useAapent).
//   SistSett          «Sett nå», «For 22 min siden»
//   Strekning         linje med prikk: hvor langt den er kommet
//   Rundt             tingene plassert rundt hjemmet etter avstand og retning (uten kart)
//   Sporrad, Merke    én ting i en liste, og symbolet dens

export type Posisjon = { id: string; navn: string; slag: string; lat?: number; lon?: number; sted?: string; tid: number; fart?: number; hjemme?: boolean; ventetHjem?: number; /** Når den navigerer: hvor, og når den er framme etter dens egen rute */ maal?: string; ankomst?: number; ikon?: string; farge?: string; batteri?: number };
export type Hjemsted = { lat: number; lon: number };

const MIN = 60000;
/** Eldre enn dette vises aldri som «nå» */
export const FERSK = 15 * MIN;
export const fersk = (x: Posisjon, na: number) => na - x.tid <= FERSK;
export const sistSett = (tid: number, na: number) => (na - tid < 2 * MIN ? 'Sett nå' : `For ${lengde(na - tid)} siden`);

const SLAG: Record<string, [navn: string, ikon: string, farge: string]> = {
  tog: ['Toget', 'tram.fill', '#FFD166'], telefon: ['Telefonen', 'iphone', '#8EE3C8'], bil: ['Bilen', 'car.fill', '#9CC9FF'], airtag: ['AirTag', 'airtag.fill', '#F3F3F5'],
  sykkel: ['Sykkelen', 'bicycle', '#C5F277'], klokke: ['Klokka', 'applewatch', '#FFB3D1'], katt: ['Katten', 'pawprint.fill', '#FFC48A'], pakke: ['Pakken', 'shippingbox.fill', '#E7C39A'], person: ['Person', 'person.fill', '#D4C1FF'],
};
const ANDRE = ['#FFC48A', '#C5F277', '#9CC9FF', '#FFB3D1', '#D4C1FF', '#8EE3C8'];
export function slagInfo(x: { slag: string; ikon?: string; farge?: string }) {
  const k = SLAG[x.slag.toLowerCase()];
  let h = 0;
  for (const c of x.slag) h = (h * 31 + c.charCodeAt(0)) >>> 0;
  return { navn: k?.[0] ?? (Stor(x.slag) || 'Ting'), ikon: x.ikon ?? k?.[1] ?? 'mappin.circle.fill', farge: x.farge ?? k?.[2] ?? ANDRE[h % ANDRE.length] };
}

/** Meter mellom to punkter, og retningen i grader */
export function avstand(a: { lat?: number; lon?: number } | undefined, b: { lat?: number; lon?: number } | undefined): { m: number; retning: number } | null {
  if (a?.lat == null || a.lon == null || b?.lat == null || b.lon == null) return null;
  const r = Math.PI / 180, d1 = (b.lat - a.lat) * r, d2 = (b.lon - a.lon) * r, c = Math.cos(a.lat * r), e = Math.cos(b.lat * r);
  const h = Math.sin(d1 / 2) ** 2 + c * e * Math.sin(d2 / 2) ** 2;
  return { m: 12742000 * Math.asin(Math.min(1, Math.sqrt(h))), retning: (Math.atan2(Math.sin(d2) * e, c * Math.sin(b.lat * r) - Math.sin(a.lat * r) * e * Math.cos(d2)) / r + 360) % 360 };
}
export const avstandTekst = (m: number) => (m < 1000 ? `${Math.max(10, Math.round(m / 10) * 10)} m` : m < 10000 ? `${(m / 1000).toFixed(1).replace('.', ',')} km` : `${Math.round(m / 1000)} km`);

export function usePosisjoner() {
  const k = useKilde('posisjoner'), hjem = useKilde('hjemsted').data as Hjemsted | undefined;
  return { status: k.status, feil: k.feil, alle: (k.data ?? []) as Posisjon[], hjem };
}

/** Reisetid og rekkevidde til jobb. Valget på flisa gjelder; står det på 0, regnes det ut fra hvor bilen, hjemmet og jobben er. */
export function useReise(p: FlisProps, bil?: { lat?: number; lon?: number }): { min: number; km: number; regnet: boolean } {
  const hjem = useKilde('hjemsted').data as Hjemsted | undefined, jobb = useKilde('jobbsted').data as (Hjemsted & { minutter?: number }) | undefined;
  // Veien er lengre enn luftlinja
  const vei = (a: { lat?: number; lon?: number } | undefined) => { const x = avstand(a, jobb); return x ? (x.m / 1000) * 1.3 : null; };
  const fra = vei(hjem), naa = vei(bil) ?? fra;
  return {
    min: tall(p, 'reise', 0) || jobb?.minutter || (fra != null ? Math.max(10, Math.round((10 + (fra / 70) * 60) / 5) * 5) : 60),
    // Dit bilen skal, hjem igjen, og en fjerdedel ekstra til kulde
    km: tall(p, 'km', 0) || (fra != null && naa != null ? Math.ceil(((naa + fra) * 1.25) / 5) * 5 : 80),
    regnet: !tall(p, 'km', 0) && fra != null,
  };
}

// ---------- Toget etter dagsverket ----------
type Punkt = { tid: number; sted: string };
export type Togplass = { vakt: Vakt; punkter: Punkt[]; fra?: Punkt; til?: Punkt; andel: number };
/** Hvor han skal være etter dagsverket: mellom hvilke to steder, og hvor langt. Et anslag, ikke en måling. */
export function togplass(vakter: Vakt[] | undefined, na: number): Togplass | null {
  const vakt = vakter?.find((v) => v.start <= na && v.slutt > na);
  if (!vakt) return null;
  const punkter = (vakt.oppgaver ?? []).flatMap((o) => (o.tid != null && o.sted ? [{ tid: o.tid, sted: o.sted }] : [])).sort((a, b) => a.tid - b.tid).filter((o, i, l) => !i || l[i - 1].sted !== o.sted);
  const til = punkter.find((x) => x.tid > na), fra = [...punkter].reverse().find((x) => x.tid <= na);
  return { vakt, punkter, fra, til, andel: fra && til ? (na - fra.tid) / (til.tid - fra.tid) : fra ? 1 : 0 };
}

/** Automatisk: på vakt gjelder toget, kjører bilen gjelder bilen, ellers telefonen */
export function velgKilde(alle: Posisjon[], paaVakt: boolean, na: number): Posisjon | undefined {
  const med = (slag: string) => alle.filter((x) => x.slag === slag).sort((a, b) => b.tid - a.tid)[0];
  const bil = med('bil');
  if (paaVakt && med('tog')) return med('tog');
  if (bil && (bil.fart ?? 0) > 3 && fersk(bil, na)) return bil;
  return med('telefon') ?? bil;
}

// ---------- Delene ----------
export function Merke({ x, str = 44 }: { x: { slag: string; ikon?: string; farge?: string }; str?: number }) {
  const i = slagInfo(x);
  return <Boks str={str} farge={i.farge} rund><Ikon navn={i.ikon} str={str * 0.54} farge="#1C1C1E" /></Boks>;
}

export function SistSett({ tid, na, str = 15 }: { tid: number; na: number; str?: number }) {
  return <Rad stil={{ gap: 5 }}><View style={{ width: 8, height: 8, borderRadius: 4, backgroundColor: na - tid <= FERSK ? '#8CF0A8' : 'rgba(255,255,255,.5)' }} /><Tx str={str} svak style={{ flexShrink: 1 }}>{sistSett(tid, na)}</Tx></Rad>;
}

/** Hvor den er, med ett ord eller en avstand */
export function stedTekst(x: Posisjon, hjem?: Hjemsted) {
  if (x.hjemme) return 'Hjemme';
  if (x.maal && x.ankomst) return `På vei til ${x.maal}, framme ${klokka(x.ankomst)}`;
  if (x.sted) return x.sted;
  const a = avstand(hjem, x);
  return a ? `${avstandTekst(a.m)} hjemmefra` : 'Ukjent sted';
}
/** Det som kan vises når sted er skjult */
export const hjemTekst = (x: Posisjon) => (x.hjemme ? 'Hjemme' : x.ventetHjem ? `Hjemme ca. ${klokka(x.ventetHjem)}` : 'Ute');

export function Sporrad({ x, na, aapent, hjem, stor }: { x: Posisjon; na: number; aapent: boolean; hjem?: Hjemsted; stor?: boolean }) {
  const a = x.hjemme || !aapent ? null : avstand(hjem, x);
  return (
    <Rad stil={{ minHeight: 48, gap: 12 }}>
      <Merke x={x} str={stor ? 50 : 40} />
      <View style={{ flex: 1 }}>
        <Tx str={stor ? 21 : 18} vekt="700">{x.navn}</Tx>
        <Tx str={stor ? 18 : 16}>{aapent ? stedTekst(x, hjem) : hjemTekst(x)}</Tx>
        {stor && aapent ? <SistSett tid={x.tid} na={na} /> : null}
      </View>
      <View style={{ alignItems: 'flex-end' }}>
        {a && x.sted ? <Tx str={stor ? 18 : 15} vekt="700">{avstandTekst(a.m)}</Tx> : null}
        {stor && aapent && x.ventetHjem && !x.hjemme ? <Tx str={15} svak>{hjemTekst(x)}</Tx> : null}
        {!stor && aapent ? <Tx str={14} svak>{na - x.tid < 2 * MIN ? 'nå' : `${lengde(na - x.tid)} siden`}</Tx> : null}
      </View>
    </Rad>
  );
}

/** En prikk som puster sakte så lenge posisjonen er fersk */
function Prikk({ farge, ikon, str, puster }: { farge: string; ikon: string; str: number; puster: boolean }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (rolig || !puster) return;
    const a = Animated.loop(Animated.timing(v, { toValue: 1, duration: 2400, easing: Easing.out(Easing.quad), useNativeDriver: true }));
    a.start();
    return () => { a.stop(); v.setValue(0); };
  }, [rolig, puster]);
  return (
    <View style={{ width: str, height: str }}>
      <Animated.View style={{ position: 'absolute', width: str, height: str, borderRadius: str / 2, backgroundColor: farge, opacity: v.interpolate({ inputRange: [0, 1], outputRange: [0.45, 0] }), transform: [{ scale: v.interpolate({ inputRange: [0, 1], outputRange: [1, 1.8] }) }] }} />
      <View style={{ width: str, height: str, borderRadius: str / 2, backgroundColor: farge, alignItems: 'center', justifyContent: 'center' }}><Ikon navn={ikon} str={str * 0.56} farge="#1C1C1E" /></View>
    </View>
  );
}

/** Linja fra A til B med en prikk som flytter seg. `andel` er 0–1. */
export function Strekning({ fra, til, fraTid, tilTid, andel, slag = 'tog', puster = true, str = 34 }: { fra: string; til: string; fraTid?: number; tilTid?: number; andel: number; slag?: string; puster?: boolean; str?: number }) {
  const i = slagInfo({ slag }), a = Math.max(0, Math.min(1, andel));
  return (
    <View style={{ gap: 4 }} accessibilityLabel={`Fra ${fra} til ${til}, ${Math.round(a * 100)} prosent`}>
      <View style={{ height: str, justifyContent: 'center', marginHorizontal: str / 2 }}>
        <View style={{ height: 8, borderRadius: 4, backgroundColor: 'rgba(255,255,255,.28)' }}><View style={{ width: `${a * 100}%`, height: 8, borderRadius: 4, backgroundColor: i.farge }} /></View>
        <View style={{ position: 'absolute', left: `${a * 100}%`, marginLeft: -str / 2 }}><Prikk farge={i.farge} ikon={i.ikon} str={str} puster={puster} /></View>
      </View>
      <Rad stil={{ justifyContent: 'space-between', alignItems: 'flex-start', gap: 16 }}>
        <Tx str={16} vekt="600" style={{ flexShrink: 1 }}>{fraTid ? `${klokka(fraTid)} ${fra}` : fra}</Tx>
        <Tx str={16} vekt="600" style={{ flexShrink: 1, textAlign: 'right' }}>{tilTid ? `${klokka(tilTid)} ${til}` : til}</Tx>
      </Rad>
    </View>
  );
}

const RINGER = [1000, 5000, 20000, 100000, 1000000];
/** Tingene rundt hjemmet: nord er opp, og ringene er avstand. Brukes til det finnes et kartbibliotek. */
export function Rundt({ ting, hjem, str, na }: { ting: Posisjon[]; hjem?: Hjemsted; str: number; na: number }) {
  const med = ting.flatMap((x) => { const a = x.hjemme ? { m: 0, retning: 0 } : avstand(hjem, x); return a ? [{ x, a }] : []; });
  const lengst = Math.max(...med.map((y) => y.a.m), 1), funnet = RINGER.findIndex((r) => r >= lengst);
  const siste = Math.max(1, funnet < 0 ? RINGER.length - 1 : funnet);
  const ringer = RINGER.slice(Math.max(0, siste - 2), siste + 1), trinn = (str / 2 - 24) / ringer.length;
  /** Hver ring er like bred, så både nabolaget og en annen by får plass */
  const radius = (m: number) => { const n = ringer.findIndex((r) => m <= r), i = n < 0 ? ringer.length - 1 : n, u = i ? ringer[i - 1] : 0; return trinn * (i + Math.min(1, (m - u) / (ringer[i] - u))); };
  // Ting på samme sted legges litt ved siden av hverandre
  const satt: { x: number; y: number }[] = [];
  const plass = (r: number, retning: number, nr: number) => {
    const q = Math.max(r, 44), fra = r ? (retning - 90) * (Math.PI / 180) : nr + 0.6;
    let o = { x: 0, y: 0 };
    for (let n = 0; n < 12; n++) { const v = fra + n * 0.5; o = { x: str / 2 + Math.cos(v) * q, y: str / 2 + Math.sin(v) * q }; if (!satt.some((s) => Math.hypot(s.x - o.x, s.y - o.y) < 42)) break; }
    satt.push(o);
    return o;
  };
  return (
    <Fast><View style={{ width: str, height: str }} accessibilityLabel="Tingene rundt hjemmet">
      <Svg width={str} height={str} style={{ position: 'absolute' }}>
        <Circle cx={str / 2} cy={str / 2} r={str / 2 - 2} fill="rgba(0,0,0,.16)" />
        {ringer.map((r, i) => <Circle key={r} cx={str / 2} cy={str / 2} r={trinn * (i + 1)} fill="none" stroke="rgba(255,255,255,.28)" strokeWidth={1.5} strokeDasharray="4 6" />)}
        <Line x1={str / 2} y1={4} x2={str / 2} y2={16} stroke={SVAK} strokeWidth={2} />
      </Svg>
      <View style={{ position: 'absolute', left: str / 2 + 6, top: 2 }}><Tx str={13} vekt="700" svak>N</Tx></View>
      {ringer.map((r, i) => <View key={r} style={{ position: 'absolute', width: 70, left: str / 2 + trinn * (i + 1) * 0.72 - 35, top: str / 2 + trinn * (i + 1) * 0.72 - 8 }}><Tx str={13} vekt="700" svak midt>{`${r / 1000} km`}</Tx></View>)}
      <View style={{ position: 'absolute', left: str / 2 - 20, top: str / 2 - 20, width: 40, height: 40, borderRadius: 20, backgroundColor: FLATE, alignItems: 'center', justifyContent: 'center' }}><Ikon navn="house.fill" str={22} /></View>
      {med.map(({ x, a }, n) => { const o = plass(radius(a.m), a.retning, n), i = slagInfo(x); return <View key={x.id} style={{ position: 'absolute', left: o.x - 19, top: o.y - 19 }}><Prikk farge={i.farge} ikon={i.ikon} str={38} puster={fersk(x, na) && !!x.fart} /></View>; })}
    </View></Fast>
  );
}

/** Kort for hver ting: brukes av «Hvor er tingene», bilen og andre fliser */
export function Sporliste({ ting, na, aapent, hjem }: { ting: Posisjon[]; na: number; aapent: boolean; hjem?: Hjemsted }): ReactNode {
  return ting.map((x) => <View key={x.id} style={{ backgroundColor: FLATE, borderRadius: 18, padding: 12 }}><Sporrad x={x} na={na} aapent={aapent} hjem={hjem} stor /></View>);
}
