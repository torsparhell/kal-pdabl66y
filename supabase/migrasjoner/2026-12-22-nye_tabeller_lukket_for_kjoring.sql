-- Sluttkontroll 22.12.2026: nye tabeller og visninger i public er lukket for kjøringene (rollen kjoring), slik nye funksjoner er.
-- Før arvet de lesetilgang av seg selv (slik fikk kjøringene trening_navn). Tilgangen til tabellene som finnes, er uendret.
-- Trenger en kjøring en ny tabell: grant select on public.navn to kjoring; i samme migrasjon. Etter drop + create må den gis på nytt.
-- Glemmes det, føres det i kjoring_nektet, og kredittvakta melder det samme time.
alter default privileges for role postgres in schema public revoke select on tables from kjoring;
alter default privileges for role postgres in schema public revoke usage, select on sequences from kjoring;
