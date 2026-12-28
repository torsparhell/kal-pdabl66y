import { Animated, View } from 'react-native';
import Svg, { Circle, Ellipse, Line, Path } from 'react-native-svg';
import { useRolig } from '../bevegelse';
import { attr, type HusEnhet, maalt, svarer, SVARER_IKKE, tekstAttr, tidspunkt, tilhorer, usePuls } from './hus-felles';

// Støvsugeren: tilstander og feil på norsk, rommene, turene, og tegningen av ham. Brukes av de fire Hermann-flisene.

export type Stemning = 'glad' | 'jobber' | 'sover' | 'bekymret';
export type Stov = {
  slag: 'gaar' | 'hjem' | 'pause' | 'klar' | 'feil' | 'borte'; ord: string;
  /** Hva han kan gjøre når noe er galt */
  raad?: string; stemning: Stemning; rom?: string; andel?: number; batteri?: number; sist?: number; lader: boolean;
};
const kode = (v?: string) => (v ?? '').trim().toLowerCase().replace(/[\s-]+/g, '_');

/** Det nøyaktige han holder på med. Står koden ikke her, vises den vanlige tilstanden, aldri koden. */
const GJOR: Record<string, string> = {
  sweeping: 'Støvsuger', cleaning: 'Støvsuger', mopping: 'Mopper', sweeping_and_mopping: 'Støvsuger og mopper', second_cleaning: 'Tar en runde til', spot_cleaning: 'Tar en flekk', extra_cleaning: 'Tar litt ekstra', initial_deep_cleaning: 'Vasker grundig',
  washing: 'Vasker moppen', drying: 'Tørker moppen', auto_emptying: 'Tømmer støvet', emptying: 'Tømmer støvet', station_cleaning: 'Vasker stasjonen', dust_bag_drying: 'Tørker støvposen', draining: 'Tømmer vannet', auto_water_draining: 'Tømmer vannet', clean_add_water: 'Fyller vann', water_check: 'Sjekker vannet',
  returning: 'På vei hjem', returning_to_wash: 'Skal vaske moppen', returning_auto_empty: 'Skal tømme støvet', returning_to_drain: 'Skal tømme vannet', returning_install_mop: 'Henter moppen', returning_remove_mop: 'Setter fra seg moppen', changing_mop: 'Bytter mopp',
  charging: 'Lader', smart_charging: 'Lader', charging_completed: 'Klar', docked: 'Klar', idle: 'Klar', waiting_for_task: 'Klar', paused: 'Pause', washing_paused: 'Pause', upgrading: 'Oppdaterer seg', building: 'Lager kart', sanitizing: 'Renser moppen', sanitizing_with_dry: 'Renser moppen', floor_maintaining: 'Steller gulvet', remote_control: 'Fjernstyres',
};
const FAST: [string, string] = ['Sitter fast', 'Løft ham fri og trykk Fortsett'], SENSOR: [string, string] = ['Ser dårlig', 'Tørk av sensorene under og foran'], STASJON: [string, string] = ['Stasjonen må ses på', 'Sjekk vanntankene og brettet i stasjonen'], INNI: [string, string] = ['Noe er galt inni ham', 'Slå ham av og på. Hjelper det ikke, trenger han service'];
/** Feil vi ikke kjenner: si det rett ut, ikke gjett */
const UKJENT: [string, string] = ['Trenger hjelp', 'Se hva som står i støvsugerappen'];
const FEIL: [RegExp, [string, string]][] = [
  [/stuck_on_pet/, ['Et dyr er i veien', 'Han venter til det er fritt']],
  [/stuck_on_curtain/, ['Sitter fast i gardinen', 'Løft gardinen og trykk Fortsett']],
  [/stuck_on_(threshold|ramp)/, ['Sitter fast på terskelen', FAST[1]]],
  [/stuck_on_carpet|^carpet$/, ['Sitter fast på teppet', FAST[1]]],
  [/slippery/, ['Sklir på gulvet', 'Tørk opp det våte og trykk Fortsett']],
  [/robot_stuck|^blocked|route|suffocate|leg_stuck|passage|hidden_room/, FAST],
  [/^(drop|cliff|drop_repeat|gesture|move)$/, ['Står i lufta eller på kanten', 'Sett ham på flatt gulv og trykk Fortsett']],
  [/bumper/, ['Støtfangeren henger', 'Dunk lett foran på ham']],
  [/^side_brush$/, ['Sidebørsten er fast', 'Ta bort hår og tråd fra sidebørsten']], [/^brush$/, ['Børsten er fast', 'Ta bort hår og tråd fra børsten']],
  [/wheel|whell/, ['Hjulet er fast', 'Ta bort hår og smårusk fra hjulene']],
  [/filter/, ['Filteret er tett', 'Bank ut eller bytt filteret']], [/^fan/, ['Suget er svakt', 'Tøm støvet og sjekk filteret']],
  [/dust_bag_full/, ['Støvposen er full', 'Bytt støvposen i stasjonen']],
  [/^(box_full|bin_full)$/, ['Støvbeholderen er full', 'Tøm støvbeholderen']], [/^(no_box|bin_open)$/, ['Støvbeholderen mangler', 'Sett inn støvbeholderen til det klikker']],
  [/dirty_(water_)?tank/, ['Skittentanken må tømmes', 'Tøm tanken og sett den på plass']],
  [/^no_tank_box$/, ['Vanntanken mangler', 'Sett vanntanken på plass']], [/^(water_box_empty|onboard_water_tank_empty|water_tank_dry|water_tank|clean_tank_level|water_pump)$/, ['Trenger vann', 'Fyll rentvannstanken']],
  [/mop/, ['Moppen må ses på', 'Sjekk at moppen sitter riktig']],
  [/no_go_zone|restricted/, ['Står på et sted han ikke får kjøre', 'Bær ham ut og trykk Fortsett']],
  [/charger_get|return_to_charge|dock_error|station_disconnected/, ['Finner ikke stasjonen', 'Sjekk at den har strøm og at det er fritt foran']], [/charge/, ['Får ikke strøm', 'Sjekk støpselet, og sett ham i laderen']], [/battery/, ['Lite batteri', 'Sett ham i laderen']],
  [/strong_magnet/, ['En magnet forstyrrer', 'Flytt ham bort fra magneten']],
  [/^(heart|rtc|p3v3|xv7001|bmi055.*|auto_key_trig|internal_error|left_magnet|right_magnet|.*malfunction)$/, INNI],
  [/washboard|drainage|wash_failed|self_test/, STASJON],
  [/optical|flow|camera|infrared|lds|laser|ultrasonic|edge/, SENSOR],
];
export function feilen(e?: HusEnhet): [string, string] | undefined {
  if (!svarer(e)) return undefined;
  const k = kode(e.tilstand);
  if (['no_error', 'no_warning', 'ok', '0'].includes(k)) return undefined;
  return FEIL.find(([r]) => r.test(k))?.[1] ?? UKJENT;
}

