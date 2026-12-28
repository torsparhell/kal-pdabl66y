import { les } from './bro';
import type { Kvittering } from './fliser/data';
import { angreSviktet } from './meny/butikk';

// Huset: fra det flisene ber om («lyset på 40 prosent, varmt») til tjenestene i Home Assistant. Serveren har lista over hva
// som er lov (supabase/functions/hjem/hus.ts). Angre setter hver lampe slik den sto.

const sviktet = (k?: Kvittering) => { if (k && !k.ok) angreSviktet(k.feil); };
type D = Record<string, any>;
type App = (handling: string, data?: D) => Promise<Kvittering>;
const s = (v: unknown) => (typeof v === 'string' ? v : '');
let hus: D[] = [];
export const settHus = (l: D[]) => { hus = l; };
export const paaNett = () => !les().frakoblet;

const ja = (e: D) => !['off', 'unavailable', 'unknown', 'idle', 'docked', 'paused', 'standby', ''].includes(e.tilstand);
const kall = (app: App, domene: string, tjeneste: string, ider: string[], data: D = {}) => app('hus', { domene, tjeneste, data: { entity_id: ider, ...data } });
const slik = (e: D): D => ({ id: e.id, paa: ja(e), ...(ja(e) && typeof e.attr.brightness === 'number' ? { styrke: Math.round(e.attr.brightness / 2.55) } : {}), ...(ja(e) && typeof e.attr.color_temp_kelvin === 'number' ? { kelvin: e.attr.color_temp_kelvin } : ja(e) && Array.isArray(e.attr.rgb_color) ? { farge: e.attr.rgb_color } : {}) });

/** Lys med ulike innstillinger. De som skal stå likt, sendes i ett kall. */
async function lys(app: App, l: D[]): Promise<Kvittering> {
  const grupper = new Map<string, { tjeneste: string; data: D; ider: string[] }>();
  for (const x of l) {
    if (typeof x.id !== 'string') continue;
    const av = x.paa === false || x.styrke === 0, tid = typeof x.overgang === 'number' ? { transition: x.overgang } : {};
    const data = av ? tid : { ...tid, ...(typeof x.styrke === 'number' ? { brightness_pct: Math.round(x.styrke) } : {}), ...(Array.isArray(x.farge) ? { rgb_color: x.farge } : typeof x.kelvin === 'number' ? { color_temp_kelvin: Math.round(x.kelvin) } : {}), ...(x.effekt ? { effect: x.effekt } : {}) };
    const tjeneste = av ? 'turn_off' : 'turn_on', n = tjeneste + JSON.stringify(data), g = grupper.get(n);
    if (g) g.ider.push(x.id); else grupper.set(n, { tjeneste, data, ider: [x.id] });
  }
  const svar = await Promise.all([...grupper.values()].map((g) => kall(app, 'light', g.tjeneste, g.ider, g.data)));
  return svar.find((k) => !k.ok) ?? { ok: true };
}
async function medAngre(app: App, l: D[]): Promise<Kvittering> {
  const ider = new Set(l.map((x) => x.id)), for_ = hus.filter((e) => ider.has(e.id)).map(slik), k = await lys(app, l);
  return k.ok ? { ok: true, angre: () => { lys(app, for_).then(sviktet, () => angreSviktet('Huset svarte ikke')); } } : k;
}
/** Gjør noe, og gir en vei tilbake når det gikk bra */
async function gjor(p: Promise<Kvittering>, tilbake?: () => Promise<unknown>): Promise<Kvittering> {
  const k = await p;
  return k.ok ? { ok: true, ...(tilbake ? { angre: () => { tilbake().then((x) => sviktet(x as Kvittering), () => angreSviktet('Huset svarte ikke')); } } : {}) } : k;
}

