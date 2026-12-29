import { LinearGradient } from 'expo-linear-gradient';
import { useEffect, useState } from 'react';
import { View } from 'react-native';
import Svg, { Circle, Rect } from 'react-native-svg';
import { Tx } from '../egne/deler';
import { FLISFARGE, Konfettiregn } from '../fliser/deler-kjente1';
import type { Kort } from './kort';
import { Aapner } from './Kortet';

// Dagsmålet er nådd: det grønne kortet fra toppen av Gjøreliste (Tor 29.12.2026). Antallet stort, konfetti, ajour-datoen og hva som skal til for en tidligere dato.

const BITER = ['#FFD23F', '#FF8FD0', '#8FD3FF', '#FFFFFF', '#FF9F6B'];
/** Ligger stille øverst til høyre, så det er fest også når regnet er over */
function Konfetti({ b, h }: { b: number; h: number }) {
  const n = Math.round(Math.min(30, (b * h) / 2600));
  return (
    <Svg width={b} height={h} style={{ position: 'absolute', right: 0, top: 0 }}>
      {Array.from({ length: n }, (_, i) => {
        // Faste plasser øverst til høyre, ved siden av det store tallet: aldri oppå teksten
        const y = 6 + 84 * (((i * 61) % 100) / 100), x = b * (1 - ((i * 37) % 100) / 100 * (y < 14 ? 0.5 : 0.42)) - 8, f = BITER[i % 5];
        return i % 4 === 0 ? <Circle key={i} cx={x} cy={y} r={3.5} fill={f} opacity={0.9} /> : <Rect key={i} x={x} y={y} width={6} height={11} rx={1.5} fill={f} opacity={0.9} transform={`rotate(${(i * 47) % 180} ${x} ${y})`} />;
      })}
    </Svg>
  );
}

export function Dagsmaal({ k, b, h, hjorne = 22 }: { k: Kort; b: number; h: number; hjorne?: number }) {
  const v = k.vis!, m = v.maal!, [regn, settRegn] = useState(0);
  // Regner når kortet kommer fram og for hvert gjøremål etter målet, ellers ligger konfettien stille
  useEffect(() => { settRegn((x) => x + 1); }, [v.stort]);
  const rad = m.til && h >= 194 ? 2 : 0, fs = Math.max(48, Math.min(120, h - 34 - 24 - 26 - (m.ajour ? 26 : 0) - rad * 22 - 14));
  return (
    <LinearGradient colors={[...FLISFARGE.gronn]} style={{ width: b, height: h, borderRadius: hjorne, borderCurve: 'continuous', overflow: 'hidden' }}>
      <Konfetti b={b} h={h} />
      <Aapner lenke={v.lenke} navn="Gjøreliste" stil={{ flex: 1, paddingHorizontal: 16, paddingVertical: 12, justifyContent: 'center' }}>
        <Tx maxFontSizeMultiplier={1} style={{ fontSize: 17, lineHeight: 23, fontWeight: '700', color: '#fff' }}>Dagsmålet er nådd!</Tx>
        <Tx maxFontSizeMultiplier={1} style={{ fontSize: fs, lineHeight: fs * 1.1, fontWeight: '800', color: '#fff', fontVariant: ['tabular-nums'] }}>{v.stort}</Tx>
        <Tx maxFontSizeMultiplier={1} style={{ fontSize: 17, lineHeight: 23, fontWeight: '700', color: '#fff' }}>{v.enhet}</Tx>
        {m.ajour ? <Tx maxFontSizeMultiplier={1} style={{ fontSize: 19, lineHeight: 26, fontWeight: '800', color: '#fff' }}>{m.ajour}</Tx> : null}
        {m.til && rad ? <Tx maxFontSizeMultiplier={1} style={{ fontSize: 16, lineHeight: 22, fontWeight: '500', color: '#fff' }}>{m.til}</Tx> : null}
      </Aapner>
      <View pointerEvents="none" style={{ position: 'absolute', left: 0, top: 0 }}>{regn ? <Konfettiregn key={regn} b={b} h={h} /> : null}</View>
    </LinearGradient>
  );
}
