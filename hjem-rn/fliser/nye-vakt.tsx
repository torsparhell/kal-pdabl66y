import Svg, { Circle, Path } from 'react-native-svg';
import type { ReactNode } from 'react';
import { View } from 'react-native';
import type { Vakt } from './data';
import { Fast } from './nye-felles';

// Døgnet rundt en vakt, regnet baklengs fra oppmøte. Brukes av Vaktdøgnet, Stille i huset, Ut døra og Bilen.
const MIN = 60000, TIME = 60 * MIN;
export const VAKTFARGE: Record<Vakt['slag'], string> = { tidlig: '#FFD166', dag: '#8EE3C8', sen: '#FFA36B', natt: '#A9B4FF', reserve: '#D4C1FF', annet: '#D8D8DC' };
export const VAKTNAVN: Record<Vakt['slag'], string> = { tidlig: 'Tidligvakt', dag: 'Dagvakt', sen: 'Senvakt', natt: 'Nattevakt', reserve: 'Reserve', annet: 'Vakt' };
export const SOVN = '#8C7BFF', REISE = '#FF9F6B';

export type Dogn = { vakt: Vakt; legg: number; opp: number; gaa: number; start: number; slutt: number; hjemme: number; hvilTil?: number };
export function dogn(v: Vakt, o: { sovn: number; klar: number; reise: number; flytt?: number }): Dogn {
  const gaa = v.start - o.reise * MIN, opp = gaa - o.klar * MIN + (o.flytt ?? 0) * MIN;
  // Før en nattevakt er det en hvil på ettermiddagen, ikke en hel natt
  const time = new Date(v.start).getHours(), hvil = v.slag === 'natt' || time >= 18;
  const legg = opp - (hvil ? Math.min(o.sovn, 3) : o.sovn) * TIME, hjemme = v.slutt + o.reise * MIN;
  const sent = new Date(v.slutt).getHours();
  return { vakt: v, legg, opp, gaa, start: v.start, slutt: v.slutt, hjemme, hvilTil: v.slag === 'natt' && sent < 12 ? hjemme + (Math.max(5, o.sovn - 1) + 0.5) * TIME : undefined };
}
export const nesteVakt = (vakter: Vakt[] | undefined, na: number) => [...(vakter ?? [])].sort((a, b) => a.start - b.start).find((v) => v.slutt > na);

/** Hva som teller nå, i to korte linjer */
export function fase(d: Dogn, na: number): { hva: string; til: number; ikon: string } {
  if (na < d.legg) return { hva: 'Legg deg om', til: d.legg, ikon: 'moon.zzz.fill' };
  if (na < d.opp) return { hva: 'Opp om', til: d.opp, ikon: 'alarm.fill' };
  if (na < d.gaa) return { hva: 'Gå om', til: d.gaa, ikon: 'figure.walk' };
  if (na < d.start) return { hva: 'Begynner om', til: d.start, ikon: 'tram.fill' };
  if (na < d.slutt) return { hva: 'Ferdig om', til: d.slutt, ikon: 'tram.fill' };
  return { hva: 'Hjemme om', til: d.hjemme, ikon: 'house.fill' };
}

const vinkel = (ms: number) => { const d = new Date(ms); return ((d.getHours() * 60 + d.getMinutes()) / 1440) * 2 * Math.PI - Math.PI / 2; };
/** Hele døgnet som en ring: søvn, reise og vakt. Midnatt er øverst. */
export function Dognring({ d, na, str, tykk = 16, children }: { d: Dogn; na: number; str: number; tykk?: number; children?: ReactNode }) {
  const r = str / 2 - tykk / 2 - 2, c = str / 2;
  const pkt = (v: number, rr = r) => `${c + Math.cos(v) * rr} ${c + Math.sin(v) * rr}`;
  const bue = (a: number, b: number) => { const va = vinkel(a), l = Math.min(0.999, (b - a) / (24 * TIME)) * 2 * Math.PI; return `M${pkt(va)} A${r} ${r} 0 ${l > Math.PI ? 1 : 0} 1 ${pkt(va + l)}`; };
  const deler: [number, number, string][] = [[d.legg, d.opp, SOVN], [d.gaa, d.start, REISE], [d.start, d.slutt, VAKTFARGE[d.vakt.slag]], [d.slutt, d.hjemme, REISE]];
  const n = vinkel(na);
  return (
    <View style={{ width: str, height: str, alignItems: 'center', justifyContent: 'center' }}>
      <Svg width={str} height={str} style={{ position: 'absolute' }}>
        <Circle cx={c} cy={c} r={r} stroke="rgba(255,255,255,.2)" strokeWidth={tykk} fill="none" />
        {deler.filter(([a, b]) => b > a).map(([a, b, f]) => <Path key={a} d={bue(a, b)} stroke={f} strokeWidth={tykk} fill="none" />)}
        <Circle cx={c + Math.cos(n) * r} cy={c + Math.sin(n) * r} r={tykk * 0.42} fill="#fff" stroke="#1C1C1E" strokeWidth={2} />
      </Svg>
      <Fast>{children}</Fast>
    </View>
  );
}
