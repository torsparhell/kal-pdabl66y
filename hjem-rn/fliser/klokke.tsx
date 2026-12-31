import { useEffect, useRef } from 'react';
import { Animated, Easing, View } from 'react-native';
import Svg, { Circle, G, Line, Path } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { useNa } from '../nyeFliser';
import { Bakbilde, bryter, dagerMellom, ett, FELLESVALG, FYLL, farger, FLISFARGE, kl, langDato, merInnhold, midnatt, om, type Props, type Rad, Rader, Ramme, Sym, TIME, to, Tx, ukenr, useTema, v, VAKTFARGE, VAKTNAVN, varighet } from './deler-kjente1';
import { type Hendelse, useKilde, type Vakt } from './data';
import type { FlisType } from './typer';
import { festPaa } from '../smart/fest';
import { FestKlokke } from './festklokke';

const STEDER: Record<string, { navn: string; sone: string }> = {
  london: { navn: 'London', sone: 'Europe/London' }, newyork: { navn: 'New York', sone: 'America/New_York' }, kanari: { navn: 'Kanariøyene', sone: 'Atlantic/Canary' },
  athen: { navn: 'Athen', sone: 'Europe/Athens' }, bangkok: { navn: 'Bangkok', sone: 'Asia/Bangkok' }, tokyo: { navn: 'Tokyo', sone: 'Asia/Tokyo' }, sydney: { navn: 'Sydney', sone: 'Australia/Sydney' }, losangeles: { navn: 'Los Angeles', sone: 'America/Los_Angeles' },
};
function tidI(sone: string, na: number) {
  try { return new Intl.DateTimeFormat('nb-NO', { hour: '2-digit', minute: '2-digit', hour12: false, timeZone: sone }).format(na).replace('.', ':'); } catch { return null; }
}

const TIMER = ['tolv', 'ett', 'to', 'tre', 'fire', 'fem', 'seks', 'sju', 'åtte', 'ni', 'ti', 'elleve'];
/** «kvart over ti», «fem på halv elleve» */
export function iOrd(na: number) {
  const d = new Date(na), m = Math.round(d.getMinutes() / 5) * 5, t = TIMER[d.getHours() % 12], n = TIMER[(d.getHours() + 1) % 12];
  return ({ 0: ['', t], 5: ['fem over', t], 10: ['ti over', t], 15: ['kvart over', t], 20: ['ti på halv', n], 25: ['fem på halv', n], 30: ['halv', n], 35: ['fem over halv', n], 40: ['ti over halv', n], 45: ['kvart på', n], 50: ['ti på', n], 55: ['fem på', n], 60: ['', n] } as Record<number, string[]>)[m];
}

const punkt = (c: number, r: number, grad: number) => { const a = ((grad - 90) * Math.PI) / 180; return [c + r * Math.cos(a), c + r * Math.sin(a)]; };
const bue = (c: number, r: number, fra: number, til: number) => {
  const [x1, y1] = punkt(c, r, fra), [x2, y2] = punkt(c, r, til);
  return `M${x1} ${y1}A${r} ${r} 0 ${til - fra > 180 ? 1 : 0} 1 ${x2} ${y2}`;
};

function Viser({ na, str, sek, stasjon }: { na: number; str: number; sek: boolean; stasjon?: boolean }) {
  const t = useTema(), d = new Date(na), c = 50, blekk = stasjon ? '#111' : t.tekst;
  const m = d.getMinutes() + (sek ? d.getSeconds() / 60 : 0), h = (d.getHours() % 12) * 30 + m / 2;
  return (
    <Svg width={str} height={str} viewBox="0 0 100 100" accessibilityLabel={`Klokka er ${kl(na)}`}>
      <Circle cx={c} cy={c} r={48} fill={stasjon ? '#FAFAF7' : t.flate} stroke={stasjon ? '#2A2A2E' : t.strek} strokeWidth={stasjon ? 3 : 1.5} />
      {Array.from({ length: 60 }, (_, i) => i).filter((i) => stasjon || i % 5 === 0).map((i) => {
        const stort = i % 5 === 0, [x1, y1] = punkt(c, 44, i * 6), [x2, y2] = punkt(c, stort ? (stasjon ? 33 : 38) : 41, i * 6);
        return <Line key={i} x1={x1} y1={y1} x2={x2} y2={y2} stroke={blekk} strokeWidth={stort ? (stasjon ? 3.6 : i % 15 ? 1.6 : 3) : 1.2} strokeLinecap={stasjon ? 'butt' : 'round'} />;
      })}
      <G transform={`rotate(${h} 50 50)`}><Line x1={50} y1={stasjon ? 60 : 50} x2={50} y2={25} stroke={blekk} strokeWidth={stasjon ? 6 : 5} strokeLinecap={stasjon ? 'butt' : 'round'} /></G>
      <G transform={`rotate(${m * 6} 50 50)`}><Line x1={50} y1={stasjon ? 61 : 50} x2={50} y2={12} stroke={blekk} strokeWidth={stasjon ? 4.4 : 3.2} strokeLinecap={stasjon ? 'butt' : 'round'} /></G>
      {sek ? <G transform={`rotate(${d.getSeconds() * 6} 50 50)`}><Line x1={50} y1={62} x2={50} y2={stasjon ? 24 : 14} stroke="#FF8A1F" strokeWidth={1.4} />{stasjon ? <Circle cx={50} cy={21} r={4} fill="#FF8A1F" /> : null}</G> : null}
      <Circle cx={c} cy={c} r={stasjon ? 2.4 : 3} fill={sek ? '#FF8A1F' : blekk} />
    </Svg>
  );
}

