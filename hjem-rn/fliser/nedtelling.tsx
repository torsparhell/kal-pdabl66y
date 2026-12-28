import { type ReactNode, useEffect, useRef, useState } from 'react';
import { Animated, Easing, Pressable, View } from 'react-native';
import Svg, { Circle, Path, Rect } from 'react-native-svg';
import { Konfetti } from '../konfetti';
import type { FlisProps, FlisType } from './typer';
import { Bakbilde, dagerMellom, dagnokkel, fraDag, FELLES_VALG, Felt, Ikon, Kn, MND, paa, passe, Ramme, Skjold, type Stil, storBokstav, tekstValg, tone, Tx, UKEDAG, useBlekk, useNa, useRolig } from './kjente2/verktoy';

const FARGE = '#5E3AA8';
const flertall = (n: number, en: string, flere: string) => (n === 1 ? en : flere);

/** Første påskedag, etter den vanlige kirkeregelen */
function paske(aar: number) {
  const a = aar % 19, b = Math.floor(aar / 100), c = aar % 100, d = Math.floor(b / 4), e = b % 4, g = Math.floor((8 * b + 13) / 25), h = (19 * a + b - d - g + 15) % 30, i = Math.floor(c / 4), k = c % 4, l = (32 + 2 * e + 2 * i - h - k) % 7, m = Math.floor((a + 11 * h + 22 * l) / 451);
  const n = h + l - 7 * m + 114;
  return `${aar}-${String(Math.floor(n / 31)).padStart(2, '0')}-${String((n % 31) + 1).padStart(2, '0')}`;
}
/** Uten egen dato teller flisa ned til neste merkedag, så den er i bruk fra første stund */
export function merkedag(na: number) {
  const idag = dagnokkel(na), aar = Number(idag.slice(0, 4));
  return [aar, aar + 1].flatMap((a) => [
    { navn: 'Første påskedag', dato: paske(a), ikon: 'sun.max.fill' }, { navn: '17. mai', dato: `${a}-05-17`, ikon: 'flag.fill' }, { navn: 'Sankthans', dato: `${a}-06-23`, ikon: 'flame.fill' },
    { navn: 'Halloween', dato: `${a}-10-31`, ikon: 'moon.stars.fill' }, { navn: 'Julaften', dato: `${a}-12-24`, ikon: 'gift.fill' }, { navn: 'Nyttårsaften', dato: `${a}-12-31`, ikon: 'party.popper.fill' },
  ]).filter((x) => x.dato > idag).sort((x, y) => x.dato.localeCompare(y.dato))[0];
}

/** Tallet, ordet under og hvor mye av ventetiden som er igjen (1 = alt, 0 = framme) */
function tell(p: FlisProps, na: number) {
  const dato = tekstValg(p.valg.dato);
  if (!/^\d{4}-\d\d-\d\d$/.test(dato)) return null;
  const d = dagerMellom(dagnokkel(na), dato);
  const timer = Math.ceil((fraDag(dato).setHours(0, 0, 0, 0) - na) / 3600000);
  const fra = tekstValg(p.valg.fra), hele = fra && dagerMellom(fra, dato) > 0 ? dagerMellom(fra, dato) : [7, 30, 100, 365].find((x) => x >= Math.abs(d)) ?? Math.abs(d);
  const iTimer = d === 1 && paa(p.valg.timer);
  const tall = d === 0 ? 'I dag!' : String(iTimer ? timer : Math.abs(d));
  const ord = d === 0 ? '' : iTimer ? `${flertall(timer, 'time', 'timer')} igjen` : `${flertall(Math.abs(d), 'dag', 'dager')} ${d > 0 ? 'igjen' : 'siden'}`;
  return { d, dato, tall, ord, andel: d <= 0 ? 0 : Math.min(1, d / hele) };
}
type Tell = NonNullable<ReturnType<typeof tell>>;

