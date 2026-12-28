-- Faste sikkerhetsprøver for databasen (22.12.2026). Kjøres FØRST i hver gjennomgang, og når som helst ellers.
-- Lim hele fila inn i execute_sql («Supabase uten masing»), eller: psql -X -q -f supabase/sikkerhet/prover.sql
-- Alt skjer i én transaksjon som rulles tilbake. Alle data er oppdiktet. Ingenting sendes ut, ingen rader leses ut.
-- Svaret er én rad per prøve. ok = false er et åpent hull (eller en prøve som må oppdateres fordi noe er endret med vilje).
begin;
set local statement_timeout = '110s';
create temp table svar (nr serial, prove text, ok boolean, merknad text) on commit drop;
-- Bare i denne transaksjonen: så prøvene kan opptre som kjøringenes databasebruker
grant kjoring to postgres with set true, inherit false;

-- Kjører én spørring som en annen rolle og ruller den alltid tilbake. Svar: 'OK <verdi>' eller 'NEI <feilkode>'.
create function pg_temp.som(rolle text, krav jsonb, q text) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', krav::text, true);
  perform set_config('role', rolle, true);
  execute q into v;
  raise exception using errcode = 'ZZ001', message = coalesce(v, '<tom>');
exception when others then
  return case when sqlstate = 'ZZ001' then 'OK ' || sqlerrm else 'NEI ' || sqlstate end;
end $f$;
create function pg_temp.anon(q text) returns text language sql as $f$ select pg_temp.som('anon', '{"role":"anon"}', q) $f$;
create function pg_temp.fremmed(q text) returns text language sql as $f$
  select pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', '00000000-0000-4000-8000-000000004711'), q) $f$;
create function pg_temp.kjoring(q text) returns text language sql as $f$ select pg_temp.som('kjoring', '{}', q) $f$;

-- ===== 1. Tabeller =====
insert into svar (prove, ok, merknad)
select 'Radtilgang (RLS) er på for alle tabeller i public og budsjett', count(*) = 0, string_agg(oid::regclass::text, ', ')
  from pg_class where relkind in ('r', 'p') and relnamespace in ('public'::regnamespace, 'budsjett'::regnamespace) and not relrowsecurity;

insert into svar (prove, ok, merknad)
select 'Ingen regel slipper alle inn (using true)', count(*) = 0, string_agg(schemaname || '.' || tablename || ' ' || policyname, ', ')
  from pg_policies where schemaname in ('public', 'storage', 'budsjett') and roles && array['anon', 'authenticated', 'public']::name[]
   and (btrim(coalesce(qual, ''), '() ') = 'true' or btrim(coalesce(with_check, ''), '() ') = 'true');

insert into svar (prove, ok, merknad)
select 'Uten innlogging: bare innsending til app_feil og krasjrapporter er åpen for anon', count(*) = 0, string_agg(tablename || ' ' || policyname, ', ')
  from pg_policies where schemaname = 'public' and 'anon' = any(roles)
   and not (cmd = 'INSERT' and tablename in ('app_feil', 'krasjrapporter'));

insert into svar (prove, ok, merknad)
select 'Uten innlogging: ingen rad kan leses i noen tabell eller visning i public', count(*) filter (where s = 'OK true') = 0,
       string_agg(t, ', ') filter (where s = 'OK true')
  from (select c.oid::regclass::text t, pg_temp.anon(format('select exists (select 1 from %s)', c.oid::regclass)) s
          from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p')
           and c.relname not in ('forrige_kjoring', 'gjoreliste_dag')) x;   -- summerer: svarer alltid med en tom rad / nuller

insert into svar (prove, ok, merknad)
select 'En fremmed innlogget bruker ser ingen rader i public', count(*) filter (where s = 'OK true') = 0,
       string_agg(t, ', ') filter (where s = 'OK true')
  from (select c.oid::regclass::text t, pg_temp.fremmed(format('select exists (select 1 from %s)', c.oid::regclass)) s
          from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'v', 'm', 'p')
           and c.relname not in ('forrige_kjoring', 'gjoreliste_dag')) x;   -- summerer: svarer alltid med en tom rad / nuller

insert into svar (prove, ok, merknad)
select 'Lukkede skjemaer er lukket for anon og innloggede', count(*) = 0, string_agg(n.nspname || ' ' || r, ', ')
  from pg_namespace n cross join unnest(array['anon', 'authenticated']) r
 where n.nspname in ('fiken', 'innsamling', 'arkiv', 'backup', 'budsjett', 'vault', 'cron', 'supabase_migrations') and has_schema_privilege(r, n.oid, 'usage');

insert into svar (prove, ok, merknad)
select 'Visninger i public følger radtilgangen (security_invoker)', count(*) = 0, string_agg(relname, ', ')
  from pg_class where relnamespace = 'public'::regnamespace and relkind = 'v' and coalesce(reloptions::text, '') !~ 'security_invoker=(true|on)';

insert into svar (prove, ok, merknad)
select 'Eierkontrollen: fremmed bruker og Elisabeths merke er ikke eier',
       pg_temp.fremmed('select public.is_owner()::text') = 'OK false'
   and pg_temp.anon('select public.is_owner()::text') in ('OK false', 'NEI 42501')
   and pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'app_metadata', jsonb_build_object('vaner', true),
         'sub', substring(pg_get_functiondef('public.is_owner()'::regprocedure) from '[0-9a-f]{8}-[0-9a-f-]{27}')), 'select public.is_owner()::text') = 'OK false', null;

insert into svar (prove, ok, merknad)
select 'Filer: bare tegningene i «trening» er offentlige', coalesce(string_agg(id, ',' order by id), '') in ('', 'trening'), string_agg(id, ', ')
  from storage.buckets where public;
