import { meldLoft } from '../smart/loft';
import { smart } from '../smart/Smart';
import { LOFTKORT } from './loft-kort';
import type { FlisType } from './typer';

meldLoft(LOFTKORT);
export const FLISER_SMART: FlisType[] = [smart];