export async function husHandling(h: string, d: D, app: App): Promise<Kvittering | null> {
  const lysene = () => hus.filter((e) => e.slag === 'lys' && e.tilstand !== 'unavailable'), id = s(d.id), domene = id.split('.')[0];
  switch (h) {
    case 'hus.lys': return medAngre(app, [d]);
    case 'hus.flereLys': return medAngre(app, Array.isArray(d.lys) ? d.lys : []);
    case 'hus.lysnivaa': {
      if (!hus.length) return { ok: false, feil: 'Huset er ikke hentet ennå' };
      const p = Number(d.prosent);
      // Lamper som er av, blir ikke tent av å dempe
      const med = p > 0 && p < 50 ? lysene().filter(ja) : lysene();
      return medAngre(app, med.map((e) => ({ id: e.id, paa: p > 0, styrke: p, ...(d.varmt && e.kan?.includes('kelvin') && p > 0 ? { kelvin: 2400 } : {}) })));
    }
    case 'hus.lysAv': return medAngre(app, lysene().filter(ja).map((e) => ({ id: e.id, paa: false })));
    case 'hus.scene': { const for_ = lysene().map(slik); return gjor(kall(app, 'scene', 'turn_on', [id]), () => lys(app, for_)); }
    case 'hus.varme': {
      const for_ = hus.find((x) => x.id === id)?.attr?.temperature;
      if (typeof d.modus === 'string' && d.modus !== 'off') return kall(app, 'climate', 'set_hvac_mode', [id], { hvac_mode: d.modus });
      if (typeof d.paa === 'boolean') return gjor(kall(app, 'climate', d.paa ? 'turn_on' : 'turn_off', [id]), () => kall(app, 'climate', d.paa ? 'turn_off' : 'turn_on', [id]));
      return gjor(kall(app, 'climate', 'set_temperature', [id], { temperature: d.grader }), typeof for_ === 'number' ? () => kall(app, 'climate', 'set_temperature', [id], { temperature: for_ }) : undefined);
    }
    case 'hus.uttak': if (Array.isArray(d.uttak)) {
      // Flere på én gang: samme retning i samme kall
      const sett = async (l: D[], snu: boolean) => { let ut: Kvittering = { ok: true }; for (const paa of [true, false]) for (const dom of ['switch', 'input_boolean']) { const ider = l.filter((x) => (snu ? !x.paa : !!x.paa) === paa && s(x.id).startsWith(dom + '.')).map((x) => x.id); if (ider.length) { const k = await kall(app, dom, paa ? 'turn_on' : 'turn_off', ider); if (!k.ok) ut = k; } } return ut; };
      const endres = d.uttak.filter((x: D) => { const e = hus.find((y) => y.id === x.id); return !e || ja(e) !== !!x.paa; });
      return gjor(sett(d.uttak, false), () => sett(endres, true));
    }
      return gjor(kall(app, domene, d.paa ? 'turn_on' : 'turn_off', [id]), () => kall(app, domene, d.paa ? 'turn_off' : 'turn_on', [id]));
    case 'hus.stovsug': return gjor(kall(app, 'vacuum', 'start', [id]), () => kall(app, 'vacuum', 'return_to_base', [id]));
    case 'hus.stovsuger': {
      const hjem = () => kall(app, 'vacuum', 'return_to_base', [id]);
      if (d.hva === 'nullstill') return kall(app, 'vacuum', 'nullstill', [id], { del: d.del });
      if (d.hva === 'rom') {
        const a = hus.find((x) => x.id === id)?.attr, navn = (Array.isArray(d.rom) ? d.rom : [d.rom]) as (string | number)[];
        const gitt = Array.isArray(d.romId) ? d.romId.map(Number).filter(Number.isInteger) : [];
        const ider = gitt.length ? gitt : navn.map((r) => (typeof r === 'number' ? r : a?.romId?.[(a.rom ?? []).indexOf(r)])).filter((x) => Number.isInteger(x));
        return ider.length ? gjor(kall(app, 'vacuum', 'rom', [id], { rom: ider }), hjem) : { ok: false, feil: 'Fant ikke rommet' };
      }
      const t = ({ start: 'start', hjem: 'return_to_base', pause: 'pause', finn: 'locate' } as Record<string, string>)[d.hva];
      return t ? gjor(kall(app, 'vacuum', t, [id]), d.hva === 'start' ? hjem : undefined) : { ok: false, feil: 'Finnes ikke' };
    }
    case 'hus.musikk': {
      if (d.hva === 'volum') return kall(app, 'media_player', 'volume_set', [id], { volume_level: Math.min(1, Math.max(0, Number(d.volum))) });
      if (d.hva === 'kilde') return kall(app, 'media_player', 'select_source', [id], { source: d.kilde });
      const t = ({ spill: 'media_play_pause', neste: 'media_next_track', forrige: 'media_previous_track', paa: 'turn_on', av: 'turn_off' } as Record<string, string>)[d.hva];
      return t ? kall(app, 'media_player', t, [id]) : { ok: false, feil: 'Finnes ikke' };
    }
    case 'hus.tv': return typeof d.paa === 'boolean' ? kall(app, 'media_player', d.paa ? 'turn_on' : 'turn_off', [id]) : { ok: false, feil: 'Lysstyrken på TV-en kan ikke styres herfra ennå' };
    case 'hus.lydbok': {
      const e = hus.find((x) => x.slag === 'lydbok');
      if (d.hva === 'tilbake') {
        const p = e?.attr.media_position, fra = Date.parse(s(e?.attr.media_position_updated_at));
        if (!e || typeof p !== 'number') return { ok: false, feil: 'Lydboka spiller ikke' };
        return kall(app, 'media_player', 'media_seek', [e.id], { seek_position: Math.max(0, Math.round(p + (e.tilstand === 'playing' && fra ? (Date.now() - fra) / 1000 : 0) - 30)) });
      }
      // «trykk» starter der han slapp, «stopp» husker stedet
      const t = ({ fortsett: 'trykk', pause: 'stopp', neste: 'neste' } as Record<string, string>)[d.hva];
      return t ? kall(app, 'script', 'lydbok', ['script.lydbok'], { handling: t }) : { ok: false, feil: 'Finnes ikke' };
    }
    case 'hus.tidsplan': return gjor(kall(app, 'automation', d.paa ? 'turn_on' : 'turn_off', [id]), () => kall(app, 'automation', d.paa ? 'turn_off' : 'turn_on', [id]));
    default: return null;
  }
}
