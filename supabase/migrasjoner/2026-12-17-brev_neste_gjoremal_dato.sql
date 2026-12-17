-- Gjøremål lagt på en dag fram i tid foreslås ikke før den dagen (Tor 17.12.2026: bursdagshilsen 16.1 kom øverst i Brev)
CREATE OR REPLACE FUNCTION public.brev_neste_gjoremal(p_token text DEFAULT NULL::text, p_hopp text[] DEFAULT '{}'::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  idag date := (now() at time zone 'Europe/Oslo')::date;
  naa time := (now() at time zone 'Europe/Oslo')::time;
  time_ int := extract(hour from (now() at time zone 'Europe/Oslo'))::int;
  lukket int;
  tommel jsonb;
  modus text;
  valgt record;
  forsok text;
begin
  perform public._brev_sjekk_token(p_token);

  -- Hvor mye som er gjort i dag (gjort eller strøket)
  select count(*) into lukket from public.tasks
   where (done and (done_at at time zone 'Europe/Oslo')::date = idag)
      or (dropped and (dropped_at at time zone 'Europe/Oslo')::date = idag);

  -- Tor sin tommel per måte å velge på, siste 30 dager
  select coalesce(jsonb_object_agg(m, s), '{}'::jsonb) into tommel from (
    select data->>'modus' m, sum(verdi) s from public.spill_logg
     where eksperiment = 'brev_neste' and hendelse = 'tommel' and dag >= idag - 30
     group by 1) x;

  create temp table if not exists _kand (id text, t text, m int, pts int, score numeric, frist date, p text) on commit drop;
  truncate _kand;
  insert into _kand
  select t.id, t.t, coalesce(nullif(t.m,0), 15),
         (case coalesce(t.i,0) when 2 then 30 when 1 then 20 else 10 end) + least(30, round(coalesce(t.m,0)/3.0)::int),
         coalesce(t.imp, 3) * 10
         + case when t.frist is null then 0 when t.frist <= idag then 20 when t.frist <= idag + 2 then 14 when t.frist <= idag + 7 then 7 else 0 end
         + least(20, greatest(0, coalesce(t.hast, case t.i when 2 then 15 when 1 then 8 else 0 end)))
         + least(10, greatest(0, idag - coalesce(t.created_at at time zone 'Europe/Oslo', now())::date) / 2.0),
         t.frist, t.p
    from public.tasks t
   where coalesce(t.done,false) = false and coalesce(t.dropped,false) = false
     and t.e is null
     and t.id not like 'tody-%' and t.id not like 'kjede-%'
     and coalesce(t.deleg,'') = ''
     and coalesce(t.needs_triage,false) = false
     and coalesce(t.star,0) <> -1
     and (t.s is null or t.s <= idag)
     -- Gjøremål lagt på en dag fram i tid (f.eks. bursdagshilsen 16.1) foreslås ikke før den dagen (Tor 17.12.2026)
     and (t.d is null or t.d <= idag)
     and (t.snooze is null or t.snooze <= idag)
     and not (t.id = any(coalesce(p_hopp,'{}')))
     and not exists (select 1 from public.meetings mm where mm.id = t.mt and (mm.brief or mm.d >= idag))
     and not exists (select 1 from public.meetings mm where mm.id = t.after and mm.d >= idag)
     and not (t.kl is not null and coalesce(t.snooze, t.d) = idag and t.kl ~ '^\d{1,2}:\d{2}$' and t.kl::time > naa);

  -- Rekkefølgen på måtene å velge på, ut fra situasjonen
  foreach forsok in array (
    case
      when exists (select 1 from _kand where frist <= idag) then array['frist','start','mest','viktigst']
      when time_ >= 21 or time_ < 6 then array['kveld','mest','viktigst']
      when lukket = 0 then array['start','mest','viktigst']
      when lukket >= 3 then array['viktigst','mest','start']
      else array['mest','start','viktigst']
    end)
  loop
    -- Måter Tor har gitt tydelig tommel ned, hoppes over (unntatt frist)
    continue when forsok <> 'frist' and coalesce((tommel->>forsok)::int, 0) <= -2;
    if forsok = 'frist' then
      select * into valgt from _kand where frist <= idag order by score desc, m limit 1;
    elsif forsok in ('start','kveld') then
      select * into valgt from _kand where m <= 10 order by score desc, m limit 1;
    elsif forsok = 'mest' then
      select * into valgt from _kand where m <= 30 order by score / greatest(m,3) desc, score desc limit 1;
    else
      select * into valgt from _kand where m <= 60 order by score desc, m limit 1;
    end if;
    if valgt.id is not null then modus := forsok; exit; end if;
  end loop;

  if valgt.id is null then
    select * into valgt from _kand order by score desc, m limit 1;
    modus := 'viktigst';
  end if;
  if valgt.id is null then return null; end if;

  return jsonb_build_object(
    'id', valgt.id, 't', valgt.t, 'm', valgt.m, 'pts', valgt.pts, 'modus', modus,
    'grunn', case modus
      when 'frist' then case when valgt.frist < idag then 'Fristen har gått ut' else 'Frist i dag' end
      when 'start' then 'Kjapp start'
      when 'kveld' then 'Kjapp en'
      when 'mest' then 'Mye for lite'
      else 'Viktigst nå' end,
    'igjen', (select count(*) from _kand));
end; $function$
;