/** Ett kort i vendetavla. Et nytt tall faller på plass. */
function Kort({ tekst, b, h }: { tekst: string; b: number; h: number }) {
  const rolig = useRolig(), a = useRef(new Animated.Value(1)).current, forste = useRef(true);
  useEffect(() => {
    if (forste.current || rolig) { forste.current = false; return; }
    a.setValue(0);
    const x = Animated.timing(a, { toValue: 1, duration: 320, easing: Easing.out(Easing.cubic), useNativeDriver: true });
    x.start();
    return () => { x.stop(); a.setValue(1); };
  }, [tekst]);
  return (
    <View style={{ width: b, height: h, borderRadius: h * 0.12, backgroundColor: '#17181D', overflow: 'hidden', alignItems: 'center', justifyContent: 'center' }}>
      <View style={{ position: 'absolute', left: 0, right: 0, top: 0, height: h / 2, backgroundColor: '#24262D' }} />
      <Animated.View style={{ transform: [{ perspective: 500 }, { rotateX: a.interpolate({ inputRange: [0, 1], outputRange: ['80deg', '0deg'] }) }] }}>
        <Tx s={h * 0.72} w="800" fast farge="#F4F4F2" style={{ fontVariant: ['tabular-nums'], lineHeight: h * 0.88 }}>{tekst}</Tx>
      </Animated.View>
      <View style={{ position: 'absolute', left: 0, right: 0, top: h / 2 - 1, height: 2, backgroundColor: 'rgba(0,0,0,.65)' }} />
    </View>
  );
}

function Vendetall({ na, b, h, sek }: { na: number; b: number; h: number; sek: boolean }) {
  const d = new Date(na), n = sek ? 3 : 2, luft = 10, kb = Math.min((b - luft * (n - 1)) / n, h * 1.12), kh = Math.min(h, kb * 0.95);
  return <View style={{ flexDirection: 'row', gap: luft }} accessibilityLabel={`Klokka er ${kl(na)}`}>{[d.getHours(), d.getMinutes(), ...(sek ? [d.getSeconds()] : [])].map((x, i) => <Kort key={i} tekst={to(x)} b={kb} h={kh} />)}</View>;
}

