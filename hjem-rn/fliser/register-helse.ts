import { helse } from './helse';
import { formen } from './helse-form';
import { hvilepuls } from './helse-puls';
import { aktivitet } from './helse-ringer';
import { skritt } from './helse-skritt';
import { sovn } from './helse-sovn';
import { vekt } from './helse-vekt';
import type { FlisType } from './typer';

/** Helseflisene (28.12.2026). Bare Tor, skjult når veggen er låst, og av til den første legges til. Se KILDER-helse.md. */
export const helseFlistyper: FlisType[] = [helse, skritt, sovn, hvilepuls, vekt, aktivitet, formen];
