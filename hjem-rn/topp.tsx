import * as Haptics from 'expo-haptics';
import { memo, type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, PanResponder, Pressable, StyleSheet, Switch, useColorScheme, View } from 'react-native';
import { aapneInnst, aapneLeggTil, lagreValg, les, settTopp, si, useTilstand, V, laasIkon } from './bro';
import { Ikon, T } from './felles';
import { veggvalg } from './meny/veggvalg';
import { useNa } from './nyeFliser';
import { ProfilTegning } from './profiltegning';

// Toppmenyen (Tor 28.12.2026, skisse A): i Rediger kan alle knappene dras til ny plass, og lås, klokke og veggvelger kan skjules.
// Innstillinger, Ferdig og Besøk kan flyttes, men aldri skjules. Rekkefølgen lagres for hver vegg og er lik på skjermene.
// Feiler koden, eller svarer den ikke, viser appen sin egen meny (RNPuls i ReactVegg.swift).

type Id = string;
type Oppsett = { orden?: Id[]; skjult?: Id[] };
const STANDARD_SKJULT: Id[] = ['klokke'];
const KAN_SKJULES = new Set<Id>(['laas', 'klokke', 'vegg']);
const NAVN: Record<Id, string> = { laas: 'Lås', klokke: 'Klokke', vegg: 'Veggvelger' };
const IKON: Record<Id, string> = { laas: 'touchid', klokke: 'clock', vegg: 'rectangle.on.rectangle' };
const BLA = '#0A84FF';

/** Kjente knapper i den lagrede rekkefølgen. Nye legger seg der de står som standard. */
export function orden(lagret: Id[] | undefined, standard: Id[]): Id[] {
  const ut = (lagret ?? []).filter((x, i, l) => standard.includes(x) && l.indexOf(x) === i);
  standard.forEach((x, i) => { if (!ut.includes(x)) { const foran = standard.slice(0, i).reverse().find((y) => ut.includes(y)); ut.splice(foran ? ut.indexOf(foran) + 1 : 0, 0, x); } });
  return ut;
}

/** Tar over menyen når siden starter. Tar appen den tilbake (en løs feil i koden, eller siden svarte ikke), prøver den igjen etter et minutt.
 *  Skjer det flere ganger, venter den lenger for hver gang, og gir seg etter fem. */
export function useEgenTopp() {
  const { klar, egenTopp } = useTilstand(), tatt = useRef(false), forsok = useRef(0);
  useEffect(() => { if (klar && !tatt.current) { tatt.current = true; settTopp(true); } }, [klar]);
  useEffect(() => {
    if (!klar || !tatt.current || egenTopp || forsok.current >= 5) return;
    const u = setTimeout(() => { forsok.current++; settTopp(true); si({ type: 'taGjort', paa: true }); }, 60000 * 2 ** forsok.current);
    return () => clearTimeout(u);
  }, [klar, egenTopp]);
}

/** Hvor menyen er (Innstillinger → Toppmenyen). «Når noen rører skjermen»: plassen står, så flisene aldri hopper. «Skjult»: en
 *  smal strek øverst henter den fram. I Rediger og Besøk vises den alltid, så ingen blir stående fast. */
export function Toppen({ boble }: { boble: (tekst: string, angre?: () => void) => void }) {
  const t = useTilstand(), hvordan = veggvalg().toppmeny, na = useNa(5000), [fram, settFram] = useState(0);
  const alltid = t.rediger || !!t.besok || !['rorer', 'skjult'].includes(hvordan);
  const rort = Math.max(t.sistRort, fram), vis = alltid || (hvordan === 'rorer' ? na - rort < FRAMME : !!fram && na - rort < FRAMME);
  useEffect(() => { if (!vis && fram) settFram(0); }, [vis]);
  const tone = useRef(new Animated.Value(vis ? 1 : 0)).current;
  useEffect(() => { Animated.timing(tone, { toValue: vis ? 1 : 0, duration: 250, useNativeDriver: true }).start(); }, [vis]);
  if (hvordan === 'skjult' && !vis) return <Pressable onPress={() => settFram(Date.now())} accessibilityRole="button" accessibilityLabel="Vis toppmenyen" hitSlop={{ bottom: 8 }} style={st.strek}><View style={st.grep} /></Pressable>;
  return <Animated.View style={{ opacity: tone, zIndex: 1 }} pointerEvents={vis ? 'box-none' : 'none'} accessibilityElementsHidden={!vis}><Topp boble={boble} /></Animated.View>;
}
const FRAMME = 20000;

