-- Brev: linja med ett gjøremål øverst i innboksen (iPhone og Mac) viser fontenen først når den er forfalt, til den er
-- krysset av (Tor 28.12.2026). Gjentakende gjøremål er ellers ikke med der. «Vis en annen» hopper over den resten av
-- dagen, som før. Appene er ikke endret: valget og avkryssingen skjer her.
do $$
declare d text := pg_get_functiondef('public.brev_neste_gjoremal(text,text[])'::regprocedure);
  fra text := '  -- Rekkefølgen på måtene å velge på, ut fra situasjonen';
begin
  if position(fra in d) = 0 or position('fontvann' in d) > 0 then raise exception 'uventet brev_neste_gjoremal'; end if;
  execute replace(d, fra, $n$  -- Fontenen først når den er forfalt (Tor 28.12.2026), samme regel som Store.fonteneNaa i Gjøreliste
  select t.id, t.t, coalesce(nullif(t.m,0), 15) m,
         (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int) pts
    into valgt from public.tasks t
   where t.id in ('fontvann', 'fontrens', 'fontfilter') and not coalesce(t.done,false) and not coalesce(t.dropped,false)
     and coalesce(t.deleg,'') = '' and (t.s is null or t.s <= idag) and (t.snooze is null or t.snooze <= idag)
     and greatest(coalesce(t.next, t.d, idag), coalesce(t.snooze, '-infinity'::date)) <= idag
     and not (t.id = any(coalesce(p_hopp,'{}')))
   order by greatest(coalesce(t.next, t.d, idag), coalesce(t.snooze, '-infinity'::date)), t.id limit 1;
  if found then
    return jsonb_build_object('id', valgt.id, 't', valgt.t, 'm', valgt.m, 'pts', valgt.pts, 'modus', 'frist',
      'grunn', 'På tide', 'igjen', (select count(*) from _kand) + 1);
  end if;

$n$ || fra);
end $$;

create or replace function public.brev_fullfor_oppgave(p_token text, p_id text, p_done boolean)
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare r public.tasks; h public.gjoreliste_hendelser; idag date := (now() at time zone 'Europe/Oslo')::date;
begin
  perform public._brev_sjekk_token(p_token);
  -- Fontenen (Tor 28.12.2026) er det eneste gjentakende som vises i Brev: krysses av som i Gjøreliste (ny dato, dagen i
  -- loggen og en rad i Historikk). Bare når den er forfalt, så et nytt forsøk etter et tidsavbrudd ikke fører den to ganger.
  if p_id in ('fontvann', 'fontrens', 'fontfilter') and exists (select 1 from public.tasks t where t.id = p_id and t.e is not null) then
    if p_done then
      select * into r from public.tasks t where t.id = p_id and not coalesce(t.dropped, false)
         and coalesce(t.next, t.d, idag) <= idag and (t.snooze is null or t.snooze <= idag) for update;
      if r.id is null then return null; end if;
      perform public.hjem_fullfor_oppgave(p_id);
    else
      -- Angre i boblen: slik den var før avkryssingen i Brev, og raden i Historikk tas bort
      select * into h from public.gjoreliste_hendelser x where x.task_id = p_id and x.symbol = 'house' and not coalesce(x.angret, false)
         and x.tid > now() - interval '10 minutes' order by x.tid desc limit 1;
      if h.id is null then return null; end if;
      update public.tasks t set next = (h.angre->'forrige'->>'next')::date, snooze = (h.angre->'forrige'->>'snooze')::date,
             log = coalesce(nullif(h.angre->'forrige'->'log', 'null'::jsonb), '[]'::jsonb)
       where t.id = p_id and jsonb_array_length(coalesce(t.log, '[]'::jsonb))
             = jsonb_array_length(coalesce(nullif(h.angre->'forrige'->'log', 'null'::jsonb), '[]'::jsonb)) + 1
       returning * into r;
      if r.id is null then return null; end if;
      delete from public.gjoreliste_hendelser x where x.id = h.id;
    end if;
    return jsonb_build_object('id', r.id, 't', r.t, 'done', p_done);
  end if;
  if p_done then
    -- Gjentakende gjøremål (e) rører vi ikke; de hukes av i gjørelista
    update public.tasks set done = true, done_at = now()
     where id = p_id and e is null and coalesce(done, false) = false and coalesce(dropped, false) = false
     returning * into r;
  else
    update public.tasks set done = false, done_at = null
     where id = p_id and done = true
     returning * into r;
  end if;
  return case when r.id is null then null else jsonb_build_object('id', r.id, 't', r.t, 'done', r.done) end;
end; $function$;
