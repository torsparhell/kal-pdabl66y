-- Løft (Tors, iPhone): «Slik stiller du det inn» fra coachen ble vist da apparatet ble lagt til, men aldri lagret i
-- databasen, så teksten forsvant ved neste henting (kontroll 22.12.2026, ko-loft-16). Kjørt 22.12.2026.
alter table public.loft_tor_utstyr add column if not exists bruk text;
