import { eDagen } from './e-dagen';
import type { PrivatFlis } from './e-felles';
import { eHard75, eReisen } from './e-hard75';
import { eLoft, eRekorder } from './e-loft';
import { eMat } from './e-mat';
import { eVaner } from './e-vaner';
import { eVann } from './e-vann';
import { gjory } from './gjory';
import { gjoryGjort } from './gjory-gjort';
import { gjoryManed } from './gjory-maned';
import { gjoryNeste } from './gjory-neste';
import { gjoryRom } from './gjory-rom';
import { gjorySiden } from './gjory-siden';
import { gjoryTur } from './gjory-tur';
import type { FlisType } from './typer';

/** Gjøry er felles for begge. De ligger bare i «Legg til»; ingenting legges på veggen av seg selv. */
export const gjoryFlistyper: FlisType[] = [gjory, gjoryNeste, gjoryManed, gjoryTur, gjoryRom, gjoryGjort, gjorySiden];
/** Elisabeths egne. Vises bare i «Legg til» og på veggen når profilen hennes er åpen. */
export const privateFlistyper: PrivatFlis[] = [eDagen, eVaner, eVann, eHard75, eReisen, eLoft, eRekorder, eMat];
export const elisabethFlistyper: FlisType[] = [...gjoryFlistyper, ...privateFlistyper];