function Nedtelling(p: FlisProps) {
  const na = useNa(60000), egen = tekstValg(p.valg.dato), merke = merkedag(na);
  const t = tell(egen ? p : { ...p, valg: { ...p.valg, dato: merke.dato, fra: '' } }, na)!;
  const [fest, settFest] = useState(false), [endrer, settEndrer] = useState(false);
  const look = tekstValg(p.valg.utseende, 'tall'), bilde = tekstValg(p.valg.bilde), navn = tekstValg(p.valg.navn, egen ? 'Nedtelling' : merke.navn);
  const f = tekstValg(p.valg.farge, FARGE), symbol = tekstValg(p.valg.ikon, egen ? 'party.popper.fill' : merke.ikon);
  const stil: Stil = { slag: 'farge', farger: [f, tone(f, 1.12, 14)] };
  const uten: FlisProps = { ...p, visTittel: false };
  const B = p.stor ? p.bredde * 0.5 : p.bredde - 32, H = (p.stor ? p.hoyde - 60 : p.hoyde) - 32;
  const tittel = <View style={{ flexDirection: 'row', alignItems: 'center', gap: 8, justifyContent: 'center' }}><Ikon navn={symbol} str={20} /><Tx str={passe(navn, B - 34, p.h > 1 ? 26 : 20)} v="600" midt stil={{ flexShrink: 1 }}>{navn}</Tx></View>;
  const o = { t, b: B, h: H, tittel, navn, symbol };
  const figur = look === 'kalenderblad' ? <Blad {...o} /> : look === 'ring' ? <Ring {...o} /> : look === 'flipp' ? <Flipp {...o} /> : look === 'sand' ? <Sand {...o} /> : look === 'tog' ? <Tog {...o} /> : <Tall {...o} />;
  return (
    <Ramme p={uten} stil={stil} bak={bilde ? <Bakbilde adresse={bilde} mork={0.5} /> : undefined} under={fest ? <Konfetti tekst={tekstValg(p.valg.hilsen, 'Gratulerer!')} lukk={() => settFest(false)} /> : undefined}>
      {p.stor ? (
        <View style={{ flex: 1, flexDirection: 'row', gap: 20 }}>
          <View style={{ width: B, justifyContent: 'center' }}>{figur}</View>
          {endrer || !egen ? <Velg p={p} dato={egen || t.dato} na={na} ferdig={() => settEndrer(false)} har={!!egen} /> : (
            <View style={{ flex: 1, justifyContent: 'center', gap: 14 }}><Mer t={t} na={na} /><View style={{ flexDirection: 'row', gap: 8 }}><Kn tekst="Endre" ikon="pencil" trykk={() => settEndrer(true)} /><Kn tekst="Prøv feiringen" ikon="party.popper.fill" trykk={() => settFest(true)} /></View></View>
          )}
        </View>
      ) : figur}
    </Ramme>
  );
}

type Figur = { t: Tell; b: number; h: number; tittel: ReactNode; navn: string; symbol: string };
const hel = (t: Tell) => (t.d === 0 ? t.tall : `${t.tall} ${t.ord}`);

/** Bred og lav flis: tallet til venstre, ordene ved siden av */
function Bred({ t, b, tall, bredde, navn, symbol }: { t: Tell; b: number; tall: ReactNode; bredde: number; navn: string; symbol: string }) {
  const plass = b - bredde - 26;
  return <View style={{ flex: 1, flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 26 }}>{tall}<View style={{ flexShrink: 1 }}><View style={{ flexDirection: 'row', gap: 10, alignItems: 'center' }}><Ikon navn={symbol} str={26} /><Tx str={passe(navn, plass - 36, 40, 20)} v="700" stil={{ flexShrink: 1 }}>{navn}</Tx></View>{t.ord ? <Tx str={28} svak>{t.ord}</Tx> : null}</View></View>;
}

function Tall({ t, b, h, tittel, navn, symbol }: Figur) {
  if (b > h * 3) { const s = passe(t.tall, b * 0.42, 132, 40); return <Bred {...{ t, b, navn, symbol }} bredde={s * t.tall.length * 0.6} tall={<Tx str={s} v="800" tall stil={{ lineHeight: s * 1.05 }}>{t.tall}</Tx>} />; }
  const stor = Math.min(h * 0.5, passe(t.tall, b * (t.d === 0 ? 0.95 : 0.8), 200, 40));
  return <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}>{tittel}<Tx str={stor} v="800" tall midt stil={{ lineHeight: stor * 1.12 }}>{t.tall}</Tx>{t.ord ? <Tx str={h > 220 ? 26 : 20} midt>{t.ord}</Tx> : null}</View>;
}