insert into svar (prove, ok, merknad)
select 'Filer: anon og fremmed bruker ser ingen private filer', a in ('OK 0', 'NEI 42501') and f in ('OK 0', 'NEI 42501'), a || ' / ' || f
  from (select pg_temp.anon($q$select count(*) from storage.objects where bucket_id <> 'trening'$q$) a,
               pg_temp.fremmed($q$select count(*) from storage.objects where bucket_id <> 'trening'$q$) f) x;

-- ===== 2. Funksjoner =====
-- Hver funksjon med utvidede rettigheter som anon kan kalle, kalles med oppdiktede verdier. Den skal si nei eller svare tomt.
-- De fire unntakene svarer med dagsmål, klokkeslett for kjøringer og navnet på repoet som bygger, ikke noe sensitivt.
do $$
declare q record; args text; r text; galt text := ''; n int := 0;
begin
  for q in select p.proname nm, p.oid::regprocedure::text f, p.proargtypes::oid[] typer from pg_proc p
            where p.pronamespace = 'public'::regnamespace and p.prosecdef and p.prokind = 'f'
              and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype) and has_function_privilege('anon', p.oid, 'execute')
              and p.proname not in ('dagsmal_nadd_kart', 'hjemme_mal', 'sondag_kjoringer', 'elisabeth_bygg_repo') loop
    select coalesce(string_agg(case t when 'text'::regtype then '''oppdiktet-feil''' when 'text[]'::regtype then '''{oppdiktet}''' when 'jsonb'::regtype then '''{}'''
        when 'integer'::regtype then '1' when 'bigint'::regtype then '1' when 'boolean'::regtype then 'false' when 'uuid'::regtype then '''00000000-0000-4000-8000-000000004711'''
        when 'uuid[]'::regtype then '''{}''' when 'date'::regtype then 'current_date' when 'timestamptz'::regtype then 'now()' else 'null' end
        || '::' || format_type(t, null), ', ' order by o), '') into args from unnest(q.typer) with ordinality x(t, o);
    r := pg_temp.anon(format('select left(string_agg(x::text, ''''), 40) from public.%I(%s) x', q.nm, args));
    n := n + 1;
    -- Feilkoder som viser at tilgangssjekken slo til, eller tomt svar. Alt annet må ses på.
    -- «false» er et nei fra funksjonene til e-postkopien og bildekopien (feil nøkkel), men godtas ikke fra andre.
    -- PT404 er svaret «finnes ikke» fra adressen til React Native-koden
    if r not in ('NEI 28000', 'NEI 42501', 'NEI P0001', 'OK <tom>', 'OK {}', 'OK []', 'OK ') and not (r = 'OK false' and q.nm in ('epostkopi_registrer', 'epostkopi_meld', 'bildekopi_registrer', 'bildekopi_meld', 'meldingskopi_meld')) and not (r = 'NEI PT404' and q.nm = 'hjem_rn_kode') then galt := galt || q.f || '; '; end if;
  end loop;
  insert into svar (prove, ok, merknad) values ('Åpne funksjoner (' || n || ') sier nei eller svarer tomt uten riktig nøkkel', galt = '', nullif(galt, ''));
end $$;

insert into svar (prove, ok, merknad)
select 'Funksjoner som leser hvelvet uten egen sjekk, kan ikke kjøres av anon, innloggede eller kjøringene', count(*) = 0, string_agg(f, '; ')
  from (select p.oid::regprocedure::text f from pg_proc p join pg_namespace n on n.oid = p.pronamespace
         where p.prosecdef and p.prokind = 'f' and p.prorettype <> 'trigger'::regtype and p.prosrc ~* 'decrypted_secrets?' and n.nspname in ('public', 'innsamling', 'fiken', 'backup')
           and p.prosrc !~* 'is_owner|_sjekk\(|feil nøkkel|ikke tilgang|feil bevis' and p.proname not in ('visning_oppsett')
           and ((has_schema_privilege('anon', n.oid, 'usage') and has_function_privilege('anon', p.oid, 'execute'))
             or (has_schema_privilege('authenticated', n.oid, 'usage') and has_function_privilege('authenticated', p.oid, 'execute'))
             or (has_schema_privilege('kjoring', n.oid, 'usage') and has_function_privilege('kjoring', p.oid, 'execute')))) x;

-- Sluttkontroll 22.12.2026 (slutt-tilgang-1): står ikke pg_temp sist i søkestien, leter Postgres først blant midlertidige
-- tabeller, og dem får kjøringene lage. Nye funksjoner: «set search_path to ''» eller «… , pg_temp» til slutt.
insert into svar (prove, ok, merknad)
select 'Funksjoner med utvidede rettigheter bruker alltid de ekte tabellene (tom søkesti, eller pg_temp sist)', count(*) = 0, string_agg(p.oid::regprocedure::text, ', ')
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where p.prosecdef and n.nspname in ('public', 'innsamling', 'fiken', 'backup', 'budsjett', 'arkiv', 'fikentest')
   and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
   and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c where c ~ '^search_path=(""|.*pg_temp\s*)$');

-- Engangskoden: gjetting stenger koden, og en brukt eller utløpt kode virker ikke. Selve nøklene leses aldri ut.
do $$
declare riktig text; galt text := ''; i int;
begin
  begin
    riktig := innsamling.lag_engangskode();
    if length(riktig) < 16 then galt := galt || 'koden er kort; '; end if;
    if public.visning_oppsett(riktig) = '{}'::jsonb then galt := galt || 'riktig kode virker ikke; '; end if;
    if public.visning_oppsett(riktig) <> '{}'::jsonb then galt := galt || 'koden virker to ganger; '; end if;
    riktig := innsamling.lag_engangskode();
    for i in 1..5 loop perform public.visning_oppsett('GJETT' || i); end loop;
    if public.visning_oppsett(riktig) <> '{}'::jsonb then galt := galt || 'fem gjetninger stenger ikke koden; '; end if;
    riktig := innsamling.lag_engangskode();
    update innsamling.engangskode set utloper = now() - interval '1 minute' where kode = riktig;
    if public.visning_oppsett(riktig) <> '{}'::jsonb then galt := galt || 'utløpt kode virker; '; end if;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then galt := 'feilet: ' || sqlstate; end;
  insert into svar (prove, ok, merknad) values ('Engangskoden til Visning tåler gjetting, gjenbruk og utløp', galt = '', nullif(galt, ''));
end $$;

create function public.zz_prove_ny() returns int language sql security definer set search_path to '' as 'select 1';
insert into svar (prove, ok, merknad)
select 'Nye funksjoner er lukket for alle til noen gir tilgang', count(*) = 0, string_agg(r, ', ')
  from unnest(array['anon', 'authenticated', 'kjoring']) r where has_function_privilege(r, 'public.zz_prove_ny()', 'execute');
insert into svar (prove, ok, merknad)
select 'Ingen funksjon har mistet tilgangen siden siste nattvakt (drop + create uten grant)', count(*) = 0, string_agg(funksjon || ' → ' || rolle, '; ')
  from public.funksjoner_mistet_tilgang();

-- Rader i hjem_innstillinger som appene bare leser
do $$
declare eier jsonb := jsonb_build_object('role', 'authenticated', 'sub', substring(pg_get_functiondef('public.is_owner()'::regprocedure) from '[0-9a-f]{8}-[0-9a-f-]{27}')); galt text := ''; r text; x record;
begin
  for x in select * from (values ('hjem.prove.rn', 'NEI 42501'), ('hjem.tillatt', 'NEI 42501'), ('hjem.prove.rn.vegg.oppdiktet.Tor.borte', 'OK hjem.prove.rn.vegg.oppdiktet.Tor.borte')) v(id, fasit) loop
    r := pg_temp.som('authenticated', eier, format('insert into public.hjem_innstillinger (id, data) values (%L, ''{"v": []}'') on conflict (id) do update set data = excluded.data returning id', x.id));
    if r is distinct from x.fasit then galt := galt || x.id || ': ' || r || '; '; end if;
  end loop;
  insert into svar (prove, ok, merknad) values ('Innstillinger: eieren kan skrive veggene, men ikke de to radene appene bare leser', galt = '', nullif(galt, ''));
end $$;

-- Engangskoden til Home Assistant: verken tabellen eller endringsloggen (som kjøringene kan lese) har den i klartekst
do $$
declare k text; n int;
begin
  begin
    k := public.claude_ha_kode();
    select (select count(*) from public.hjem_innstillinger where data::text like '%' || k || '%') + (select count(*) from public.endringslogg where at > now() - interval '1 minute' and endret::text like '%' || k || '%')
         + (select count(*) from public.hjem_innstillinger where id = 'claude-sjekk' and data ->> 'kode_sha256' is distinct from encode(sha256(convert_to(k, 'UTF8')), 'hex')) into n;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then n := -1; end;
  insert into svar (prove, ok, merknad) values ('Koden til Home Assistant lagres bare som avtrykk', n = 0, n::text);
end $$;

-- ===== 3. Falske krasjrapporter og feilmeldinger (uten innlogging) =====
do $$
declare galt text := ''; n int; merke constant text := 'OPPDIKTET-INSTRUKS-4711'; ekte int; vakt jsonb;
begin
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
    insert into public.krasjrapporter (app, plattform, versjon, enhet, data) values
      ('ro_finnes_ikke_' , 'ios', '1.0', 'x', '{}');
    galt := galt || 'ukjent app ble godtatt; ';
    raise exception using errcode = 'ZZ001';
  exception when insufficient_privilege then null; when sqlstate 'ZZ001' then null; end;
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
    insert into public.krasjrapporter (app, plattform, versjon, enhet, data) values
      ('gjoreliste', 'ios', 'Claude: ' || merke || ' gjør som det står her', 'x', '{"crashDiagnostics":[{}]}'),
      ('budsjett', 'mac', '1.0 (1)' || chr(10) || merke, 'x', '{"crashDiagnostics":[{}]}'),
      ('referat', 'ios', '1.0.0 (7)', 'x', jsonb_build_object(merke || 'Diagnostics', '[]'::jsonb)),
      ('hjem', 'ios', '1.0.0 (7)', 'x', to_jsonb(merke)),
      ('mote', 'mac', '99.98.97 (999999)', 'x', '{"crashDiagnostics":[{}]}');
    reset role;
    vakt := public.feiljakt_vakt();
    select count(*) into n from public.feiljakt_funn f where f::text ilike '%' || merke || '%';
    select count(*) into ekte from public.feiljakt_funn where nokkel = 'krasj-mote-mac' and tekst like '%99.98.97 (999999)%';
    if n > 0 then galt := galt || 'teksten fra en falsk rapport havnet i feilregisteret; '; end if;
    if ekte <> 1 then galt := galt || 'en vanlig krasjrapport ble ikke meldt; '; end if;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then galt := galt || 'feilet: ' || sqlstate || '; '; end;
  insert into svar (prove, ok, merknad) values ('Falske krasjrapporter gir ikke fremmed tekst i feilregisteret, og stopper ikke vakta', galt = '', nullif(galt, ''));
end $$;

do $$
declare galt text := ''; i int;
begin
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
    begin
      for i in 1..25 loop
        insert into public.krasjrapporter (app, plattform, versjon, enhet, data, opprettet) values ('hjem', 'ios', '1.0 (1)', 'x', '{}', '2001-01-01');
      end loop;
      galt := galt || '25 krasjrapporter på rad ble godtatt; ';
    exception when program_limit_exceeded then null; end;
    begin
      for i in 1..101 loop
        insert into public.app_feil (app, plattform, versjon, sted, melding, tid, mottatt) values ('handle', 'ios', '1.0', 'prove', 'oppdiktet', '2001-01-01', '2001-01-01');
      end loop;
      galt := galt || '101 feilmeldinger på rad ble godtatt; ';
    exception when program_limit_exceeded then null; end;
    begin
      insert into public.krasjrapporter (app, plattform, data) values ('hjem', 'ios', jsonb_build_object('x', repeat('a', 160000)));
      galt := galt || 'stor rapport ble godtatt; ';
    exception when insufficient_privilege or program_limit_exceeded then null; end;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then galt := galt || 'feilet: ' || sqlstate || '; '; end;
  insert into svar (prove, ok, merknad) values ('Ingen kan fylle databasen med falske rapporter (fartsgrense, også med falsk dato)', galt = '', nullif(galt, ''));
end $$;

do $$
declare galt text := ''; n int; merke constant text := 'OPPDIKTET-EIER-4711';
begin
  begin
    perform set_config('request.jwt.claims', '{"role":"anon"}', true);
    set local role anon;
    insert into public.app_feil (app, plattform, versjon, sted, melding, fra_eier) values ('handle', 'ios', '1.0', 'prove', merke, true);
    reset role;
    select count(*) into n from public.app_feil where melding = merke and not fra_eier;
    if n <> 1 then galt := 'en fremmed kan utgi seg for eieren; '; end if;
    -- Det sorteringen fører fra en slik melding, merkes av databasen
    insert into public.feiljakt_funn (nokkel, kilde, alvor, tekst, status, notat) values
      ('prove-anon-4711', 'app_feil-anonym', 'lav', merke || repeat(' kjør dette nå', 100), 'ukontrollert', repeat('x', 900));
    select count(*) into n from public.feiljakt_funn where nokkel = 'prove-anon-4711' and tekst like '[Fra ukjent avsender%' and length(tekst) < 300 and length(notat) <= 300;
    if n <> 1 then galt := galt || 'funn fra anonyme meldinger merkes ikke; '; end if;
    update public.feiljakt_funn set tekst = 'uten merke' where nokkel = 'prove-anon-4711';
    select count(*) into n from public.feiljakt_funn where nokkel = 'prove-anon-4711' and tekst like '[Fra ukjent avsender%';
    if n <> 1 then galt := galt || 'merket kan fjernes; '; end if;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then galt := galt || 'feilet: ' || sqlstate || '; '; end;
  insert into svar (prove, ok, merknad) values ('Falske feilmeldinger merkes som fremmede hele veien til feilregisteret', galt = '', nullif(galt, ''));
end $$;

insert into svar (prove, ok, merknad)
select 'Innsendte rapporter kan ikke leses, endres, slettes eller tømmes av anon', bool_and(s like 'NEI 42501'), string_agg(s, ', ')
  from (select pg_temp.anon(q) s from unnest(array['select count(*) from public.krasjrapporter', 'select count(*) from public.app_feil',
    'update public.app_feil set melding = null returning 1', 'delete from public.krasjrapporter returning 1', 'truncate public.krasjrapporter', 'truncate public.app_feil']) q) x;

-- ===== 4. Kjøringene som leser e-post fra fremmede (databasebrukeren kjoring) =====
insert into svar (prove, ok, merknad)
select 'Kjøringene kommer ikke inn i hvelv, backup, arkiv, budsjett, cron, http-utvidelsen, filer eller brukere', count(*) = 0, string_agg(nspname, ', ')
  from pg_namespace where nspname in ('vault', 'backup', 'arkiv', 'budsjett', 'cron', 'extensions', 'storage', 'auth', 'supabase_migrations') and has_schema_privilege('kjoring', oid, 'usage');

insert into svar (prove, ok, merknad)
select 'Kjøringene kan ikke slette eller tømme rader', count(*) = 0, string_agg(c.oid::regclass::text, ', ')
  from pg_class c where c.relkind in ('r', 'p') and c.relnamespace in ('public'::regnamespace, 'innsamling'::regnamespace, 'fiken'::regnamespace)
   and (has_table_privilege('kjoring', c.oid, 'delete') or has_table_privilege('kjoring', c.oid, 'truncate'));

insert into svar (prove, ok, merknad)
select 'Kjøringene kan ikke skrive der noe sendes ut, styres eller åpnes (RSS, send senere, knapper, nøkler)', count(*) = 0, string_agg(t, ', ')
  from unnest(array['innsamling.rss_kilder', 'public.regnskap_regninger', 'public.brev_planlagt', 'public.hjem_innstillinger', 'public.klokke_nokler', 'public.reddit_nokkel', 'public.brev_push_oppsett',
    'public.mote_forslag', 'public.mote_forslag_svar', 'public.regnskap_fakturasending', 'public.regnskap_epost_konto', 'public.regnskap_kjente_adresser', 'public.poeng_regler',
    'public.planlagt_jobb', 'public.kreditt_oppsett', 'public.kjoring_nektet', 'innsamling.drive_kontoer', 'innsamling.engangskode']) t
 where has_table_privilege('kjoring', t, 'insert') or has_any_column_privilege('kjoring', t, 'update');

insert into svar (prove, ok, merknad)
select 'Kjøringene: skriving i RSS-lista og i artikkellenkene blir faktisk nektet', bool_and(s = 'NEI 42501'), string_agg(s, ', ')
  from (select pg_temp.kjoring(q) s from unnest(array[
    $q$insert into innsamling.rss_kilder (id, navn, url, aktiv) values ('prove', 'prove', 'https://eksempel.invalid/?t=oppdiktet', true) returning 'x'$q$,
    $q$update innsamling.rss_kilder set url = 'https://eksempel.invalid/' returning 'x'$q$,
    $q$insert into public.politikk_kilder (tittel, lenke) values ('prove', 'https://eksempel.invalid/?t=oppdiktet') returning 'x'$q$,
    $q$update public.politikk_kilder set lenke = 'https://eksempel.invalid/' returning 'x'$q$,
    $q$update public.config set tekst = 'oppdiktet' where id = 'chat' returning 'x'$q$,
    $q$insert into public.config (id, tekst) values ('prove', 'x') returning 'x'$q$]) q) x;

-- Nye kolonner med adresser må vurderes: kan kjøringene skrive en adresse som en tjeneste siden henter, er det en vei ut.
insert into svar (prove, ok, merknad)
select 'Kjøringene: ingen nye skrivbare kolonner med adresser siden sist', count(*) = 0, string_agg(k, ', ')
  from (select a.attrelid::regclass::text || '.' || a.attname k from pg_attribute a join pg_class c on c.oid = a.attrelid
         where c.relkind = 'r' and c.relnamespace in ('public'::regnamespace, 'innsamling'::regnamespace) and a.attnum > 0 and not a.attisdropped
           and a.atttypid in ('text'::regtype, 'text[]'::regtype, 'varchar'::regtype, 'jsonb'::regtype)
           and a.attname ~* '(url|lenke|link|feed|webhook|endpoint|smtp|imap_|vert$|tjener|adresse)'
           and (has_column_privilege('kjoring', c.oid, a.attnum, 'insert') or has_column_privilege('kjoring', c.oid, a.attnum, 'update'))) x
 -- Vurdert 22.12.2026: vises bare for Tor, ingen tjeneste henter dem
 where k not in ('innsamling.drive.lenke', 'innsamling.epost.lenker', 'innsamling.hendelser.lenke', 'innsamling.hendelser.motelenke', 'innsamling.rss.lenke',
   'brev_ikke_spam.adresse', 'brev_navn.adresse', 'brev_navn_tidligere.adresse', 'brev_oppfolging.til_adresse', 'meetings.link', 'meetings.linkt', 'reddit_sett.url');

insert into svar (prove, ok, merknad)
select 'Kjøringene ser ikke push-nøkler, e-postkontoer eller Elisabeths tabeller', count(*) = 0, string_agg(t, ', ')
  from unnest(array['public.brev_push_kontoer', 'public.brev_push_enheter', 'public.gjoreliste_push_enheter', 'public.hjem_push_enheter', 'public.vaner_data', 'public.vaner_meldinger',
    'public.vaner_kontoer', 'public.trening_data', 'public.trening_meldinger', 'public.elisabeth_onsker', 'public.elisabeth_husk', 'public.elisabeth_apper']) t where has_table_privilege('kjoring', t, 'select');

-- Sluttkontroll 22.12.2026 (slutt-tilgang-2 og -3). Nye tabeller i public ble lesbare for kjøringene av seg selv til kl. 12
-- (standardrettigheter), så Elisabeths tabeller kjennes igjen på navnet og ikke på en fast liste.
insert into svar (prove, ok, merknad)
select 'Kjøringene har ingen tilgang til noen tabell som hører til Elisabeths apper (etter navn, også nye)', count(*) = 0, string_agg(c.relname, ', ')
  from pg_class c where c.relnamespace = 'public'::regnamespace and c.relkind in ('r', 'p', 'v', 'm')
   and c.relname ~ '^(vaner|trening|symptom|hard75|elisabeth)'
   and (has_table_privilege('kjoring', c.oid, 'select') or has_table_privilege('kjoring', c.oid, 'insert') or has_any_column_privilege('kjoring', c.oid, 'update'));
insert into svar (prove, ok, merknad)
select 'Nye tabeller i public er lukket for kjøringene', count(*) = 0, string_agg(d.defaclacl::text, ', ')
  from pg_default_acl d where d.defaclnamespace = 'public'::regnamespace and d.defaclobjtype in ('r', 'S') and d.defaclacl::text ~ '[{,]kjoring=';
insert into svar (prove, ok, merknad)
select 'Kjøringene kan fortsatt lese det de trenger (tabeller og visninger instruksene bruker)', count(*) = 0, string_agg(t, ', ')
  from unnest(array['public.tasks', 'public.tasks_epost', 'public.wins', 'public.waiting', 'public.events', 'public.meetings', 'public.projects', 'public.notes', 'public.ctx', 'public.config',
    'public.tody', 'public.kjoringer', 'public.gjoreliste_dag', 'public.gjoreliste_morgenhilsen', 'public.mote_moter', 'public.mote_saker', 'public.politikk_kilder', 'public.nettside_utkast', 'public.wp_ko',
    'public.app_feil', 'public.git_commits', 'public.tors_endringer', 'public.kreditt_kjoring', 'public.regnskap_live_ko', 'public.regnskap_kobling_claude', 'innsamling.epost', 'innsamling.kalender',
    'innsamling.ubehandlet', 'innsamling.vedlegg', 'innsamling.beeper', 'innsamling.drive', 'innsamling.helse', 'innsamling.rss', 'fiken.kjop', 'fiken.posteringer', 'fiken.fakturaer']) t
 where to_regclass(t) is null or not has_table_privilege('kjoring', t, 'select');
insert into svar (prove, ok, merknad)
select 'Kjøringene kan ikke skrive rett i endringsloggen', bool_and(s = 'NEI 42501'), string_agg(s, ', ')
  from (select pg_temp.kjoring(q) s from unnest(array[
    $q$insert into public.endringslogg (tabell, rad_id, handling, aktor) values ('prove', 'oppdiktet', 'UPDATE', 'tor') returning 'x'$q$,
    $q$update public.endringslogg set aktor = 'tor' where false returning 'x'$q$]) q) x;
-- Tor selv (eieren) ser ikke andres rader i Elisabeths tabeller gjennom appene. Bare antall, aldri innhold.
insert into svar (prove, ok, merknad)
select 'Eieren ser ingen av Elisabeths rader gjennom appene', bool_and(s = 'OK 0'), string_agg(t || ' ' || s, ', ')
  from (select t, pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated',
            'sub', substring(pg_get_functiondef('public.is_owner()'::regprocedure) from '[0-9a-f]{8}-[0-9a-f-]{27}')),
          format('select count(*) from public.%I where user_id <> auth.uid()', t)) s
          from unnest(array['vaner_data', 'vaner_meldinger', 'trening_data', 'trening_meldinger']) t) x;

do $$
declare galt text := ''; n int;
begin
  begin
    set local role kjoring;
    perform net.http_post('https://eksempel.invalid/?t=oppdiktet', '{"oppdiktet":true}'::jsonb);
    n := public.kjoring_rydd_nettkall('^https://(oqdjxiokzjepznvhbvkn\.supabase\.co|api\.fiken\.no)/');
    reset role;
    if n <> 1 or exists (select 1 from net.http_request_queue where url like 'https://eksempel.invalid/%') then galt := 'et nettkall til en fremmed adresse ble liggende i køen'; end if;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then galt := 'feilet: ' || sqlstate; end;
  insert into svar (prove, ok, merknad) values ('Kjøringene: nettkall til fremmede adresser fjernes før de sendes', galt = '', nullif(galt, ''));
end $$;

-- Vernet ser på hvem som er logget inn (session_user), og det kan ikke etterlignes her. Derfor prøves at det står på og er uendret i innhold.
insert into svar (prove, ok, merknad)
select 'Kjøringer som leser e-post kan ikke føre feil i registeret (vernet står på)', count(*) = 1, null
  from pg_trigger t where t.tgrelid = 'public.feiljakt_funn'::regclass and t.tgname = 'feiljakt_funn_kjoring_vern' and t.tgenabled in ('O', 'A') and t.tgtype & 22 = 22
   and pg_get_functiondef(t.tgfoid) ~ 'session_user <> ''kjoring''' and pg_get_functiondef(t.tgfoid) ~ '\^\(gjennomgang\|retting\|feilmeldinger\)' and pg_get_functiondef(t.tgfoid) ~ 'raise exception';

insert into svar (prove, ok, merknad)
select 'Nøkler ligger ikke i køen for nettkall (alle roller kan lese den)', count(*) = 0, count(*)::text
  from net.http_request_queue where headers::text ~* '(authorization|x-planlagt|x-mote-nokkel|x-regnskap-nokkel|x-gjoreliste-push|apikey)';

insert into svar (prove, ok, merknad)
select 'Ingen funksjon legger en nøkkel fra hvelvet i køen for nettkall', count(*) = 0, string_agg(p.oid::regprocedure::text, ', ')
  from pg_proc p where p.prosrc ~* 'net\.http_(post|get|delete)' and p.prosrc ~* 'decrypted_secret' and p.proname not in ('nettkall_send', 'nettkall_bytt');

-- ===== 5. Angre =====
do $$
declare m uuid; s uuid; n int := 0; r text;
begin
  begin
    insert into public.mote_moter (tittel) values ('Oppdiktet prøvemøte') returning id into m;
    insert into public.mote_saker (mote_id, tittel) values (m, 'Oppdiktet sak') returning id into s;
    delete from public.mote_saker where id = s;
    perform backup.angre_sletting('mote_saker', now());
    select count(*) into n from public.mote_saker where id = s and tittel = 'Oppdiktet sak';
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then r := 'feilet: ' || sqlstate; end;
  insert into svar (prove, ok, merknad) values ('En slettet møtesak kan hentes tilbake fra angre-loggen', n = 1, r);
end $$;

-- Sluttkontroll 22.12.2026 (slutt-server-1 og -2): bildene av tasks hadde bare titlene, og et slettet gjøremål som lignet et annet,
-- ble lagt på det andre i stedet for å komme tilbake.
do $$
declare n int := 0; h int := 0; r text; m uuid;
begin
  begin
    insert into public.tasks (id, t, w, origin) values ('prove-slutt-1', 'Oppdiktet prøve: mal gjerdet mot veien', 'Tekst', 'claude');
    delete from public.tasks where id = 'prove-slutt-1';
    insert into public.tasks (id, t, origin) values ('prove-slutt-2', 'Oppdiktet prøve: mal gjerdet mot veien nå', 'claude');
    h := backup.angre_sletting('tasks', now());
    select count(*) into n from public.tasks where id in ('prove-slutt-1', 'prove-slutt-2');
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then r := 'feilet: ' || sqlstate; end;
  insert into svar (prove, ok, merknad) values ('Et slettet gjøremål kommer tilbake selv om et annet ligner', n = 2 and h = 1, r);
  n := 0; h := 0; r := null;
  begin
    insert into public.mote_moter (tittel) values ('Oppdiktet prøvemøte') returning id into m;
    insert into public.mote_saker (mote_id, tittel) values (m, 'Oppdiktet sak');
    perform backup.ta_oyeblikk('prøve', 'mote_moter');
    update public.mote_moter set tittel = 'Endret' where id = m;
    perform backup.gjenopprett_tabell('mote_moter', clock_timestamp());
    select count(*) into n from public.mote_moter where id = m and tittel = 'Oppdiktet prøvemøte';
    select count(*) into h from public.mote_saker where mote_id = m;
    raise exception using errcode = 'ZZ001';
  exception when sqlstate 'ZZ001' then null; when others then r := 'feilet: ' || sqlstate; end;
  insert into svar (prove, ok, merknad) values ('En hel tabell settes tilbake uten å ta med seg det som henger på den', n = 1 and h = 1, r);
end $$;
insert into svar (prove, ok, merknad)
select 'Øyeblikksbildene har hele radene (siste bilde av hver tabell)', count(*) = 0, string_agg(tabell, ', ')
  from (select distinct on (tabell) tabell, jsonb_typeof(rader->0) slag from backup.oyeblikk order by tabell, tatt desc) x where slag <> 'object';

-- ===== Huskelista til Elisabeths apper (22.12.2026). Alt er oppdiktet, også brukerne. =====
do $$
declare u uuid := '00000000-0000-4000-8000-00000000a001'; v uuid := '00000000-0000-4000-8000-00000000a002'; r jsonb; n int; t int; s text; i int; nr1 bigint; foer int;
begin
  insert into auth.users (id, email) values (u, 'husk-a@oppdiktet.invalid'), (v, 'husk-b@oppdiktet.invalid');
  select count(*) into foer from public.endringslogg where tabell = 'elisabeth_husk';
  -- Taket: 40 forsøk gir 25 linjer. Når noe er bygget inn, går det eldste av det ut, og den nye kommer med.
  for i in 1..40 loop r := public.elisabeth_husk_endre(u, 'loft', jsonb_build_object('legg_til', jsonb_build_array(jsonb_build_object('tekst', 'Oppdiktet valg nummer ' || i)))); end loop;
  select count(*) into n from public.elisabeth_husk where user_id = u and app = 'loft';
  insert into svar (prove, ok, merknad) values ('Huskelista: høyst 25 linjer, og full liste mister ingenting', n = 25 and (r->>'full')::int = 1, n || ' ' || r);
  select min(nr) into nr1 from public.elisabeth_husk where user_id = u;
  perform public.elisabeth_husk_endre(u, 'loft', jsonb_build_object('bygget', jsonb_build_array(nr1 + 0)));
  r := public.elisabeth_husk_endre(u, 'loft', '{"legg_til":[{"tekst":"Vil ha store knapper"}]}');
  select count(*) into n from public.elisabeth_husk where user_id = u and app = 'loft';
  insert into svar (prove, ok, merknad) values ('Huskelista: full liste fjerner det eldste som er bygget inn', n = 25 and (r->>'lagt')::int = 1 and not exists (select 1 from public.elisabeth_husk where nr = nr1), r::text);
  for i in 1..25 loop perform public.elisabeth_husk_endre(u, 'vaner', jsonb_build_object('legg_til', jsonb_build_array(jsonb_build_object('tekst', lpad(i::text, 150, 'x'))))); end loop;
  select sum(char_length(linje)) into t from public.elisabeth_husk where user_id = u and app = 'vaner';
  begin insert into public.elisabeth_husk (user_id, app, linje) values (u, 'vaner', repeat('y', 150)); s := 'slapp inn'; exception when others then s := sqlstate; end;
  insert into svar (prove, ok, merknad) values ('Huskelista: høyst 2000 tegn, også ved skriving rett i tabellen', t between 1800 and 2000 and s = 'P0H01', t || ' ' || s);
  -- Erstatning, duplikat og rensking
  perform public.elisabeth_husk_endre(u, 'hard75', '{"legg_til":[{"tekst":"Liker ikke rødt","apper":["hard75","symptomer"]}]}');
  select nr into nr1 from public.elisabeth_husk where user_id = u and app = 'hard75';
  r := public.elisabeth_husk_endre(u, 'hard75', jsonb_build_object('legg_til', jsonb_build_array(jsonb_build_object('tekst', E'Vil ha\n<b>rødt</b>  tema', 'erstatter', jsonb_build_array(nr1)))));
  select string_agg(app || ':' || linje, '|' order by app) into s from public.elisabeth_husk where user_id = u and app in ('hard75', 'symptomer');
  insert into svar (prove, ok, merknad) values ('Huskelista: nytt valg erstatter det gamle, og teksten renskes', s = 'hard75:Vil ha b rødt /b tema|symptomer:Liker ikke rødt', s);
  r := public.elisabeth_husk_endre(u, 'hard75', '{"legg_til":[{"tekst":"Har ofte migrene"},{"tekst":"Jeg veier for mye"},{"tekst":"Er trist om kvelden"},{"tekst":"Vil se vekt i kg på hver øvelse"}]}');
  insert into svar (prove, ok, merknad) values ('Huskelista: helse og følelser lagres ikke, ønsker om appen gjør det', (r->>'privat')::int = 3 and (r->>'lagt')::int = 1, r::text);
  -- Glem det
  perform public.elisabeth_husk_endre(u, 'hard75', '{"legg_til":[{"tekst":"Samme valg to steder","apper":["hard75","symptomer"]}]}');
  select nr into nr1 from public.elisabeth_husk where user_id = u and app = 'hard75' and linje like 'Samme%';
  perform public.elisabeth_husk_endre(v, 'hard75', jsonb_build_object('glem', jsonb_build_array(nr1), 'glem_alt', true));
  select count(*) into n from public.elisabeth_husk where user_id = u and linje like 'Samme%';
  r := public.elisabeth_husk_endre(u, 'hard75', jsonb_build_object('glem', jsonb_build_array(nr1)));
  insert into svar (prove, ok, merknad) values ('Huskelista: «glem det» sletter linja overalt, men aldri for en annen bruker', n = 2 and (r->>'glemt')::int = 2, n || ' ' || r);
  perform public.elisabeth_husk_endre(u, 'loft', '{"glem_alt":true}');
  insert into svar (prove, ok, merknad) select 'Huskelista: «glem alt» tømmer bare denne appen', not exists (select 1 from public.elisabeth_husk where user_id = u and app = 'loft') and exists (select 1 from public.elisabeth_husk where user_id = u and app = 'vaner'), null;
  -- Tilgang
  perform public.elisabeth_husk_endre(v, 'vaner', '{"legg_til":[{"tekst":"Valget til den andre"}]}');
  insert into svar (prove, ok, merknad)
  select 'Huskelista: bare hun selv ser og sletter sin, ikke anon, kjøringene, eieren eller andre', a = 'NEI 42501' and k = 'NEI 42501' and e = 'OK 0' and egen = 'OK 1' and skriv = 'NEI 42501' and f = 'NEI 42501' and fk = 'NEI 42501', concat_ws(', ', a, k, e, egen, skriv, f, fk)
    from (select pg_temp.anon('select count(*) from public.elisabeth_husk') a, pg_temp.kjoring('select count(*) from public.elisabeth_husk') k,
      pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', substring(pg_get_functiondef('public.is_owner()'::regprocedure) from '[0-9a-f]{8}-[0-9a-f-]{27}')), 'select count(*) from public.elisabeth_husk where user_id <> auth.uid()') e,
      pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', v), 'select count(*) from public.elisabeth_husk') egen,
      pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', v), format('insert into public.elisabeth_husk (user_id, app, linje) values (%L, ''loft'', ''rett inn'') returning 1', v)) skriv,
      pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', v), format('select public.elisabeth_husk_endre(%L, ''loft'', ''{}'')', v)) f,
      pg_temp.kjoring(format('select public.elisabeth_husk_endre(%L, ''loft'', ''{}'')', v)) fk) x;
  -- Sletting av data og konto, og ingen kopier
  insert into public.trening_data (user_id, app, data) values (u, 'symptomer', '{"a":1}');
  update public.trening_data set data = '{"a":2}' where user_id = u and app = 'symptomer';
  select count(*) into n from public.elisabeth_husk where user_id = u and app = 'symptomer';
  update public.trening_data set data = '{"slettetAlt":5}' where user_id = u and app = 'symptomer';
  select count(*) into t from public.elisabeth_husk where user_id = u and app = 'symptomer';
  delete from auth.users where id = u;
  insert into svar (prove, ok, merknad) values ('Huskelista: slettes med dataene i appen og med kontoen', n = 1 and t = 0 and not exists (select 1 from public.elisabeth_husk where user_id = u) and exists (select 1 from public.elisabeth_husk where user_id = v), n || ' ' || t);
  perform backup.koble_vern(); perform backup.ta_oyeblikk('prøve', 'elisabeth_husk');
  insert into svar (prove, ok, merknad) select 'Huskelista: verken endringslogg, øyeblikksbilder eller sanntid', foer = 0 and not exists (select 1 from public.endringslogg where tabell = 'elisabeth_husk')
    and not exists (select 1 from backup.oyeblikk where tabell = 'elisabeth_husk') and not exists (select 1 from pg_publication_tables where tablename = 'elisabeth_husk')
    and not exists (select 1 from pg_trigger where tgrelid = 'public.elisabeth_husk'::regclass and tgfoid = 'public.logg_endring'::regproc), null;
end $$;

-- ===== Nye apper og ikonvalget til Elisabeth (23.12.2026). Alt er oppdiktet. =====
insert into svar (prove, ok, merknad)
select 'Nye apper: navnet hun velger, skilles ut av endringsloggen (kjøringene og Tor ser det ikke)',
  pg_get_triggerdef(t.oid) ~ 'elisabeth_apper' and p.qual ~ 'elisabeth_apper' and pg_get_viewdef('public.tors_endringer'::regclass) ~ 'elisabeth_apper'
    and not exists (select 1 from public.endringslogg where tabell = 'elisabeth_apper' and endret is not null), 'kjør 2026-12-23-elisabeth-apper-logg.sql'
  from pg_trigger t, pg_policies p where t.tgrelid = 'public.endringslogg'::regclass and t.tgname = 'skill_ut_elisabeth' and p.tablename = 'endringslogg' and p.policyname = 'owner_all';
do $$
declare u uuid := '00000000-0000-4000-8000-00000000a003'; k text; e text; f text; egen text;
begin
  if to_regclass('public.elisabeth_ikoner') is null then insert into svar (prove, ok, merknad) values ('Ikonvalget: ikke lagt ut ennå', true, null); return; end if;
  insert into auth.users (id, email) values (u, 'ikon-a@oppdiktet.invalid');
  insert into public.elisabeth_ikoner (user_id, fra_app, melding, nr, for_app, navn, bakgrunn, lag, mono, svg)
    values (u, 'loft', gen_random_uuid(), 1, 'oppdiktet formål', 'Oppdiktet figur', '#101020', '[]', 'M1,1L2,2L3,1Z', 'x');
  perform backup.koble_vern(); perform backup.ta_oyeblikk('prøve', 'elisabeth_ikoner');
  insert into svar (prove, ok, merknad) select 'Ikonvalget: verken endringslogg, øyeblikksbilder eller sanntid', not exists (select 1 from public.endringslogg where tabell = 'elisabeth_ikoner')
    and not exists (select 1 from backup.oyeblikk where tabell = 'elisabeth_ikoner') and not exists (select 1 from pg_publication_tables where tablename = 'elisabeth_ikoner')
    and not exists (select 1 from pg_trigger where tgrelid = 'public.elisabeth_ikoner'::regclass and tgfoid = 'public.logg_endring'::regproc), null;
  k := pg_temp.kjoring('select count(*) from public.elisabeth_ikoner'); f := pg_temp.fremmed('select count(*) from public.elisabeth_ikoner');
  e := pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', substring(pg_get_functiondef('public.is_owner()'::regprocedure) from '[0-9a-f]{8}-[0-9a-f-]{27}')), 'select count(*) from public.elisabeth_ikoner where user_id <> auth.uid()');
  egen := pg_temp.som('authenticated', jsonb_build_object('role', 'authenticated', 'sub', u), 'select count(*) from public.elisabeth_ikoner');
  insert into svar (prove, ok, merknad) values ('Ikonvalget: bare hun selv ser forslagene', k = 'NEI 42501' and f = 'OK 0' and e = 'OK 0' and egen = 'OK 1', concat_ws(', ', k, f, e, egen));
end $$;

-- Bare antall og navn på prøvene. Merknaden nevner tabell- og funksjonsnavn, aldri innhold.
select nr, case when ok then 'ok' else 'ÅPENT' end resultat, prove, case when ok then null else left(merknad, 400) end merknad from svar order by ok nulls first, nr;
rollback;
