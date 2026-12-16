-- Regnskap: innboks-skann prøver et bilag som feilet høyst én gang i timen (feiljakt 16.12.2026).
-- Før ble bare «feil» oppdatert ved nytt forsøk, så bilaget ble prøvd (med betalt KI-kall) ved hver kjøring i tre døgn.
-- Må kjøres før supabase/functions/innboks-skann legges ut (koden bruker kolonnen).
alter table fiken.innboks_skann add column if not exists sist_forsokt timestamptz;