export function stov(hus: HusEnhet[], v: HusEnhet): Stov {
  const del = (n: string) => tilhorer(hus, v, n), batteri = maalt(del('battery_level')) ?? attr(v, 'battery_level');
  const felles = { batteri: svarer(v) ? batteri : undefined, sist: sistTur(hus, v), lader: false };
  if (!svarer(v)) return { ...felles, slag: 'borte', ord: SVARER_IKKE, stemning: 'sover' };
  const t = kode(v.tilstand), naa = kode(svarer(del('state')) ? del('state')!.tilstand : ''), f = feilen(del('error'));
  if (t === 'error' || (f && t !== 'cleaning' && t !== 'docked')) { const [ord, raad] = f ?? UKJENT; return { ...felles, slag: 'feil', ord, raad, stemning: 'bekymret' }; }
  const r = del('current_room'), rom = svarer(r) ? romnavn(r.tilstand) : undefined, framdrift = maalt(del('cleaning_progress'));
  if (t === 'cleaning') return { ...felles, slag: 'gaar', ord: GJOR[naa] && !['Klar', 'Lader', 'Pause'].includes(GJOR[naa]) ? GJOR[naa] : 'Støvsuger', stemning: 'jobber', rom, andel: framdrift === undefined ? undefined : framdrift / 100 };
  if (t === 'returning') return { ...felles, slag: 'hjem', ord: naa.startsWith('returning') && GJOR[naa] ? GJOR[naa] : 'På vei hjem', stemning: 'jobber' };
  if (t === 'paused') return { ...felles, slag: 'pause', ord: 'Pause', stemning: 'glad', rom, andel: framdrift ? framdrift / 100 : undefined };
  const lader = /charging$/.test(naa), sover = t === 'docked';
  return { ...felles, slag: 'klar', lader, ord: f ? f[0] : GJOR[naa] ?? 'Klar', raad: f?.[1], stemning: f ? 'bekymret' : sover ? 'sover' : 'glad' };
}

