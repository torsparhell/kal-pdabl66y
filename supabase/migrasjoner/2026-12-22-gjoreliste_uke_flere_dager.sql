-- ko-gjoreliste-16 (kontroll 22.12.2026): uka i avtaleoppgaver viste en hendelse over flere dager bare på den første
-- dagen, og ikke i det hele tatt når den begynte uka før. Nå én rad per dag i uka: den første dagen som før (med
-- klokkeslett), de neste med bare datoen (vises uten klokkeslett, og regnes ikke som «i møte nå» i appene).
-- Sluttdatoen på en heldagshendelse er dagen etter, og 00:00 hører til dagen før. En vakt som går over midnatt og
-- varer under et døgn, står fortsatt bare på dagen den begynner. Appene og nettsiden leser svaret som før.
-- Angre: supabase/migrasjoner/2026-12-19-gjoreliste_uke_avtale.sql.
create or replace function public.gjoreliste_uke(fra date)
 returns table(tittel text, start_tekst text, slutt_tekst text, kalender text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  with h as (
    select k.tittel, k.start_tekst, k.slutt_tekst, k.kalender_navn, left(k.start_tekst,10)::date forste,
      case when k.slutt_tekst is null then left(k.start_tekst,10)::date
           when length(k.slutt_tekst) = 10 then k.slutt_tekst::date - 1
           when k.slutt_tekst::timestamptz - k.start_tekst::timestamptz < interval '1 day' then left(k.start_tekst,10)::date
           when substr(k.slutt_tekst,12,5) = '00:00' then left(k.slutt_tekst,10)::date - 1
           else left(k.slutt_tekst,10)::date end siste
    from kalender_kjente k
    where public.is_owner() and k.slettet is null and k.kalender_navn ilike 'Tor%'
      and left(k.start_tekst,10) < (fra + 7)::text and coalesce(left(k.slutt_tekst,10), left(k.start_tekst,10)) >= fra::text
  ), d as (
    select h.tittel, case when g.dag::date = h.forste then h.start_tekst else g.dag::date::text end start_tekst,
      h.slutt_tekst, h.kalender_navn
    from h cross join lateral generate_series(greatest(h.forste, fra)::timestamp,
      least(greatest(h.siste, h.forste), fra + 6)::timestamp, interval '1 day') g(dag)
  )
  select distinct on (d.tittel, d.start_tekst) d.tittel, d.start_tekst, d.slutt_tekst, d.kalender_navn
  from d order by d.tittel, d.start_tekst
$function$;
