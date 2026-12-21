-- Knappene hjemme (Home Assistant) gjør nøyaktig det samme som å krysse av steget i Gjøreliste-appen
-- (feiljakt 2026-12-22-fe-gjoreliste-01). Funksjonen fantes bare i databasen før – dette er nå fasiten.
--
-- Endret fra forrige utgave (ligger i backup.config_arkiv som «funksjon-husarbeid_knapp-2026-12-22»):
-- 1. Runden velges som i appen (Store.rundeFor/apneRunder): den ELDSTE åpne runden fra siste 18 timer som
--    mangler steget – før: den nyeste, 12 timer. Ellers havnet et trykk på knappen og et i appen i hver sin runde.
-- 2. «Neste steg»-oppgaven kjede-<runde>-<steg> slettes når steget føres (som Store.scheduleFollowUp/clearFollowUps),
--    hele rundens oppgaver når runden er full, og gamle kjede-oppgaver for kjeden når en ny runde starter uten at
--    noen er åpne (Store.clearOldFollowUps). Før ble de liggende, og et kryss på den gamle raden ga poengene en gang til.
-- 3. Appen trekker varselet «Neste steg i kjeden» når oppgaven er borte (Store.lastInnholdEnGang). En ren sletting
--    endrer ikke tasks.updated_at, så det stille pushet ble ikke sendt: merket nullstilles, så neste runde av
--    gjoreliste_stille_push_send vekker telefonen.
-- 4. Tody-oppgaven brukes bare når den kan krysses av (gjentakende, eller åpen), som Store.todyTask. Før ga
--    «Benken» 0 poeng når engangsoppgaven i Tody alt var gjort.
-- Hvert trykk teller, vises med en gang og angres i appen (Tor 19.12.2026) – uendret.

insert into backup.config_arkiv (id, tekst, oppdatert, arkivert)
select 'funksjon-husarbeid_knapp-2026-12-22', pg_get_functiondef('public.husarbeid_knapp(text, timestamptz)'::regprocedure),
       '2026-12-22', now()
where not exists (select 1 from backup.config_arkiv where id = 'funksjon-husarbeid_knapp-2026-12-22');

create or replace function public.husarbeid_knapp(steg text, tid timestamp with time zone default now())
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  kjede text; stegene text[]; bonus int; gruppe text;
  p int; tody_id text; tekst text; dag date := (tid at time zone 'Europe/Oslo')::date;
  runde text; vist int; t record; ny_id uuid := gen_random_uuid();
  full_runde boolean; slettet int := 0; n int;
