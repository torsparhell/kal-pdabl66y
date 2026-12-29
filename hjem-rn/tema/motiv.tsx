import { memo } from 'react';
import { StyleSheet, View } from 'react-native';
import Svg, { Circle, Defs, Ellipse, G, Line, LinearGradient, Path, Pattern, Rect, Stop } from 'react-native-svg';
import type { PyntSlag } from './stil';
import type { Tema } from './temaer';

// Tegningene i temaene. Bakgrunnen er tegnet på 1080 × 760 og fyller hele veggen; pynten ligger bak innholdet i hver flis.

/** Faste «tilfeldige» tall, så stjernene ikke hopper når noe tegnes på nytt */
export function fro(n: number) { let s = n * 9301 + 49297; return () => { s = (s * 9301 + 49297) % 233280; return s / 233280; }; }

export const gran = (x: number, y: number, h: number) => { const b = h * 0.42; return `M${x} ${y - h}l${b * 0.5} ${h * 0.36}h${-b * 0.2}l${b * 0.42} ${h * 0.3}h${-b * 0.24}l${b * 0.5} ${h * 0.34}h${-b * 1.96}l${b * 0.5} ${-h * 0.34}h${-b * 0.24}l${b * 0.42} ${-h * 0.3}h${-b * 0.2}z`; };
export const FLAGGERMUS = 'M0 0C-3 -7 -10 -9 -16 -6C-22 -12 -32 -12 -40 -4C-32 -5 -28 0 -27 6C-22 2 -17 3 -14 8C-10 5 -5 6 0 14C5 6 10 5 14 8C17 3 22 2 27 6C28 0 32 -5 40 -4C32 -12 22 -12 16 -6C10 -9 3 -7 0 0zM-5 -4L-6 -11L-1 -6zM5 -4L6 -11L1 -6z';
export const HJERTE = 'M0 6C-10 -4 -6 -12 0 -7C6 -12 10 -4 0 6z';
export const BLAD = 'M0 -12C9 -8 10 4 0 12C-10 4 -9 -8 0 -12zM0 -12V16';

export function Stjerner({ n, h, farge, hjerter }: { n: number; h: number; farge: string; hjerter?: boolean }) {
  const r = fro(n);
  return <G>{Array.from({ length: n }, (_, i) => { const x = r() * 1080, y = r() * h, s = 0.6 + r() * 1.6; return hjerter && i % 5 === 0 ? <Path key={i} d={HJERTE} transform={`translate(${x} ${y}) scale(${s * 0.5})`} fill={farge} opacity={0.8} /> : <Circle key={i} cx={x} cy={y} r={s} fill={farge} opacity={0.35 + r() * 0.6} />; })}</G>;
}
const flokk = (l: [number, number, number][], farge: string) => l.map(([x, y, s], i) => <Path key={i} d={FLAGGERMUS} transform={`translate(${x} ${y}) scale(${s})`} fill={farge} />);

/** Toget i Lokfører-temaet og i feiringen. 420 × 100. */
export function Tog({ lys = '#FFE9AE' }: { lys?: string }) {
  return (
    <G>
      <Path d="M0 88V14Q0 0 16 0H330Q372 0 398 44L414 74Q418 88 402 88z" fill="#1F5A4A" />
      <Path d="M0 60H410L414 74Q418 88 402 88H0z" fill="#F2C14E" />
      {[18, 72, 126, 180, 234].map((x) => <Rect key={x} x={x} y={18} width={42} height={26} rx={4} fill={lys} />)}
      <Path d="M300 18H336Q358 20 374 44H300z" fill={lys} />
      <Circle cx={396} cy={72} r={5} fill="#fff" />
      {[40, 80, 280, 320].map((x) => <Circle key={x} cx={x} cy={92} r={11} fill="#0B1217" />)}
    </G>
  );
}