function Topp({ boble }: { boble: (tekst: string, angre?: () => void) => void }) {
  const t = useTilstand(), mork = useColorScheme() === 'dark';
  const rad = 'topp.' + (t.vegg ?? 'gang'), lagret = (t.rader[V + rad] ?? {}) as Oppsett;
  const profiler = t.profiler ?? [], standard = ['vegg', 'klokke', ...profiler.map((p) => 'profil.' + p.id), 'laas', 'rediger', 'innst', 'besok'];
  const alle = orden(lagret.orden, standard), skjult = lagret.skjult ?? STANDARD_SKJULT;
  // Det som ikke gjelder nå (veggvelgeren finnes bare på telefonen, låsen bare hos Tor uten Besøk)
  const finnes = (id: Id) => (id === 'vegg' ? t.enhet === 'iphone' && !!t.vegg : id === 'laas' ? t.profil === 'Tor' && (!t.besok || t.rediger) : true);
  const [midlertidig, settMidlertidig] = useState<Id[] | null>(null), [drar, settDrar] = useState<{ id: Id; fra: number; dx: number } | null>(null);
  const plass = useRef<Record<Id, { x: number; b: number }>>({}), [, tegn] = useState(0);
  const synlige = (midlertidig ?? alle).filter((id) => finnes(id) && !skjult.includes(id)), skjulte = alle.filter((id) => finnes(id) && skjult.includes(id));

  const lagre = (ny: Oppsett, tekst?: string) => {
    const for_ = les().rader[V + rad] ?? null;
    lagreValg(rad, { orden: alle, skjult, ...ny });
    if (tekst) boble(tekst, () => lagreValg(rad, for_));
  };
  const flytter = (id: Id, dx: number) => {
    const p = plass.current[id];
    if (!p) return;
    const fra = drar?.id === id ? drar.fra : p.x, midt = fra + dx + p.b / 2, rekke = midlertidig ?? alle, andre = rekke.filter((x) => x !== id);
    // Etter den siste synlige knappen som har midten til venstre for fingeren
    const foran = synlige.filter((x) => x !== id && (plass.current[x]?.x ?? 0) + (plass.current[x]?.b ?? 0) / 2 < midt).pop();
    const ny = [...andre]; ny.splice(foran ? andre.indexOf(foran) + 1 : 0, 0, id);
    if (ny.join() !== rekke.join()) { Haptics.selectionAsync(); settMidlertidig(ny); }
    settDrar({ id, fra, dx });
  };
  const slapp = (id: Id, trykk: boolean) => {
    const ny = midlertidig;
    settDrar(null); settMidlertidig(null);
    if (trykk) { trykket(id); return; }
    if (ny && ny.join() !== alle.join()) { Haptics.impactAsync(Haptics.ImpactFeedbackStyle.Light); lagre({ orden: ny }, 'Menyen er flyttet'); }
  };
  const trykket = (id: Id) => {
    if (id.startsWith('profil.')) si({ type: t.rediger ? 'aapneProfil' : 'profil', id: id.slice(7) });
    else if (id === 'rediger') si({ type: 'rediger', paa: !t.rediger });
    else if (id === 'innst') aapneInnst();
    else if (t.rediger) return;
    else if (id === 'laas') si({ type: t.aapen ? 'laas' : 'laasOpp' });
    else if (id === 'vegg') si({ type: 'aapneVegger' });
  };

  const blekk = mork ? '#fff' : '#000', knapp = { backgroundColor: mork ? 'rgba(120,120,128,.32)' : 'rgba(120,120,128,.16)' };
  const innhold = (id: Id): ReactNode => {
    const p = id.startsWith('profil.') ? profiler.find((x) => x.id === id.slice(7)) : undefined;
    if (p) {
      const aktiv = t.profil === p.id;
      return (
        <View style={[st.profil, { opacity: aktiv || t.rediger ? 1 : 0.5 }, ]}>
          <Tegning profil={p.id} bunn={p.bunn} tekst={p.tekst} />
          <Ikon navn={p.ikon} str={22} farge={p.tekst} />
          <T maxFontSizeMultiplier={1} style={[st.profilnavn, { color: p.tekst, textShadowColor: p.bunn }]}>{p.navn}</T>
          {t.rediger ? <Ikon navn="pencil" str={17} farge={p.tekst} /> : null}
          {aktiv ? <View pointerEvents="none" style={st.aktiv} /> : null}
        </View>
      );
    }
    switch (id) {
      case 'klokke': return <Klokke farge={blekk} />;
      case 'vegg': return <View style={[st.knapp, knapp]}><Ikon navn="rectangle.on.rectangle" str={17} farge={BLA} /><Tekst>{t.veggNavn ?? 'Vegg'}</Tekst></View>;
      case 'laas': return <View style={[st.knapp, knapp]}><Ikon navn={t.aapen ? 'lock.open.fill' : laasIkon()} str={18} farge={BLA} /></View>;
      case 'rediger': return t.rediger ? <View style={[st.knapp, { backgroundColor: BLA }]}><Ikon navn="checkmark" str={16} /><Tekst farge="#fff">Ferdig</Tekst></View>
        : <View style={[st.knapp, knapp]}><Ikon navn="square.grid.2x2" str={16} farge={BLA} /><Tekst>Rediger</Tekst></View>;
      case 'innst': return <View style={[st.knapp, knapp]}><Ikon navn="gearshape" str={18} farge={BLA} /></View>;
      default: return (
        // Av: hva bryteren gjør, så det ikke glemmes. På: bare bryteren.
        <View style={st.besok}>
          {t.besok && !t.rediger ? null : <View accessible={false}><T maxFontSizeMultiplier={1} style={[st.liten, { color: blekk, fontWeight: '600', textAlign: 'right' }]}>Besøk</T>{t.rediger ? null : <T maxFontSizeMultiplier={1} style={[st.mini, { color: mork ? 'rgba(235,235,245,.6)' : 'rgba(60,60,67,.6)' }]}>Holder veggen låst</T>}</View>}
          <Switch value={!!t.besok} disabled={t.rediger} onValueChange={(paa) => si({ type: 'besok', paa })} trackColor={{ true: '#FF9500' }} accessibilityLabel="Besøk" />
        </View>
      );
    }
  };
  const beskriv = (id: Id) => (id.startsWith('profil.') ? (t.rediger ? 'Rediger profilen ' : '') + (profiler.find((p) => 'profil.' + p.id === id)?.navn ?? '') : { laas: t.aapen ? 'Lås nå' : 'Lås opp', rediger: t.rediger ? 'Ferdig' : 'Rediger', innst: 'Innstillinger', vegg: `Bytt vegg. Viser ${t.veggNavn ?? ''}`, klokke: 'Klokke', besok: 'Besøk' }[id] ?? id);

  return (
    <View style={st.alt}>
      <View style={st.rad}>
        {t.rediger ? <Pressable onPress={aapneLeggTil} accessibilityRole="button" style={[st.knapp, knapp]}><Ikon navn="plus" str={16} farge={BLA} /><Tekst>Legg til</Tekst></Pressable> : null}
        {t.rediger && t.profil === 'Tor' ? (
          <View style={[st.segment, knapp]}>{(['naer', 'borte'] as const).map((v) => { const paa = (v === 'naer') === t.naer; return <Pressable key={v} onPress={() => si({ type: 'oppsett', v })} accessibilityRole="button" accessibilityState={{ selected: paa }} style={[st.del, paa && { backgroundColor: mork ? '#636366' : '#fff' }]}><T maxFontSizeMultiplier={1} style={[st.liten, { color: blekk, fontWeight: paa ? '600' : '400' }]}>{v === 'naer' ? 'Nær' : 'Borte'}</T></Pressable>; })}</View>
        ) : null}
        {synlige.map((id) => {
          const d = drar?.id === id ? drar : null, x = d ? d.fra + d.dx - (plass.current[id]?.x ?? d.fra) : 0, utvid = id.startsWith('profil.');
          return (
            <View key={id} onLayout={(e) => { const l = e.nativeEvent.layout; plass.current[id] = { x: l.x, b: l.width }; if (drar) tegn((n) => n + 1); }}
              style={[utvid && { flex: 1, minWidth: 64 }, t.rediger && st.ramme, d && { transform: [{ translateX: x }, { scale: 1.05 }], zIndex: 2 }]}>
              {t.rediger ? <Dra navn={beskriv(id)} flytt={(dx) => flytter(id, dx)} slipp={(trykk) => slapp(id, trykk)}>{innhold(id)}</Dra>
                : id === 'klokke' || id === 'besok' ? innhold(id)
                  : <Pressable onPress={() => trykket(id)} accessibilityRole="button" accessibilityLabel={beskriv(id)} accessibilityState={utvid ? { selected: 'profil.' + t.profil === id } : undefined} style={({ pressed }) => pressed && { opacity: 0.6 }}>{innhold(id)}</Pressable>}
              {t.rediger && KAN_SKJULES.has(id) ? <Pressable onPress={() => lagre({ skjult: [...skjult, id] }, `${NAVN[id]} er skjult`)} accessibilityRole="button" accessibilityLabel={`Skjul ${NAVN[id]}`} hitSlop={12} style={st.minus}><Ikon navn="minus" str={12} /></Pressable> : null}
            </View>
          );
        })}
      </View>
      {t.rediger && skjulte.length ? (
        <View style={[st.rad, { paddingTop: 2 }]}>
          <T maxFontSizeMultiplier={1} style={[st.liten, { color: blekk }]}>Skjult:</T>
          {skjulte.map((id) => <Pressable key={id} onPress={() => lagre({ skjult: skjult.filter((x) => x !== id) }, `${NAVN[id]} er tilbake`)} accessibilityRole="button" accessibilityLabel={`Vis ${NAVN[id]}`} style={[st.knapp, knapp]}><Ikon navn="plus" str={14} farge={BLA} /><Ikon navn={IKON[id]} str={16} farge={BLA} /><Tekst>{NAVN[id]}</Tekst></Pressable>)}
        </View>
      ) : null}
    </View>
  );
}

