-- Kjørt 23.12.2026. Krever 2026-12-23-elisabeth-nye-apper.sql, -apper-logg.sql og -ikonvalg.sql. Utlegging og angring: trening/ny-app/README.md.
-- En tom app ligger alltid klar til Elisabeth (Tor 23.12.2026): bestiller hun en ny app, får hun lenken med en gang, og ser i appen at den lages.
--  * elisabeth_reserver: tomme apper som alt ligger i intern testing. Bestillingen tar den eldste. Er det ingen, går alt som før (lenken kommer når appen er ferdig).
--  * Bryteren (nye_apper.paa) er uendret, og ingenting av dette merkes mens den er av. Ingen tabell appene bruker i dag, låses eller endres.
--  * Navnet i Google Play byttes av byggejobben når innholdet er klart (trening/ny-app/play_navn.py). Tor får bare beskjed om det når det ikke gikk.
set local lock_timeout = '3s';

create table if not exists public.elisabeth_reserver (
  nokkel text primary key check (nokkel ~ '^e[0-9]{1,3}$'),
  nr int not null unique,
  navn_i_play text not null check (char_length(navn_i_play) between 1 and 30),  -- det nøytrale navnet den ble opprettet med
  lenke text not null check (lenke ~ '^https://play\.google\.com/[A-Za-z0-9/?=&._-]+$'),
  klar timestamptz not null default now(),
  brukt timestamptz                                                            -- da den ble hennes. Raden blir stående, så nøkkelen aldri brukes igjen
);
alter table public.elisabeth_reserver enable row level security;
drop policy if exists owner_all on public.elisabeth_reserver;
create policy owner_all on public.elisabeth_reserver for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_reserver from anon, kjoring;

alter table public.elisabeth_apper
  add column if not exists steg text check (steg in ('lages', 'kontroll', 'sendes')),  -- hvor langt byggejobben er kommet med første utgave
  add column if not exists apnet timestamptz;                                          -- første gang hun åpnet appen mens den var tom

-- Nøkkelen til neste app, enten den blir en reserve eller bestilles uten.
create or replace function public.elisabeth_neste_nr() returns int language sql stable security definer set search_path to '' as $$
  select greatest(coalesce((select max(a.nr) from public.elisabeth_apper a), 0), coalesce((select max(r.nr) from public.elisabeth_reserver r), 0)) + 1 $$;

-- Som før, men: finnes en reserve, blir den appen, og den kan bygges med en gang. Samme navn før første utgave er levert = mer til samme bestilling.
create or replace function public.elisabeth_ny_app(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text)
 returns text language plpgsql security definer set search_path to '' as $$
declare n_ text := public.elisabeth_rent_navn(p_navn); app_ text; n int; ny boolean := false; r public.elisabeth_reserver;
begin
  if p_user is null or not public.vaner_kan_onske(p_user) then raise exception 'ukjent konto'; end if;
  if n_ is null then raise exception 'navnet mangler'; end if;
  if not (public.elisabeth_nye_apper_bryter()->>'paa')::boolean then raise exception 'bestilling av nye apper er av'; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select a.nokkel into app_ from public.elisabeth_apper a where a.eier = p_user and lower(a.navn) = lower(n_) and a.levert is null order by a.nr limit 1;
  if found then
    if exists (select 1 from public.elisabeth_onsker o where o.user_id = p_user and o.app = app_ and o.meldinger && p_meldinger) then return app_; end if;
  else
    ny := true;
    select * into r from public.elisabeth_reserver x where x.brukt is null order by x.nr limit 1 for update;
    if found then
      app_ := r.nokkel;
      update public.elisabeth_reserver x set brukt = now() where x.nokkel = r.nokkel;
      insert into public.elisabeth_apper (nokkel, nr, eier, navn, navn_i_play, klar, lenke) values (r.nokkel, r.nr, p_user, n_, r.navn_i_play, now(), r.lenke);
    else
      n := public.elisabeth_neste_nr(); app_ := 'e' || n;
      insert into public.elisabeth_apper (nokkel, nr, eier, navn) values (app_, n, p_user, n_);
    end if;
  end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave, meldinger, lovet)
    values (p_user, app_, p_fra, left(coalesce(nullif(p_tekst, ''), n_), 40000),
      case when ny then 'Helt ny app. Den skal hete «' || n_ || '». ' else '' end || coalesce(p_oppgave, ''), p_meldinger, p_lovet);
  return app_;
end $$;

-- Som før, pluss: «reserve» (en tom app ligger klar) og «apnet» (hun har åpnet den tomme appen).
create or replace function public.elisabeth_appliste(p_user uuid, p_alle boolean default false) returns jsonb language sql stable security definer set search_path to '' as $$
  select public.elisabeth_nye_apper_bryter() || jsonb_build_object('reserve', exists (select 1 from public.elisabeth_reserver r where r.brukt is null),
    'apper', coalesce((select jsonb_agg(jsonb_build_object('nokkel', a.nokkel, 'navn', a.navn, 'eier', a.eier,
      'fra_app', (select x.fra_app from public.elisabeth_onsker x where x.app = a.nokkel order by x.opprettet limit 1),
      'bestilt', a.bestilt, 'klar', a.klar is not null, 'lenke', a.lenke, 'levert', a.levert, 'apnet', a.apnet is not null) order by a.nr)
    from public.elisabeth_apper a where a.eier = p_user or (p_user is null and p_alle)), '[]'::jsonb))
