-- Husarbeid som gjentas, krysset av i Hjem, føres i Historikk i Gjøreliste med «Angre» (Tor 28.12.2026), som når det
-- krysses av i Gjøreliste (Store.complete og complete() på nettsiden). Resten av funksjonen er uendret.
create or replace function public.hjem_fullfor_oppgave(p_id text, p_nokkel text default null, p_tid timestamptz default null)
 returns jsonb
 language plpgsql
 set search_path to ''
as $function$
declare
  r public.tasks;
  forrige public.tasks;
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
  forrige := r;
  update public.tasks t set
    next   = case when t.e is not null and not senere then dag + t.e else t.next end,
    snooze = case when t.e is not null and not senere then dag + t.e else t.snooze end,
    log    = case when t.e is not null then coalesce(t.log, '[]'::jsonb) || to_jsonb(dag::text) else t.log end,
    done   = case when t.e is null then true else t.done end,
    done_at = case when t.e is null then tidspunkt else t.done_at end
  where t.id = p_id and coalesce(t.done, false) = false and coalesce(t.dropped, false) = false
  returning * into r;
  if r.id is not null and r.e is not null and (r.id like 'tody-%' or r.id in ('fontvann', 'fontrens', 'fontfilter')) then
    insert into public.gjoreliste_hendelser (tid, task_id, tekst, symbol, angre)
    values (tidspunkt, r.id, regexp_replace(r.t, '\s*\(Tody\)\s*$', ''), 'house', jsonb_build_object('forrige', to_jsonb(forrige)));
  end if;
  return case when r.id is null then null else jsonb_build_object('id', r.id, 'done', r.done, 'next', r.next) end;
end $function$;
