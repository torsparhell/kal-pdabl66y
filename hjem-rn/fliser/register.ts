import { bareProfil, settKatalog, settStartvalg } from '../meny/katalog';
import '../meny/maler';
import { medSmart } from '../smart/utseende';
import * as egne from './register-egne';
import * as elisabeth from './register-elisabeth';
import * as helse from './register-helse';
import * as hus from './register-hus';
import * as kjente1 from './register-kjente1';
import * as kjente2 from './register-kjente2';
import * as meny from './register-meny';
import * as nye from './register-nye';
import * as smart from './register-smart';
import type { FlisType } from './typer';

// Alle flisene, fra alle gruppene. Ny flis: legg den i registerfila til gruppa, ikke her.

/** Registerfilene har hver sin liste, uansett hva den heter. Er det flere, gjelder alle. */
const lista = (m: object): FlisType[] => { const l = Object.values(m).filter((x) => Array.isArray(x)).flat() as FlisType[]; return l.filter((t, i) => l.indexOf(t) === i); };
/** Gruppene har satt «populær» på hver sin skala. Her får den mest populære i hver gruppe det samme tallet. */
const jevn = (l: FlisType[]) => { const m = Math.max(...l.map((t) => t.populær), 0); return l.length < 5 ? l : l.map((t) => ({ ...t, populær: Math.round((t.populær / m) * 97) })); };
const alle = [smart, kjente1, kjente2, nye, hus, elisabeth, helse, egne, meny].flatMap((m) => jevn(lista(m)));

/** Finnes samme type to ganger, gjelder den første */
export const REGISTER: FlisType[] = alle.filter((t, i) => alle.findIndex((x) => x.type === t.type) === i).map((t) => (bareProfil(t) ? t : medSmart(t)));
// Elisabeths egne fliser er med, men «Legg til» viser dem først når koblingen kan hente dem (kanHentes i meny/vegg.ts)
settKatalog(REGISTER);
settStartvalg(Object.fromEntries([smart, kjente1, kjente2, nye, hus, elisabeth, helse, egne, meny].flatMap((m) => { const s = (m as { STARTVALG?: Record<string, unknown> }).STARTVALG; return s ? lista(m).map((t) => [t.type, s] as const) : []; })));
export default REGISTER;