/** Døgnet rundt: vakt og avtaler som buer, midnatt nederst */
function Dogn({ na, str, vakter, hendelser }: { na: number; str: number; vakter: Vakt[]; hendelser: Hendelse[] }) {
  const t = useTema(), start = midnatt(na), slutt = midnatt(na, 1), grad = (ms: number) => ((Math.min(slutt, Math.max(start, ms)) - start) / (slutt - start)) * 360 + 180;
  const idag = <X extends { start: number; slutt: number }>(a: X[]) => a.filter((x) => x.slutt > start && x.start < slutt);
  const [nx, ny] = punkt(100, 84, grad(na));
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }} accessibilityLabel={`Klokka er ${kl(na)}`}>
      <Svg width={str} height={str} viewBox="0 0 200 200" style={{ position: 'absolute' }}>
        <Circle cx={100} cy={100} r={84} stroke={t.strek} strokeWidth={16} fill="none" />
        {idag(vakter).map((x) => <Path key={x.id} d={bue(100, 84, grad(x.start), Math.max(grad(x.start) + 2, grad(x.slutt) - 0.01))} stroke={VAKTFARGE[x.slag][1]} strokeWidth={16} fill="none" />)}
        {idag(hendelser).filter((x) => !x.heldag).map((x) => <Path key={x.id} d={bue(100, 68, grad(x.start), Math.max(grad(x.start) + 3, grad(x.slutt) - 0.01))} stroke={x.farge} strokeWidth={8} fill="none" />)}
        {[0, 6, 12, 18].map((h) => { const [x1, y1] = punkt(100, 93, h * 15 + 180), [x2, y2] = punkt(100, 98, h * 15 + 180); return <Line key={h} x1={x1} y1={y1} x2={x2} y2={y2} stroke={t.tekst} strokeWidth={2.5} strokeLinecap="round" />; })}
        <Circle cx={nx} cy={ny} r={10} fill={t.tekst} stroke={t.tekst === '#fff' ? '#20244F' : '#fff'} strokeWidth={3} />
      </Svg>
      <Tx s={str * 0.2} w="800" fast style={{ fontVariant: ['tabular-nums'] }}>{kl(na)}</Tx>
    </View>
  );
}

