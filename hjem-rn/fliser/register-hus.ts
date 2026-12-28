import { batterier } from './hus-batterier';
import { hermann } from './hus-hermann';
import { hermannrekord } from './hus-hermannrekord';
import { hermannstell } from './hus-hermannstell';
import { hjemmenaa } from './hus-hjemmenaa';
import { inneluft } from './hus-inneluft';
import { liv } from './hus-liv';
import { paa } from './hus-paa';
import { plantelys } from './hus-plantelys';
import { romstov } from './hus-romstov';
import { strom } from './hus-strom';
import { tvlydbok } from './hus-tvlydbok';
import type { FlisType } from './typer';
import { varme } from './hus-varme';

/** Flisene i gruppa «hus»: alt fra Home Assistant. Kilder og handlinger står i KILDER-hus.md. */
export const liste: FlisType[] = [hermann, varme, inneluft, paa, romstov, strom, tvlydbok, hermannstell, hjemmenaa, batterier, liv, plantelys, hermannrekord];
export default liste;
