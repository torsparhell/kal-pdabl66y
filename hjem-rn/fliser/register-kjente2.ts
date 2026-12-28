import { beskjed } from './beskjed';
import { bilder } from './bilder';
import { gjestenett } from './gjestenett';
import { handle } from './handle';
import { huske } from './huske';
import { liste as egenListe } from './liste';
import { lysshow } from './lysshow';
import { nedtelling } from './nedtelling';
import { notat } from './notat';
import { profil } from './profil';
import { smarthus } from './smarthus';
import { spotify } from './spotify';
import { timer } from './timer';
import { dennedagen } from './dennedagen';
import { gjestebok } from './gjestebok';
import { himmel } from './himmel';
import { hvaskalvise } from './hvaskalvise';
import { krittavle } from './krittavle';
import { lytte } from './lytte';
import { sporsmaal } from './sporsmaal';
import { toppliste } from './toppliste';
import type { FlisType } from './typer';

export { STARTVALG } from './kjente2/verktoy';

/** Flisene i gruppa «kjente2»: de som fantes fra før, musikk, og Gjester og Moro */
export const liste: FlisType[] = [handle, huske, beskjed, bilder, smarthus, spotify, lysshow, profil, nedtelling, egenListe, notat, timer, gjestenett, gjestebok, krittavle, toppliste, sporsmaal, hvaskalvise, dennedagen, himmel, lytte];
export default liste;