function Klokke(p: Props) {
  const sek = v(p, 'sekunder', false), na = useNa(sek ? 1000 : 60000);
  const stil = v(p, 'stil', 'digital'), W = p.bredde - 32, H = p.hoyde - 32;
  const kal = useKilde('kalender'), vk = useKilde('vakter');
  const vakter = vk.data ?? [];
  const vakt = vakter.filter((x) => x.slutt > na).sort((a, b) => a.start - b.start)[0];
  // «Som før»: bare klokka og dato, og det han selv har slått på
  const mer = merInnhold(p) || stil !== 'digital', paa = (id: string) => (mer ? v(p, id, true) : p.valg[id] === true), visVakt = v(p, 'vakt', false) || p.stor || (mer && p.h > 2);
  // Vises vakta på egen linje, står den ikke blant avtalene også
  const avtaler = (kal.data ?? []).filter((h) => !h.heldag && h.start > na && !(visVakt && vakt && /jobb/i.test(h.kalender))).sort((a, b) => a.start - b.start), neste = avtaler[0];
  const idagVakt = vakt && midnatt(vakt.start) <= na ? vakt : undefined;
  const bred = p.b > 1 || p.stor, hoy = p.h > 1 || p.stor;
  const dato = v(p, 'dato', true);

  // Linjene ved siden av eller under klokka
  const rader: Rad[] = [];
  const linje = (id: string, ikon: string, tekst: string, under?: string) => rader.push({ id, rad: (
    <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
      <Sym navn={ikon} str={p.stor ? 26 : 20} />
      <View style={{ flex: 1 }}><Tx s={p.stor ? 24 : 19} w="700">{tekst}</Tx>{under ? <Tx s={p.stor ? 18 : 15} svak>{under}</Tx> : null}</View>
    </View>
  ) });
  if (paa('neste') && neste) linje('neste', 'calendar', neste.tittel, `${om(neste.start, na)} · ${dagerMellom(na, neste.start) ? langDato(neste.start) + ' ' : ''}${kl(neste.start)}`);
  // Høye fliser har plass til dagen videre, så flata aldri står tom
  if (mer && paa('neste')) avtaler.slice(1, p.stor ? 4 : p.h > 2 ? 4 : p.b > 1 && p.h > 1 ? 3 : p.h > 1 ? 2 : 1).forEach((h, i) => linje(`neste${i}`, 'calendar', h.tittel, `${dagerMellom(na, h.start) ? langDato(h.start) + ' ' : ''}${kl(h.start)}`));
  if (visVakt && vakt) linje('vakt', 'tram.fill', vakt.start <= na ? `Vakta er ferdig om ${varighet(vakt.slutt - na)}` : `${varighet(vakt.start - na)} til vakt`, `${VAKTNAVN[vakt.slag]} ${kl(vakt.start)}–${kl(vakt.slutt)}`);
  if (paa('uke')) linje('uke', 'number', `Uke ${ukenr(na)}`, p.stor ? `Dag ${dagerMellom(new Date(new Date(na).getFullYear(), 0, 1).getTime(), na) + 1} i året` : undefined);
  const turStart = v(p, 'turnusstart', ''), turUker = v(p, 'turnusuker', 12);
  if (v(p, 'turnus', false) && !turStart) linje('turnus', 'arrow.triangle.2.circlepath', 'Når begynte turnusen?', 'Sett datoen bak blyanten');
  if (v(p, 'turnus', false) && turStart) {
    const [a, m, d] = turStart.split('-').map(Number), n = Math.floor(dagerMellom(new Date(a, m - 1, d).getTime(), na) / 7);
    linje('turnus', 'arrow.triangle.2.circlepath', `Turnusuke ${((n % turUker) + turUker) % turUker + 1} av ${turUker}`);
  }
  if (v(p, 'rekke', false) && idagVakt) {
    const har = (n: number) => vakter.some((x) => midnatt(x.start) === midnatt(na, n));
    let for_ = 0, etter = 0;
    while (har(-for_ - 1)) for_++;
    while (har(etter + 1)) etter++;
    linje('rekke', 'square.stack.3d.up.fill', `Dag ${for_ + 1} av ${for_ + etter + 1} på jobb`);
  }
  const steder = p.stor ? [...new Set([v(p, 'sted', 'ingen'), v(p, 'sted2', 'ingen')])] : [v(p, 'sted', 'ingen')];
  for (const s of steder) if (STEDER[s]) { const t = tidI(STEDER[s].sone, na); if (t) linje('sted' + s, 'globe.europe.africa.fill', `${t} i ${STEDER[s].navn}`); }

  const medLinjer = rader.length > 0 && (bred || hoy);
  const fb = p.stor ? W * 0.6 : bred && medLinjer ? (p.b === 3 ? W * 0.5 : W * 0.52) : W, fh = !bred && medLinjer ? H * (p.h > 2 ? 0.32 : 0.5) : H;
  const lavt = !hoy;
  const datoH = dato ? (p.stor ? 44 : 32) : 0;
  const rund = Math.min(fb, fh - datoH);
  const skrift = Math.min(p.stor ? 210 : p.b === 1 ? 98 : 150, fb / (sek ? 4.7 : 3.1), (fh - datoH) / 1.12);
  const ord = iOrd(na), ordStr = Math.min(p.stor ? 170 : 92, fb / 4.1, (fh - datoH - 6) / 1.78);
  // Smal, lav flis: skiva til venstre og datoen ved siden av, så skiva kan være stor
  const ved = !bred && !hoy && (stil === 'viser' || stil === 'stasjon' || stil === 'dogn');
  const flate = stil === 'viser' || stil === 'stasjon' ? <Viser na={na} str={ved ? H : rund} sek={sek} stasjon={stil === 'stasjon'} />
    : stil === 'dogn' ? <Dogn na={na} str={ved ? H : rund} vakter={vakter} hendelser={kal.data ?? []} />
    : stil === 'vende' ? <Vendetall na={na} b={fb} h={Math.min(fh - datoH - 6, p.stor ? 330 : 190)} sek={sek} />
    : stil === 'ord' ? (
      <View accessibilityLabel={`Klokka er ${ord.join(' ')}`}>
        <Tx s={ordStr * 0.44} w="600" fast svak>{ord[0] || 'Klokka er'}</Tx>
        <Tx s={ordStr} w="800" fast>{ord[1]}</Tx>
      </View>
    ) : <Tx s={skrift} w="800" fast numberOfLines={1} adjustsFontSizeToFit style={{ fontVariant: ['tabular-nums'], lineHeight: skrift * 1.1 }}>{kl(na) + (sek ? ':' + to(new Date(na).getSeconds()) : '')}</Tx>;
  const idato = dato ? <Tx s={p.stor ? 32 : 23} svak w="500">{langDato(na)}</Tx> : null;
  const midt = stil === 'viser' || stil === 'stasjon' || stil === 'dogn';
  const bilde = v(p, 'bilde', '');
  // Ringen rundt kanten som tømmes mot neste avtale (siste tolv timer)
  const visRing = v(p, 'ring', false) && !!neste && neste.start - na < 12 * TIME;
  return (
    <Ramme p={p} farger={v(p, 'vaktfarge', false) && idagVakt ? VAKTFARGE[idagVakt.slag] : FLISFARGE.klokke} standard={bilde ? 'livlig' : 'tradisjonell'}
      bak={<>{bilde ? <Bakbilde adresse={bilde} /> : null}{visRing ? <Kantring b={p.bredde} h={p.hoyde} andel={(neste!.start - na) / (12 * TIME)} /> : null}</>}>
      <View style={{ flex: 1, flexDirection: bred ? 'row' : 'column', gap: bred ? 24 : 12 }}>
        <View style={[{ gap: 4 }, bred ? { width: medLinjer ? fb : W, justifyContent: medLinjer || lavt ? 'center' : 'flex-start' } : { height: medLinjer ? fh : H, justifyContent: hoy && !medLinjer && mer ? 'center' : 'flex-start' }, midt && !ved && { alignItems: 'center' }, ved && { flexDirection: 'row', alignItems: 'center', gap: 16 }]}>
          {flate}
          {ved ? (
            <View style={{ flex: 1, gap: 2 }}>
              {stil === 'dogn' && neste ? <><Tx s={18} w="700">{neste.tittel}</Tx><Tx s={16} svak>{om(neste.start, na)}</Tx></>
                : <><Tx s={34} w="800" fast style={{ fontVariant: ['tabular-nums'] }}>{kl(na)}</Tx>{dato ? <Tx s={17} svak>{langDato(na)}</Tx> : null}</>}
            </View>
          ) : idato}
        </View>
        {medLinjer ? <Rader rader={rader} mellom={p.stor ? 24 : 12} midt={bred} /> : null}
      </View>
    </Ramme>
  );
}

