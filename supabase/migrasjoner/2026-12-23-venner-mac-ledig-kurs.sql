-- Møtesjekken for MacBooken: et heldagskurs (8–14 timer) er et møte. Før var alt over åtte timer regnet som vakt, uansett kalender.
-- Nå er det bare i jobbkalenderen en lang hendelse er en vakt. Over 14 timer er det en reise eller lignende. Rettighetene beholdes. Kjørt 23.12.2026.
create or replace function public.venner_mac_ledig(p_minutter integer default 40) returns boolean language sql stable security definer set search_path to '' as $f$
  with n as (select now() at time zone 'Europe/Oslo' naa)
  select exists (select 1 from innsamling.kalendere where rolle = 'tor')
    and not exists (select 1 from innsamling.kalendere where rolle = 'tor' and (feil is not null or sist_ok is null or sist_ok < now() - interval '1 hour'))
    and not exists (select 1 from innsamling.kalender k, n where k.rolle = 'tor' and not coalesce(k.heldag, false) and not coalesce(k.slettet, false) and coalesce(k.mitt_svar, '') <> 'declined'
      and coalesce(k.slutt - k.start, interval '3 hours') <= case when exists (select 1 from innsamling.kalendere j where j.rolle = 'tor' and j.navn ilike '%jobbkalender%' and k.kalender in (j.kalender_id, j.navn)) then interval '8 hours' else interval '14 hours' end
      and k.start < n.naa + make_interval(mins => p_minutter) and coalesce(k.slutt, k.start + interval '3 hours') > n.naa)
    and not exists (select 1 from public.mote_moter m, n where m.arkivert is null and m.start is not null
      and case when coalesce(m.heldag, false) then (m.start at time zone 'Europe/Oslo')::date = n.naa::date else m.start < now() + make_interval(mins => p_minutter) and coalesce(m.slutt, m.start + interval '4 hours') > now() end) $f$;
