-- IKKE KJØRT (laget 23.12.2026). Krever 2026-12-23-elisabeth-byggsperre.sql. Utlegging og angring: trening/ny-app/README.md.
-- Elisabeth kan bestille en helt ny app fra chatten i en av appene sine. AV til bryteren skrus på:
--   update vaner_oppsett set verdi = jsonb_set(verdi::jsonb, '{paa}', 'true')::text where nokkel = 'nye_apper';
--   «lenke_fra» = første versjon av hver app som kan åpne lenker i chatten, for eksempel {"loft":"0.31"}. Uten den tilbys det ikke i den appen,
--   for lenken til den ferdige appen kommer i chatten hun bestilte fra.
--  * Det hun skrev, ligger bare i elisabeth_onsker, som alt er skjermet. elisabeth_apper har nøkkelen (e1, e2 …), navnet hun valgte (det står også i
--    Google Play), tidspunkter og lenken. Varselet til Tor har verken navn eller formål.
--  * Nøkkelen blir pakkenavnet no.sparhell.e1. Det kan aldri byttes, derfor sier den ingenting. Navnet kan hun bytte når hun vil.
--  * Applistene som sto skrevet i fire regler, to policyer og to funksjoner, godtar e<tall>. Neste app trenger ingen ny migrasjon.
--  * Endringene som låser tabellene appene bruker, står sist. Får de ikke låsen på 3 sekunder, blir ingenting endret.
set local lock_timeout = '3s';

create table if not exists public.elisabeth_apper (
  nokkel text primary key check (nokkel ~ '^e[0-9]{1,3}$'),
  nr int not null unique,
  eier uuid not null,
  navn text not null check (char_length(navn) between 1 and 30),
  navn_i_play text,                          -- navnet som står i Google Play. Er det et annet enn «navn», skal det byttes der
  bestilt timestamptz not null default now(),
  varslet timestamptz,                       -- sist Tor fikk beskjed om at noe skal gjøres i Google Play
  klar timestamptz,                          -- appen finnes i Google Play og i repoet: byggejobben kan ta ønskene
  lenke text check (lenke ~ '^https://play\.google\.com/'),
  levert text                                -- kjøringen som ga henne lenken til den ferdige appen
);
alter table public.elisabeth_apper enable row level security;
drop policy if exists owner_all on public.elisabeth_apper;
create policy owner_all on public.elisabeth_apper for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_apper from anon;

insert into public.vaner_oppsett (nokkel, verdi) values ('nye_apper', '{"paa":false,"lenke_fra":{}}') on conflict (nokkel) do nothing;
-- Er bryteren skrevet feil, er den av.
create or replace function public.elisabeth_nye_apper_bryter() returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare j jsonb;
begin
  begin select o.verdi::jsonb into j from public.vaner_oppsett o where o.nokkel = 'nye_apper'; exception when others then j := null; end;
  return jsonb_build_object('paa', coalesce(j->'paa' = 'true'::jsonb, false), 'lenke_fra', case when jsonb_typeof(j->'lenke_fra') = 'object' then j->'lenke_fra' else '{}'::jsonb end);
end $$;
-- Navnet slik det skal stå i appen og i Google Play (høyst 30 tegn).
create or replace function public.elisabeth_rent_navn(p text) returns text language sql immutable set search_path to '' as $$
  select nullif(btrim(left(btrim(regexp_replace(regexp_replace(coalesce(p, ''), '[[:cntrl:]<>&"\\«»]+', ' ', 'g'), '\s+', ' ', 'g')), 30)), '') $$;

-- Bestillingen: gir appen en nøkkel og legger ønsket i kø, i én kjøring. Samme navn én gang til mens den venter = mer til samme bestilling.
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

-- Nytt navn på en app hun har bestilt: gjelder med en gang i chatten, byggejobben bytter det i appen, og Google Play byttes etterpå.
create or replace function public.elisabeth_app_navn(p_user uuid, p_app text, p_fra text, p_navn text, p_tekst text, p_meldinger uuid[], p_lovet text)
 returns text language plpgsql security definer set search_path to '' as $$
