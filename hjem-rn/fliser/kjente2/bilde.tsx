import { Image } from 'expo-image';
import { useState } from 'react';
import { StyleSheet, View } from 'react-native';
import type { Bilde } from '../data';

/** Hvor bildet skal ligge så `midt` (det viktigste i bildet, 0–1) havner midt i ramma, uten å vise utsiden av bildet */
export function plass(midt: number, bilde: number, ramme: number) {
  if (bilde - ramme < 1) return '50%';
  return `${Math.round(Math.min(1, Math.max(0, (midt * bilde - ramme / 2) / (bilde - ramme))) * 1000) / 10}%`;
}

/** Bilde som fyller ramma og beskjæres rundt det viktigste */
export function Utsnitt({ bilde, b, h, tid = 900, hele }: { bilde: Bilde; b: number; h: number; tid?: number; hele?: boolean }) {
  const [mal, sett] = useState<Record<string, { b: number; h: number }>>({});
  const m = mal[bilde.id], midt = bilde.midt ?? { x: 0.5, y: 0.45 };
  const s = m ? Math.max(b / m.b, h / m.h) : 0;
  return (
    <View style={{ width: b, height: h, overflow: 'hidden' }}>
      <Image source={{ uri: bilde.adresse, cacheKey: bilde.id }} style={StyleSheet.absoluteFill} contentFit={hele ? 'contain' : 'cover'} transition={tid} accessibilityLabel={bilde.sted ? `Bilde fra ${bilde.sted}` : 'Bilde'}
        contentPosition={m && !hele ? { left: plass(midt.x, m.b * s, b) as any, top: plass(midt.y, m.h * s, h) as any } : 'center'}
        onLoad={(e) => { const { width, height } = e.source; if (width && height) sett((f) => ({ ...f, [bilde.id]: { b: width, h: height } })); }} />
    </View>
  );
}
