import type { ReactNode } from 'react';

// Avtalen mellom flisene i denne mappa og resten av veggen (Tor 28.12.2026: «bygg absolutt alt», alle fliser i React Native).
// Én fil per flis. Flisa får data fra useKilde() og gjør ting med utfor() (data.ts), aldri rett gjennom broen.

export type Kategori = 'Jobb og reise' | 'Hjemme' | 'Oss' | 'Mat og lister' | 'Musikk og bilder' | 'Tid og vær' | 'Prosjekter' | 'Moro' | 'Gjester' | 'Penger og post';

export type FlisProps = {
  /** Flisa står inne i Smartflisa: radene kan stå tettere */
  trang?: boolean;
  id: string;
  /** Flisa i punkter, og i ruter (1–3 × 1–4) */
  bredde: number; hoyde: number; b: number; h: number;
  /** Maksimert: vis mer, ikke bare større */
  stor: boolean;
  maksimer: () => void;
  /** Valgene bak blyanten. Ukjente nøkler skal overleve. */
  valg: Record<string, unknown>;
  settValg: (endring: Record<string, unknown>) => void;
  /** Tittelen kan være slått av: start da rett på innholdet */
  visTittel: boolean;
};

export type Valg =
  | { id: string; navn: string; slag: 'ett'; mulige: { v: string; navn: string }[]; standard: string }
  | { id: string; navn: string; slag: 'bryter'; standard: boolean }
  | { id: string; navn: string; slag: 'tall'; min: number; maks: number; steg?: number; enhet?: string; standard: number }
  | { id: string; navn: string; slag: 'tekst'; hint?: string; flere?: boolean; standard?: string }
  | { id: string; navn: string; slag: 'dato' | 'bilde' | 'farge'; standard?: string }
  /** Mulighetene kommer fra en kilde: kalendere, album, lys, høyttalere */
  | { id: string; navn: string; slag: 'fra'; kilde: string; flere?: boolean };

export type FlisType = {
  type: string; navn: string; ikon: string; farge: string; under: string; kategori: Kategori;
  /** Størrelsen når den legges til */
  b: number; h: number;
  /** Rekkefølgen i «Legg til» før Tor har dratt: hvor mange av de fire agentene som foreslo den, og stjerner */
  populær: number;
  kunTor?: boolean;
  /** Post og penger: vises bare når veggen er åpen */
  kunNaer?: boolean;
  /** Kildene flisa trenger. Mangler en, viser flisa «Koble til …» i stedet for oppdiktede tall. */
  kilder: string[];
  valg: Valg[];
  Flis: (p: FlisProps) => ReactNode;
};