function Lokforer({ m }: { m: boolean }) {
  const fjern = m ? '#1F4254' : '#7C99A8', naer = m ? '#122B39' : '#4F6F7F', bakke = m ? '#0A1A24' : '#33505E', led = m ? '#5B7C8C' : '#22404E';
  return (
    <G>
      {m ? <Stjerner n={70} h={380} farge="#DDEBF2" /> : null}
      <Circle cx={850} cy={150} r={46} fill={m ? '#E8EEF0' : '#FFE7A8'} />
      <Path d="M0 470L130 320L210 400L340 210L470 390L560 300L700 450L830 260L960 410L1080 330V760H0z" fill={fjern} />
      <Path d="M340 210L300 268L332 256L350 280L374 258L390 280zM830 260L798 304L826 296L846 316L862 298zM130 320L104 350L128 344L144 356L158 348z" fill={m ? '#C9DBE2' : '#fff'} opacity={0.85} />
      <Path d="M0 560C150 480 260 520 400 500S700 440 860 510S1010 500 1080 480V760H0z" fill={naer} />
      <Path d={[40, 92, 150, 960, 1010, 1052, 610, 650].map((x, i) => gran(x, 600 - (i % 3) * 8, 70 + (i % 4) * 14)).join('')} fill={bakke} />
      <Rect y={596} width={1080} height={170} fill={bakke} />
      <Path d="M0 470H1080M0 488C90 474 180 474 270 488S450 474 540 488S720 474 810 488S990 474 1080 488" stroke={led} strokeWidth={2} fill="none" />
      {[270, 540, 810].map((x) => <Path key={x} d={`M${x} 640V452M${x} 470L${x + 44} 470M${x} 500L${x + 40} 472`} stroke={led} strokeWidth={4} fill="none" />)}
      <G transform="translate(330 546)"><Tog lys={m ? '#FFE9AE' : '#CFE6EF'} /></G>
      <Path d="M0 650H1080" stroke="#A9BBC4" strokeWidth={5} />
      <Path d="M0 658H1080" stroke="#5A4636" strokeWidth={12} strokeDasharray="22 14" />
      <Path d="M930 650V470" stroke={m ? '#7F97A3' : '#1B323D'} strokeWidth={7} />
      <Rect x={908} y={410} width={44} height={96} rx={20} fill="#0B1217" />
      <Circle cx={930} cy={434} r={12} fill="#3DDC84" /><Circle cx={930} cy={434} r={24} fill="#3DDC84" opacity={0.22} />
      <Circle cx={930} cy={458} r={12} fill="#33291A" /><Circle cx={930} cy={482} r={12} fill="#F2C14E" />
    </G>
  );
}

function Goth({ m }: { m: boolean }) {
  const a = m ? '#4B2756' : '#9C6C99', b = m ? '#2A1535' : '#6E4270', c = m ? '#150A1E' : '#432347', rosa = '#F3B6D5';
  const stein = (x: number, y: number, s: number) => <G key={x} transform={`translate(${x} ${y}) scale(${s})`}><Path d="M-22 40V-6Q-22 -30 0 -30T22 -6V40z" fill={m ? '#5C3E66' : '#8D6390'} /><Path d={HJERTE} transform="scale(1.1)" fill={rosa} opacity={0.8} /></G>;
  return (
    <G>
      <Stjerner n={90} h={460} farge={m ? '#F8DCEB' : '#fff'} hjerter />
      <Circle cx={210} cy={170} r={150} fill={rosa} opacity={0.1} /><Circle cx={210} cy={170} r={112} fill={rosa} opacity={0.14} />
      <Path d="M210 84A86 86 0 1 0 290 200A74 74 0 0 1 210 84z" fill="#FBE3EF" />
      <Path d="M0 540C180 440 340 520 520 470S880 430 1080 520V760H0z" fill={a} />
      <Path d="M700 620V430H716V400L736 340L756 400V430H784V330L816 240L848 330V430H880V396L902 330L924 396V430H944V620z" fill={b} />
      {[[736, 440], [816, 380], [902, 440], [816, 470]].map(([x, y]) => <Path key={x + '' + y} d={`M${x - 8} ${y + 24}V${y}Q${x} ${y - 14} ${x + 8} ${y}V${y + 24}z`} fill="#FFD9A0" />)}
      <Path d="M0 640C160 560 380 620 560 590S900 570 1080 620V760H0z" fill={c} />
      {[[90, 610, 1], [170, 624, 0.8], [440, 606, 0.9], [560, 600, 0.7]].map(([x, y, s]) => stein(x, y, s))}
      {flokk([[430, 150, 1], [520, 210, 0.7], [640, 120, 0.8], [330, 300, 0.6], [960, 170, 1]], c)}
    </G>
  );
}

