-- Feiljakt-vakta melder NYE security definer-funksjoner som anon eller authenticated kan kjøre uten is_owner()-sjekk
-- (Tor 21.12.2026: «Ok hvis du anbefaler det», rapporten feilregister-analyse punkt 4). Bare melding til feiljakt_funn
-- (kilde vakt, app supabase, kategori sikkerhet) – ingen tilgang endres. Dagens åpne funksjoner (70) er lagret som kjente
-- i feiljakt_status id 'apne-funksjoner'. Migreringen heter feiljakt_vakt_apne_funksjoner.
-- Angre: drop function public.feiljakt_vakt_funksjoner(); drop view public.feiljakt_apne_funksjoner;
--        og kjør teksten i backup.config_arkiv id 'fn-feiljakt_vakt-for-apne-funksjoner-20261221'.

-- 1) Gammel funksjonstekst i arkivet først
insert into backup.config_arkiv (id, tekst)
values ('fn-feiljakt_vakt-for-apne-funksjoner-20261221', pg_get_functiondef('public.feiljakt_vakt()'::regprocedure));

-- 2) Lista: funksjoner med utvidede rettigheter som anon/authenticated kan kalle, uten is_owner() i teksten.
--    Triggerfunksjoner kan ikke kalles utenfra og er ikke med. Utvidelsenes egne funksjoner er ikke med.
create or replace view public.feiljakt_apne_funksjoner with (security_invoker = true) as
select p.oid::regprocedure::text as funksjon,
       has_function_privilege('anon', p.oid, 'execute') and has_schema_privilege('anon', n.oid, 'usage') as anon,
       has_function_privilege('authenticated', p.oid, 'execute') and has_schema_privilege('authenticated', n.oid, 'usage') as innlogget
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where p.prosecdef
   and p.prorettype <> 'trigger'::regtype
   and p.prosrc !~* 'is_owner\s*\('
   and n.nspname not in ('pg_catalog','information_schema','extensions','graphql','graphql_public','vault','pgsodium','auth',
                         'storage','realtime','net','cron','supabase_functions','pgbouncer','supabase_migrations')
   and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
   and ((has_function_privilege('anon', p.oid, 'execute') and has_schema_privilege('anon', n.oid, 'usage'))
     or (has_function_privilege('authenticated', p.oid, 'execute') and has_schema_privilege('authenticated', n.oid, 'usage')));
revoke all on public.feiljakt_apne_funksjoner from public, anon, authenticated;

-- 3) Sammenligningen: melder det som ikke sto i lista sist, og lagrer dagens liste som kjent (hver ny meldes én gang).
create or replace function public.feiljakt_vakt_funksjoner()
 returns integer language plpgsql set search_path to 'public'
as $f$
declare r record; kjente jsonb; na jsonb; nye int := 0;
begin
  select coalesce(jsonb_agg(funksjon order by funksjon), '[]'::jsonb) into na from feiljakt_apne_funksjoner;
  select verdi->'kjente' into kjente from feiljakt_status where id = 'apne-funksjoner';
  if kjente is null then
    insert into feiljakt_status (id, verdi) values ('apne-funksjoner', jsonb_build_object('kjente', na, 'antall', jsonb_array_length(na), 'startet', current_date))
    on conflict (id) do update set verdi = excluded.verdi, oppdatert = now();
    return 0;
  end if;
  for r in select * from feiljakt_apne_funksjoner f where not (kjente ? f.funksjon) order by 1 loop
    perform feiljakt_meld('apen-funksjon-' || r.funksjon, 'middels',
      format('Ny databasefunksjon med utvidede rettigheter (security definer) kan kjøres av %s uten is_owner()-sjekk: %s. '
          || 'Er det med vilje (appen sender et hemmelig merke, eller funksjonen sjekker tilgangen selv): sett funnet til rettet med notat. '
          || 'Ellers: revoke execute on function %s from public, anon, authenticated; og gi den bare til den som trenger den. Meldes bare én gang.',
             case when r.anon then 'alle, også ikke-innloggede (anon)' else 'alle innloggede (authenticated)' end, r.funksjon, r.funksjon));
    update feiljakt_funn set app = 'supabase', kategori = 'sikkerhet' where nokkel = 'apen-funksjon-' || r.funksjon and app is null;
    nye := nye + 1;
  end loop;
  update feiljakt_status set oppdatert = now(),
         verdi = jsonb_build_object('kjente', na, 'antall', jsonb_array_length(na), 'startet', verdi->'startet', 'sist_nye', nye, 'sist_kjort', current_date)
   where id = 'apne-funksjoner';
  return nye;
end $f$;
revoke all on function public.feiljakt_vakt_funksjoner() from public, anon, authenticated;

-- 4) Dagens åpne funksjoner er kjente fra start
select public.feiljakt_vakt_funksjoner();

-- 5) Inn i nattvakta, rett før lørdagspåminnelsen. Resten av funksjonen er uendret.
do $do$
declare def text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure);
        anker text := '  -- 6) Lørdag: minn Tor';
        nytt text := E'  -- 5b) Nye funksjoner med utvidede rettigheter som står åpne (21.12.2026). Bare melding, ingen tilgang endres.\n'
                  || E'  begin\n    funn := funn + feiljakt_vakt_funksjoner();\n  exception when others then\n'
                  || E'    perform feiljakt_meld(''vakt-apne-funksjoner-feilet'', ''middels'', ''Vakta fikk ikke sjekket åpne databasefunksjoner: '' || sqlerrm);\n  end;\n\n';
begin
  if position(anker in def) = 0 then raise exception 'fant ikke ankeret i feiljakt_vakt'; end if;
  if position('feiljakt_vakt_funksjoner' in def) > 0 then return; end if;
  execute replace(def, anker, nytt || anker);
end $do$;
