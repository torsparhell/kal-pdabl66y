-- Tetting av databasebrukeren «kjoring» (kjøringene på API-kreditten) 22.12.2026.
-- Feiljakt fe-supabase-01 og -08, sikkerhetsgjennomgangen sik-supabase-1 (bare tilgangene) og sik-supabase-3.
-- Kjørt som migrasjonene kjoring_tetting_1_tilganger, kjoring_tetting_2_jobbmerke og kjoring_tetting_3_funn_vern.
-- Grunnlag for hva kjøringene trenger: config-radene instruks*, regnskap-ki-sjekk, fakta, arshjul, bakgrunn og hjemme-mal,
-- .github/scripts/planlagt-claude.py, CLAUDE.md, FEILJAKT.md, GJENNOMGANG.md, BYGG.md, og funksjoner som kalles fra
-- funksjoner uten security definer. Lista over de 108 funksjonene som ble trukket: backup.config_arkiv id
-- acl-kjoring-trekk-20261222. Alle tilgangene fra før: backup.config_arkiv id acl-kjoring-for-20261222.
--
-- IKKE MULIG I DATABASEN: å ta fra rollen lesing av net.http_request_queue og net._http_response. Supabase (supabase_admin)
-- har gitt dem til PUBLIC, og postgres kan ikke trekke det (prøvd 22.12: revoke gjør ingenting). Bremsen ligger derfor i
-- Edge-funksjonen kjoring-sql (setninger som nevner køen eller kjører SQL bygget som tekst, avvises og logges).
--
-- ANGRE (én linje per ting hvis en kjøring feiler på «permission denied» – se public.kjoring_nektet):
--   En tabell:      grant insert, update on public.<tabell> to kjoring;
--   En funksjon:    grant execute on function public.<funksjon>(<typer>) to kjoring;
--   Alle funksjonene: do $$ declare r record; begin for r in select p.oid::regprocedure f from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' in (select jsonb_array_elements_text(tekst::jsonb) from backup.config_arkiv where id = 'acl-kjoring-trekk-20261222') loop execute format('grant execute on function %s to kjoring', r.f); end loop; end $$;
--   Funn-vernet:    drop trigger feiljakt_funn_kjoring_vern on public.feiljakt_funn;
--   Nødbryter (alt): update kreditt_oppsett set db_bruker = 'admin' where id = 1;

