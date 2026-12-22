-- Bare én kjøring vurderer en sak (feiljakt 2026-12-22-ko-edge-12): regnskap-live setter startet når den tar saken.
alter table public.regnskap_live_ko add column if not exists startet timestamptz;
