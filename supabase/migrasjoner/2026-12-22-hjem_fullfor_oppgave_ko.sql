-- Hjem sender en avkryssing på nytt når den ikke rakk fram (fl-hjem-01, angre-boblen 22.12.2026). To endringer mot
-- 2026-12-22-hjem_fullfor_oppgave_tåler_gjentak.sql: raden låses først, så to samtidige kall for samme gjøremål ikke
-- begge flytter datoen, og vinduet for «allerede ført» er ti minutter i stedet for ett.
-- Forrige utgave: backup.config_arkiv «funksjon-hjem_fullfor_oppgave-2026-12-22-0700».
create or replace function public.hjem_fullfor_oppgave(p_id text)
 returns jsonb
 language plpgsql
 set search_path to ''
as $function$
declare
  r public.tasks;
  dag date := (now() at time zone 'Europe/Oslo')::date;
begin
  perform 1 from public.tasks t where t.id = p_id for update;
  select * into r from public.tasks t
   where t.id = p_id and t.e is not null and t.next = dag + t.e
     and coalesce(t.log, '[]'::jsonb) ? dag::text and t.updated_at > now() - interval '10 minutes';
  if found then
    return jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next);
  end if;
  update public.tasks t set
    next   = case when t.e is not null then dag + t.e else t.next end,
    snooze = case when t.e is not null then dag + t.e else t.snooze end,
    log    = case when t.e is not null then coalesce(t.log, '[]'::jsonb) || to_jsonb(dag::text) else t.log end,
    done   = case when t.e is null then true else t.done end,
    done_at = case when t.e is null then now() else t.done_at end
  where t.id = p_id and coalesce(t.done, false) = false and coalesce(t.dropped, false) = false
  returning * into r;
  return case when r.id is null then null else jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next) end;
end $function$;
