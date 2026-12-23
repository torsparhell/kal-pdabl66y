-- 1) Samme sjekk som før (2026-12-23-venner-mac-ledig.sql), men med valgfri lengde: 90 minutter før en kjede starter, 40 rett før hver jobb på Macen.
drop function if exists public.venner_mac_ledig();
create function public.venner_mac_ledig(p_minutter integer default 40) returns boolean language sql stable security definer set search_path to '' as $f$
  with n as (select now() at time zone 'Europe/Oslo' naa)
  select exists (select 1 from innsamling.kalendere where rolle = 'tor')
    and not exists (select 1 from innsamling.kalendere where rolle = 'tor' and (feil is not null or sist_ok is null or sist_ok < now() - interval '1 hour'))
    and not exists (select 1 from innsamling.kalender k, n where k.rolle = 'tor' and not coalesce(k.heldag, false) and not coalesce(k.slettet, false) and coalesce(k.mitt_svar, '') <> 'declined'
      and coalesce(k.slutt - k.start, interval '3 hours') <= interval '8 hours' and k.start < n.naa + make_interval(mins => p_minutter) and coalesce(k.slutt, k.start + interval '3 hours') > n.naa)
    and not exists (select 1 from public.mote_moter m, n where m.arkivert is null and m.start is not null
      and case when coalesce(m.heldag, false) then (m.start at time zone 'Europe/Oslo')::date = n.naa::date else m.start < now() + make_interval(mins => p_minutter) and coalesce(m.slutt, m.start + interval '4 hours') > now() end) $f$;
revoke all on function public.venner_mac_ledig(integer) from public, anon, authenticated;
grant execute on function public.venner_mac_ledig(integer) to service_role;

-- 2) Den private nøkkelen som låser opp sikkerhetskopiene av vennenes database. Lages én gang av Edge-funksjonen venner-kopi og byttes aldri ut her.
create or replace function public.venner_kopi_nokkel(p_ny text default null) returns text language plpgsql security definer set search_path to '' as $f$
begin
  perform pg_advisory_xact_lock(4714);
  if p_ny is not null and not exists (select 1 from vault.secrets where name = 'venneapper_kopi_privat') then
    perform vault.create_secret(p_ny, 'venneapper_kopi_privat', 'Privat nøkkel (JWK) til sikkerhetskopiene av Supabase-prosjektet venneapper. Uten den kan ingen kopi leses. Se venner/kopi/README.md i venneapper.');
  end if;
  return (select decrypted_secret from vault.decrypted_secrets where name = 'venneapper_kopi_privat');
end $f$;
revoke all on function public.venner_kopi_nokkel(text) from public, anon, authenticated;
grant execute on function public.venner_kopi_nokkel(text) to service_role;