const Tekst = ({ children, farge = BLA }: { children: ReactNode; farge?: string }) => <T maxFontSizeMultiplier={1} style={[st.liten, { color: farge, fontWeight: '600' }]}>{children}</T>;
function Klokke({ farge }: { farge: string }) {
  const d = new Date(useNa(60000));
  return <T maxFontSizeMultiplier={1} style={{ fontSize: 17, fontWeight: '600', color: farge, fontVariant: ['tabular-nums'], paddingHorizontal: 4, lineHeight: 36 }}>{`${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`}</T>;
}
/** Tegningen fra profilknappen, i målet knappen fikk */
const Tegning = memo(function Tegning({ profil, bunn, tekst }: { profil: string; bunn: string; tekst: string }) {
  const [b, sett] = useState(0);
  return <View style={StyleSheet.absoluteFill} pointerEvents="none" onLayout={(e) => sett(Math.round(e.nativeEvent.layout.width))}>{b ? <ProfilTegning profil={profil} bunn={bunn} tekst={tekst} b={b} h={56} /> : null}</View>;
});

/** Tar fingeren med en gang. Et lite trykk uten å dra er et vanlig trykk. */
function Dra({ children, navn, flytt, slipp }: { children: ReactNode; navn: string; flytt: (dx: number) => void; slipp: (trykk: boolean) => void }) {
  const naa = useRef({ flytt, slipp });
  naa.current = { flytt, slipp };
  const pan = useMemo(() => PanResponder.create({
    onStartShouldSetPanResponder: () => true, onPanResponderTerminationRequest: () => false,
    onPanResponderMove: (_, g) => { if (Math.abs(g.dx) > 4) naa.current.flytt(g.dx); },
    onPanResponderRelease: (_, g) => naa.current.slipp(Math.abs(g.dx) + Math.abs(g.dy) < 8), onPanResponderTerminate: () => naa.current.slipp(false),
  }), []);
  return <View {...pan.panHandlers} accessible accessibilityRole="button" accessibilityLabel={navn} accessibilityHint="Dra for å flytte" onAccessibilityTap={() => naa.current.slipp(true)}><View pointerEvents="none">{children}</View></View>;
}