// ---------- Rommene ----------
export type Rom = { id: string; navn: string };
export const romnavn = (n: string) => { const t = n.trim().replace(/^room (\d+)$/i, 'Rom $1').replace(/_/g, ' '); return t.charAt(0).toUpperCase() + t.slice(1); };
/** `attr.rom` er en liste med navn eller {id, navn}. `attr.rooms` er slik støvsugeren selv gir dem, ett kart om gangen. */
export function rommene(v?: HusEnhet): Rom[] {
  const a = v?.attr ?? {}, kart = a.rooms && typeof a.rooms === 'object' && !Array.isArray(a.rooms) ? (a.rooms as Record<string, unknown>) : undefined;
  const valgtKart = typeof a.selected_map === 'string' ? kart?.[a.selected_map] : undefined;
  const raa = Array.isArray(a.rom) ? a.rom : Array.isArray(a.rooms) ? a.rooms : (valgtKart ?? (kart ? Object.values(kart)[0] : undefined));
  if (!Array.isArray(raa)) return [];
  return raa.flatMap((r: any): Rom[] => {
    const navn = typeof r === 'string' ? r : r?.navn ?? r?.name, id = typeof r === 'object' && r ? r.id : undefined;
    return typeof navn === 'string' && navn.trim() ? [{ id: String(id ?? navn), navn: romnavn(navn) }] : [];
  });
}
/** Det broen trenger for å støvsuge rom: id-ene fra støvsugeren, og navnene */
export const romKall = (v: HusEnhet, rom: Rom[]) => ({ id: v.id, hva: 'rom', rom: rom.map((r) => r.navn), romId: rom.map((r) => r.id) });

// ---------- Turene ----------
export type Tur = { tid: number; min?: number; m2?: number; hel?: boolean };
const forsteTall = (x: unknown) => { const n = typeof x === 'number' ? x : typeof x === 'string' ? parseFloat(x.replace(',', '.')) : NaN; return Number.isFinite(n) ? n : undefined; };
/** Turene, nyeste først. Støvsugeren gir dem som attributter med dato som navn. */
export function turer(hus: HusEnhet[], v?: HusEnhet): Tur[] {
  const h = tilhorer(hus, v, 'cleaning_history');
  if (!h) return [];
  return Object.values(h.attr ?? {}).flatMap((x: any): Tur[] => { const tid = x && typeof x === 'object' ? tidspunkt(x.timestamp) : undefined; return tid ? [{ tid, min: forsteTall(x.cleaning_time), m2: forsteTall(x.cleaned_area), hel: typeof x.completed === 'boolean' ? x.completed : undefined }] : []; }).sort((a, b) => b.tid - a.tid);
}
export function sistTur(hus: HusEnhet[], v?: HusEnhet) {
  const h = tilhorer(hus, v, 'cleaning_history');
  return turer(hus, v)[0]?.tid ?? (svarer(h) ? tidspunkt(h.tilstand) : undefined) ?? tidspunkt(tekstAttr(v, 'sist'));
}

