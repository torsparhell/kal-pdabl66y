-- Rett etter 2026-12-31-elisabeth-skall-lager.sql: dataene, cron-jobben og det som ikke lenger brukes. Bare for den ekte databasen.
set local lock_timeout = '3s';
update public.elisabeth_reserver set pakke = 'no.sparhell.e1', brukt_av = 'bestilling', opprettet = klar where nokkel = 'e1';
-- e2 er Handle (no.sparhell.app04), ikke et skall og ikke en bestilling (Tor 30.12.2026). Den kan aldri deles ut igjen.
update public.elisabeth_reserver set pakke = 'no.sparhell.app04', brukt_av = 'Handle', holdt_av = 'Handle', navn_i_play = 'Handle', opprettet = klar where nokkel = 'e2';
-- e3 og e4 har egne skall under arbeid. De deles ikke ut, og bestillingene deres røres ikke av fordelingen.
insert into public.elisabeth_reserver (nokkel, nr, navn_i_play, pakke, brukt, brukt_av, holdt_av) values
  ('e3', 3, 'Ny app', 'no.sparhell.app06', now(), 'bestilling', 'e3'), ('e4', 4, 'Ny app', 'no.sparhell.app07', now(), 'bestilling', 'e4') on conflict (nokkel) do nothing;
delete from public.vaner_oppsett where nokkel = 'nye_apper:reserve_varslet';
drop function if exists public.elisabeth_nye_apper_varsle(text);
select cron.alter_job(jobid, command := 'select public.elisabeth_vakt_kjor()') from cron.job where jobname = 'elisabeth-vakt';
