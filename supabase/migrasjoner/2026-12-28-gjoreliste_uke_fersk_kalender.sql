-- Ukevisningen i Gjøreliste leser innsamlerens kopi (innsamling.hendelser), som hentes fra Google hvert kvarter,
-- i stedet for kalender_kjente, som bare fylles når Almanakk eller Brev åpnes (Tor 28.12.2026).
-- Innsamleren henter bare 14 dager bakover og 120 dager fremover. Avtaler som begynner utenfor det, og kalendere
-- innsamleren ikke har fått hentet på et døgn, leses fortsatt fra kalender_kjente. Svaret har samme form som før.
create or replace function public.gjoreliste_uke(fra date)
returns table(tittel text, start_tekst text, slutt_tekst text, kalender text)
language sql
stable security definer
set search_path to 'public', 'pg_temp'
as $function$
  with grenser as (
    select (now() at time zone 'Europe/Oslo')::date - 13 fom, (now() at time zone 'Europe/Oslo')::date + 118 tom
  ), ferske as (
    select kalender_id, navn from innsamling.kalendere where navn ilike 'Tor%' and sist_ok > now() - interval '1 day'
  ), nye as (
    select i.kalender_id, i.event_id, i.tittel, f.navn kalender_navn, i.heldag,
      i.start at time zone 'Europe/Oslo' s, i.slutt at time zone 'Europe/Oslo' e,
      i.start at time zone 'Europe/Oslo' - i.start at time zone 'UTC' so,
      i.slutt at time zone 'Europe/Oslo' - i.slutt at time zone 'UTC' eo
    from innsamling.hendelser i join ferske f using (kalender_id) cross join grenser g
    where public.is_owner() and i.slettet is not true and coalesce(i.status, '') <> 'cancelled'
      and (i.start at time zone 'Europe/Oslo')::date >= g.fom
  ), k as (
    select n.tittel, n.kalender_navn,
      case when n.heldag then to_char(n.s, 'YYYY-MM-DD') else to_char(n.s, 'YYYY-MM-DD"T"HH24:MI:SS') || '+' || to_char(n.so, 'HH24:MI') end start_tekst,
      case when n.heldag then to_char(n.e, 'YYYY-MM-DD') else to_char(n.e, 'YYYY-MM-DD"T"HH24:MI:SS') || '+' || to_char(n.eo, 'HH24:MI') end slutt_tekst
    from nye n
    union all
    select g.tittel, g.kalender_navn, g.start_tekst, g.slutt_tekst
    from kalender_kjente g cross join grenser b
    where public.is_owner() and g.slettet is null and g.kalender_navn ilike 'Tor%'
      and (left(g.start_tekst,10)::date not between b.fom and b.tom
           or not exists (select 1 from ferske f where f.kalender_id = g.kalender_id))
      and not exists (select 1 from nye n where n.kalender_id = g.kalender_id and n.event_id = g.hendelse_id)
  ), h as (
    select k.tittel, k.start_tekst, k.slutt_tekst, k.kalender_navn, left(k.start_tekst,10)::date forste,
      case when k.slutt_tekst is null then left(k.start_tekst,10)::date
           when length(k.slutt_tekst) = 10 then k.slutt_tekst::date - 1
           when k.slutt_tekst::timestamptz - k.start_tekst::timestamptz < interval '1 day' then left(k.start_tekst,10)::date
           when substr(k.slutt_tekst,12,5) = '00:00' then left(k.slutt_tekst,10)::date - 1
           else left(k.slutt_tekst,10)::date end siste
    from k
    where left(k.start_tekst,10) < (fra + 7)::text and coalesce(left(k.slutt_tekst,10), left(k.start_tekst,10)) >= fra::text
  ), d as (
    select h.tittel, case when g.dag::date = h.forste then h.start_tekst else g.dag::date::text end start_tekst,
      h.slutt_tekst, h.kalender_navn
    from h cross join lateral generate_series(greatest(h.forste, fra)::timestamp,
      least(greatest(h.siste, h.forste), fra + 6)::timestamp, interval '1 day') g(dag)
  )
  select distinct on (d.tittel, d.start_tekst) d.tittel, d.start_tekst, d.slutt_tekst, d.kalender_navn
  from d order by d.tittel, d.start_tekst
$function$;
revoke all on function public.gjoreliste_uke(date) from public, anon;
grant execute on function public.gjoreliste_uke(date) to authenticated, service_role;
