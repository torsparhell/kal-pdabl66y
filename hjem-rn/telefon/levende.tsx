import { memo, useMemo } from 'react';
import { StyleSheet, Text, View } from 'react-native';
import { useTilstand } from '../bro';
import { type Kilde, useKilde } from '../fliser/data';
import type { FlisType } from '../fliser/typer';
import { Skjult, useAapen } from '../meny/laast';
import { Forhaandsvisning, type Rute } from '../meny/RNFlis';
import { eksempler, erPrivat, privatKilde } from './eksempel';
import { androidEksempler } from './eksempelAndroid';
import { kobling, ProvCtx, StilleCtx } from './prov';
import { hennes } from './tilgang';

let eks: ReturnType<typeof eksempler> | null = null;
const RUND = (t: FlisType): FlisType => ({ ...t, valg: [], Flis: (p) => <Skjult navn={t.navn} ikon={t.ikon} farge={t.farge} hoyde={p.hoyde} /> });

/** Flisa tegnet på ordentlig. Post og penger: ekte når telefonen er åpen for det, ellers et tydelig eksempel. Elisabeths fliser: bare på profilen hennes. */
export const Levende = memo(function Levende({ t, b, h, valg, bredde, hoyde, stille, merke = true, rute }: { t: FlisType; b: number; h: number; valg: Record<string, unknown>; bredde: number; hoyde: number; stille?: boolean; merke?: boolean; rute?: Rute }) {
  const aapen = useAapen(), profil = useTilstand().profil, k = useKilde(privatKilde(t) ?? '§') as Kilde<unknown>, privat = erPrivat(t), fremmed = hennes(t) && profil !== 'Elisabeth';
  const privatEks = !fremmed && !hennes(t) && privat && kobling.kilder && (!aapen || (!!privatKilde(t) && k.status !== 'klar'));
  // Android har ikke alle kildene iPaden har
  const android = useMemo(() => (kobling.kilder && !hennes(t) ? androidEksempler(t) : null), [t]), eksempel = privatEks || !!android;
  const kilder = useMemo(() => (eksempel ? { ...(privatEks ? (eks ??= eksempler()) : {}), ...android } : null), [eksempel, privatEks, android]);
  const vis = useMemo(() => (fremmed ? RUND(t) : privatEks ? { ...t, kunNaer: false } : t), [t, fremmed, privatEks]);
  // Dekket på toppen: ingen felt eller knapper i flisa skal ta trykket
  const el = <StilleCtx.Provider value={!!stille}><Forhaandsvisning t={vis} b={b} h={h} valg={valg} bredde={bredde} hoyde={hoyde} rute={rute} /><View style={StyleSheet.absoluteFill} /></StilleCtx.Provider>;
  if (!eksempel) return <View>{el}</View>;
  return <View><ProvCtx.Provider value={kilder}>{el}</ProvCtx.Provider>{merke ? <View pointerEvents="none" style={{ position: 'absolute', right: 6, top: 6, backgroundColor: 'rgba(0,0,0,.72)', borderRadius: 9, paddingHorizontal: 8, paddingVertical: 2 }}><Text style={{ color: '#fff', fontSize: 12, fontWeight: '700' }}>Eksempel</Text></View> : null}</View>;
});