/** Bladet fra en veggkalender */
function Blad({ t, navn, b, h, symbol }: Figur) {
  const d = fraDag(t.dato), side = b > h * 1.5, bh = side ? h : h * 0.6, bb = Math.min(b, bh * 0.92), plass = side ? b - bb - 20 : b;
  return (
    <View style={{ flex: 1, flexDirection: side ? 'row' : 'column', gap: side ? 20 : 12, alignItems: 'center', justifyContent: 'center' }}>
      <View style={{ width: bb, height: bh, borderRadius: 16, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: '#fff' }}>
        <View style={{ backgroundColor: '#E8743B', height: bh * 0.25, alignItems: 'center', justifyContent: 'center' }}><Tx str={passe(MND[d.getMonth()].toUpperCase(), bb * 0.8, bh * 0.14, 9)} v="800" farge="#fff">{MND[d.getMonth()].toUpperCase()}</Tx></View>
        <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center' }}><Tx str={bh * 0.44} v="800" farge="#1C1C1E" tall stil={{ lineHeight: bh * 0.48 }}>{d.getDate()}</Tx><Tx str={Math.max(12, bh * 0.095)} v="600" farge="#6C6C70">{UKEDAG[d.getDay()]}</Tx></View>
      </View>
      <View style={{ alignItems: side ? 'flex-start' : 'center', flexShrink: 1 }}><View style={{ flexDirection: 'row', gap: 8, alignItems: 'center' }}><Ikon navn={symbol} str={18} /><Tx str={passe(navn, plass - 30, 24)} v="600">{navn}</Tx></View><Tx str={passe(hel(t), plass, side ? 44 : 30, 17)} v="800">{hel(t)}</Tx></View>
    </View>
  );
}

function Ring({ t, b, h, tittel }: Figur) {
  const f = useBlekk(), side = b > h * 1.4, d = Math.min(side ? h : h - 44, b), r = d / 2 - 9, o = 2 * Math.PI * r, inne = d > 150;
  const stor = passe(t.tall, d * 0.66, d * 0.42, 18);
  const ring = (
    <View style={{ width: d, height: d, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={d} height={d} style={{ position: 'absolute' }}><Circle cx={d / 2} cy={d / 2} r={r} stroke={f.strek} strokeWidth={14} fill="none" /><Circle cx={d / 2} cy={d / 2} r={r} stroke="#FFD66B" strokeWidth={14} strokeLinecap="round" fill="none" strokeDasharray={`${o * (1 - t.andel)} ${o}`} transform={`rotate(-90 ${d / 2} ${d / 2})`} /></Svg>
      <Tx str={stor} v="800" tall stil={{ lineHeight: stor * 1.1 }}>{t.tall}</Tx>{t.ord && inne ? <Tx str={Math.max(14, d * 0.07)}>{t.ord}</Tx> : null}
    </View>
  );
  return <View style={{ flex: 1, flexDirection: side ? 'row' : 'column', gap: side ? 18 : 10, alignItems: 'center', justifyContent: 'center' }}>{side ? ring : tittel}{side ? <View style={{ flexShrink: 1, alignItems: 'flex-start', gap: 2 }}>{tittel}{t.ord && !inne ? <Tx str={20}>{t.ord}</Tx> : null}</View> : ring}</View>;
}

/** Flipptall som på en gammel stasjonstavle */
function Flipp({ t, b, h, tittel, navn, symbol }: Figur) {
  const tegn = t.d === 0 ? ['I', 'D', 'A', 'G'] : [...t.tall];
  if (b > h * 3) { const bb = h * 0.74; return <Bred {...{ t, b, navn, symbol }} bredde={tegn.length * (bb + 6)} tall={<View style={{ flexDirection: 'row', gap: 6 }}>{tegn.map((x, i) => <Vend key={i} x={x} b={bb} h={h} />)}</View>} />; }
  const bb = Math.min((b - (tegn.length - 1) * 6) / tegn.length, (h - 74) * 0.74, 150), bh = bb * 1.32;
  return <View style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 8 }}>{tittel}<View style={{ flexDirection: 'row', gap: 6 }}>{tegn.map((x, i) => <Vend key={i} x={x} b={bb} h={bh} />)}</View>{t.ord ? <Tx str={h > 220 ? 24 : 18} v="600">{t.ord}</Tx> : null}</View>;
}
function Vend({ x, b, h }: { x: string; b: number; h: number }) {
  const rolig = useRolig(), v = useRef(new Animated.Value(1)).current, forst = useRef(true);
  useEffect(() => {
    if (forst.current) { forst.current = false; return; }
    if (rolig) return;
    v.setValue(0);
    Animated.timing(v, { toValue: 1, duration: 420, easing: Easing.out(Easing.cubic), useNativeDriver: true }).start();
  }, [x]);
  return (
    <Animated.View style={{ width: b, height: h, borderRadius: b * 0.14, backgroundColor: '#16161A', alignItems: 'center', justifyContent: 'center', transform: [{ perspective: 600 }, { rotateX: v.interpolate({ inputRange: [0, 1], outputRange: ['88deg', '0deg'] }) }] }}>
      <Tx str={h * 0.72} v="800" tall farge="#F8F3E3" stil={{ lineHeight: h * 0.86 }}>{x}</Tx>
      <View style={{ position: 'absolute', left: 0, right: 0, top: h / 2 - 1, height: 2.5, backgroundColor: 'rgba(0,0,0,.75)' }} />
    </Animated.View>
  );
}

