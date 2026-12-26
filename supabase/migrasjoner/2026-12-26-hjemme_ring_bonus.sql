-- IKKE KJØRT ENNÅ (26.12.2026): sperren i auto-modus stoppet apply_migration for kontrolløren. Hovedchatten kjører fila
-- med apply_migration (navn 2026-12-26-hjemme_ring_bonus) og tar bort disse to linjene. Prøve: bash supabase/tester/hjemmering/kjor.sh
-- Hjemme-ringen og +25 «Hjemme-målet nådd» teller likt (kontrollrunden 26.12.2026, funn
-- 2026-12-25-gj-gjoreliste-fontene-hjemme-ring og 2026-12-26-kontroll-synk-1).
--
-- Før: hjemme_bonus_sjekk() brukte husarbeid_gjort(), som er tallet til DAGSMÅLET (hurtigknapper og kjedesteg er med),
-- og som svarer 0 til alle andre enn Tor. Tre følger:
--   1) Et trykk på en husarbeid-knapp hjemme (hjem_knapp, uten innlogging) eller en synk fra Tody-skriptet regnet 0 gjort
--      og SLETTET dagens bonus (sett i endringsloggen 21.12 og 22.12.2026), eller ga den aldri (25.12).
--   2) Bonusen kom når en hurtigknapp ble trykket, selv om ringen i appen sto tom (ringen teller bare lista, Tor 19.12.2026).
--   3) Fontene-oppgavene (fontvann, fontrens, fontfilter) talte ikke, og triggeren på tasks gikk ikke for dem.
-- Nå: egen teller med samme regning som hjemmeGjort i appene og nettsiden, uavhengig av hvem som gjør endringen.
-- husarbeid_gjort() og dagsmålet er urørt. Gamle wins-rader røres ikke.
-- Angre: de gamle funksjonene og triggeren ligger i backup.config_arkiv (id slutter på «-for-2026-12-26-hjemme_ring_bonus»).

create or replace function public.hjemme_ring_gjort(p_dag date)
 returns integer
 language sql
 stable security definer
 set search_path to 'public', 'pg_temp'
as $function$
  -- Husarbeid krysset av i lista en dag: Tody-oppgaver (ikke dem et kjedesteg krysser av, og ikke «neste steg»-oppgavene
  -- kjede-…) og de tre fontene-oppgavene. Hurtigknappene teller ikke (Tor 19.12.2026). Listene står også i
  -- Chains (Store.swift) og KJEDE_TODY/FONTENE (gjoreliste/index.html).
  with husarbeid as (
    select t.done, t.done_at, case when jsonb_typeof(t.log) = 'array' then t.log else '[]'::jsonb end as log
      from tasks t
     where (t.id like 'tody-%' or t.id in ('fontvann', 'fontrens', 'fontfilter'))
       and t.id not in ('tody-kitchen-do-the-dishes', 'tody-kitchen-wipe-counters', 'tody-kitchen-take-out-garbage'))
  select ((select count(*) from husarbeid h, jsonb_array_elements_text(h.log) x where x = p_dag::text)
        + (select count(*) from husarbeid h where coalesce(h.done, false)
            and (h.done_at at time zone 'Europe/Oslo')::date = p_dag and not h.log ? p_dag::text))::int;
$function$;
revoke all on function public.hjemme_ring_gjort(date) from public, anon, authenticated;

create or replace function public.hjemme_bonus_sjekk(p_dag date)
 returns void
 language plpgsql
 security definer
 set search_path to 'public', 'pg_temp'
as $function$
begin
  if p_dag is null then return; end if;
  if public.hjemme_ring_gjort(p_dag) >= public.hjemme_mal(p_dag) then
    insert into wins (id, t, d, pts, src) values ('hjemme-' || p_dag, 'Hjemme-målet nådd', p_dag, 25, 'hjemme-bonus')
    on conflict (id) do nothing;
  else
    delete from wins where id = 'hjemme-' || p_dag;
  end if;
end $function$;

create or replace function public.hjemme_bonus_trigger()
 returns trigger
 language plpgsql
 security definer
 set search_path to 'public', 'pg_temp'
as $function$
declare d text; idag date := (now() at time zone 'Europe/Oslo')::date;
begin
  if tg_table_name = 'chore_log' then
    perform public.hjemme_bonus_sjekk(coalesce(new.log_day, old.log_day)::date);
  else
    perform public.hjemme_bonus_sjekk(idag);
    if new.done and new.done_at is not null then
      perform public.hjemme_bonus_sjekk((new.done_at at time zone 'Europe/Oslo')::date);
    end if;
    -- Satt tilbake: dagen den var gjort, mister kanskje bonusen
    if old.done and not coalesce(new.done, false) and old.done_at is not null then
      perform public.hjemme_bonus_sjekk((old.done_at at time zone 'Europe/Oslo')::date);
    end if;
    -- Dager lagt til eller tatt bort i loggen: en avkryssing uten nett kommer fram dagen etter, og Angre tar en dag ut.
    -- Bare den siste uka, så en opprydding i gamle logger ikke rører gammel historikk.
    if new.log is distinct from old.log then
      for d in
        select x from (
          select jsonb_array_elements_text(case when jsonb_typeof(new.log) = 'array' then new.log else '[]'::jsonb end) x
          union
          select jsonb_array_elements_text(case when jsonb_typeof(old.log) = 'array' then old.log else '[]'::jsonb end)) alle
         where x ~ '^\d{4}-\d{2}-\d{2}$' and x <> idag::text and x >= (idag - 7)::text and x <= idag::text
      loop
        perform public.hjemme_bonus_sjekk(d::date);
      end loop;
    end if;
  end if;
  return null;
end $function$;

drop trigger if exists hjemme_bonus on public.tasks;
create trigger hjemme_bonus after update of done, log on public.tasks for each row
  when (new.id ~ '^(tody|kjede)-' or new.id in ('fontvann', 'fontrens', 'fontfilter'))
  execute function public.hjemme_bonus_trigger();
