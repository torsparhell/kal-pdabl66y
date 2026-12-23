-- Kan MacBooken bygge for vennene uten å bråke i et møte? (BYGG.md) Kjørt 23.12.2026. Kalles bare av Edge-funksjonen venner-start.
-- Sant bare når svaret er sikkert: Tors egne kalendere er hentet uten feil den siste timen, og ingenting der eller i mote_moter ligger mellom
-- nå og om 40 minutter. Hendelser på over åtte timer er vakter, ikke møter.
create or replace function public.venner_mac_ledig() returns boolean language sql stable security definer set search_path to '' as $f$
  with n as (select now() at time zone 'Europe/Oslo' naa)
  select exists (select 1 from innsamling.kalendere where rolle = 'tor')
    and not exists (select 1 from innsamling.kalendere where rolle = 'tor' and (feil is not null or sist_ok is null or sist_ok < now() - interval '1 hour'))
    and not exists (select 1 from innsamling.kalender k, n where k.rolle = 'tor' and not coalesce(k.heldag, false) and not coalesce(k.slettet, false) and coalesce(k.mitt_svar, '') <> 'declined'
      and coalesce(k.slutt - k.start, interval '3 hours') <= interval '8 hours' and k.start < n.naa + interval '40 minutes' and coalesce(k.slutt, k.start + interval '3 hours') > n.naa)
    and not exists (select 1 from public.mote_moter m, n where m.arkivert is null and m.start is not null
      and case when coalesce(m.heldag, false) then (m.start at time zone 'Europe/Oslo')::date = n.naa::date else m.start < now() + interval '40 minutes' and coalesce(m.slutt, m.start + interval '4 hours') > now() end) $f$;
revoke all on function public.venner_mac_ledig() from public, anon, authenticated;
grant execute on function public.venner_mac_ledig() to service_role;