function Sand({ t, b, h, tittel }: Figur) {
  const side = b > h * 1.2, gh = side ? h : h * 0.56, gb = gh * 0.62;
  return <View style={{ flex: 1, flexDirection: side ? 'row' : 'column', gap: side ? 22 : 10, alignItems: 'center', justifyContent: 'center' }}><Timeglass andel={t.andel} b={gb} h={gh} /><View style={{ alignItems: side ? 'flex-start' : 'center', flexShrink: 1 }}>{tittel}<Tx str={passe(hel(t), side ? b - gb - 24 : b, 40, 18)} v="800">{hel(t)}</Tx></View></View>;
}
/** Timeglass i 62 × 100. `andel` er sanden som er igjen øverst. */
export function Timeglass({ andel, b, h, sand = '#FFD66B' }: { andel: number; b: number; h: number; sand?: string }) {
  const f = useBlekk(), a = Math.min(1, Math.max(0, andel));
  // Høyden på sanda i en trekant går som roten av mengden
  const oppe = 36 * Math.sqrt(a), halvO = 23 * Math.sqrt(a), nede = 36 * Math.sqrt(1 - a), yb = 90 - nede;
  return (
    <Svg width={b} height={h} viewBox="0 0 62 100">
      <Path d="M8 8H54C54 32 35 40 35 50C35 60 54 68 54 92H8C8 68 27 60 27 50C27 40 8 32 8 8Z" fill={f.felt} stroke={f.strek} strokeWidth={2} />
      {a > 0.01 ? <Path d={`M${31 - halvO} ${48 - oppe}H${31 + halvO}Q${31 + halvO * 0.8} ${48 - oppe * 0.45} 33 49H29Q${31 - halvO * 0.8} ${48 - oppe * 0.45} ${31 - halvO} ${48 - oppe}Z`} fill={sand} /> : null}
      {a > 0.01 && a < 1 ? <Rect x={30.2} y={48} width={1.6} height={42} fill={sand} /> : null}
      {a < 0.99 ? <Path d={`M10 91C11 ${yb + 18} 22 ${yb + 4} 31 ${yb}C40 ${yb + 4} 51 ${yb + 18} 52 91Z`} fill={sand} /> : null}
      <Rect x={3} y={3} width={56} height={6} rx={3} fill={f.blekk} /><Rect x={3} y={91} width={56} height={6} rx={3} fill={f.blekk} />
    </Svg>
  );
}