function Skandinavisk({ m }: { m: boolean }) {
  const f = m ? ['#4A4437', '#5B4A3A', '#3F4A41', '#2C332D'] : ['#E3C9AF', '#CBB79A', '#A9B5A0', '#8A9A88'];
  return (
    <G>
      <Circle cx={780} cy={230} r={120} fill={m ? '#8A5F4B' : '#D9A384'} />
      <Path d="M0 470C200 380 380 420 560 460S900 500 1080 400V760H0z" fill={f[0]} />
      <Path d="M0 540C240 500 420 420 640 520S960 560 1080 510V760H0z" fill={f[1]} />
      <Path d="M0 620C260 540 480 640 700 590S980 580 1080 620V760H0z" fill={f[2]} />
      <Path d="M0 690C260 650 520 700 760 670S1000 660 1080 690V760H0z" fill={f[3]} />
      {[120, 176, 250].map((x, i) => <G key={x}><Rect x={x} y={120 + i * 30} width={14 - i * 2} height={560 - i * 20} fill={m ? '#C9C2B2' : '#FBF8F1'} />
        {[0, 1, 2, 3, 4, 5].map((k) => <Rect key={k} x={x + (k % 2 ? 0 : 5)} y={170 + i * 30 + k * 74} width={8} height={4} fill={m ? '#23231F' : '#6B6257'} />)}</G>)}
      {[[120, 130, -30], [150, 90, 20], [190, 150, 40], [236, 170, -20], [270, 210, 30], [96, 190, -60], [214, 100, 10], [290, 160, 60]].map(([x, y, v]) => <Path key={x} d={BLAD} transform={`translate(${x} ${y}) rotate(${v}) scale(1.7)`} fill={m ? '#6F7F63' : '#8FA085'} stroke={f[3]} strokeWidth={0.8} />)}
    </G>
  );
}

function Jul({ m }: { m: boolean }) {
  const r = fro(17), lys = ['#F4D58A', '#F2A65A', '#9BD1E5', '#E88F9C'];
  return (
    <G>
      {m ? <Stjerner n={110} h={440} farge="#fff" /> : null}
      <Path d="M860 90l9 26 27 1-22 16 8 26-22-15-22 15 8-26-22-16 27-1z" fill="#F4D58A" />
      <Path d="M0 500C220 400 400 480 600 430S920 420 1080 470V760H0z" fill={m ? '#2C4F63' : '#DCE8EE'} />
      <Path d={[60, 130, 210, 860, 930, 1000, 1060].map((x, i) => gran(x, 560 - (i % 2) * 14, 150 + (i % 3) * 40)).join('')} fill={m ? '#17392F' : '#5B8A76'} />
      <G transform="translate(560 470)"><Rect y={40} width={130} height={76} fill={m ? '#54352E' : '#9A6450'} /><Path d="M96 -20V10L118 28V-20z" fill={m ? '#3B2520' : '#7E4F3E'} /><Path d="M-18 48L65 -22L148 48z" fill="#fff" /><Rect x={22} y={62} width={34} height={28} fill="#FFD68A" /><Path d="M39 62V90M22 76H56" stroke={m ? '#54352E' : '#9A6450'} strokeWidth={3} /><Rect x={80} y={62} width={28} height={54} fill="#6E2433" /></G>
      <Path d="M0 610C240 540 420 600 620 580S960 560 1080 600V760H0z" fill={m ? '#CFE0E8' : '#fff'} />
      <Path d={gran(330, 660, 270)} fill={m ? '#0F2E26' : '#3F7560'} />
      {Array.from({ length: 26 }, (_, i) => { const y = 430 + r() * 215, b = (y - 390) * 0.32; return <Circle key={i} cx={330 + (r() - 0.5) * 2 * b} cy={y} r={4.5} fill={lys[i % 4]} />; })}
      <Path d="M330 372l6 16 17 1-13 10 4 17-14-9-14 9 4-17-13-10 17-1z" fill="#F4D58A" />
      <Path d="M0 680C300 630 640 700 1080 650V760H0z" fill={m ? '#E6F0F4' : '#F2F8FB'} />
    </G>
  );
}

