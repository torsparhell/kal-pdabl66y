-- Angrer 2026-12-23-elisabeth-reserve.sql. IKKE KJØRT. Følg README.md: de gamle Edge-funksjonene legges ut igjen FØRST.
-- Nekter når en reserve finnes, eller en app er bestilt: da ville lenken eller statusen gått tapt. Skru av bryteren i stedet.
begin;
set local lock_timeout = '3s';
do $d$ begin
  if exists (select 1 from public.elisabeth_reserver) or exists (select 1 from public.elisabeth_apper) then raise exception 'en reserve finnes, eller en app er bestilt – angres ikke'; end if;
end $d$;
drop function public.elisabeth_app_status(text), public.elisabeth_reserve_neste(), public.elisabeth_reserve_klar(text, text, text);
-- GAMLE FUNKSJONER (ordrett fra 2026-12-23-elisabeth-nye-apper.sql)
create or replace function public.elisabeth_ny_app(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text)
 returns text language plpgsql security definer set search_path to '' as $$
declare n_ text := public.elisabeth_rent_navn(p_navn); app_ text; n int; ny boolean := false;
begin
  if p_user is null or not public.vaner_kan_onske(p_user) then raise exception 'ukjent konto'; end if;
  if n_ is null then raise exception 'navnet mangler'; end if;
  if not (public.elisabeth_nye_apper_bryter()->>'paa')::boolean then raise exception 'bestilling av nye apper er av'; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select a.nokkel into app_ from public.elisabeth_apper a where a.eier = p_user and lower(a.navn) = lower(n_) and a.klar is null order by a.nr limit 1;
  if found then
    if exists (select 1 from public.elisabeth_onsker o where o.user_id = p_user and o.app = app_ and o.meldinger && p_meldinger) then return app_; end if;
  else
    select coalesce(max(a.nr), 0) + 1 into n from public.elisabeth_apper a;
    app_ := 'e' || n; ny := true;
    insert into public.elisabeth_apper (nokkel, nr, eier, navn) values (app_, n, p_user, n_);
  end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave, meldinger, lovet)
    values (p_user, app_, p_fra, left(coalesce(nullif(p_tekst, ''), n_), 40000),
      case when ny then 'Helt ny app. Den skal hete «' || n_ || '». ' else '' end || coalesce(p_oppgave, ''), p_meldinger, p_lovet);
  return app_;
end $$;
create or replace function public.elisabeth_appliste(p_user uuid, p_alle boolean default false) returns jsonb language sql stable security definer set search_path to '' as $$
  select public.elisabeth_nye_apper_bryter() || jsonb_build_object('apper', coalesce((select jsonb_agg(jsonb_build_object('nokkel', a.nokkel, 'navn', a.navn, 'eier', a.eier,
      'fra_app', (select x.fra_app from public.elisabeth_onsker x where x.app = a.nokkel order by x.opprettet limit 1),
      'bestilt', a.bestilt, 'klar', a.klar is not null, 'lenke', a.lenke, 'levert', a.levert) order by a.nr)
    from public.elisabeth_apper a where a.eier = p_user or (p_user is null and p_alle)), '[]'::jsonb))
$$;
create or replace function public.elisabeth_nye_apper_varsle(p_nokkel text) returns int language plpgsql security definer set search_path to '' as $$
declare n int; opprett boolean;
begin
  if p_nokkel is null or p_nokkel is distinct from (select s.decrypted_secret from vault.decrypted_secrets s where s.name = 'brev_push_cron') then raise exception 'nei'; end if;
  if extract(hour from now() at time zone 'Europe/Oslo') not between 7 and 20 then return 0; end if;
  with x as (update public.elisabeth_apper a set varslet = now() where (a.klar is null or a.navn is distinct from a.navn_i_play)
    and (a.varslet is null or a.varslet < now() - interval '3 days') returning a.klar)
  select count(*), bool_or(x.klar is null) into n, opprett from x;
  if n > 0 then
    perform public.planlagt_push(case when opprett then 'En ny app til Elisabeth må opprettes i Google Play Console.' else 'Navnet på en av Elisabeths apper skal byttes i Google Play Console.' end
      || ' Be Claude i Chrome gjøre det (oppskrift: trening/ny-app/README.md).', 'Elisabeths apper');
  end if;
  return n;
end $$;
create or replace function public.elisabeth_nye_apper_venter() returns table (nokkel text, pakke text, navn text, hva text, bestilt timestamptz)
 language sql stable security definer set search_path to '' as $$
  select a.nokkel, 'no.sparhell.' || a.nokkel, a.navn, case when a.klar is null then 'opprett' else 'bytt navn' end, a.bestilt
  from public.elisabeth_apper a where a.klar is null or a.navn is distinct from a.navn_i_play order by a.nr
$$;
drop function public.elisabeth_neste_nr(), public.elisabeth_navn_star_igjen(public.elisabeth_apper);
drop table public.elisabeth_reserver;
alter table public.elisabeth_apper drop column steg, drop column apnet;
delete from public.vaner_oppsett where nokkel = 'nye_apper:reserve_varslet';
commit;
