import { createContext, useContext } from 'react';
import type { FlisType } from '../fliser/typer';
import { veggvalg } from './veggvalg';

// «Rull i listene» (Tor 28.12.2026 kl. 12.46): av som standard. Bak blyanten på hver liste: Som i Innstillinger, På eller Av (`valg.rull`).

/** Settes av RNFlis for hver flis. Delen som tegner lista, spør useRull() og trenger ingen egne valg. */
export const RullCtx = createContext(false);
export const useRull = () => useContext(RullCtx);
export const rullPaa = (valg: Record<string, unknown>) => (valg.rull === 'paa' ? true : valg.rull === 'av' ? false : veggvalg().rull);

const LISTER = new Set(['gjoremal', 'handleliste', 'huskeliste', 'kalender', 'beskjeder', 'post', 'nyheter', 'bilag', 'avfall', 'penger', 'moter', 'lager.folk', 'lager.gjester', 'lager.utdora', 'lager.ferien', 'lager.printer']);
/** Har flisa en liste som kan rulles? Bare de får valget. */
export const erListe = (t: FlisType) => t.type === 'liste' || t.type === 'egen' || t.valg.some((v) => v.id === 'rull') || t.kilder.some((k) => LISTER.has(k));