declare n_ text := public.elisabeth_rent_navn(p_navn);
begin
  if n_ is null then raise exception 'navnet mangler'; end if;
  update public.elisabeth_apper a set navn = n_, varslet = case when a.klar is null then a.varslet end where a.nokkel = p_app and a.eier = p_user and a.navn <> n_;
  if not found then
    if exists (select 1 from public.elisabeth_apper a where a.nokkel = p_app and a.eier = p_user) then return 'uendret'; end if;
    raise exception 'ukjent app';
  end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave, meldinger, lovet)
    values (p_user, p_app, p_fra, left(coalesce(nullif(p_tekst, ''), n_), 40000), 'Appen skal hete «' || n_ || '». Bytt app_navn i verdier.xml, og navnet der det ellers står på skjermen.', p_meldinger, p_lovet);
  return 'endret';
end $$;

-- Lista Edge-funksjonene leser ved hvert kall: appene til én bruker. Uten bruker svarer den bare når p_alle er satt (dørene til byggejobbene).
create or replace function public.elisabeth_appliste(p_user uuid, p_alle boolean default false) returns jsonb language sql stable security definer set search_path to '' as $$
  select public.elisabeth_nye_apper_bryter() || jsonb_build_object('apper', coalesce((select jsonb_agg(jsonb_build_object('nokkel', a.nokkel, 'navn', a.navn, 'eier', a.eier,
      'fra_app', (select x.fra_app from public.elisabeth_onsker x where x.app = a.nokkel order by x.opprettet limit 1),
      'bestilt', a.bestilt, 'klar', a.klar is not null, 'lenke', a.lenke, 'levert', a.levert) order by a.nr)
    from public.elisabeth_apper a where a.eier = p_user or (p_user is null and p_alle)), '[]'::jsonb))
$$;

-- Nøytral beskjed til Tor (kalles av elisabeth-vakt, 07–21). Ett varsel, og en påminnelse hver tredje dag til det er gjort.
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

-- Til chatten som gjør jobben i Google Play Console: nøkkelen og navnet hun valgte, aldri ønsket eller formålet.
create or replace function public.elisabeth_nye_apper_venter() returns table (nokkel text, pakke text, navn text, hva text, bestilt timestamptz)
 language sql stable security definer set search_path to '' as $$
  select a.nokkel, 'no.sparhell.' || a.nokkel, a.navn, case when a.klar is null then 'opprett' else 'bytt navn' end, a.bestilt
  from public.elisabeth_apper a where a.klar is null or a.navn is distinct from a.navn_i_play order by a.nr
$$;
-- Når første versjon ligger i intern testing: ønsket slippes til byggejobben. p_lenke = lenken testerne bruker, p_navn = navnet du skrev i Google Play.
create or replace function public.elisabeth_ny_app_klar(p_app text, p_lenke text, p_navn text) returns text language plpgsql security definer set search_path to '' as $$
begin
  if p_lenke is null or p_lenke !~ '^https://play\.google\.com/[A-Za-z0-9/?=&._-]+$' then raise exception 'lenken må begynne med https://play.google.com/'; end if;
  update public.elisabeth_apper a set klar = coalesce(a.klar, now()), lenke = p_lenke, navn_i_play = p_navn where a.nokkel = p_app;
  if not found then raise exception 'ukjent app'; end if;
  return 'ok: vakta starter byggingen innen en halv time';
end $$;
-- Når navnet er byttet i Google Play.
create or replace function public.elisabeth_app_navn_byttet(p_app text, p_navn text) returns text language plpgsql security definer set search_path to '' as $$
begin
  update public.elisabeth_apper a set navn_i_play = p_navn where a.nokkel = p_app;
  if not found then raise exception 'ukjent app'; end if;
  return case when (select a.navn = p_navn from public.elisabeth_apper a where a.nokkel = p_app) then 'ok' else 'hun har byttet igjen: se elisabeth_nye_apper_venter()' end;
