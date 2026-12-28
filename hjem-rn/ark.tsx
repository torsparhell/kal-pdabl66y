import type { Flis, Innhold } from './bro';
import { Endre } from './meny/Endre';
import { LeggTil } from './meny/LeggTil';
import { fliser } from './meny/vegg';

// Menyene ligger i meny/. Disse to navnene er for App.tsx til den er koblet om (meny/KOBLE.md); da kan fila slettes.

export function LeggTilArk({ lukk }: { lukk: () => void; paa?: Flis[]; ny?: (i: Innhold) => void; fraFor?: (id: string) => void; app?: (type: string) => void }) { return <LeggTil lukk={lukk} />; }
export function EndreArk({ id, lukk }: { id: string; lukk: () => void }) { const f = fliser().find((x) => x.id === id); return f ? <Endre f={f} lukk={lukk} /> : null; }
