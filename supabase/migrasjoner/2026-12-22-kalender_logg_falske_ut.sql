-- 419 falske linjer ut av kalender_logg (ko3-brev, kontroll 22.12.2026): 412 «gjenopprettet» og 7 «slettet» fra de siste seks dagene for
-- bursdagen som bare synes for den ene Google-kontoen (årsaken er rettet i 2026-12-22-kalender-logg-delvis-synlig.sql).
-- Kopi: backup.kalender_logg_falske_20261222. Tilbake: insert into public.kalender_logg select * from backup.kalender_logg_falske_20261222;
-- Eldre linjer av samme slag (før 16.12 kl. 09) er ikke med i de 419 og står igjen.
create table backup.kalender_logg_falske_20261222 as
  select l.* from public.kalender_logg l join public.kalender_kjente k using (kalender_id, hendelse_id)
  where l.kilde = 'utenfor appene' and l.tid > '2026-12-16 08:00+00' and k.delvis_synlig and k.slettet is null
    and ((l.handling = 'gjenopprettet' and l.google_tid = k.google_oppdatert) or (l.handling = 'slettet' and l.google_tid is null));
do $$ declare g int; s int; n int; begin
  select count(*) filter (where handling = 'gjenopprettet'), count(*) filter (where handling = 'slettet') into g, s from backup.kalender_logg_falske_20261222;
  if (g, s) is distinct from (412, 7) then raise exception 'ventet 412 og 7, fant % og %', g, s; end if;
  delete from public.kalender_logg l using backup.kalender_logg_falske_20261222 b where b.id = l.id;
  get diagnostics n = row_count;
  if n <> 419 then raise exception 'slettet %', n; end if;
end $$;
