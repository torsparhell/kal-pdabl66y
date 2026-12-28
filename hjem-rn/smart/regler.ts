import type { Vakt } from '../fliser/data';
import { klokke, mellom, minutter } from './regi/regi';

// De samme reglene som i Swift (hjem-ios/Hjem/SmartRegler.swift): samme navn, samme oppsett, samme svar. Endres den ene, endres begge.

export type Naar = 'vakt' | 'spiller' | 'liste' | 'tid' | 'alltid';
export type SmartRegel = { id: string; flis: string; naar: Naar; timer?: number; fra?: string; til?: string };
export type SmartOppsett = { regler: SmartRegel[]; ellers: string };
export type SmartTilstand = { naa: number; vakter: Pick<Vakt, 'start' | 'slutt'>[]; spiller: boolean; antall: Record<string, number> };

export const TIMEVALG = [6, 12, 24, 48, 72];
/** Reglene som passer for en flistype. Den første er standarden. */
export const naarFor = (flis: string): Naar[] => (flis === 'jobb' ? ['vakt', 'tid', 'alltid'] : flis === 'spotify' ? ['spiller', 'tid', 'alltid'] : ['handle', 'huske', 'beskjed'].includes(flis) ? ['liste', 'tid', 'alltid'] : ['tid', 'alltid']);
export const medStandard = (r: SmartRegel): SmartRegel => (r.naar === 'vakt' ? { ...r, timer: r.timer ?? 48 } : r.naar === 'tid' ? { ...r, fra: r.fra ?? '06:00', til: r.til ?? '09:00' } : r);
export const STANDARD: SmartOppsett = { regler: [{ id: 'jobb', flis: 'jobb', naar: 'vakt', timer: 48 }, { id: 'spotify', flis: 'spotify', naar: 'spiller' }, { id: 'handle', flis: 'handle', naar: 'liste' }], ellers: 'bilder' };

export function regeltekst(r: SmartRegel): string {
  switch (r.naar) {
    case 'vakt': return `Fra ${r.timer ?? 48} timer før vakt, til den starter`;
    case 'spiller': return 'Når noe spilles';
    case 'liste': return r.flis === 'beskjed' ? 'Når det er en ny beskjed' : 'Når det står noe på den';
    case 'tid': return `Fra ${r.fra ?? '06:00'} til ${r.til ?? '09:00'}`;
    case 'alltid': return 'Alltid';
  }
}
/** Hvorfor den vises, til ham */
export function regelgrunn(r: SmartRegel, navn: string): string {
  switch (r.naar) {
    case 'vakt': return 'Du skal snart på vakt.';
    case 'spiller': return 'Det spilles musikk.';
    case 'liste': return r.flis === 'beskjed' ? 'Det er en ny beskjed.' : `Det står noe på ${navn.toLowerCase()}.`;
    case 'tid': return `Du har valgt ${navn} fra ${r.fra} til ${r.til}.`;
    case 'alltid': return `Du har valgt at ${navn} alltid kan vises.`;
  }
}

export function passer(r: SmartRegel, t: SmartTilstand): boolean {
  switch (r.naar) {
    case 'alltid': return true;
    case 'spiller': return t.spiller;
    case 'liste': return (t.antall[r.flis] ?? 0) > 0;
    case 'vakt': {
      // Er han på jobb nå, vises noe annet, også når den neste vakta er nær
      if (t.vakter.some((v) => v.start <= t.naa && t.naa < v.slutt)) return false;
      const neste = Math.min(...t.vakter.map((v) => v.start).filter((s) => s > t.naa));
      return Number.isFinite(neste) && neste - t.naa <= (r.timer ?? 48) * 3600000;
    }
    case 'tid': { const fra = klokke(r.fra), til = klokke(r.til), d = new Date(t.naa); return !!fra && !!til && minutter(fra) !== minutter(til) && mellom(fra, til, d.getHours() * 60 + d.getMinutes()); }
  }
}
/** Tåler det som måtte stå i raden: en ukjent regel faller bort, resten virker */
export function lesOppsett(raa: unknown): SmartOppsett {
  const o = raa as SmartOppsett | null;
  if (!o || typeof o !== 'object' || !Array.isArray(o.regler)) return STANDARD;
  const regler = o.regler.filter((r) => r && typeof r.id === 'string' && typeof r.flis === 'string' && ['vakt', 'spiller', 'liste', 'tid', 'alltid'].includes(r.naar)).map(medStandard);
  return { regler, ellers: typeof o.ellers === 'string' ? o.ellers : STANDARD.ellers };
}
