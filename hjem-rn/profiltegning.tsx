import Svg, { Circle, ClipPath, Defs, Ellipse, G, LinearGradient, Path, Rect, Stop } from 'react-native-svg';

// Tegningene fra profilknappene (ProfilTegning.swift): Tor har fjell, sol og tog, Elisabeth måne, flaggermus og gravsteiner.
const poly = (p: number[][]) => 'M' + p.map(([x, y]) => `${x} ${y}`).join('L') + 'Z';
const flaggermus = (x: number, y: number, b: number) => { const v = b / 2, q = (dx: number, dy: number) => `${x + v * dx} ${y + v * dy}`; return `M${q(-1, -0.35)}Q${q(-0.45, -0.6)} ${q(-0.2, -0.1)}L${q(-0.16, -0.42)}L${q(0, -0.2)}L${q(0.16, -0.42)}L${q(0.2, -0.1)}Q${q(0.45, -0.6)} ${q(1, -0.35)}Q${q(0.6, -0.1)} ${q(0.45, 0.15)}Q${q(0.12, 0.02)} ${q(0, 0.5)}Q${q(-0.12, 0.02)} ${q(-0.45, 0.15)}Q${q(-0.6, -0.1)} ${q(-1, -0.35)}Z`; };
const hjerte = (x: number, y: number, b: number) => `M${x} ${y + b * 0.8}C${x - b} ${y + b * 0.1} ${x - b * 0.4} ${y - b * 0.55} ${x} ${y}C${x + b * 0.4} ${y - b * 0.55} ${x + b} ${y + b * 0.1} ${x} ${y + b * 0.8}Z`;

export function ProfilTegning({ profil, bunn, tekst, b, h }: { profil: string; bunn: string; tekst: string; b: number; h: number }) {
  // Tegnet i 230 × 56 og festet nederst til høyre
  const s = Math.max(h / 56 > 3 ? b / 250 : h / 56, b / 460), B = b / s, H = h / s, sol = '#FFD65C', id = `t${profil}${Math.round(b)}${Math.round(h)}`;
  return (
    <Svg width={b} height={h} viewBox={`${230 - B} ${56 - H} ${B} ${H}`}>
      <Defs><LinearGradient id={id} x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor="#000" stopOpacity={0.18} /><Stop offset="0.5" stopColor="#000" stopOpacity={0} /><Stop offset="1" stopColor="#fff" stopOpacity={0.12} /></LinearGradient><ClipPath id={id + 'c'}><Path fillRule="evenodd" clipRule="evenodd" d="M170 -8H230V46H170ZM199 13.5A13.5 13.5 0 1 1 172 13.5A13.5 13.5 0 1 1 199 13.5Z" /></ClipPath></Defs>
      <Rect x={230 - B} y={56 - H} width={B} height={H} fill={bunn} /><Rect x={230 - B} y={56 - H} width={B} height={H} fill={`url(#${id})`} />
      {profil === 'Elisabeth' ? (
        <G>
          <Circle cx={195} cy={19} r={23} fill="#FFEDD1" opacity={0.1} /><Circle cx={195} cy={19} r={15} fill="#FFEDD1" clipPath={`url(#${id}c)`} />
          {[[24, 12, 1.4], [58, 24, 1], [88, 8, 1.6], [130, 20, 1.1], [160, 9, 1.3], [222, 10, 1.1], [-20, 16, 1.3], [40, -14, 1.5], [110, -20, 1.2], [180, -26, 1.4]].map(([x, y, r], i) => <Circle key={i} cx={x} cy={y} r={r} fill="#fff" opacity={0.9} />)}
          <Path d={flaggermus(112, 17, 24)} fill={tekst} /><Path d={flaggermus(148, 27, 16)} fill={tekst} opacity={0.75} /><Path d={flaggermus(74, 15, 13)} fill={tekst} opacity={0.55} />
          {[[98, 33, 13, 18], [124, 29, 16, 20], [154, 34, 12, 16], [202, 32, 15, 18]].map(([x, y, w, k]) => <G key={x}><Path d={`M${x} ${y + k + 6}V${y + w / 2}A${w / 2} ${w / 2} 0 0 1 ${x + w} ${y + w / 2}V${y + k + 6}Z`} fill="#8F7AA8" /><Path d={hjerte(x + w / 2, y + w * 0.42, w * 0.42)} fill={tekst} /></G>)}
          <Path d={`M${230 - B} 57V52Q150 41 230 46V57Z`} fill="#332145" />
        </G>
      ) : profil === 'Tor' ? (
        <G>
          <Circle cx={91} cy={18} r={17} fill={sol} opacity={0.25} /><Circle cx={91} cy={18} r={11} fill={sol} />
          <Path d={poly([[30, 46], [70, 18], [92, 32], [124, 8], [168, 46]])} fill="#000" opacity={0.22} /><Path d={poly([[110, 46], [160, 12], [186, 30], [204, 20], [240, 46]])} fill="#000" opacity={0.36} />
          <Path d={poly([[124, 8], [112.8, 16.4], [119, 15], [124, 19], [129, 14.5], [134, 16.6]])} fill="#fff" opacity={0.85} /><Path d={poly([[160, 12], [148, 20.2], [155, 19], [160, 23], [165, 18.5], [172, 20.3]])} fill="#fff" opacity={0.9} />
          <Rect x={230 - B} y={45} width={B} height={12} fill="#000" opacity={0.42} />
          {Array.from({ length: Math.ceil(B / 9) }, (_, i) => <Rect key={i} x={226 - i * 9} y={49.5} width={5} height={3.5} fill="#fff" opacity={0.28} />)}
          <Rect x={230 - B} y={48} width={B} height={1.4} fill="#fff" opacity={0.75} />
          <Path d="M222 28H128Q113 29 104 42Q103 45 107 45H222Z" fill="#fff" /><Path d={poly([[119, 31.5], [128, 31.5], [128, 37], [112, 37]])} fill="#000" opacity={0.75} />
          {[133, 144, 155, 177, 188, 199, 210].map((x) => <Rect key={x} x={x} y={31.5} width={8} height={5.5} rx={1.5} fill="#000" opacity={0.7} />)}
          <Rect x={106} y={40} width={116} height={2} fill="#E6523D" /><Rect x={169.5} y={28} width={1.2} height={17} fill="#000" opacity={0.35} />
          {[122, 134, 156, 180, 204, 214].map((x) => <Circle key={x} cx={x + 3} cy={46} r={3} fill="#000" opacity={0.85} />)}<Ellipse cx={107.2} cy={39.6} rx={1.7} ry={1.2} fill={sol} />
        </G>
      ) : <G><Circle cx={190} cy={20} r={34} fill="#fff" opacity={0.1} /><Circle cx={130} cy={44} r={22} fill="#fff" opacity={0.08} /></G>}
    </Svg>
  );
}
