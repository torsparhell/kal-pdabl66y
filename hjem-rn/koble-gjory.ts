import { be } from './bro';
import type { Kvittering } from './fliser/data';

// Gjøry på veggen: leser og lagrer rett i de felles tabellene, slik appen gjør det (e1-android). Aldri noe til Tody herfra.

type D = Record<string, any>;
const FELT = ['forfall', 'forfall_satt', 'pause_siden', 'tur'];
const rest = (metode: string, tabell: string, valg: Record<string, string>, kropp?: unknown): Promise<any> => be('rest', { metode, tabell, valg, ...(kropp === undefined ? {} : { kropp }) });
const dagen = (t: string) => { const d = new Date(t); return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`; };
const fraTody = (r: D) => typeof r.kilde === 'string' && r.kilde.startsWith('tody:');

/** Krysset av både i Tody og her, samme oppgave og dag: ett gjøremål, ikke to. Speilingen fra Tody vet ikke om det andre.
 *  To fra samme sted er to ganger på ordentlig og blir stående. */
export function slaaSammen(historikk: D[]): D[] {
  const tody = new Map<string, number>();
  for (const r of historikk) if (fraTody(r)) { const n = r.oppgave_id + dagen(r.tid); tody.set(n, (tody.get(n) ?? 0) + 1); }
  // Vår rad blir stående: den vet hvem som gjorde det, og kan angres
  const bort = new Map<string, number>();
  for (const r of historikk) if (!fraTody(r)) { const n = r.oppgave_id + dagen(r.tid); if ((bort.get(n) ?? 0) < (tody.get(n) ?? 0)) bort.set(n, (bort.get(n) ?? 0) + 1); }
  return historikk.filter((r) => { if (!fraTody(r)) return true; const n = r.oppgave_id + dagen(r.tid), v = bort.get(n) ?? 0; if (v > 0) { bort.set(n, v - 1); return false; } return true; });
}

export async function hentGjory(): Promise<D> {
  const hele = async (tabell: string, order: string) => { const ut: D[] = []; for (let i = 0; i < 40; i++) { const l = (await rest('GET', tabell, { select: '*', order, limit: '1000', offset: String(i * 1000) })) as D[]; ut.push(...l); if (l.length < 1000) break; } return ut; };
  const [personer, rom, oppgaver, historikk, oppsett] = await Promise.all([hele('gjory_personer', 'id'), hele('gjory_rom', 'rekkefolge,id'), hele('gjory_oppgaver', 'id'), hele('gjory_historikk', 'tid.desc,id'), hele('gjory_oppsett', 'id')]);
  return { personer, rom, oppgaver, historikk: slaaSammen(historikk), oppsett: oppsett[0] };
}

const endre = async (oppgave: unknown, e: unknown) => {
  const o = Object.fromEntries(Object.entries((e ?? {}) as D).filter(([k]) => FELT.includes(k)));
  if (typeof oppgave === 'string' && Object.keys(o).length) await rest('PATCH', 'gjory_oppgaver', { id: 'eq.' + oppgave }, o);
};

/** Lagrer. Kaster når det ikke gikk, så flisa går tilbake. Alt kan sendes to ganger uten å bli dobbelt. */
export async function gjoryHandling(h: string, d: D): Promise<Kvittering | null> {
  const g = (d.gjort ?? {}) as D;
  switch (h) {
    case 'gjory.gjort': {
      const start = new Date(g.tid), slutt = new Date(g.tid);
      start.setHours(0, 0, 0, 0); slutt.setHours(24, 0, 0, 0);
      // Er den alt krysset av i Tody i dag, og ikke her, er det den samme gangen
      const samme = (await rest('GET', 'gjory_historikk', { select: 'id,oppgave_id,tid,kilde', oppgave_id: 'eq.' + g.oppgave_id, tid: 'gte.' + start.toISOString(), limit: '50' })) as D[];
      const idag = samme.filter((r) => Date.parse(r.tid) < slutt.getTime() && r.id !== g.id), nTody = idag.filter(fraTody).length;
      if (nTody <= idag.length - nTody) await rest('POST', 'gjory_historikk', { on_conflict: 'id' }, { id: g.id, oppgave_id: g.oppgave_id, person: g.person, tid: g.tid, innsats: g.innsats });
      await endre(d.oppgave, d.endre);
      return { ok: true };
    }
    case 'gjory.taBort': await rest('DELETE', 'gjory_historikk', { id: 'eq.' + g.id }); await endre(d.oppgave, d.endre); return { ok: true };
    case 'gjory.endre': await endre(d.oppgave, { tur: (d.endre as D)?.tur }); return { ok: true };
    case 'gjory.hent': return { ok: true };
    default: return null;
  }
}
