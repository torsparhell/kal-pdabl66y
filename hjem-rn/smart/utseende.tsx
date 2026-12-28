import type { ReactElement } from 'react';
import type { FlisProps, FlisType, Valg } from '../fliser/typer';
import { giver } from './kort';
import { brytere } from './lager';
import { SmartFlis } from './Smart';

// «Smart» som et utseende på en vanlig flis: den bytter mellom sine egne kort. Ligger klart, men tilbys først når raden
// «smart.brytere» har utseende: true (Tor 28.12.2026 kl. 12.32: begynn med ÉN Smartflis). register.ts: REGISTER.map(medSmart).

export function medSmart(t: FlisType): FlisType {
  // Bare fliser med flere ting å vise har meldt inn kort som «smart»
  const kan = () => !!giver(t.type)?.smart && brytere().utseende, Vanlig = t.Flis as (p: FlisProps) => ReactElement;
  const ekstra = { v: 'smart', navn: 'Smart' };
  return Object.defineProperty({ ...t, Flis: (p: FlisProps) => (p.valg.utseende === 'smart' && kan() ? <SmartFlis p={p} bare={t.type} /> : <Vanlig {...p} />) } as FlisType, 'valg', {
    enumerable: true,
    get: (): Valg[] => {
      if (!kan()) return t.valg;
      const har = t.valg.some((v) => v.id === 'utseende' && v.slag === 'ett');
      return har ? t.valg.map((v) => (v.id === 'utseende' && v.slag === 'ett' ? { ...v, mulige: [...v.mulige, ekstra] } : v)) : [{ id: 'utseende', navn: 'Utseende', slag: 'ett', mulige: [{ v: 'vanlig', navn: 'Vanlig' }, ekstra], standard: 'vanlig' }, ...t.valg];
    },
  });
}
