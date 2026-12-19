-- Banklinjer hentes automatisk én gang i døgnet (Tor 19.12.2026). To veier prøves en uke, evalueres 26.12.2026:
--   A: bakgrunnsoppdatering i Regnskap-appen (kilde app-bakgrunn) – og app-forgrunn når Tor åpner appen selv
--   B: døgnjobben på PC-en «visning» (kilde visning-pc, visning/banklinjer/)
-- Appen bruker Tors innlogging (is_owner). PC-en har ingen Supabase-innlogging, bare nøkkelen «regnskap_henter»
-- i Vault, som installer.ps1 henter med engangskoden (visning_oppsett).

-- 1. Nøkkelen til PC-en (lages én gang, verdien er tilfeldig og ligger bare i Vault og på PC-en)
do $$ begin
  if not exists (select 1 from vault.secrets where name = 'regnskap_henter') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(24), 'hex'), 'regnskap_henter');
  end if;
end $$;

create or replace function public.regnskap_henter_tilgang(p_nokkel text) returns boolean
language plpgsql stable security definer set search_path to 'public', 'vault' as $$
begin
  if public.is_owner() then return true; end if;
  return p_nokkel is not null
     and p_nokkel = (select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_henter');
end $$;
revoke execute on function public.regnskap_henter_tilgang(text) from public, anon, authenticated;

-- 2. Loggen: start skrives FØR hentingen, så et forsøk som blir avbrutt (iOS stopper appen, PC-en slås av) står igjen
--    uten «ferdig». En tom logg betyr da «kjørte ikke», ikke «gikk fint».
create or replace function public.regnskap_hent_logg_start(p_kilde text, p_detaljer jsonb default null, p_nokkel text default null)
returns bigint language plpgsql security definer set search_path to '' as $$
declare v bigint;
begin
  if not public.regnskap_henter_tilgang(p_nokkel) then raise exception 'Ikke tilgang'; end if;
  insert into public.regnskap_hent_logg (kilde, detaljer) values (p_kilde, p_detaljer) returning id into v;
  return v;
end $$;

create or replace function public.regnskap_hent_logg_ferdig(p_id bigint, p_innlogget boolean, p_nye_linjer integer default null,
  p_totalt_linjer integer default null, p_feil text default null, p_detaljer jsonb default null, p_nokkel text default null)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.regnskap_henter_tilgang(p_nokkel) then raise exception 'Ikke tilgang'; end if;
  update public.regnskap_hent_logg
     set ferdig = now(), innlogget = p_innlogget, nye_linjer = p_nye_linjer, totalt_linjer = p_totalt_linjer,
         feil = left(p_feil, 1000), detaljer = coalesce(detaljer, '{}'::jsonb) || coalesce(p_detaljer, '{}'::jsonb)
   where id = p_id and ferdig is null;
end $$;

grant execute on function public.regnskap_hent_logg_start(text, jsonb, text) to anon, authenticated;
grant execute on function public.regnskap_hent_logg_ferdig(bigint, boolean, integer, integer, text, jsonb, text) to anon, authenticated;

-- 3. Lagringen svarer nå med hvor mange linjer som var NYE (ikke sett før), og PC-en kan bruke den med nøkkelen.
--    Uendret for appen: samme navn og parametere (p_nokkel er ny og valgfri).
drop function if exists public.regnskap_banklinjer_lagre(text, jsonb, boolean);
create or replace function public.regnskap_banklinjer_lagre(p_konto text, p_linjer jsonb, p_komplett boolean default true, p_nokkel text default null)
returns integer language plpgsql security definer set search_path to '' as $$
declare v_nye integer;
begin
  if not public.regnskap_henter_tilgang(p_nokkel) then raise exception 'Ikke tilgang'; end if;
  -- Tor 13.12.2026: skriv bare linjer som faktisk er endret – før ble alle skrevet om ved hver oppdatering
  with skrevet as (
    insert into public.regnskap_banklinjer(linje_id, konto, dato, belop, tittel, tekst, mottaker, ignorert, forslag, data, sett, behandlet)
    select (x->>'id')::bigint, p_konto, (x->>'dato')::date, (x->>'belop')::numeric, x->>'tittel', x->>'tekst', x->>'mottaker',
           coalesce((x->>'ignorert')::boolean, false), x->>'forslag', x->'data', now(), false
    from jsonb_array_elements(p_linjer) x
    on conflict (linje_id) do update set konto = excluded.konto, dato = excluded.dato, belop = excluded.belop, tittel = excluded.tittel,
      tekst = excluded.tekst, mottaker = excluded.mottaker, ignorert = excluded.ignorert,
      forslag = coalesce(excluded.forslag, public.regnskap_banklinjer.forslag),
      data = coalesce(excluded.data, public.regnskap_banklinjer.data), sett = now(), behandlet = false
    where (public.regnskap_banklinjer.konto, public.regnskap_banklinjer.dato, public.regnskap_banklinjer.belop,
           public.regnskap_banklinjer.tittel, public.regnskap_banklinjer.tekst, public.regnskap_banklinjer.mottaker,
           public.regnskap_banklinjer.ignorert, public.regnskap_banklinjer.behandlet,
           public.regnskap_banklinjer.forslag, public.regnskap_banklinjer.data)
      is distinct from
          (excluded.konto, excluded.dato, excluded.belop, excluded.tittel, excluded.tekst, excluded.mottaker,
           excluded.ignorert, false,
           coalesce(excluded.forslag, public.regnskap_banklinjer.forslag), coalesce(excluded.data, public.regnskap_banklinjer.data))
    returning (xmax = 0) as ny
  )
  select count(*) filter (where ny) into v_nye from skrevet;
  if p_komplett then
    update public.regnskap_banklinjer set behandlet = true
     where not behandlet and konto = p_konto and linje_id not in (select (x->>'id')::bigint from jsonb_array_elements(p_linjer) x);
  end if;
  return v_nye;
end $$;
grant execute on function public.regnskap_banklinjer_lagre(text, jsonb, boolean, text) to anon, authenticated;

-- 4. Engangskoden på Visning gir også PC-ens nøkkel til banklinjejobben
create or replace function public.visning_oppsett(p_kode text) returns jsonb
language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  update innsamling.engangskode set brukt = now() where kode = upper(trim(p_kode)) and brukt is null and utloper > now();
  if not found then return '{}'::jsonb; end if;
  return jsonb_build_object(
    'brev_lytter', (select decrypted_secret from vault.decrypted_secrets where name = 'brev_lytter'),
    'beeper_lytter', (select decrypted_secret from vault.decrypted_secrets where name = 'beeper_lytter'),
    'regnskap_henter', (select decrypted_secret from vault.decrypted_secrets where name = 'regnskap_henter'));
end $$;
grant execute on function public.visning_oppsett(text) to anon, authenticated;

-- 5. Ukesoversikten får «avbrutt»: startet, men aldri ferdig (over 15 min siden)
create or replace view public.regnskap_hent_status as
select
  date_trunc('day', startet)::date as dag,
  kilde,
  count(*)                                        as forsok,
  count(*) filter (where feil is null and ferdig is not null) as uten_feil,
  count(*) filter (where innlogget is false)      as ikke_innlogget,
  sum(coalesce(nye_linjer, 0))                    as nye_linjer,
  min(startet::time)                              as forste,
  max(startet::time)                              as siste,
  count(*) filter (where ferdig is null and startet < now() - interval '15 minutes') as avbrutt
from public.regnskap_hent_logg
group by 1, 2
order by 1 desc, 2;
