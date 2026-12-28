import { beskjed } from './beskjed';
import { bilder } from './bilder';
import { handle } from './handle';
import { huske } from './huske';
import type { FlisType } from './typer';

/** Flisene i gruppa «kjente2»: de som fantes fra før, og Gjester og Moro */
export const liste: FlisType[] = [handle, huske, beskjed, bilder];
export default liste;