$$;

-- Det den tomme appen viser. Bare eieren får svar, og bare om sin egen app. Første gang noteres at den er åpnet, så beskjeden om at den er
-- klar, kommer i den nye appen og ikke bare der hun bestilte den.
create or replace function public.elisabeth_app_status(p_app text) returns jsonb language plpgsql volatile security definer set search_path to '' as $$
declare a public.elisabeth_apper;
begin
  if (select auth.uid()) is null then return null; end if;
  select * into a from public.elisabeth_apper x where x.nokkel = p_app and x.eier = (select auth.uid());
  if not found then return null; end if;
  if a.apnet is null then update public.elisabeth_apper x set apnet = now() where x.nokkel = p_app; end if;
  return jsonb_build_object('navn', a.navn, 'status', case when a.levert is not null then 'klar' else coalesce(a.steg, 'bestilt') end);
end $$;

-- Navnet byttes av byggejobben sammen med første utgave, og senere når hun bytter det. Sto det igjen etterpå, må det gjøres for hånd.
create or replace function public.elisabeth_navn_star_igjen(a public.elisabeth_apper) returns boolean language sql stable security definer set search_path to '' as $$
  select a.levert is not null and a.navn is distinct from a.navn_i_play and not exists (select 1 from public.elisabeth_onsker o where o.app = a.nokkel and o.status = 'ny') $$;
create or replace function public.elisabeth_nye_apper_varsle(p_nokkel text) returns int language plpgsql security definer set search_path to '' as $$
declare n int; opprett boolean; sist timestamptz;
begin
  if p_nokkel is null or p_nokkel is distinct from (select s.decrypted_secret from vault.decrypted_secrets s where s.name = 'brev_push_cron') then raise exception 'nei'; end if;
  if extract(hour from now() at time zone 'Europe/Oslo') not between 7 and 20 then return 0; end if;
  with x as (update public.elisabeth_apper a set varslet = now() where (a.klar is null or public.elisabeth_navn_star_igjen(a))
    and (a.varslet is null or a.varslet < now() - interval '3 days') returning a.klar)
  select count(*), bool_or(x.klar is null) into n, opprett from x;
  if n > 0 then
    perform public.planlagt_push(case when opprett then 'En ny app til Elisabeth må opprettes i Google Play Console.' else 'Navnet på en av Elisabeths apper skal byttes i Google Play Console.' end
      || ' Be Claude i Chrome gjøre det (oppskrift: trening/ny-app/README.md).', 'Elisabeths apper');
  end if;
  -- Ligger det ingen tom app klar? Bare når bestilling er på, og ikke samtidig med beskjeden over.
  if n = 0 and (public.elisabeth_nye_apper_bryter()->>'paa')::boolean and not exists (select 1 from public.elisabeth_reserver r where r.brukt is null) then
    select o.oppdatert into sist from public.vaner_oppsett o where o.nokkel = 'nye_apper:reserve_varslet';
    if sist is null or sist < now() - interval '3 days' then
      insert into public.vaner_oppsett (nokkel, verdi, oppdatert) values ('nye_apper:reserve_varslet', '1', now()) on conflict (nokkel) do update set oppdatert = now();
      perform public.planlagt_push('Det ligger ingen tom app klar til Elisabeth. Be Claude i Chrome lage en ny i Google Play Console (oppskrift: trening/ny-app/README.md).', 'Elisabeths apper');
      n := 1;
    end if;
  end if;
  return n;
end $$;
create or replace function public.elisabeth_nye_apper_venter() returns table (nokkel text, pakke text, navn text, hva text, bestilt timestamptz)
 language sql stable security definer set search_path to '' as $$
  select a.nokkel, 'no.sparhell.' || a.nokkel, a.navn, case when a.klar is null then 'opprett' else 'bytt navn' end, a.bestilt
  from public.elisabeth_apper a where a.klar is null or public.elisabeth_navn_star_igjen(a) order by a.nr
$$;

-- Til chatten som lager reserven: nøkkelen den skal ha, og hvor mange som ligger klare.
create or replace function public.elisabeth_reserve_neste() returns table (nokkel text, pakke text, klare bigint) language sql stable security definer set search_path to '' as $$
  select 'e' || public.elisabeth_neste_nr(), 'no.sparhell.e' || public.elisabeth_neste_nr(), (select count(*) from public.elisabeth_reserver r where r.brukt is null) $$;
-- Når den tomme appen ligger i intern testing og er prøvd.
create or replace function public.elisabeth_reserve_klar(p_app text, p_lenke text, p_navn text) returns text language plpgsql security definer set search_path to '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  if p_app is distinct from 'e' || public.elisabeth_neste_nr() then raise exception 'neste reserve skal hete e%', public.elisabeth_neste_nr(); end if;
  insert into public.elisabeth_reserver (nokkel, nr, navn_i_play, lenke) values (p_app, public.elisabeth_neste_nr(), p_navn, p_lenke);
  delete from public.vaner_oppsett where nokkel = 'nye_apper:reserve_varslet';
  return 'ok: ' || p_app || ' ligger klar';
end $$;

revoke all on function public.elisabeth_neste_nr(), public.elisabeth_app_status(text), public.elisabeth_navn_star_igjen(public.elisabeth_apper), public.elisabeth_reserve_neste(),
  public.elisabeth_reserve_klar(text, text, text) from public, anon, authenticated;
grant execute on function public.elisabeth_app_status(text) to authenticated;