/** Toget kjører mot stasjonen etter hvert som dagene går */
function Tog({ t, b, h, tittel, navn }: Figur) {
  const f = useBlekk(), lav = h < 200, sh = lav ? 56 : Math.min(120, h * 0.36), B = (b * 56) / sh, x = 4 + (1 - t.andel) * (B - 112);
  return (
    <View style={{ flex: 1, justifyContent: 'center', gap: lav ? 6 : 12 }}>
      {lav ? <Tx str={passe(`${navn}: ${hel(t)}`, b, 34, 17)} v="800">{`${navn}: ${hel(t)}`}</Tx> : <><View style={{ flexDirection: 'row' }}>{tittel}</View><Tx str={passe(hel(t), b, 64, 22)} v="800">{hel(t)}</Tx></>}
      <Svg width={b} height={sh} viewBox={`0 0 ${B} 56`}>
        {Array.from({ length: Math.floor(B / 9) }, (_, i) => <Rect key={i} x={i * 9} y={50} width={5} height={4} fill={f.strek} />)}
        <Rect x={0} y={47.5} width={B} height={1.8} fill={f.blekk} opacity={0.8} />
        <Rect x={B - 36} y={20} width={30} height={26} fill={f.blekk} opacity={0.92} /><Path d={`M${B - 42} 21L${B - 21} 7L${B} 21Z`} fill="#FFD66B" /><Rect x={B - 26} y={31} width={9} height={15} fill="#4B2E83" /><Circle cx={B - 21} cy={16.5} r={2.4} fill="#4B2E83" />
        <Path d={`M${x} 26H${x + 44}Q${x + 60} 27 ${x + 66} 42Q${x + 66} 46 ${x + 62} 46H${x}Z`} fill="#fff" /><Path d={`M${x + 47} 30H${x + 53}Q${x + 57} 33 ${x + 59} 37H${x + 47}Z`} fill="#222" />
        {[4, 15, 26, 36].map((v) => <Rect key={v} x={x + v} y={30} width={8} height={7} rx={1.5} fill="#222" />)}
        <Rect x={x} y={40.5} width={65} height={2.4} fill="#E6523D" />{[8, 20, 42, 54].map((v) => <Circle key={v} cx={x + v} cy={47} r={3} fill="#111" />)}
      </Svg>
    </View>
  );
}

/** Navn og dato velges rett på flisa. Hvert trykk lagres med en gang. */
function Velg({ p, dato, na, ferdig, har }: { p: FlisProps; dato: string; na: number; ferdig: () => void; har: boolean }) {
  const b = useBlekk(), valgt = fraDag(dato), idag = dagnokkel(na);
  const [m, settM] = useState({ a: valgt.getFullYear(), m: valgt.getMonth() });
  const bla = (n: number) => settM((x) => { const d = new Date(x.a, x.m + n, 1); return { a: d.getFullYear(), m: d.getMonth() }; });
  const forste = (new Date(m.a, m.m, 1).getDay() + 6) % 7, antall = new Date(m.a, m.m + 1, 0).getDate();
  return (
    <Skjold stil={{ flex: 1, justifyContent: 'center', gap: 12 }}>
      <Tx str={26} v="700">Hva gleder du deg til?</Tx>
      <Felt defaultValue={tekstValg(p.valg.navn)} placeholder="Navn, for eksempel Ferie" accessibilityLabel="Navn" onChangeText={(v) => p.settValg({ navn: v })} />
      <View style={{ backgroundColor: b.felt, borderRadius: 20, borderCurve: 'continuous', padding: 12 }}>
        <View style={{ flexDirection: 'row', alignItems: 'center' }}><Kn ikon="chevron.left" navn="Forrige måned" trykk={() => bla(-1)} /><Tx str={20} v="700" midt stil={{ flex: 1 }}>{`${storBokstav(MND[m.m])} ${m.a}`}</Tx><Kn ikon="chevron.right" navn="Neste måned" trykk={() => bla(1)} /></View>
        <View style={{ flexDirection: 'row', flexWrap: 'wrap', paddingTop: 6 }}>
          {['ma', 'ti', 'on', 'to', 'fr', 'lø', 'sø'].map((x) => <View key={x} style={{ width: '14.28%' }}><Tx str={14} v="600" svak midt>{x}</Tx></View>)}
          {Array.from({ length: forste }, (_, i) => <View key={'t' + i} style={{ width: '14.28%', height: 44 }} />)}
          {Array.from({ length: antall }, (_, i) => {
            const d = `${m.a}-${String(m.m + 1).padStart(2, '0')}-${String(i + 1).padStart(2, '0')}`, paa_ = har && d === dato;
            return <Pressable key={d} onPress={() => p.settValg({ dato: d })} accessibilityRole="button" accessibilityLabel={`${i + 1}. ${MND[m.m]}`} accessibilityState={{ selected: paa_ }} style={{ width: '14.28%', height: 44, alignItems: 'center', justifyContent: 'center' }}><View style={{ width: 38, height: 38, borderRadius: 19, alignItems: 'center', justifyContent: 'center', backgroundColor: paa_ ? '#fff' : d === idag ? b.strek : 'transparent' }}><Tx str={18} v="600" farge={paa_ ? '#000' : undefined}>{i + 1}</Tx></View></Pressable>;
          })}
        </View>
      </View>
      {har ? <View style={{ flexDirection: 'row' }}><Kn tekst="Ferdig" ikon="checkmark" sterk trykk={ferdig} /></View> : <Tx str={16} svak>Til da teller flisa ned til neste merkedag.</Tx>}
    </Skjold>
  );
}