end $$;

revoke all on function public.elisabeth_nye_apper_bryter(), public.elisabeth_rent_navn(text), public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text),
  public.elisabeth_app_navn(uuid, text, text, text, text, uuid[], text), public.elisabeth_appliste(uuid, boolean), public.elisabeth_nye_apper_varsle(text),
  public.elisabeth_nye_apper_venter(), public.elisabeth_ny_app_klar(text, text, text), public.elisabeth_app_navn_byttet(text, text) from public, anon, authenticated;
grant execute on function public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text), public.elisabeth_app_navn(uuid, text, text, text, text, uuid[], text),
  public.elisabeth_appliste(uuid, boolean), public.elisabeth_nye_apper_varsle(text) to service_role;

-- Funksjonene og policyene med applista i seg: bare lista byttes, resten er uendret. Er de endret siden 23.12.2026, stopper migrasjonen.
do $d$
declare d text; e text; p record;
begin
  d := pg_get_functiondef('public.elisabeth_husk_endre'::regproc);
  e := replace(d, $q$text[] := array['vaner', 'loft', 'hard75', 'symptomer', 'mat'];$q$,
    $q$text[] := array['vaner', 'loft', 'hard75', 'symptomer', 'mat'] || array(select n.nokkel from public.elisabeth_apper n where n.eier = p_user order by n.nr);$q$);
  if e = d then raise exception 'husk: fant ikke applista'; end if; execute e;

  d := pg_get_functiondef('public.elisabeth_vakt_data'::regproc);
  e := replace(d, $q$app in ('loft','hard75','symptomer','mat')$q$,
    $q$(app in ('loft','hard75','symptomer','mat') or app in (select n.nokkel from public.elisabeth_apper n where n.klar is not null))$q$);
  if e = d then raise exception 'vakt: fant ikke applista'; end if; execute e;

  -- Morgensjekken skal ikke tro at noe står fast når en ny app bare venter på å bli opprettet.
  d := pg_get_functiondef('public.elisabeth_fast_status'::regproc);
  e := replace(d, $q$from elisabeth_onsker where status='ny'$q$,
    $q$from elisabeth_onsker where status='ny' and app not in (select n.nokkel from public.elisabeth_apper n where n.klar is null)$q$);
  if e = d then raise exception 'fast_status: fant ikke ønskene'; end if; execute e;

  -- Beskjeden fra nødbremsen («begynner jeg på i morgen tidlig») gjelder aldri en app som ikke er opprettet ennå.
  d := pg_get_functiondef('public.elisabeth_bygg_si_fra'::regproc);
  e := replace(d, $q$where o.status = 'ny' and (o.app = 'vaner')$q$,
    $q$where o.status = 'ny' and o.app not in (select n.nokkel from public.elisabeth_apper n where n.klar is null) and (o.app = 'vaner')$q$);
  if e = d then raise exception 'si_fra: fant ikke ønskene'; end if; execute e;

  for p in select policyname, tablename, with_check w from pg_policies where schemaname = 'public' and (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    e := replace(p.w, '(app = ANY (ARRAY[', $q$(app ~ '^e[0-9]{1,3}$'::text OR app = ANY (ARRAY[$q$);
    if e = p.w then raise exception '%: fant ikke applista', p.policyname; end if;
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, e);
  end loop;
end $d$;

alter table public.trening_data drop constraint trening_data_app_check, add constraint trening_data_app_check check (app ~ '^(loft|hard75|symptomer|mat|felles|e[0-9]{1,3})$');
alter table public.trening_meldinger drop constraint trening_meldinger_app_check, add constraint trening_meldinger_app_check check (app ~ '^(loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_app_check, add constraint elisabeth_onsker_app_check check (app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_fra_app_check, add constraint elisabeth_onsker_fra_app_check check (fra_app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_husk drop constraint elisabeth_husk_app_check, add constraint elisabeth_husk_app_check check (app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');