-- 1. Tilgangene fra før (angre: se nederst)
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'acl-kjoring-for-20261222', jsonb_build_object(
  'tatt', now(),
  'rolle', (select to_jsonb(r) from (select rolname, rolbypassrls, rolconfig from pg_roles where rolname = 'kjoring') r),
  'tabeller', (select jsonb_agg(jsonb_build_object('t', t, 'p', p) order by t) from (
     select table_schema || '.' || table_name t, string_agg(privilege_type, ',' order by privilege_type) p
     from information_schema.role_table_grants where grantee = 'kjoring' group by 1) x),
  'kolonner', (select jsonb_agg(jsonb_build_object('k', table_schema || '.' || table_name || '.' || column_name, 'p', privilege_type))
     from information_schema.column_privileges c where grantee = 'kjoring'
     and not exists (select 1 from information_schema.role_table_grants g where g.grantee = 'kjoring' and g.table_schema = c.table_schema
       and g.table_name = c.table_name and g.privilege_type = c.privilege_type)),
  'funksjoner', (select jsonb_agg(jsonb_build_object('f', n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')',
       'secdef', p.prosecdef, 'acl', p.proacl::text) order by 1)
     from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public','innsamling','fiken','backup','arkiv') and has_function_privilege('kjoring', p.oid, 'execute')),
  'standard', (select jsonb_agg(jsonb_build_object('skjema', n.nspname, 'type', d.defaclobjtype::text, 'acl', d.defaclacl::text))
     from pg_default_acl d left join pg_namespace n on n.oid = d.defaclnamespace where d.defaclacl::text like '%kjoring%')
)::text, '2026-12-22', 1
where not exists (select 1 from backup.config_arkiv where id = 'acl-kjoring-for-20261222');

-- 2. Tabeller ingen kjøring skriver i (instruks-radene, planlagt-claude.py og dokumentene nevner dem ikke)
revoke insert, update on public.brev_planlagt, public.hjem_innstillinger, public.klokke_nokler, public.reddit_nokkel,
  public.kjoring_nektet, public.ki_grense, public.brev_push_oppsett, public.brev_push_laas, public.brev_signaturer,
  public.brev_regelpakker, public.brev_ehf_regler, public.brev_hytte_mottaker, public.mote_forslag, public.mote_forslag_svar,
  public.mote_forslag_tider, public.regnskap_fakturasending, public.regnskap_kjente_adresser, public.regnskap_epost_konto,
  public.poeng_regler, public.almanakk_oppsett, public.referat_settings, innsamling.drive_kontoer from kjoring;
revoke all on innsamling.engangskode from kjoring;

-- 3. Nye tabeller: kjøringene får lese, men ikke skrive før noen gir det uttrykkelig
alter default privileges for role postgres in schema public revoke insert, update on tables from kjoring;
alter default privileges for role postgres in schema innsamling revoke insert, update on tables from kjoring;

-- 4. Security definer-funksjoner ingen kjøring kaller (lista: backup.config_arkiv id acl-kjoring-trekk-20261222)
do $$
declare r record;
begin
  for r in select p.oid::regprocedure f, p.proacl is null or exists (select 1 from aclexplode(p.proacl) a where a.grantee = 0) via_public,
      has_function_privilege('anon', p.oid, 'execute') anon, has_function_privilege('authenticated', p.oid, 'execute') auth,
      has_function_privilege('service_role', p.oid, 'execute') sr
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname || '.' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ')' in
      (select jsonb_array_elements_text(tekst::jsonb) from backup.config_arkiv where id = 'acl-kjoring-trekk-20261222')
  loop
    if r.via_public then
      execute format('revoke execute on function %s from public', r.f);
      if r.anon then execute format('grant execute on function %s to anon', r.f); end if;
      if r.auth then execute format('grant execute on function %s to authenticated', r.f); end if;
      if r.sr then execute format('grant execute on function %s to service_role', r.f); end if;
    end if;
    execute format('revoke execute on function %s from kjoring', r.f);
  end loop;
end $$;

-- 5. Hvilken jobb en kjøring er: kjoring-sql merker hver transaksjon. Bare Edge-funksjonen kjenner beviset (rollens eget
--    databasepassord fra Vault), så Claude i kjøringen kan ikke utgi seg for en annen jobb.
create table if not exists backup.kjoring_okt (
  xid bigint primary key, pid integer not null, jobb text not null, tid timestamptz not null default now());
create or replace function public.kjoring_merk(p_jobb text, p_bevis text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if p_bevis is null or p_bevis is distinct from (select decrypted_secret from vault.decrypted_secrets where name = 'kjoring_db_passord') then
    raise exception 'kjoring_merk: feil bevis' using errcode = '42501';
  end if;
  delete from backup.kjoring_okt where tid < now() - interval '2 days';
  insert into backup.kjoring_okt (xid, pid, jobb) values (txid_current(), pg_backend_pid(), left(coalesce(p_jobb, '?'), 40))
  on conflict (xid) do update set jobb = excluded.jobb, tid = now();
end $$;
revoke all on function public.kjoring_merk(text, text) from public, anon, authenticated;
grant execute on function public.kjoring_merk(text, text) to kjoring;

-- 6. Nettkall kjøringen selv har lagt i køen i denne transaksjonen, og som ikke går til våre egne tjenester, fjernes.
--    Før slettet kjoring-sql ALLE slike rader i køen, også andre jobbers. «Våre» = rader vi ser som ennå ikke er lagret
--    (xmin i gang) – det dekker også rader lagt inn i en under-transaksjon (do-blokk med exception).
create or replace function public.kjoring_rydd_nettkall(p_egne text) returns integer
language plpgsql security definer set search_path = '' as $$
declare n integer;
begin
  with s as (delete from net.http_request_queue q
    where q.url !~ p_egne
      and pg_catalog.pg_xact_status((((pg_catalog.pg_current_xact_id()::text::bigint >> 32) << 32) + q.xmin::text::bigint)::text::xid8) = 'in progress'
    returning 1)
  select count(*) into n from s;
  return n;
end $$;
revoke all on function public.kjoring_rydd_nettkall(text) from public, anon, authenticated;
grant execute on function public.kjoring_rydd_nettkall(text) to kjoring;

-- 7. feiljakt_funn: bare jobbene som selv arbeider med kode (gjennomgang, retting, feilmeldinger) får skrive der.
--    Kjøringene som leser e-post og meldinger (innboks, kalender, brief, time, ettermiddag, avkryss m.fl.) kan dermed ikke
--    legge inn eller endre funn som retting-jobben (Bash og push) senere tar som oppdrag. Jobben kommer fra kjoring_merk.
create or replace function public.feiljakt_funn_kjoring_vern() returns trigger
language plpgsql security definer set search_path = '' as $$
declare j text;
begin
  if session_user <> 'kjoring' then return new; end if;
  select jobb into j from backup.kjoring_okt where xid = txid_current();
  if j is null or j !~ '^(gjennomgang|retting|feilmeldinger)' then
    raise exception 'Kjøringen «%» får ikke skrive i feiljakt_funn (bare gjennomgang, retting og feilmeldinger)', coalesce(j, 'ukjent')
      using errcode = '42501';
  end if;
  return new;
end $$;
revoke all on function public.feiljakt_funn_kjoring_vern() from public, anon, authenticated, kjoring;
drop trigger if exists feiljakt_funn_kjoring_vern on public.feiljakt_funn;
create trigger feiljakt_funn_kjoring_vern before insert or update on public.feiljakt_funn
  for each row execute function public.feiljakt_funn_kjoring_vern();