/** Maksimert: det samme sagt på andre måter, så det blir lett å planlegge */
function Mer({ t, na }: { t: Tell; na: number }) {
  const f = useBlekk(), n = Math.abs(t.d), d = fraDag(t.dato), uker = Math.floor(n / 7), rest = n % 7;
  let helger = 0; for (let i = 1; i <= Math.min(n, 1500); i++) { if (new Date(na + (t.d > 0 ? i : -i) * 86400000).getDay() === 6) helger++; }
  const rad = (ikon: string, over: string, under: string) => <View style={{ flexDirection: 'row', gap: 16, alignItems: 'center', backgroundColor: f.felt, borderRadius: 20, borderCurve: 'continuous', padding: 16 }}><Ikon navn={ikon} str={30} /><View style={{ flex: 1 }}><Tx str={26} v="700">{over}</Tx><Tx str={17} svak>{under}</Tx></View></View>;
  return (
    <>
      {rad('calendar', `${storBokstav(UKEDAG[d.getDay()])} ${d.getDate()}. ${MND[d.getMonth()]} ${d.getFullYear()}`, 'Datoen')}
      {n > 6 ? rad('clock.fill', `${uker} ${flertall(uker, 'uke', 'uker')}${rest ? ` og ${rest} ${flertall(rest, 'dag', 'dager')}` : ''}`, t.d > 0 ? 'Igjen' : 'Siden') : null}
      {n > 6 ? rad('sun.max.fill', `${helger} ${flertall(helger, 'helg', 'helger')}`, t.d > 0 ? 'Før det skjer' : 'Har gått siden') : null}
    </>
  );
}

export const nedtelling: FlisType = {
  type: 'nedtelling', navn: 'Nedtelling', ikon: 'party.popper.fill', farge: FARGE, under: 'Dager til noe gøy, eller dager siden', kategori: 'Moro', b: 2, h: 2, populær: 82,
  kilder: [], Flis: Nedtelling,
  valg: [
    { id: 'utseende', navn: 'Utseende', slag: 'ett', standard: 'tall', mulige: [{ v: 'tall', navn: 'Stort tall' }, { v: 'kalenderblad', navn: 'Kalenderblad' }, { v: 'ring', navn: 'Ring' }, { v: 'flipp', navn: 'Flipptall' }, { v: 'sand', navn: 'Timeglass' }, { v: 'tog', navn: 'Tog mot stasjonen' }] },
    { id: 'dato', navn: 'Dato', slag: 'dato' }, { id: 'hilsen', navn: 'På dagen', slag: 'tekst', hint: 'Gratulerer!' },
    { id: 'bilde', navn: 'Bilde bak', slag: 'bilde' }, { id: 'fra', navn: 'Tell fra (ring, sand og tog)', slag: 'dato' }, { id: 'timer', navn: 'Timer det siste døgnet', slag: 'bryter', standard: false },
    ...FELLES_VALG,
  ],
};