// ---------- Tegningen ----------
/** Ham selv, sett ovenfra, med øyne. Han rusler når han jobber og sover i laderen. */
export function Robot({ str, stemning, gaar }: { str: number; stemning: Stemning; gaar?: boolean }) {
  const rolig = useRolig(), gang = usePuls(!!gaar && !rolig, 900), pust = usePuls(stemning === 'sover' && !rolig, 2400);
  const mork = '#28323C', kinn = '#FFB9A8';
  return (
    <View style={{ width: str, height: str }}>
      <Animated.View style={{ width: str, height: str, transform: gaar ? [{ translateX: gang.interpolate({ inputRange: [0, 1], outputRange: [-str * 0.035, str * 0.035] }) }, { rotate: gang.interpolate({ inputRange: [0, 1], outputRange: ['-4deg', '4deg'] }) }] : [{ scale: pust.interpolate({ inputRange: [0, 1], outputRange: [1, 1.025] }) }] }}>
        <Svg width={str} height={str} viewBox="0 0 120 120">
          {[[-14, 10], [4, 16], [-4, -8]].map(([x, y], i) => <Line key={i} x1={24} y1={96} x2={24 + x} y2={96 + y} stroke="#FFD27A" strokeWidth={4} strokeLinecap="round" />)}
          <Circle cx={60} cy={62} r={53} fill="rgba(0,0,0,.18)" />
          <Circle cx={60} cy={59} r={53} fill="#F5F7F9" />
          <Path d="M12 74a50 50 0 0 0 96 0" stroke="#C9D2DA" strokeWidth={6} strokeLinecap="round" fill="none" />
          <Circle cx={60} cy={31} r={16} fill="#D5DDE4" /><Circle cx={60} cy={31} r={9} fill={mork} /><Circle cx={60} cy={31} r={3.4} fill={stemning === 'bekymret' ? '#FFB340' : stemning === 'sover' ? '#7FA8C9' : '#5BE08A'} />
          {stemning === 'sover' ? <><Path d="M33 66q8 7 16 0M71 66q8 7 16 0" stroke={mork} strokeWidth={4.5} strokeLinecap="round" fill="none" /><Ellipse cx={60} cy={82} rx={4} ry={3} fill={mork} /></>
            : <><Ellipse cx={42} cy={64} rx={7} ry={9} fill={mork} /><Ellipse cx={78} cy={64} rx={7} ry={9} fill={mork} /><Circle cx={44.5} cy={60.5} r={2.6} fill="#fff" /><Circle cx={80.5} cy={60.5} r={2.6} fill="#fff" />
              {stemning === 'bekymret' ? <Path d="M31 53l17-6M89 53l-17-6M50 86q10-8 20 0" stroke={mork} strokeWidth={4.5} strokeLinecap="round" fill="none" /> : <Path d="M49 79q11 10 22 0" stroke={mork} strokeWidth={4.5} strokeLinecap="round" fill="none" />}</>}
          <Circle cx={29} cy={77} r={5} fill={kinn} opacity={0.7} /><Circle cx={91} cy={77} r={5} fill={kinn} opacity={0.7} />
        </Svg>
      </Animated.View>
    </View>
  );
}
/** Sporet etter ham, svakt bak innholdet */
export const Spor = () => <Svg width="100%" height="100%" viewBox="0 0 350 170" preserveAspectRatio="xMaxYMid slice"><Path d="M-10 150H300a26 26 0 0 0 0-52H140a26 26 0 0 1 0-52H370" stroke="#fff" strokeOpacity={0.07} strokeWidth={34} fill="none" strokeLinecap="round" /></Svg>;
