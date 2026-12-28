import { bilen } from './bilen';
import { datenight } from './datenight';
import { ferien } from './ferien';
import { folk } from './folk';
import { frikjop } from './frikjop';
import { gjester } from './gjester';
import { hentes } from './hentes';
import { hvorer } from './hvorer';
import { hvorertor } from './hvorertor';
import { kasserer } from './kasserer';
import { middag } from './middag';
import { monster } from './monster';
import { mote } from './mote';
import { nyheter } from './nyheter';
import { ossto } from './ossto';
import { platting } from './platting';
import { printer } from './printer';
import { sover } from './sover';
import { strekning } from './strekning';
import { trening } from './trening';
import { medSkala } from './nye-felles';
import type { FlisType } from './typer';
import { ukaslag } from './ukaslag';
import { utdora } from './utdora';
import { vaktdogn } from './vaktdogn';

/** De nye flisene (gruppe «nye», 28.12.2026) */
export const nyeFlistyper: FlisType[] = [vaktdogn, utdora, monster, middag, ossto, datenight, ukaslag, ferien, bilen, hvorertor, platting, nyheter, mote, trening, sover, frikjop, printer, hentes, folk, hvorer, kasserer, strekning, gjester].map((t) => ({ ...t, Flis: medSkala(t.Flis) }));
