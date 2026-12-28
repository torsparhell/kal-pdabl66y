import { createContext } from 'react';
import type { Kilde } from '../fliser/data';

// To brytere for forhåndsvisninger. data.ts (useKilde) og bevegelse.tsx (useRolig) leser dem, se koble-telefon.patch.

/** Kilder som gjelder bare inne i en forhåndsvisning. De ekte dataene røres aldri. */
export const ProvCtx = createContext<Record<string, Kilde<unknown>> | null>(null);
/** Sann i lista: levende bevegelser står stille */
export const StilleCtx = createContext(false);
/** Settes av data.ts når den leser ProvCtx. Uten den vises aldri eksempler, bare navnet på flisa. */
export const kobling = { kilder: false };
