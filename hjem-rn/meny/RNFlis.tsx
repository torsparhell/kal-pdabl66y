import { memo, type ReactNode, useEffect, useMemo, useRef, useState } from 'react';
import { Animated, Easing, Pressable, StyleSheet, View } from 'react-native';
import type { Flis } from '../bro';
import { Flate, Ikon, T } from '../felles';
import { type Kilde, useKilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { StilCtx, useStil } from '../tema/stil';
import { Vern } from './deler';
import { bareProfil, finnType } from './katalog';
import { RullCtx, rullPaa } from './rull';
import { harEgetLitt, Litt, Skjult, useAapen, useSynlighet } from './laast';
import { tommeB, useLager } from './lager';
import { kanSpoles, SpolCtx, useSpol } from './tid';
import { flisStil, medTema, settValg, valgFor } from './vegg';
import { Pynt } from '../tema/motiv';
import type { Stil } from '../tema/stil';

// Én React Native-flis på veggen: tema, valgene bak blyanten, hva som vises når veggen er låst, og demping når veggen er spolt.

export function RNFlis({ f, b, h, stor, maksimer, laas }: { f: Flis; b: number; h: number; stor: boolean; maksimer: () => void; /** Ingen knapper virker: Rediger, eller den som er framme får ikke endre */ laas?: boolean }) {
  useLager();
  const t = finnType(f.type), valg = valgFor(f), syn = useSynlighet(valg, t?.kunNaer), { til } = useSpol(), tom = tommeB.bruk().has(f.id);
  // En annen flis i stor visning (valget «Stor visning» bak blyanten)
  const annen = stor && typeof valg.storVisning === 'string' ? finnType(valg.storVisning) : undefined, vis = annen ?? t, stil = flisStil(vis?.type ?? f.type, annen ? {} : valg);
  if (!t || !vis) return <Flate farge="#3A3A3C" stil={{ alignItems: 'center', justifyContent: 'center' }}><Ikon navn="arrow.down.circle" str={34} /><T style={{ textAlign: 'center' }}>Denne flisa kommer med neste oppdatering</T></Flate>;
  const navn = stil.navn ?? ((valg.beskrivelse as { navn?: string } | undefined)?.navn || vis.navn), ikon = stil.ikon ?? vis.ikon, farge = stil.farge ?? vis.farge, V = vis.Flis;
  // En egen flis som bare skal vises av og til, og som han ikke har valgt noe annet for: navnet, aldri et hull
  const venter = f.type === 'egen' && tom && !stor;
  // Elisabeths egne fliser låser seg selv, strengere enn dette
  const skjult = bareProfil(vis) ? false : venter || syn === 'skjult' || (syn === 'litt' && !harEgetLitt(vis.type)) || (!!annen?.kunNaer && syn !== 'alt');
  // Smartflisa er ofte lavere enn ramma, og har sin egen kant og pynt (Samleramme)
  const flereKort = vis.type === 'smart' && !skjult;
  return (
    <StilCtx.Provider value={stil}><SpolCtx.Provider value={kanSpoles(vis)}><RullCtx.Provider value={!stor && rullPaa(valg)}>
      <View pointerEvents={laas || til !== null ? 'none' : 'box-none'} style={{ flex: 1, borderRadius: stil.hjorne, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: stil.hjorne < 28 && !flereKort ? farge : undefined, opacity: til !== null && !kanSpoles(vis) ? 0.28 : stor ? 1 : stil.glass }}>
        <Vern navn={'flis.' + vis.type} ved={<Flate farge={farge} ikon={ikon} tittel={navn}><T>Flisa stoppet på en feil. Den er meldt fra om.</T></Flate>}>
          {skjult ? (syn === 'litt' && !venter ? <Litt t={vis} navn={navn} ikon={ikon} farge={farge} hoyde={h} /> : <Skjult navn={navn} ikon={ikon} farge={farge} hoyde={h} />)
            : <V id={f.id} bredde={b} hoyde={h} b={stor ? 3 : f.b} h={stor ? 4 : f.h} stor={stor} maksimer={maksimer} valg={medTema(vis.type, annen ? {} : valg)} settValg={(e) => { if (!annen) settValg(f, e); }} visTittel={valg.visTittel !== false} />}
        </Vern>
        {flereKort ? null : <Temapynt s={stil} />}
      </View>
    </RullCtx.Provider></SpolCtx.Provider></StilCtx.Provider>
  );
}

/** Hjørnene og pynten fra temaet rundt den samlede Smartflisa. Temaets farge gjelder ikke her: appene kjennes igjen på sine egne. */
export function Samleramme({ hoyde, children }: { hoyde: number; children: ReactNode }) {
  const s = useStil();
  return <View style={{ height: hoyde, borderRadius: s.hjorne, borderCurve: 'continuous', overflow: 'hidden' }}><StilCtx.Provider value={{ ...s, farge: undefined, ikon: undefined, navn: undefined, luft: 0 }}>{children}</StilCtx.Provider><Temapynt s={s} bareKant /></View>;
}

/** Pynten og kanten fra temaet. Ligger over ramma, uansett hvem som tegnet den, og stopper aldri et trykk. */
function Temapynt({ s, bareKant }: { s: Stil; bareKant?: boolean }) {
  return <>{s.pynt === 'ingen' ? null : <Pynt slag={s.pynt} bareKant={bareKant} />}{s.kant ? <View pointerEvents="none" style={[StyleSheet.absoluteFill, { borderRadius: s.hjorne, borderCurve: 'continuous', borderWidth: 1.5, borderColor: s.kant }]} /> : null}</>;
}

/** Levende forhåndsvisning i riktig form, krympet til plassen */
/** Størrelsen på én rute på veggen flisa skal stå på. Standard er iPaden (1080 × 760). */
export type Rute = { b: number; h: number; luft: number };
export const RUTE: Rute = { b: 346, h: 170, luft: 10 };
export const Forhaandsvisning = memo(function Forhaandsvisning({ t, b, h, valg, bredde, hoyde, rute = RUTE }: { t: FlisType; b: number; h: number; valg: Record<string, unknown>; bredde: number; hoyde: number; rute?: Rute }) {
  useLager();
  const rb = rute.b * b + rute.luft * (b - 1), rh = rute.h * h + rute.luft * (h - 1), k = Math.min(1, bredde / rb, hoyde / rh), stil = flisStil(t.type, valg), V = t.Flis, aapen = useAapen();
  if (bredde < 10) return null;
  return (
    <View style={{ width: rb * k, height: rh * k }} pointerEvents="none" accessible accessibilityLabel={`Slik blir ${t.navn}`}>
      <View style={{ position: 'absolute', left: (rb * k - rb) / 2, top: (rh * k - rh) / 2, width: rb, height: rh, transform: [{ scale: k }] }}>
        <StilCtx.Provider value={stil}>
          <Vern navn={'prov.' + t.type} ved={<Flate farge={t.farge} ikon={t.ikon} tittel={t.navn}><T>Kan ikke vises her</T></Flate>}>
            <View style={{ flex: 1, borderRadius: stil.hjorne, borderCurve: 'continuous', overflow: 'hidden', backgroundColor: stil.hjorne < 28 ? stil.farge ?? t.farge : undefined }}>
              {t.kunNaer && !aapen && !bareProfil(t) ? <Skjult navn={stil.navn ?? t.navn} ikon={stil.ikon ?? t.ikon} farge={stil.farge ?? t.farge} hoyde={rh} /> : <V id="prov" bredde={rb} hoyde={rh} b={b} h={h} stor={false} maksimer={() => {}} valg={medTema(t.type, valg)} settValg={() => {}} visTittel={valg.visTittel !== false} />}
              <Temapynt s={stil} />
            </View>
          </Vern>
        </StilCtx.Provider>
      </View>
    </View>
  );
});

// ---------- Er den tom? Er det noe nytt? ----------
type Status = { tom: boolean; merke: string };
const tomt = (k: Kilde<unknown>) => k.status === 'klar' && (k.data == null || (Array.isArray(k.data) && !k.data.length));
/** Følger kildene til én flis. Én liten del per kilde, så antallet kan variere. */
export function Kildevakt({ t, meld }: { t: FlisType; meld: (o: Status) => void }) {
  const alt = useRef<Record<string, Status>>({}), m = useRef(meld);
  m.current = meld;
  const si = (k: string, v: Status) => { alt.current[k] = v; const l = Object.values(alt.current); if (l.length === t.kilder.length) m.current({ tom: l.every((x) => x.tom), merke: l.map((x) => x.merke).join('|') }); };
  return <>{t.kilder.map((k) => <EnKilde key={k} navn={k} si={si} />)}</>;
}
function EnKilde({ navn, si }: { navn: string; si: (k: string, v: Status) => void }) {
  const k = useKilde(navn) as Kilde<unknown>, tom = tomt(k), klar = k.status === 'klar';
  // «Nytt» er at det er kommet noe til, ikke at noe er tatt bort eller at et tall endret seg
  const merke = Array.isArray(k.data) ? (k.data as { id?: string }[]).map((x) => x?.id ?? '').filter(Boolean).sort().join() : '';
  useEffect(() => { if (klar) si(navn, { tom, merke }); }, [navn, tom, merke, klar]);
  return null;
}
export const noeNytt = (for_: string, naa: string) => { const f = new Set(for_.split(/[|,]/)); return naa.split(/[|,]/).some((x) => x && !f.has(x)); };

/** Flisa puster svakt til noen har sett på den. Ingen varsler og ikke noe rødt. */
export function Glod({ paa, rolig, hjorne, farge = '#FFE3A0' }: { paa: boolean; rolig: boolean; hjorne: number; farge?: string }) {
  const v = useRef(new Animated.Value(0)).current;
  useEffect(() => {
    if (!paa) { v.setValue(0); return; }
    if (rolig) { v.setValue(0.7); return; }
    const til = (toValue: number) => Animated.timing(v, { toValue, duration: 1900, easing: Easing.inOut(Easing.sin), useNativeDriver: true });
    const a = Animated.loop(Animated.sequence([til(1), til(0.25)])); a.start();
    return () => a.stop();
  }, [paa, rolig]);
  if (!paa) return null;
  return <Animated.View pointerEvents="none" style={[StyleSheet.absoluteFill, { opacity: v, borderRadius: hjorne, borderCurve: 'continuous', borderWidth: 4, borderColor: farge, boxShadow: `inset 0px 0px 34px 0px ${farge}88` } as object]} />;
}

/** Trykk, dobbelttrykk og hold. Uten dobbelttrykk svarer et trykk med en gang. */
export function Trykkflate({ trykk, dobbelt, hold, av, children }: { trykk: () => void; dobbelt?: () => void; hold: () => void; av: boolean; children: ReactNode }) {
  const ur = useRef<ReturnType<typeof setTimeout>>(undefined);
  useEffect(() => () => clearTimeout(ur.current), []);
  return (
    <Pressable style={{ flex: 1 }} accessible={false} disabled={av} pointerEvents={av ? 'none' : 'auto'} delayLongPress={600} onLongPress={hold}
      onPress={() => { if (!dobbelt) { trykk(); return; } if (ur.current) { clearTimeout(ur.current); ur.current = undefined; dobbelt(); return; } ur.current = setTimeout(() => { ur.current = undefined; trykk(); }, 240); }}>{children}</Pressable>
  );
}
type R = { x: number; y: number; b: number; h: number };
/** Flisa vokser fram fra der den lå når den blir stor */
export function Voks({ fra, til, rolig, children }: { fra: R | null; til: R; rolig: boolean; children: ReactNode }) {
  const [f] = useState(rolig ? null : fra), v = useMemo(() => new Animated.Value(f ? 0 : 1), []);
  useEffect(() => { if (f) Animated.spring(v, { toValue: 1, stiffness: 190, damping: 24, mass: 1, useNativeDriver: true }).start(); }, []);
  const i = (a: number, b: number) => v.interpolate({ inputRange: [0, 1], outputRange: [a, b] });
  return <Animated.View pointerEvents="box-none" style={[{ flex: 1 }, f && { transform: [{ translateX: i(f.x + f.b / 2 - til.x - til.b / 2, 0) }, { translateY: i(f.y + f.h / 2 - til.y - til.h / 2, 0) }, { scaleX: i(f.b / til.b, 1) }, { scaleY: i(f.h / til.h, 1) }] }]}>{children}</Animated.View>;
}
