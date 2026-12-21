-- Regnskap: KI-sjekkens kjøringer og billige sjekk (Tor 13.12.2026)
-- «Jeg håper den da kun kjører på nye ting» + «legg inn det på Forsiden sammen med rapporten
-- som sier når KI-sjekk har kjørt så jeg alltid ser det».
--
-- regnskap_ki_sjekk_start(kilde) kjøres FØRST i hver KI-sjekk. Den teller det som er nytt siden
-- forrige kjøring (nye bilag i Fiken-innboksen, nye e-postvedlegg, nye åpne banklinjer uten
-- kontoforslag, nye kjøp i Fiken). Er ingenting nytt, lagrer den selv en ferdig rad
-- («Ingenting nytt») og svarer nytt = false – da avslutter kjøringen.
-- regnskap_ki_sjekk_ferdig(id, oppsummering, funn) lagrer resultatet. Appen viser siste rad på Forsiden.

create table if not exists public.regnskap_ki_sjekk_kjoring (
  id bigint generated always as identity primary key,
  startet timestamptz not null default now(),
  ferdig timestamptz,
  kilde text not null default 'planlagt',
  noe_nytt boolean not null default false,
  nytt jsonb,
  oppsummering text,
  funn int not null default 0,
  maks_kjop bigint
);
alter table public.regnskap_ki_sjekk_kjoring enable row level security;
drop policy if exists owner_all on public.regnskap_ki_sjekk_kjoring;
create policy owner_all on public.regnskap_ki_sjekk_kjoring for all using (is_owner()) with check (is_owner());

create or replace function public.regnskap_ki_sjekk_start(p_kilde text default 'planlagt')
returns jsonb language plpgsql security definer set search_path to 'public', 'fiken', 'innsamling' as $$
declare
  siste timestamptz;
  siste_kjop bigint;
  n_innboks int; n_epost int; n_bank int; n_kjop int;
  maks bigint;
  ny_id bigint;
  alt jsonb;
begin
  select coalesce(max(startet), now() - interval '4 days') into siste from regnskap_ki_sjekk_kjoring where ferdig is not null;
  select max(maks_kjop) into siste_kjop from regnskap_ki_sjekk_kjoring;
  select max(purchase_id) into maks from fiken.kjop;

  select count(*) into n_innboks from fiken.innboks_ubrukt where forst_sett > siste;
  select count(*) into n_epost from innsamling.vedlegg v
    join regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
    where greatest(v.laget, r.vurdert_at) > siste;
  select count(*) into n_bank from jsonb_array_elements(regnskap_ki_konto_grunnlag()->'linjer') l
    where not exists (select 1 from regnskap_ki_konto k where k.linje_id = (l->>'id')::bigint)
      and not exists (select 1 from regnskap_ki_sett s where s.linje_id = l->>'id');  -- feiljakt 2026-12-13-regnskap-ki-aldri-ny
  select count(*) into n_kjop from fiken.kjop where siste_kjop is not null and purchase_id > siste_kjop;

  alt := jsonb_build_object('siden', siste, 'innboks', n_innboks, 'epost', n_epost,
                            'banklinjer', n_bank, 'kjop', n_kjop, 'kjop_over', siste_kjop);

  if n_innboks + n_epost + n_bank + n_kjop = 0 then
    insert into regnskap_ki_sjekk_kjoring (kilde, ferdig, noe_nytt, nytt, oppsummering, maks_kjop)
      values (p_kilde, now(), false, alt, 'Ingenting nytt', maks);
    return alt || jsonb_build_object('nytt', false);
  end if;

  insert into regnskap_ki_sjekk_kjoring (kilde, noe_nytt, nytt, maks_kjop)
    values (p_kilde, true, alt, maks) returning id into ny_id;
  return alt || jsonb_build_object('nytt', true, 'kjoring_id', ny_id);
end $$;

create or replace function public.regnskap_ki_sjekk_ferdig(p_id bigint, p_oppsummering text, p_funn int default 0)
returns void language sql security definer set search_path to 'public' as $$
  update regnskap_ki_sjekk_kjoring set ferdig = now(), oppsummering = left(p_oppsummering, 120), funn = coalesce(p_funn, 0)
  where id = p_id;
$$;

-- Det appen leser: siste ferdige kjøring
create or replace function public.regnskap_ki_sjekk_siste()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select to_jsonb(k) from (
    select ferdig, kilde, noe_nytt, oppsummering, funn
    from regnskap_ki_sjekk_kjoring where is_owner() and ferdig is not null order by ferdig desc limit 1) k;
$$;

revoke all on function public.regnskap_ki_sjekk_start(text) from public, anon, authenticated;   -- bare den planlagte oppgaven (postgres) kaller den (feiljakt 13.12.2026)
revoke all on function public.regnskap_ki_sjekk_ferdig(bigint, text, int) from public, anon, authenticated;
grant execute on function public.regnskap_ki_sjekk_siste() to authenticated;

-- Feiljakt 2026-12-13-regnskap-ki-aldri-ny: linjer KI-sjekken har sett men ikke foreslått konto for (kikonto fyller den)
create table if not exists public.regnskap_ki_sett (linje_id text primary key, sett timestamptz not null default now());
alter table public.regnskap_ki_sett enable row level security;
drop policy if exists owner_all on public.regnskap_ki_sett;
create policy owner_all on public.regnskap_ki_sett for all using (is_owner()) with check (is_owner());

-- «Nytt bilag» med flere filer, valg B (Tor 21.12.2026): etter opplasting kjører appen maskinsjekken (regnskap_koble, gratis)
-- med en gang og starter KI-sjekken (planlagt jobb ki-sjekk, ca. 0,05–0,26 USD per kjøring) – høyst én gang per 10 min,
-- og ikke når en KI-sjekk alt går. Flere filer i samme opplasting gir én kjøring.
create table if not exists public.regnskap_ki_manuell (id int primary key default 1 check (id = 1), sist timestamptz);
alter table public.regnskap_ki_manuell enable row level security;
drop policy if exists owner_all on public.regnskap_ki_manuell;
create policy owner_all on public.regnskap_ki_manuell for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.regnskap_nye_bilag_sjekk()
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare n int; ki text;
begin
  if not is_owner() then raise exception 'Ikke tilgang'; end if;
  n := regnskap_koble();
  if exists (select 1 from regnskap_ki_manuell where sist > now() - interval '10 minutes')
     or exists (select 1 from kreditt_kjoring where jobb = 'ki-sjekk' and ferdig is null and startet > now() - interval '30 minutes') then
    ki := 'går alt';
  else
    insert into regnskap_ki_manuell (id, sist) values (1, now()) on conflict (id) do update set sist = now();
    perform planlagt_start('ki-sjekk');
    ki := 'startet';
  end if;
  return jsonb_build_object('koblet', n, 'ki', ki);
end $$;
revoke all on function public.regnskap_nye_bilag_sjekk() from public, anon;
grant execute on function public.regnskap_nye_bilag_sjekk() to authenticated;
