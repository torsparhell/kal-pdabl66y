-- Skal MacBooken være stille nå? (Tor 28.12.2026) Byggenes maskinvalg spør gjennom Edge-funksjonen mac-stille.
-- Sant når Tor sitter i et møte: et møte i Møter-appen, eller en avtale med klokkeslett i hans egne kalendere
-- (kasserer og torsparhell, og i privatkalenderen bare dem med SV i tittelen). Fra ti minutter før til møtet er slutt. Svarer bare ja eller nei, aldri hva møtet er.
create or replace function public.mac_stille()
returns boolean
language sql
stable
security definer
set search_path to ''
as $$
  select exists (
    select 1 from public.mote_moter m
    where m.heldag is not true and m.arkivert is null and coalesce(m.status, 'kommende') in ('kommende', 'avholdt')
      and now() >= m.start - interval '10 minutes'
      and now() < least(coalesce(m.slutt, m.start + interval '2 hours'), m.start + interval '8 hours')
  ) or exists (
    select 1 from public.kalender_kjente k
    where (k.kalender_id in ('kasserer@oslo.lokmann.no', 'torsparhell@gmail.com')
           -- Privatkalenderen («Tor privat»): bare avtaler med bokstavene SV i tittelen (Tor 28.12.2026)
           or (k.kalender_id = 'batblib@gmail.com' and k.tittel like '%SV%'))
      and k.slettet is null and k.start_tid is not null
      and k.start_tekst like '%T%' and k.slutt_tekst like '%T%'
      and now() >= k.start_tid - interval '10 minutes'
      -- Høyst åtte timer: en avtale som varer i dagevis, er ikke et møte Macen skal tie for
      and now() < least(case when k.slutt_tekst ~ '^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}' then k.slutt_tekst::timestamptz else k.start_tid + interval '1 hour' end,
                        k.start_tid + interval '8 hours')
  );
$$;
-- Bare Edge-funksjonen (service_role) får spørre: ingen app og ingen uten innlogging.
revoke all on function public.mac_stille() from public, anon, authenticated;
grant execute on function public.mac_stille() to service_role;
