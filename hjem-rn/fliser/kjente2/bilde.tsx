import { Image } from 'expo-image';
import { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import type { Bilde } from '../data';
import { utsnitt } from './utsnitt';

/** Hvor bildet skal ligge så `midt` (det viktigste i bildet, 0–1) havner midt i ramma, uten å vise utsiden av bildet */
export function plass(midt: number, bilde: number, ramme: number) {
  if (bilde - ramme < 1) return '50%';
  return `${Math.round(Math.min(1, Math.max(0, (midt * bilde - ramme / 2) / (bilde - ramme))) * 1000) / 10}%`;
}

/**
 * Bilde som fyller ramma og beskjæres rundt det viktigste. `hele`: alltid hele bildet.
 * `heleVedBehov`: hele bildet med uskarpe kanter bare når noen ellers blir kuttet (Tor 29.12.2026).
 */
export function Utsnitt({ bilde, b, h, tid = 900, hele, heleVedBehov }: { bilde: Bilde; b: number; h: number; tid?: number; hele?: boolean; heleVedBehov?: boolean }) {
  const [mal, sett] = useState<Record<string, { b: number; h: number }>>({});
  const m = bilde.maal ?? mal[bilde.id], midt = bilde.midt ?? { x: 0.5, y: 0.45 };
  const s = m ? Math.max(b / m.b, h / m.h) : 0;
  const u = m && bilde.motiv && b > 0 && h > 0 ? utsnitt(bilde.motiv, m, b, h) : undefined;
  const uskarp = !hele && !!heleVedBehov && !!u && !u.alle;
  const kilde = { uri: bilde.adresse, cacheKey: bilde.id };
  const plassen = hele || uskarp || !m ? 'center' : u ? { left: `${u.left}%`, top: `${u.top}%` } : { left: plass(midt.x, m.b * s, b), top: plass(midt.y, m.h * s, h) };
  return (
    <View style={{ width: b, height: h, overflow: 'hidden' }}>
      {uskarp ? <><Image source={kilde} style={[StyleSheet.absoluteFill, { transform: [{ scale: 1.12 }] }]} contentFit="cover" blurRadius={28} transition={tid} accessible={false} /><View style={[StyleSheet.absoluteFill, { backgroundColor: 'rgba(0,0,0,.18)' }]} /></> : null}
      <Image source={kilde} style={StyleSheet.absoluteFill} contentFit={hele || uskarp ? 'contain' : 'cover'} transition={tid} accessibilityLabel={bilde.sted ? `Bilde fra ${bilde.sted}` : 'Bilde'}
        contentPosition={plassen as any}
        onLoad={(e) => { const { width, height } = e.source; if (!bilde.maal && width && height) sett((f) => ({ ...f, [bilde.id]: { b: width, h: height } })); }} />
    </View>
  );
}
