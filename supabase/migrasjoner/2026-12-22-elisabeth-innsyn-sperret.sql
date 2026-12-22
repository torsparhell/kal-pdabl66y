-- Kjørt 22.12.2026 (ko-elisabeth-09): Tors innlogging kan ikke lese Elisabeths data via endringsloggen, sikkerhetskopiene eller tors_endringer.
-- Loggradene beholdes som angre-vern og slettes etter 7 dager (backup.ta_oyeblikk).
alter policy owner_all on public.endringslogg
  using (is_owner() and tabell <> all (array['vaner_data','trening_data','vaner_meldinger','trening_meldinger','elisabeth_onsker','vaner_oppsett']))
  with check (is_owner() and tabell <> all (array['vaner_data','trening_data','vaner_meldinger','trening_meldinger','elisabeth_onsker','vaner_oppsett']));
alter policy owner_all on public.vaner_oppsett
  using (is_owner() and nokkel !~ '(data_for_agent|data_rettet)')
  with check (is_owner() and nokkel !~ '(data_for_agent|data_rettet)');
create or replace view public.tors_endringer with (security_invoker=on) as
 select id, at, tabell, rad_id, handling, aktor, epost, endret from public.endringslogg e
 where aktor = 'tor' and tabell <> all (array['vaner_data','trening_data','vaner_meldinger','trening_meldinger','elisabeth_onsker','vaner_oppsett'])
   and at > coalesce((select forrige_kjoring.startet from public.forrige_kjoring), now() - interval '1 day')
 order by at;