function Retro({ m }: { m: boolean }) {
  const messing = '#D9B45A', tre = m ? '#1C1510' : '#6B4E2E';
  return (
    <G>
      <Defs><Pattern id="flis" width={60} height={30} patternUnits="userSpaceOnUse"><Path d="M0 0H60M0 15H60M0 0V15M30 15V30" stroke={m ? '#000' : '#A8946A'} strokeOpacity={m ? 0.45 : 0.4} strokeWidth={1.5} /></Pattern></Defs>
      <Rect y={150} width={1080} height={480} fill="url(#flis)" />
      <Rect width={1080} height={46} fill={tre} /><Rect y={46} width={1080} height={7} fill={messing} />
      {[60, 380, 700, 1020].map((x) => <G key={x}><Rect x={x - 11} y={53} width={22} height={600} fill={tre} /><Path d={`M${x - 11} 170Q${x - 100} 160 ${x - 116} 56M${x + 11} 170Q${x + 100} 160 ${x + 116} 56`} stroke={tre} strokeWidth={9} fill="none" /><Circle cx={x - 46} cy={96} r={17} stroke={tre} strokeWidth={6} fill="none" /><Circle cx={x + 46} cy={96} r={17} stroke={tre} strokeWidth={6} fill="none" /></G>)}
      <Path d="M540 53V120" stroke={messing} strokeWidth={9} />
      <Circle cx={540} cy={196} r={82} fill={messing} /><Circle cx={540} cy={196} r={71} fill="#FBF5E4" />
      {Array.from({ length: 12 }, (_, i) => <Line key={i} x1={540} y1={134} x2={540} y2={i % 3 ? 144 : 150} stroke="#1E1E1C" strokeWidth={i % 3 ? 3 : 6} transform={`rotate(${i * 30} 540 196)`} />)}
      <Path d="M540 196L512 160M540 196L584 156" stroke="#1E1E1C" strokeWidth={7} strokeLinecap="round" /><Circle cx={540} cy={196} r={6} fill="#A8432A" />
      <G transform="translate(140 250)"><Rect width={180} height={120} rx={6} fill="#14130F" stroke={messing} strokeWidth={4} />{[0, 1, 2].map((y) => [0, 1, 2, 3, 4, 5].map((x) => <G key={x + '' + y}><Rect x={12 + x * 26} y={12 + y * 34} width={23} height={28} rx={3} fill="#2A2822" /><Rect x={12 + x * 26} y={25.5 + y * 34} width={23} height={1.5} fill="#000" />{(x + y) % 4 ? <Rect x={18 + x * 26} y={18 + y * 34} width={11} height={16} rx={2} fill="#F3D58B" opacity={0.75} /> : null}</G>))}</G>
      <Path d="M770 560H960M770 582H960M770 604H960" stroke={m ? '#6B4A2C' : '#8A5F38'} strokeWidth={13} strokeLinecap="round" /><Path d="M796 552V650M934 552V650" stroke={tre} strokeWidth={9} />
      <Rect y={646} width={1080} height={120} fill={m ? '#3B3326' : '#A8946A'} /><Rect y={646} width={1080} height={14} fill={messing} opacity={0.8} />
    </G>
  );
}

