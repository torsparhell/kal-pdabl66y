-- Avvis på en vakt endret i TPO (Almanakk, også når Avvis trykkes i Jobb) lager et høyt prioritert gjøremål
-- med varsel: send e-post til Tjenestekontoret og avvis vaktene (Tor 20.12.2026).
-- Ett åpent gjøremål samler alle avviste vakter: nye linjer legges til så lenge det ikke er gjort.
create or replace function public.almanakk_tpo_avvist(p_tekst text)
returns text
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_id text;
  v_linje text := '• ' || btrim(p_tekst);
  v_ny boolean := false;
begin
  if not public.is_owner() then raise exception 'ikke tilgang'; end if;
  if coalesce(btrim(p_tekst), '') = '' then return null; end if;
  select id into v_id from tasks
   where origin = 'almanakk-tpo' and not done and not dropped
   order by created_at desc limit 1;
  if v_id is null then
    v_id := 'tpo-avvist-' || to_char(now() at time zone 'Europe/Oslo', 'YYYYMMDD-HH24MISS');
    insert into tasks (id, t, w, p, c, imp, hast, origin)
    values (v_id, 'Mail Tjenestekontoret og avvis vaktene',
            'Send en e-post til Tjenestekontoret og avvis disse endringene i TPO:' || chr(10) || v_linje
              || chr(10) || chr(10) || 'Teksten kan kopieres fra «Avvist – til planavdelingen» i Jobb › TPO.',
            'jobb', 'PC', 5, 20, 'almanakk-tpo');
    v_ny := true;
  elsif not exists (select 1 from tasks where id = v_id and position(v_linje in coalesce(w, '')) > 0) then
    update tasks set w = replace(coalesce(w, ''), chr(10) || chr(10) || 'Teksten kan kopieres',
                                 chr(10) || v_linje || chr(10) || chr(10) || 'Teksten kan kopieres'),
                     imp = 5, hast = 20, updated_at = now()
     where id = v_id;
    v_ny := true;
  end if;
  if v_ny then
    perform planlagt_push('Send e-post til Tjenestekontoret og avvis: ' || btrim(p_tekst),
                          'Avvis vakter i TPO', 'almanakk-tpo', null, v_id);
  end if;
  return v_id;
end $$;

revoke all on function public.almanakk_tpo_avvist(text) from public, anon;
grant execute on function public.almanakk_tpo_avvist(text) to authenticated;
