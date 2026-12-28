-- Leser kalenderne fra innsamlerens kopi (innsamling.hendelser), som serveren henter rett fra Google hvert kvarter,
-- i stedet for kalender_kjente, som bare fylles når appene åpnes (Tor 28.12.2026: kopien var for gammel).
-- Er en av kalenderne ikke hentet på to timer, svarer den null (vet ikke): da går automatiske bygg på GitHub.
-- Avtaler Tor har takket nei til, teller ikke. Erstatter funksjonen i 2026-12-28-mac_stille.sql.
create or replace function public.mac_stille()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select case
    when exists (
      select 1 from public.mote_moter m
      where m.heldag is not true and m.arkivert is null and coalesce(m.status, 'kommende') in ('kommende', 'avholdt')
        and now() >= m.start - interval '10 minutes'
        and now() < least(coalesce(m.slutt, m.start + interval '2 hours'), m.start + interval '8 hours')
    ) or exists (
      select 1 from innsamling.hendelser h
      where (h.kalender_id in ('kasserer@oslo.lokmann.no', 'torsparhell@gmail.com')
             -- Privatkalenderen («Tor privat»): bare avtaler med bokstavene SV i tittelen (Tor 28.12.2026)
             or (h.kalender_id = 'batblib@gmail.com' and h.tittel like '%SV%'))
        and h.slettet is not true and h.heldag is not true and coalesce(h.status, '') <> 'cancelled'
        and coalesce(h.mitt_svar, '') <> 'declined'
        and now() >= h.start - interval '10 minutes'
        -- Høyst åtte timer: en avtale som varer i dagevis, er ikke et møte Macen skal tie for
        and now() < least(coalesce(h.slutt, h.start + interval '1 hour'), h.start + interval '8 hours')
    ) then true
    when (select count(*) from innsamling.kalendere k
          where k.kalender_id in ('kasserer@oslo.lokmann.no', 'torsparhell@gmail.com', 'batblib@gmail.com')
            and k.sist_ok > now() - interval '2 hours') < 3 then null
    else false
  end;
$$;
revoke all on function public.mac_stille() from public, anon, authenticated;
grant execute on function public.mac_stille() to service_role;