function Mai17({ m }: { m: boolean }) {
  const flagg = ['#BA3B46', '#fff', '#1C3F7A'];
  const bue = (t: number) => 60 + Math.sin(t * Math.PI * 2 - 0.4) * 18 + Math.sin(t * Math.PI) * 60;
  const r = fro(5);
  return (
    <G>
      <Circle cx={870} cy={230} r={60} fill={m ? '#F0E6C8' : '#FFE27A'} />
      {m ? <Stjerner n={50} h={300} farge="#fff" /> : <G fill="#fff" opacity={0.9}><Path d="M330 270a34 34 0 0 1 62-18a28 28 0 0 1 44 20a22 22 0 0 1-2 44H336a24 24 0 0 1-6-46z" /><Path d="M620 230a26 26 0 0 1 48-14a22 22 0 0 1 34 16a18 18 0 0 1-2 34H624a18 18 0 0 1-4-36z" /></G>}
      <Path d={'M' + Array.from({ length: 55 }, (_, i) => `${(i / 54) * 1080} ${bue(i / 54)}`).join('L')} stroke="#fff" strokeWidth={3} fill="none" />
      {Array.from({ length: 22 }, (_, i) => { const t = (i + 0.5) / 22; return <Path key={i} d={`M${t * 1080 - 17} ${bue(t)}h34l-17 38z`} fill={flagg[i % 3]} />; })}
      <Path d="M0 520C240 400 460 520 640 460S940 420 1080 500V760H0z" fill={m ? '#1E5A44' : '#A6CF8C'} />
      <Path d="M0 620C260 540 520 620 760 570S1000 580 1080 600V760H0z" fill={m ? '#174634' : '#7DB464'} />
      {Array.from({ length: 34 }, (_, i) => <G key={i} transform={`translate(${r() * 1080} ${640 + r() * 100})`}><Circle r={5} fill={['#fff', '#FFE27A', '#8FB4EE'][i % 3]} /><Circle r={2} fill="#E0A32E" /></G>)}
      <Path d="M70 760C74 560 62 400 84 210" stroke={m ? '#D8D8CC' : '#fff'} strokeWidth={26} fill="none" /><Path d="M58 300h14M76 380h16M60 470h12M70 550h16M60 640h14" stroke="#3B3B36" strokeWidth={5} />
      <Path d="M80 260C150 230 190 240 240 280M82 230C40 200 20 210 -10 230" stroke="#6B6257" strokeWidth={6} fill="none" />
      {Array.from({ length: 46 }, (_, i) => <Path key={i} d={BLAD} transform={`translate(${20 + r() * 230} ${160 + r() * 150}) rotate(${r() * 360}) scale(1.25)`} fill={['#7DB464', '#5F9A48', '#93C873'][i % 3]} />)}
    </G>
  );
}

function Halloween({ m }: { m: boolean }) {
  const a = m ? '#2C1734' : '#7A4A6A', b = m ? '#170C20' : '#4A2A48', c = m ? '#0A0610' : '#2C1730';
  const gresskar = (x: number, y: number, s: number) => (
    <G key={x} transform={`translate(${x} ${y}) scale(${s})`}>
      <Path d="M-4 -34Q-2 -50 10 -50L12 -44Q4 -44 4 -32z" fill="#5B6B2A" />
      <Ellipse cx={-22} rx={26} ry={34} fill="#D9691A" /><Ellipse cx={22} rx={26} ry={34} fill="#D9691A" /><Ellipse rx={24} ry={37} fill="#EE8226" />
      <Path d="M-24 -8L-12 -20L-4 -6zM24 -8L12 -20L4 -6zM-26 8L-14 14L-8 8L0 15L8 8L14 14L26 8Q18 28 0 28T-26 8z" fill="#FFE08A" />
    </G>
  );
  return (
    <G>
      {m ? <Stjerner n={60} h={340} farge="#F5D7B0" /> : null}
      <Circle cx={760} cy={210} r={170} fill="#F7C46C" opacity={0.12} /><Circle cx={760} cy={210} r={112} fill="#F7D79A" /><Circle cx={724} cy={180} r={16} fill="#E8C07C" /><Circle cx={796} cy={236} r={24} fill="#E8C07C" />
      <Path d="M0 540C200 470 420 540 620 490S940 480 1080 530V760H0z" fill={a} />
      <Path d="M660 600V400L640 402L720 310L748 342V270L782 220L816 270V400L880 360L936 420H918V600z" fill={b} />
      {[[694, 430], [760, 300], [776, 440], [870, 440], [694, 510], [870, 510]].map(([x, y]) => <Rect key={x + '' + y} x={x} y={y} width={24} height={34} fill="#F7B24A" />)}
      <Path d="M210 660C214 560 190 500 210 400M208 500C160 470 140 420 100 400M206 540C260 500 280 440 330 420M212 440C230 400 220 370 250 340M130 420C120 390 100 380 90 350M290 450C320 470 340 460 370 480" stroke={c} strokeWidth={13} strokeLinecap="round" fill="none" />
      <Path d="M0 630C240 570 460 640 680 600S960 590 1080 620V760H0z" fill={c} />
      {gresskar(120, 640, 1)}{gresskar(470, 636, 1.25)}{gresskar(560, 652, 0.75)}{gresskar(980, 640, 1.05)}
      {flokk([[560, 130, 1], [470, 220, 0.7], [900, 120, 0.9], [650, 90, 0.55], [330, 160, 0.8]], c)}
      <Ellipse cx={300} cy={590} rx={360} ry={22} fill="#fff" opacity={0.08} /><Ellipse cx={820} cy={610} rx={380} ry={20} fill="#fff" opacity={0.08} />
    </G>
  );
}

