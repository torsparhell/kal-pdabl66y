import { batteriene, lavt } from './hus-batterier';
import { alltidPaa, erTv, type HusEnhet, malere, navnet, svarer } from './hus-felles';
import { stell } from './hus-hermannstell';

// To ting veggen og menyen trenger fra husflisene. Ingen av dem må være på plass for at flisene skal virke.

const slag = (...s: string[]) => (hus: HusEnhet[]) => hus.filter((e) => s.includes(e.slag));
const FINN: Record<string, (hus: HusEnhet[]) => HusEnhet[]> = {
  'hus.stovsuger': slag('stovsuger'), 'hus.varme': slag('varme'), 'hus.uttak': (hus) => slag('uttak')(hus).filter((e) => !alltidPaa(e)), 'hus.lysOgUttak': slag('lys', 'uttak'), 'hus.bevegelse': slag('bevegelse'), 'hus.person': slag('person'), 'hus.lydbok': slag('lydbok'),
  'hus.tv': (hus) => hus.filter(erTv), 'hus.luft': (hus) => { const co2 = malere(hus, 'carbon_dioxide'); return co2.length ? co2 : malere(hus, 'radon'); },
};
/** Svarene til valg med `slag: 'fra'` og kilde «hus.…», regnet ut fra kilden `hus` */
export const husMulige = (kilde: string, hus: HusEnhet[]) => (FINN[kilde]?.(hus) ?? []).map((e) => ({ id: e.id, navn: navnet(e) }));

const tallet = (v: unknown, std: number) => { const n = typeof v === 'string' && v.trim() ? Number(v) : v; return typeof n === 'number' && Number.isFinite(n) ? n : std; };
/** Sant når flisa har valgt «Skjul flisa» og alt er i orden, så naboene kan bruke plassen. Flisa tegner ingenting da. */
export function husTom(type: string, hus: HusEnhet[], valg: Record<string, unknown>): boolean {
  if (valg.tom !== 'skjul') return false;
  if (type === 'batterier') { const l = batteriene(hus, valg.ladbare === true).filter(svarer); return l.length > 0 && !l.some((e) => lavt(e, tallet(valg.grense, 15))); }
  if (type === 'hermannstell') { const v = hus.find((e) => e.slag === 'stovsuger' && (!valg.enhet || e.id === valg.enhet)), l = v ? stell(hus, v, tallet(valg.grense, 10)) : []; return l.length > 0 && !l.some((x) => x.trenger); }
  return false;
}