const st = StyleSheet.create({
  alt: { paddingHorizontal: 16, paddingVertical: 6, zIndex: 1 },
  rad: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 10, minHeight: 56 },
  knapp: { flexDirection: 'row', alignItems: 'center', justifyContent: 'center', gap: 6, minWidth: 48, height: 40, paddingHorizontal: 14, borderRadius: 20 },
  segment: { flexDirection: 'row', height: 36, borderRadius: 18, padding: 2 },
  del: { paddingHorizontal: 14, borderRadius: 16, alignItems: 'center', justifyContent: 'center' },
  profil: { height: 56, borderRadius: 20, borderCurve: 'continuous', overflow: 'hidden', flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 16 },
  aktiv: { ...StyleSheet.absoluteFill, borderRadius: 20, borderCurve: 'continuous', borderWidth: 3, borderColor: '#fff' },
  profilnavn: { fontSize: 22, fontWeight: '700', fontFamily: undefined, textShadowRadius: 3, flexShrink: 1 },
  besok: { flexDirection: 'row', alignItems: 'center', gap: 10, minHeight: 44 },
  liten: { fontSize: 15, fontFamily: undefined },
  mini: { fontSize: 11, fontFamily: undefined },
  ramme: { borderWidth: 2, borderStyle: 'dashed', borderColor: BLA, borderRadius: 22, padding: 3 },
  strek: { height: 26, alignItems: 'center', justifyContent: 'center' },
  grep: { width: 56, height: 5, borderRadius: 3, backgroundColor: 'rgba(140,140,150,.7)' },
  minus: { position: 'absolute', left: -8, top: -8, width: 24, height: 24, borderRadius: 12, backgroundColor: '#636366', alignItems: 'center', justifyContent: 'center' },
});