const MOTIV: Record<string, (p: { m: boolean }) => React.JSX.Element> = { lokforer: Lokforer, goth: Goth, skandinavisk: Skandinavisk, jul: Jul, retro: Retro, mai17: Mai17, halloween: Halloween };

/** Bakgrunnen i temaet, i hvilken som helst størrelse */
export const Motiv = memo(function Motiv({ t, mork, b, h }: { t: Tema; mork: boolean; b: number; h: number }) {
  const [topp, bunn] = mork ? t.mork : t.lys;
  const M = MOTIV[t.id];
  const id = `bak${t.id}${mork ? 'm' : 'l'}`;
  return (
    <Svg width={b} height={h} viewBox="0 0 1080 760" preserveAspectRatio="xMidYMid slice">
      <Defs><LinearGradient id={id} x1="0" y1="0" x2="0" y2="1"><Stop offset="0" stopColor={topp} /><Stop offset="1" stopColor={bunn} /></LinearGradient></Defs>
      <Rect width={1080} height={760} fill={`url(#${id})`} />
      {M ? <M m={mork} /> : null}
    </Svg>
  );
});

/** Pynten i hver flis: bak innholdet, i kantene der det er luft */
export const Pynt = memo(function Pynt({ slag, bareKant }: { slag: PyntSlag; /** Bare snøen, blonden eller skinna langs kanten. Tegningene i hjørnet ville ligget oppå teksten. */ bareKant?: boolean }) {
  if (slag === 'ingen' || (bareKant && !['sno', 'blonde', 'skinner'].includes(slag))) return null;
  return <View pointerEvents="none" style={StyleSheet.absoluteFill}>{bareKant && slag !== 'skinner' ? tegnPynt(slag)?.props.children[0] : tegnPynt(slag)}</View>;
});
const nede = { position: 'absolute', right: 0, bottom: 0 } as const, langs = { position: 'absolute', left: 0, right: 0 } as const;
function tegnPynt(slag: PyntSlag) {
  switch (slag) {
    case 'skinner': return (
      <View style={[langs, { bottom: 0, height: 11, opacity: 0.55 }]}><Svg width="100%" height={11}><Defs><Pattern id="sville" width={18} height={11} patternUnits="userSpaceOnUse"><Rect x={4} y={1} width={8} height={9} fill="#000" fillOpacity={0.35} /></Pattern></Defs><Rect width="100%" height={11} fill="url(#sville)" /><Rect y={2.5} width="100%" height={1.8} fill="#F2C14E" /><Rect y={7} width="100%" height={1.8} fill="#F2C14E" /></Svg></View>
    );
    case 'blonde': return (
      <>
        <View style={[langs, { top: 0, height: 11 }]}><Svg width="100%" height={11}><Defs><Pattern id="blonde" width={18} height={11} patternUnits="userSpaceOnUse"><Path d="M0 0H18V2A9 8 0 0 1 0 2z" fill="#F3B6D5" fillOpacity={0.5} /><Circle cx={9} cy={4.5} r={1.7} fill="#2E2140" fillOpacity={0.6} /></Pattern></Defs><Rect width="100%" height={11} fill="url(#blonde)" /></Svg></View>
        <Svg width={96} height={96} viewBox="0 0 96 96" style={nede}><Path d="M58 22A34 34 0 1 0 86 66A29 29 0 0 1 58 22z" fill="#F3B6D5" opacity={0.16} /><Path d={HJERTE} transform="translate(78 34) scale(1.1)" fill="#F3B6D5" opacity={0.3} /></Svg>
      </>
    );
    case 'kvist': return <Svg width={110} height={110} viewBox="0 0 110 110" style={nede}><G opacity={0.17} stroke="#fff" strokeWidth={2} fill="none"><Path d="M112 104C80 96 50 70 34 26" />{[[98, 98, -110], [82, 82, 30], [72, 92, -100], [62, 66, 34], [54, 72, -80], [47, 46, 40], [36, 50, -60], [33, 22, -14]].map(([x, y, v]) => <Path key={x} d={BLAD} fill="#fff" transform={`translate(${x} ${y}) rotate(${v}) scale(1.05)`} />)}</G></Svg>;
    case 'sno': return (
      <>
        <View style={[langs, { top: 0, height: 15 }]}><Svg width="100%" height={15}><Defs><Pattern id="sno" width={132} height={15} patternUnits="userSpaceOnUse"><Path d="M0 0H132V5C122 4 119 12 110 11C101 10 98 5 88 6C78 7 76 14 66 13C56 12 54 5 44 6C35 7 32 10 24 10C14 10 10 6 0 5z" fill="#fff" fillOpacity={0.88} /></Pattern></Defs><Rect width="100%" height={15} fill="url(#sno)" /></Svg></View>
        <Svg width={92} height={92} viewBox="0 0 92 92" style={nede}><G opacity={0.16} stroke="#fff" strokeWidth={3.4} strokeLinecap="round">{[0, 60, 120, 180, 240, 300].map((v) => <Path key={v} d="M54 54V14M54 26L45 18M54 26L63 18M54 38L47 32M54 38L61 32" transform={`rotate(${v} 54 54)`} />)}</G></Svg>
      </>
    );
    case 'klaff': return (
      <View style={[StyleSheet.absoluteFill, { justifyContent: 'center' }]}><View style={{ height: 2, backgroundColor: 'rgba(0,0,0,.28)' }} /><View style={{ height: 1, backgroundColor: 'rgba(255,255,255,.08)' }} />
        <View style={{ position: 'absolute', left: -4, width: 9, height: 22, borderRadius: 3, backgroundColor: '#D9B45A' }} /><View style={{ position: 'absolute', right: -4, width: 9, height: 22, borderRadius: 3, backgroundColor: '#D9B45A' }} /></View>
    );
    case 'sloyfe': return <Svg width={44} height={44} viewBox="0 0 64 64" style={nede}><Path d="M64 6L6 64H18L64 18z" fill="#BA3B46" /><Path d="M64 18L18 64H24L64 24z" fill="#fff" /><Path d="M64 24L24 64H40L64 40z" fill="#2B55A0" /><Path d="M64 40L40 64H46L64 46z" fill="#fff" /><Path d="M64 46L46 64H58L64 58z" fill="#BA3B46" /></Svg>;
    case 'spindel': return <Svg width={96} height={96} viewBox="0 0 120 120" style={nede}><G opacity={0.24} stroke="#fff" strokeWidth={1.4} fill="none"><Path d="M120 120L10 120M120 120L20 72M120 120L52 34M120 120L86 14M120 120L120 6" />{[0.3, 0.52, 0.74, 0.95].map((k) => { const p = (x: number, y: number) => `${120 + (x - 120) * k} ${120 + (y - 120) * k}`, q = (x: number, y: number) => p(120 + (x - 120) * 0.82, 120 + (y - 120) * 0.82); return <Path key={k} d={`M${p(10, 120)}Q${q(14, 95)} ${p(20, 72)}Q${q(35, 52)} ${p(52, 34)}Q${q(68, 22)} ${p(86, 14)}Q${q(103, 8)} ${p(120, 6)}`} />; })}</G></Svg>;
    default: return null;
  }
}
