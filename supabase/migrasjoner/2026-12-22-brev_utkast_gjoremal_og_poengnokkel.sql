-- Brev 22.12.2026 (feiljakt fl-brev-03 og fe-brev-10)
-- Gamle funksjonstekster: backup.config_arkiv, id 'funksjon-brev_claude_utkast_liste-for-2026-12-22' og
-- 'funksjon-brev_poeng-for-2026-12-22'.

-- 1. Utkast bestilt fra et gjøremål bærer gjøremålets id og tittel, så Brev kan krysse det av ved Send (fl-brev-03).
--    Bare åpne gjøremål som ikke gjentar seg – som «Svar …»-gjøremålene.
drop function if exists public.brev_claude_utkast_liste(text);
create function public.brev_claude_utkast_liste(p_token text)
 returns table(id uuid, konto text, til text, emne text, grunn text, laget timestamp with time zone, task_id text, task_tittel text)
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  return query select u.id, u.konto, u.til, u.emne, u.grunn, u.laget, t.id, t.t
    from public.brev_claude_utkast u
    left join public.tasks t on t.id = u.task_id and coalesce(t.done, false) = false
      and coalesce(t.dropped, false) = false and t.e is null
    where u.ferdig is null order by u.laget;
end; $function$;
revoke all on function public.brev_claude_utkast_liste(text) from public;
grant execute on function public.brev_claude_utkast_liste(text) to anon, authenticated, service_role;

-- 2. Poenghendelser med fast nøkkel fra appen: samme nøkkel teller bare én gang (fe-brev-10 – «arkiv» sendt på nytt
--    etter et tidsavbrudd der serveren likevel tok imot, ga doble poeng).
create table if not exists public.brev_poeng_sett (
  nokkel text primary key,
  tid timestamptz not null default now()
);
alter table public.brev_poeng_sett enable row level security;
drop policy if exists owner_all on public.brev_poeng_sett;
create policy owner_all on public.brev_poeng_sett for all using (public.is_owner()) with check (public.is_owner());

drop function if exists public.brev_poeng(text, text, text, text);
create function public.brev_poeng(p_hendelse text, p_id text default null, p_tekst text default null, p_token text default null, p_nokkel text default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare
  v_dag date := (now() at time zone 'Europe/Oslo')::date;
  v_ny boolean := false;
  v_n int;
begin
  perform public._brev_sjekk_token(p_token);
  if p_nokkel is not null and p_nokkel <> '' then
    insert into public.brev_poeng_sett (nokkel) values (p_nokkel) on conflict (nokkel) do nothing;
    get diagnostics v_n = row_count;
    if v_n = 0 then
      -- Sett før: serveren tok imot første gang, appen fikk bare ikke svaret
      return public._brev_poeng_status() || jsonb_build_object('ny', false);
    end if;
    delete from public.brev_poeng_sett where tid < now() - interval '30 days';
  end if;
  if p_hendelse = 'svar' then
    insert into public.wins (id, t, d, pts, src, at)
    values ('brev-svar-' || left(md5(coalesce(p_id, gen_random_uuid()::text)), 16), coalesce(p_tekst, 'Svarte på e-post'), v_dag, 10, 'brev-svar', now())
    on conflict (id) do nothing;
    get diagnostics v_n = row_count; v_ny := v_n > 0;
  elsif p_hendelse = 'svar-angre' then
    delete from public.wins where id = 'brev-svar-' || left(md5(coalesce(p_id,'')), 16);
  elsif p_hendelse = 'arkiv' then
    insert into public.wins (id, t, d, pts, src, at)
    values ('brev-arkiv-' || v_dag::text, 'Arkiverte 1 e-post i Brev', v_dag, 2, 'brev-arkiv', now())
    on conflict (id) do update set pts = public.wins.pts + 2, t = 'Arkiverte ' || ((public.wins.pts + 2) / 2) || ' e-poster i Brev', at = now();
    v_ny := true;
  elsif p_hendelse = 'arkiv-angre' then
    update public.wins set pts = greatest(0, pts - 2), t = 'Arkiverte ' || (greatest(0, pts - 2) / 2) || ' e-poster i Brev'
     where id = 'brev-arkiv-' || v_dag::text;
  elsif p_hendelse = 'tom' then
    insert into public.wins (id, t, d, pts, src, at)
    values ('brev-tom-' || v_dag::text, 'Tom innboks', v_dag, 25, 'brev-tom', now())
    on conflict (id) do nothing;
    get diagnostics v_n = row_count; v_ny := v_n > 0;
  else
    raise exception 'Ukjent hendelse %', p_hendelse;
  end if;
  return public._brev_poeng_status() || jsonb_build_object('ny', v_ny);
end; $function$;
revoke all on function public.brev_poeng(text, text, text, text, text) from public;
grant execute on function public.brev_poeng(text, text, text, text, text) to anon, authenticated, service_role;
