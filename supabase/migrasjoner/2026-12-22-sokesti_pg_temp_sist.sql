-- Sluttkontroll 22.12.2026 (2026-12-22-slutt-tilgang-1): funksjoner med utvidede rettigheter (security definer) hadde
-- søkesti uten pg_temp til slutt. Da leter Postgres FØRST blant midlertidige tabeller, og kjøringene (rollen kjoring)
-- får lage slike. Nå står pg_temp uttrykkelig sist, så funksjonene alltid bruker de ekte tabellene. Ingen annen endring:
-- samme skjemaer i samme rekkefølge, rettighetene beholdes. 149 funksjoner fikk «, pg_temp», 2 i fiken fikk tom søkesti.
-- Nye funksjoner: «set search_path to ''» eller «… , pg_temp» til slutt (prøven i supabase/sikkerhet/prover.sql sier fra).
do $$
declare r record; sp text;
begin
  if to_regclass('public._dm') is not null or to_regclass('budsjett._b_res') is not null or to_regclass('budsjett._b_carry') is not null
     or to_regclass('public._b_res') is not null or to_regclass('public._b_carry') is not null then
    raise exception 'en fast tabell har samme navn som en midlertidig';
  end if;
  for r in select p.oid::regprocedure f,
             (select substring(c from 'search_path=(.*)') from unnest(coalesce(p.proconfig, '{}')) c where c like 'search_path=%') sp
        from pg_proc p join pg_namespace n on n.oid = p.pronamespace
       where p.prosecdef and n.nspname in ('public', 'innsamling', 'fiken', 'backup', 'budsjett', 'arkiv', 'fikentest')
         and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e') loop
    if r.sp is null then
      -- fiken.fakturaer_kryss_gjoremal og fiken.kryss_koblede_gjoremal: kaller bare public.gjoreliste_koblet_kryss() med fullt navn
      execute format('alter function %s set search_path to ''''', r.f);
    elsif r.sp not in ('""', '') and r.sp !~ 'pg_temp\s*$' then
      execute format('alter function %s set search_path to %s, pg_temp', r.f, r.sp);
    end if;
  end loop;
end $$;
