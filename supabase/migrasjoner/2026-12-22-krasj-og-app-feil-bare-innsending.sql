-- krasjrapporter og app_feil: appene sender bare inn (POST med return=minimal gjennom policyene krasj_inn og feil_inn).
-- anon og authenticated hadde alle rettigheter på tabellene (også TRUNCATE, som RLS ikke stopper). Nå: anon bare INSERT,
-- authenticated SELECT og INSERT (lesing er fortsatt bare eieren, policyen owner_all). Policyene er ikke endret.
-- Rollen kjoring: leser begge, og kan bare oppdatere app_feil (behandlet/behandling i jobben feilmeldinger).
-- Prøvd 22.12.2026 som anon og som innlogget ikke-eier i en transaksjon som ble rullet tilbake: innsending virker.
-- Tilgangene fra før: backup.config_arkiv id acl-krasj-app_feil-for-20261222.
-- Kjørt som migrasjonen krasj_og_app_feil_bare_innsending.
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'acl-krasj-app_feil-for-20261222', (select jsonb_agg(jsonb_build_object('t', c.relname, 'acl', c.relacl::text))::text from pg_class c
  where c.relnamespace = 'public'::regnamespace and c.relname in ('krasjrapporter', 'app_feil')), '2026-12-22', 1
where not exists (select 1 from backup.config_arkiv where id = 'acl-krasj-app_feil-for-20261222');
revoke all on public.krasjrapporter, public.app_feil from anon, authenticated;
grant insert on public.krasjrapporter, public.app_feil to anon;
grant select, insert on public.krasjrapporter, public.app_feil to authenticated;
revoke insert, update on public.krasjrapporter from kjoring;
revoke insert on public.app_feil from kjoring;