begin
  case steg
    when 'oppvask-ut'   then p := 18; tody_id := null;                            tekst := 'Ta ut av oppvaskmaskinen';
    when 'oppvask-inn'  then p := 18; tody_id := 'tody-kitchen-do-the-dishes';    tekst := 'Sett inn i oppvaskmaskinen';
    when 'oppvask-benk' then p := 15; tody_id := 'tody-kitchen-wipe-counters';    tekst := 'Tørk av kjøkkenbenken';
    when 'oppvask-vask' then p := 15; tody_id := null;                            tekst := 'Rengjør kjøkkenvasken';
    when 'rest-ut'      then p := 18; tody_id := 'tody-kitchen-take-out-garbage'; tekst := 'Ta ut restavfallet';
    when 'rest-pose'    then p := 15; tody_id := null;                            tekst := 'Sett ny pose i restavfallet';
    when 'komfyr'       then p := 15; tody_id := 'tody-kitchen-clean-stove-top'; tekst := 'Rengjør komfyrtoppen';
    when 'kaffemaskin'  then p := 15; tody_id := 'tody-kitchen-kaffemaskin';      tekst := 'Rengjør kaffemaskinen';
    when 'vask-pa'      then p := 18; tody_id := null;                            tekst := 'Sett på en klesvask';
    when 'vask-tork'    then p := 18; tody_id := null;                            tekst := 'Heng klesvasken til tørk eller legg den i tørketrommelen';
    when 'vask-brett'   then p := 20; tody_id := null;                            tekst := 'Brett klærne og legg dem på plass';
    else return 'ukjent steg';
  end case;
  if steg in ('komfyr','kaffemaskin') then
    kjede := steg; gruppe := steg; bonus := 0; stegene := array[steg];
  elsif steg like 'oppvask-%' then
    kjede := 'oppvask'; gruppe := 'oppvask'; bonus := 15;
    stegene := array['oppvask-ut','oppvask-inn','oppvask-benk','oppvask-vask'];
  elsif steg like 'vask-%' then
    kjede := 'klesvask'; gruppe := 'klesvask'; bonus := 15;
    stegene := array['vask-pa','vask-tork','vask-brett'];
  else
    kjede := 'rest'; gruppe := 'søppel'; bonus := 5;
    stegene := array['rest-ut','rest-pose'];
  end if;

  -- Samme valg som appen: den eldste åpne runden (siste 18 timer) som mangler steget. Åpen = ikke alle stegene ført.
  select r.run into runde
    from (select c.run, max(c.at) as sist from chore_log c
           where c.chore = any(stegene) and c.at > tid - interval '18 hours' and c.run is not null
           group by c.run) r
   where (select count(distinct d.chore) from chore_log d where d.run = r.run and d.chore = any(stegene)) < array_length(stegene, 1)
     and not exists (select 1 from chore_log d where d.run = r.run and d.chore = steg)
   order by r.sist asc limit 1;

  if runde is null then
    -- Ny runde. Er ingen runder i gang, ryddes gamle «neste steg»-oppgaver for kjeden (som appen)
    if not exists (
      select 1 from (select distinct c.run from chore_log c
                      where c.chore = any(stegene) and c.at > tid - interval '18 hours' and c.run is not null) r
       where (select count(distinct d.chore) from chore_log d where d.run = r.run and d.chore = any(stegene)) < array_length(stegene, 1)
    ) then
      delete from tasks where id ~ '^kjede-.{8}-' and substr(id, 16) = any(stegene)
         and not coalesce(done, false) and not coalesce(dropped, false);
      get diagnostics n = row_count; slettet := slettet + n;
    end if;
    runde := gen_random_uuid()::text;
  end if;

  select * into t from tasks where id = tody_id;
  vist := p;
  -- Tody-oppgaven krysses bare av når den kan det: gjentakende, eller åpen (som appen)
  if found and (t.e is not null or (not coalesce(t.done, false) and not coalesce(t.dropped, false))) then
    -- Samme utregning som appene bruker for husarbeid (poengDeler): 15 + minutter/3, høyst 10 ekstra
    vist := 15 + least(10, round(coalesce(t.m,0)/3.0)::int);
    p := 0;
    if t.e is not null then
      update tasks set next = dag + t.e, snooze = dag + t.e,
             log = coalesce(log, '[]'::jsonb) || to_jsonb(dag::text), updated_at = now()
       where id = tody_id;
    else
      update tasks set done = true, done_at = tid, updated_at = now() where id = tody_id;
    end if;
  else
    tody_id := null;
  end if;

  insert into chore_log (id, chore, at, task_id, log_day, run, kind, pts, label, feires)
  values (ny_id, steg, tid, tody_id, dag, runde, 'done', p, tekst, vist);

  full_runde := (select count(distinct chore) from chore_log where run = runde and chore = any(stegene)) = array_length(stegene, 1);

  -- «Neste steg»-oppgaven for steget lukkes (slettes, som i appen). Er runden full, går alle rundens oppgaver.
  delete from tasks
   where left(id, 15) = 'kjede-' || left(runde, 8) || '-'
     and (full_runde or substr(id, 16) in (select c.chore from chore_log c where c.run = runde));
  get diagnostics n = row_count; slettet := slettet + n;

  if full_runde and bonus > 0
     and (select count(distinct chore) from chore_log where run = runde and chore = any(stegene) and kind in ('done','clean')) = array_length(stegene, 1)
     and not exists (select 1 from chore_log where run = runde and kind = 'bonus') then
    insert into chore_log (chore, at, task_id, log_day, run, kind, pts, label, feires)
    values (kjede || '-bonus', tid, null, dag, runde, 'bonus', bonus, 'Hele kjeden: ' || gruppe, bonus);
  end if;

  -- En sletting endrer ikke tasks.updated_at: be om stille push, så telefonen trekker varselet for steget
  if slettet > 0 then update gjoreliste_stille_push set merke = null where id = 1; end if;
  return steg || ' registrert';
end $function$;

-- Opprydding 22.12.2026: åpne kjede-oppgaver som knappen lot ligge. Ingen poeng endres (chore_log røres ikke).
-- Slettes når steget er ført etter at oppgaven ble laget, eller når runden ikke har vært rørt på 18 timer
-- (da regner appen den ikke lenger som åpen, og en ny runde ville ryddet den).
delete from tasks k
 where k.id ~ '^kjede-.{8}-' and not coalesce(k.done, false) and not coalesce(k.dropped, false)
   and (exists (select 1 from chore_log c where c.chore = substr(k.id, 16) and c.at >= k.created_at)
     or not exists (select 1 from chore_log c where left(c.run, 8) = substr(k.id, 7, 8) and c.at > now() - interval '18 hours'));
