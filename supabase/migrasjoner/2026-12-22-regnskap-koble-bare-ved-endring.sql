-- Feiljakt 2026-12-22-yt-regnskap-06: regnskap_koble() (1,35 s, sletter og bygger regnskap_kobling og regnskap_uten_betaling)
-- gikk 100+ ganger i døgnet uten at noe var endret. Nå merkes behovet bare når noe faktisk er endret:
--   * regnskap_banklinjer: triggeren var «for each statement» og merket ved hvert kall til regnskap_banklinjer_lagre, også når
--     ingen linje var ny eller endret. Nå tre triggere med overgangstabell – de merker bare når setningen rørte minst én rad.
--   * regnskap_tlf_tekst: merker bare når en tekst ble satt inn eller endret.
--   * Fiken: nye og endrede kjøp, posteringer, salg, bilag i innboksen og fakturaer merker selv (før ventet de på :33/:48).
--     innboks og fakturaer får nytt rundenummer hver time; det alene er ikke en endring.
--   * fiken.innboks_skann: et bilag som er lest (innboks-skann) merker.
--   * Edge-funksjonen regnskap-live kjører ikke lenger hele koblingen først i hver runde (hvert 10. minutt); den kjører den bare
--     når noe er merket, og merker selv når den har koblet noe.
--   * Sikkerhetsnettet «regnskap-koble-fast» går én gang i timen (:48) i stedet for to (:33 og :48).
-- Koblingen kjøres som før av minutt-tikket (regnskap_koble_ved_behov) innen ett minutt etter at noe er merket.

create or replace function public.regnskap_koble_merk_ved_endring() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if exists (select 1 from endret) then perform public.regnskap_koble_merk(); end if;
  return null;
end $f$;
revoke all on function public.regnskap_koble_merk_ved_endring() from public, anon, authenticated;

-- innboks og fakturaer: rundenummeret (sist_sett_runde) skrives hver runde og teller ikke som endring
create or replace function public.regnskap_koble_merk_fiken_innboks() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if exists (select 1 from endret n join gammel o on o.document_id = n.document_id
              where (to_jsonb(n) - 'sist_sett_runde') is distinct from (to_jsonb(o) - 'sist_sett_runde')) then
    perform public.regnskap_koble_merk();
  end if;
  return null;
end $f$;
revoke all on function public.regnskap_koble_merk_fiken_innboks() from public, anon, authenticated;

create or replace function public.regnskap_koble_merk_fiken_fakturaer() returns trigger
 language plpgsql security definer set search_path to ''
as $f$
begin
  if exists (select 1 from endret n join gammel o on o.invoice_id = n.invoice_id
              where (to_jsonb(n) - 'sist_sett_runde') is distinct from (to_jsonb(o) - 'sist_sett_runde')) then
    perform public.regnskap_koble_merk();
  end if;
  return null;
end $f$;
revoke all on function public.regnskap_koble_merk_fiken_fakturaer() from public, anon, authenticated;

drop trigger if exists regnskap_bilag_finn_etter on public.regnskap_banklinjer;
drop trigger if exists regnskap_koble_ny on public.regnskap_banklinjer;
drop trigger if exists regnskap_koble_endret on public.regnskap_banklinjer;
drop trigger if exists regnskap_koble_slettet on public.regnskap_banklinjer;
create trigger regnskap_koble_ny after insert on public.regnskap_banklinjer
  referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring();
create trigger regnskap_koble_endret after update on public.regnskap_banklinjer
  referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring();
create trigger regnskap_koble_slettet after delete on public.regnskap_banklinjer
  referencing old table as endret for each statement execute function public.regnskap_koble_merk_ved_endring();

do $$
declare t text;
begin
  foreach t in array array['kjop', 'posteringer', 'salg', 'innboks_skann'] loop
    execute format('drop trigger if exists regnskap_koble_ny on fiken.%I', t);
    execute format('drop trigger if exists regnskap_koble_endret on fiken.%I', t);
    execute format('create trigger regnskap_koble_ny after insert on fiken.%I referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
    execute format('create trigger regnskap_koble_endret after update on fiken.%I referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
  end loop;
  foreach t in array array['innboks', 'fakturaer'] loop
    execute format('drop trigger if exists regnskap_koble_ny on fiken.%I', t);
    execute format('drop trigger if exists regnskap_koble_endret on fiken.%I', t);
    execute format('create trigger regnskap_koble_ny after insert on fiken.%I referencing new table as endret for each statement execute function public.regnskap_koble_merk_ved_endring()', t);
    execute format('create trigger regnskap_koble_endret after update on fiken.%I referencing old table as gammel new table as endret for each statement execute function public.regnskap_koble_merk_fiken_%s()', t, t);
  end loop;
end $$;

create or replace function public.regnskap_tlf_tekst(p_tekster jsonb)
 returns integer language plpgsql security definer set search_path to 'public'
as $function$
declare n int;
begin
  if not is_owner() then raise exception 'Ikke tilgang'; end if;
  insert into regnskap_innboks_forklaring (document_id, tlf_tekst, laget)
  select (e.key)::bigint, left(e.value #>> '{}', 20000), now() from jsonb_each(p_tekster) e
  on conflict (document_id) do update set tlf_tekst = excluded.tlf_tekst
   where regnskap_innboks_forklaring.tlf_tekst is distinct from excluded.tlf_tekst;
  get diagnostics n = row_count;
  -- kjøres av minutt-tikket innen ett minutt (13.12.2026) – bare når en tekst faktisk er ny eller endret (22.12.2026)
  if n > 0 then perform regnskap_koble_merk(); end if;
  return n;
end $function$;

select cron.schedule('regnskap-koble-fast', '48 * * * *', 'select public.regnskap_koble_merk()');
