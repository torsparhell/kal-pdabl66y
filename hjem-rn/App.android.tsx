import { type ReactNode, useEffect } from 'react';
import { lagreRad, si, slettRad, useTilstand } from './bro';
import './fliser/register';
import { koble, useKobling } from './koble';
import { kobleLager } from './meny/lager';
import { Telefon } from './telefon/Telefon';

// Android (Tor 28.12.2026). Appen Hjemme for Android har ingen React Native-vegg, bare siden «Fliser til iPaden». Metro velger
// denne fila i stedet for App.tsx, så iPhone og iPad er uendret. Alt under telefon/, meny/ og fliser/ er den samme koden.

(globalThis as any).ErrorUtils?.setGlobalHandler((e: Error) => si({ type: 'feil', tekst: `${e?.message}\n${e?.stack ?? ''}` }));
kobleLager({ skriv: lagreRad, slett: slettRad });
koble();

function Kobling() { useKobling(); return null; }
/** Koden virker først når siden er tegnet med data fra appen. Uten svaret går appen tilbake til koden som fulgte med. */
function Oppe() {
  const klar = useTilstand().klar;
  useEffect(() => { if (!klar) return; const u = setTimeout(() => si({ type: 'oppe' }), 1000); return () => clearTimeout(u); }, [klar]);
  return null;
}
const lukk = () => si({ type: 'lukkSide' });
/** Sidene appen kan åpne. Noe annet: tilbake til appen, aldri en tom side. */
const SIDER: Record<string, () => ReactNode> = { fliser: () => <Telefon lukk={lukk} /> };

export default function App({ side = 'fliser' }: { side?: string }) {
  const tegn = SIDER[side];
  useEffect(() => { if (!tegn) lukk(); }, [tegn]);
  return <><Kobling />{tegn?.()}<Oppe /></>;
}
