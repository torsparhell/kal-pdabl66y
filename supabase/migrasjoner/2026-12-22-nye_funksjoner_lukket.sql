-- Nye databasefunksjoner er lukket som standard (sikkerhetskartet punkt 1, 22.12.2026). Før kunne alle, også uten innlogging, kjøre
-- hver ny funksjon i public, og en lukket funksjon ble åpen igjen ved drop + create (regnskap_ki_sjekk_grunnlag samme morgen).
-- Gjelder bare funksjoner som lages ETTER dette. Ingen eksisterende rettighet er endret (prøvd med rollback: 0 avvik).
-- service_role beholder standarden sin i public. Triggerfunksjoner trenger ingen grant. «create or replace» beholder rettighetene.
-- Kalles funksjonen fra en app eller nettside:  grant execute on function public.<navn>(<typer>) to authenticated;   (anon bare med egen nøkkelsjekk)
-- Kalles den av kreditt-kjøringene:             grant execute on function public.<navn>(<typer>) to kjoring;
-- ANGRE: alter default privileges for role postgres grant execute on functions to public;
--        alter default privileges for role postgres in schema public grant execute on functions to anon, authenticated;
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;

-- Sikkerhetsnett: funksjoner som hadde tilgang ved forrige nattvakt, men ikke har det nå (typisk drop + create uten grant)
create or replace function public.funksjoner_tilgang() returns jsonb language sql stable set search_path to '' as $$
  select coalesce(jsonb_object_agg(p.oid::regprocedure::text, array_to_string(array(select r from unnest(array['anon', 'authenticated', 'kjoring']) r
           where pg_catalog.has_function_privilege(r, p.oid, 'execute')), ',')), '{}'::jsonb)
    from pg_catalog.pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' and p.prorettype not in ('trigger'::regtype, 'event_trigger'::regtype)
     and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
$$;
create or replace function public.funksjoner_mistet_tilgang() returns table (funksjon text, rolle text) language sql stable set search_path to '' as $$
  select f.key, r from public.feiljakt_status s, jsonb_each_text(s.verdi) f, unnest(string_to_array(f.value, ',')) r, (select public.funksjoner_tilgang() na) n
   where s.id = 'funksjon-tilgang' and n.na ? f.key and not (r = any(string_to_array(n.na ->> f.key, ',')))
$$;
revoke all on function public.funksjoner_tilgang(), public.funksjoner_mistet_tilgang() from public, anon, authenticated;
insert into public.feiljakt_status (id, verdi) values ('funksjon-tilgang', public.funksjoner_tilgang())
  on conflict (id) do update set verdi = excluded.verdi, oppdatert = now();

do $m$
declare d text := pg_get_functiondef('public.feiljakt_vakt_funksjoner()'::regprocedure); s constant text := E'  return nye;\n';
begin
  if (length(d) - length(replace(d, s, ''))) / length(s) <> 1 then raise exception 'feiljakt_vakt_funksjoner er ikke som ventet'; end if;
  d := replace(d, s, $t$  -- 22.12.2026: nye funksjoner er lukket som standard. Meld funksjoner som har mistet tilgangen siden i går (drop + create uten grant).
  for r in select m.funksjon, string_agg(m.rolle, ', ') roller from public.funksjoner_mistet_tilgang() m group by 1 loop
    perform feiljakt_meld('mistet-tilgang-' || r.funksjon, 'hoy',
      format('Funksjonen %s kan ikke lenger kjøres av %s. Er den laget på nytt med drop + create, må den få: grant execute on function %s to %s; Er det med vilje: sett funnet til rettet. Meldes bare én gang.',
             r.funksjon, r.roller, r.funksjon, r.roller));
    nye := nye + 1;
  end loop;
  update feiljakt_status set verdi = public.funksjoner_tilgang(), oppdatert = now() where id = 'funksjon-tilgang';
$t$ || s);
  execute d;
end $m$;
