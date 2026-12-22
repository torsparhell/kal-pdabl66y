-- Arkivert e-post krysser ikke av gjøremål med dato fram i tid (22.12.2026). Kjørt som migreringen arkivert_fram_i_tid.

CREATE OR REPLACE FUNCTION public.gjoremal_fram_i_tid(t tasks, p_dag date DEFAULT ((now() AT TIME ZONE 'Europe/Oslo'::text))::date)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
  -- 22.12.2026: arkivering av e-posten betyr ikke at gjøremålet er gjort når frist, dato, start eller åpning ligger fram i tid.
  -- d er fristen når den finnes (instruks-felles), ellers dagen gjøremålet ble lagt inn.
  select coalesce(greatest(t.frist, t.d, t.s, t.snooze) > p_dag, false)
$function$
;

CREATE OR REPLACE FUNCTION innsamling.epost_arkivert()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare n int;
begin
  if new.rolle <> 'innboks' or not coalesce(old.i_innboks, false) or coalesce(new.i_innboks, true) then return new; end if;
  -- «Arkiver, behold gjøremålet» i Brev: ikke kryss av noe for denne e-posten
  if new.message_id is not null and exists (select 1 from public.brev_behold_gjoremal b
      where b.message_id = new.message_id and b.tid > now() - interval '2 days') then return new; end if;
  with k as (
    update public.tasks t set done = true, done_at = now(), gjort_av = 'arkivert',
      note = concat_ws(' – ', t.note, 'krysset av: du arkiverte e-posten «' || left(coalesce(new.emne,''), 80) || '»')
    where not coalesce(t.done,false) and not coalesce(t.dropped,false)
      -- 22.12.2026: ikke når gjøremålet har frist, dato, start eller åpning fram i tid (Norgespris ble krysset av før det gikk an å bestille)
      and not public.gjoremal_fram_i_tid(t)
      and t.id in (select te.task_id from public.tasks_epost te
                   where te.epost_id = new.id or (new.message_id is not null and te.message_id = new.message_id)
                      or (new.trad is not null and te.trad = new.trad))
      -- Gjennomgang 21.12.2026: kryss bare av når ingen av e-postene gjøremålet er knyttet til, ligger i innboksen lenger
      and not exists (select 1 from public.tasks_epost te2 join innsamling.epost e2
                        on e2.id = te2.epost_id or (te2.message_id is not null and e2.message_id = te2.message_id)
                      where te2.task_id = t.id and e2.id <> new.id and e2.rolle = 'innboks' and coalesce(e2.i_innboks, false))
    returning 1)
  select count(*) into n from k;
  if n > 0 then return new; end if;
  -- Er e-posten knyttet til et åpent gjøremål fram i tid, er saken kjent: KI-en skal ikke vurdere den på nytt
  if exists (select 1 from public.tasks t join public.tasks_epost te on te.task_id = t.id
              where not coalesce(t.done,false) and not coalesce(t.dropped,false) and public.gjoremal_fram_i_tid(t)
                and (te.epost_id = new.id or (new.message_id is not null and te.message_id = new.message_id)
                     or (new.trad is not null and te.trad = new.trad))) then return new; end if;
  if new.dato < now() - interval '60 days' then return new; end if;
  if new.trad is not null and exists (select 1 from innsamling.epost s where s.trad = new.trad and s.rolle = 'sendt' and s.dato > new.dato) then return new; end if;
  if exists (select 1 from innsamling.live_ko k where k.epost_id = new.id and k.steg in ('regel','haiku')) then return new; end if;
  insert into innsamling.live_arkiv (epost_id) values (new.id) on conflict do nothing;
  return new;
end $function$
;

CREATE OR REPLACE FUNCTION public.brev_oppgaver_for_traad(p_token text, p_thr text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public._brev_sjekk_token(p_token);
  return coalesce((
    select jsonb_agg(distinct jsonb_build_object('thr', substring(kilde->>'url' from 'thread-f:([0-9]+)'),
                     'id', t.id, 't', t.t, 'done', t.done, 'dropped', t.dropped, 'd', t.d, 'gjentar', (t.e is not null or public.gjoremal_fram_i_tid(t)), 'fram', (t.e is null and public.gjoremal_fram_i_tid(t)),
                     'note', nullif(t.note, ''),
                     'pts', (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int)))
      from public.tasks t, jsonb_array_elements(case when jsonb_typeof(t.src) = 'array' then t.src else '[]'::jsonb end) as kilde
     where substring(kilde->>'url' from 'thread-f:([0-9]+)') = any(p_thr)), '[]'::jsonb);
end; $function$
;

CREATE OR REPLACE FUNCTION public.brev_oppgaver_for_epost(p_token text, p_mids text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public._brev_sjekk_token(p_token);
  return coalesce((
    select jsonb_agg(jsonb_build_object('mid', kilde->>'mid', 'id', t.id, 't', t.t, 'done', t.done, 'dropped', t.dropped, 'd', t.d,
                     'gjentar', (t.e is not null or public.gjoremal_fram_i_tid(t)), 'fram', (t.e is null and public.gjoremal_fram_i_tid(t)), 'note', nullif(t.note, ''),
                     'pts', (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int)))
      from public.tasks t, jsonb_array_elements(case when jsonb_typeof(t.src) = 'array' then t.src else '[]'::jsonb end) as kilde
     where kilde->>'mid' = any(p_mids)), '[]'::jsonb);
end; $function$
;

revoke all on function public.gjoremal_fram_i_tid(public.tasks, date) from public, anon, authenticated;
grant execute on function public.gjoremal_fram_i_tid(public.tasks, date) to service_role;