function Kantring({ b, h, andel }: { b: number; h: number; andel: number }) {
  const t = useTema(), m = 5, r = 24, B = b - 2 * m, H = h - 2 * m, o = 2 * (B + H - 4 * r) + 2 * Math.PI * r;
  const d = `M${b / 2} ${m}H${b - m - r}A${r} ${r} 0 0 1 ${b - m} ${m + r}V${h - m - r}A${r} ${r} 0 0 1 ${b - m - r} ${h - m}H${m + r}A${r} ${r} 0 0 1 ${m} ${h - m - r}V${m + r}A${r} ${r} 0 0 1 ${m + r} ${m}Z`;
  return (
    <Svg width={b} height={h} style={{ position: 'absolute', left: 0, top: 0 }} pointerEvents="none">
      <Path d={d} stroke={t.strek} strokeWidth={5} fill="none" />
      <Path d={d} stroke={t.livlig ? '#FFC24B' : t.aksent} strokeWidth={5} fill="none" strokeLinecap="round" strokeDasharray={[o * Math.min(1, andel), o]} />
    </Svg>
  );
}

/** Til 1.1 kl. 15 har den lille klokka festantrekk (Tor 31.12.2026). Stor visning er som før. */
function KlokkeEllerFest(p: Props) {
  const na = useNa(15000);
  return festPaa(na) && !p.stor ? <FestKlokke p={p} na={na} /> : <Klokke {...p} />;
}

const flis: FlisType = {
  type: 'klokke', navn: 'Klokke', ikon: 'clock.fill', farge: '#383D7A', under: 'Tall, viser, ord eller hele døgnet', kategori: 'Tid og vær', b: 1, h: 1, populær: 40, kilder: ['kalender', 'vakter'],
  valg: [
    ett('stil', 'Utseende', 'digital', [['digital', 'Digital'], ['viser', 'Viser'], ['stasjon', 'Stasjonsklokke'], ['vende', 'Vendetall'], ['ord', 'Med ord'], ['dogn', 'Døgnring']]),
    { id: 'bilde', navn: 'Bilde bak', slag: 'bilde' }, bryter('sekunder', 'Sekunder'), bryter('neste', 'Neste avtale', true), farger('tradisjonell'), FYLL,
    bryter('dato', 'Dato', true), bryter('ring', 'Ring som teller ned til neste avtale'), bryter('vakt', 'Timer til vakt'), bryter('vaktfarge', 'Egen farge på vaktdager'), bryter('rekke', 'Hvilken vakt på rad'), bryter('uke', 'Ukenummer', true),
    bryter('turnus', 'Uke i turnusen'), { id: 'turnusstart', navn: 'Turnusuke 1 begynte', slag: 'dato' }, { id: 'turnusuker', navn: 'Uker i turnusen', slag: 'tall', min: 1, maks: 52, standard: 12 },
    ett('sted', 'Klokka et annet sted', 'ingen', [['ingen', 'Ingen'], ...Object.entries(STEDER).map(([k, s]) => [k, s.navn] as [string, string])]),
    ett('sted2', 'Ett sted til i stor visning', 'ingen', [['ingen', 'Ingen'], ...Object.entries(STEDER).map(([k, s]) => [k, s.navn] as [string, string])]),
    ...FELLESVALG,
  ],
  Flis: KlokkeEllerFest,
};
export default flis;
