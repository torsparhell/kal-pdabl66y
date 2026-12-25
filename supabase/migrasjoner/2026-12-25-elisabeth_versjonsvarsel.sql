-- Kan Elisabeths apper varsle om nye versjoner nå? vaner_oppsett «versjonsvarsel»: «på» (vanlig) eller «av» (utgaven sendes i stillhet).
-- Appene spør rett før de viser varselet (SvarSjekk.kt). Gir bare ja eller nei. Virker fra utgavene 25.12.2026.
-- Stille: update vaner_oppsett set verdi = 'av' where nokkel = 'versjonsvarsel';  Skru på igjen et døgn etter at utgaven ligger i Play.
create or replace function public.elisabeth_versjonsvarsel() returns boolean language sql stable security definer set search_path to 'public' as
$$ select coalesce((select verdi <> 'av' from vaner_oppsett where nokkel = 'versjonsvarsel'), true) $$;
revoke execute on function public.elisabeth_versjonsvarsel() from public, anon;
grant execute on function public.elisabeth_versjonsvarsel() to authenticated;
insert into public.vaner_oppsett (nokkel, verdi) values ('versjonsvarsel', 'på') on conflict do nothing;
-- Angre: drop function public.elisabeth_versjonsvarsel(); delete from public.vaner_oppsett where nokkel = 'versjonsvarsel';
