-- Hjem: en avkryssing som kom fram uten at svaret kom tilbake (appen gikk i bakgrunnen, nettsiden ble lukket), sendes
-- på nytt ved neste åpning. Gikk det mer enn ti minutter, fikk et gjentakende gjøremål dagen og poengene to ganger.
-- Avkryssinger gjort uten nett før midnatt ble dessuten ført på dagen de ble sendt (2026-12-22-ko-hjem-14).
-- Nå kan appen sende med en nøkkel per avkryssing og tidspunktet den ble gjort. Eldre apper, som bare sender p_id, virker som før.
create table if not exists public.hjem_fullfort (
  nokkel text primary key,
  task_id text not null,
  tid timestamptz not null default now()
);
alter table public.hjem_fullfort enable row level security;
drop policy if exists owner_all on public.hjem_fullfort;
create policy owner_all on public.hjem_fullfort for all using (public.is_owner()) with check (public.is_owner());

drop function if exists public.hjem_fullfor_oppgave(text);
create or replace function public.hjem_fullfor_oppgave(p_id text, p_nokkel text default null, p_tid timestamptz default null)
 returns jsonb
 language plpgsql
 set search_path to ''
as $function$
declare
  r public.tasks;
  tidspunkt timestamptz := case when p_tid between now() - interval '14 days' and now() then p_tid else now() end;
  dag date := (tidspunkt at time zone 'Europe/Oslo')::date;
  senere boolean;
begin
  select * into r from public.tasks t where t.id = p_id for update;
  if not found then return null; end if;
  if p_nokkel is not null then
    insert into public.hjem_fullfort (nokkel, task_id) values (p_nokkel, p_id) on conflict (nokkel) do nothing;
    if not found then   -- samme avkryssing er alt ført
      return jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next);
    end if;
    delete from public.hjem_fullfort f where f.tid < now() - interval '60 days';
  end if;
  if r.e is not null and r.next = dag + r.e and coalesce(r.log, '[]'::jsonb) ? dag::text
     and r.updated_at > now() - interval '10 minutes' then
    return jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next);
  end if;
  -- Er gjøremålet gjort igjen etter dagen avkryssingen gjelder, flyttes ikke neste dato tilbake
  senere := exists (select 1 from jsonb_array_elements_text(coalesce(r.log, '[]'::jsonb)) l where l > dag::text);
  update public.tasks t set
    next   = case when t.e is not null and not senere then dag + t.e else t.next end,
    snooze = case when t.e is not null and not senere then dag + t.e else t.snooze end,
    log    = case when t.e is not null then coalesce(t.log, '[]'::jsonb) || to_jsonb(dag::text) else t.log end,
    done   = case when t.e is null then true else t.done end,
    done_at = case when t.e is null then tidspunkt else t.done_at end
  where t.id = p_id and coalesce(t.done, false) = false and coalesce(t.dropped, false) = false
  returning * into r;
  return case when r.id is null then null else jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next) end;
end $function$;
revoke all on function public.hjem_fullfor_oppgave(text, text, timestamptz) from public, anon;
grant execute on function public.hjem_fullfor_oppgave(text, text, timestamptz) to authenticated, service_role;
