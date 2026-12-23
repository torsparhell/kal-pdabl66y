-- IKKE KJØRT (laget 23.12.2026). Elisabeth kan bestille en helt ny app fra chatten i en av appene sine.
--  * Det hun skrev, og navnet hun valgte, ligger i elisabeth_onsker, som alt er skjermet (ingen lesetilgang, og innholdet i endringsloggen er skilt ut).
--  * elisabeth_apper har bare det nøytrale: nøkkelen (e1, e2 …), tidspunkter og lenken i Google Play. Tor får ett varsel uten navn og formål.
--  * Nøkkelen blir pakkenavnet no.sparhell.e1. Det kan aldri byttes og er synlig, derfor sier den ingenting om hva appen er.
--  * Applistene som sto skrevet i fire regler, to policyer og to funksjoner, godtar e<tall>. Neste app trenger ingen ny migrasjon.
create table if not exists public.elisabeth_apper (
  nokkel text primary key check (nokkel ~ '^e[0-9]{1,3}$'),
  nr int not null unique,
  bestilt timestamptz not null default now(),
  varslet timestamptz,                       -- sist Tor fikk beskjed om at en app venter
  klar timestamptz,                          -- appen finnes i Google Play og i repoet: byggejobben kan ta ønskene
  lenke text check (lenke ~ '^https://play\.google\.com/'),
  levert text                                -- kjøringen som ga henne lenken til den ferdige appen
);
alter table public.elisabeth_apper enable row level security;
drop policy if exists owner_all on public.elisabeth_apper;
create policy owner_all on public.elisabeth_apper for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.elisabeth_apper from anon;

alter table public.elisabeth_onsker add column if not exists app_navn text check (char_length(app_navn) between 1 and 40);
comment on column public.elisabeth_onsker.app_navn is 'Bare på bestillingen av en ny app: navnet hun valgte.';

alter table public.trening_data drop constraint trening_data_app_check, add constraint trening_data_app_check check (app ~ '^(loft|hard75|symptomer|mat|felles|e[0-9]{1,3})$');
alter table public.trening_meldinger drop constraint trening_meldinger_app_check, add constraint trening_meldinger_app_check check (app ~ '^(loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_app_check, add constraint elisabeth_onsker_app_check check (app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_onsker drop constraint elisabeth_onsker_fra_app_check, add constraint elisabeth_onsker_fra_app_check check (fra_app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');
alter table public.elisabeth_husk drop constraint elisabeth_husk_app_check, add constraint elisabeth_husk_app_check check (app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$');

-- Funksjonene og policyene med applista i seg: bare lista byttes, resten er uendret. Er de endret siden 23.12.2026, stopper migrasjonen.
do $d$
declare d text; e text; p record;
begin
  d := pg_get_functiondef('public.elisabeth_husk_endre'::regproc);
  e := replace(d, $q$text[] := array['vaner', 'loft', 'hard75', 'symptomer', 'mat'];$q$,
    $q$text[] := array['vaner', 'loft', 'hard75', 'symptomer', 'mat'] || array(select n.nokkel from public.elisabeth_apper n order by n.nr);$q$);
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

  for p in select policyname, tablename, with_check w from pg_policies where schemaname = 'public' and (tablename, policyname) in (('krasjrapporter','krasj_inn'),('app_feil','feil_inn')) loop
    e := replace(p.w, '(app = ANY (ARRAY[', $q$(app ~ '^e[0-9]{1,3}$'::text OR app = ANY (ARRAY[$q$);
    if e = p.w then raise exception '%: fant ikke applista', p.policyname; end if;
    execute format('alter policy %I on public.%I with check (%s)', p.policyname, p.tablename, e);
  end loop;
end $d$;

-- Bestillingen: gir appen en nøkkel og legger ønsket i kø, i én kjøring. Samme navn én gang til mens den venter = mer til samme bestilling.
create or replace function public.elisabeth_ny_app(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text)
 returns text language plpgsql security definer set search_path to '' as $$
declare navn text := left(btrim(regexp_replace(regexp_replace(coalesce(p_navn, ''), '[[:cntrl:]<>&"\\«»]+', ' ', 'g'), '\s+', ' ', 'g')), 40);
  app_ text; n int; fra_start boolean := true;
begin
  if p_user is null or not public.vaner_kan_onske(p_user) then raise exception 'ukjent konto'; end if;
  navn := coalesce(nullif(btrim(navn), ''), 'Ny app');
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select o.app into app_ from public.elisabeth_onsker o where o.user_id = p_user and lower(o.app_navn) = lower(navn) and o.status = 'ny' order by o.opprettet limit 1;
  if found then
    if exists (select 1 from public.elisabeth_onsker o where o.user_id = p_user and o.app = app_ and o.meldinger && p_meldinger) then return app_; end if;
    fra_start := false;
  else
    select coalesce(max(a.nr), 0) + 1 into n from public.elisabeth_apper a;
    app_ := 'e' || n;
    insert into public.elisabeth_apper (nokkel, nr) values (app_, n);
  end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave, meldinger, lovet, app_navn)
    values (p_user, app_, p_fra, left(coalesce(nullif(p_tekst, ''), navn), 40000),
      case when fra_start then 'Helt ny app. Den skal hete «' || navn || '». ' else '' end || coalesce(p_oppgave, ''), p_meldinger, p_lovet, case when fra_start then navn end);
  return app_;
end $$;

-- Lista Edge-funksjonene leser ved hvert kall.
create or replace function public.elisabeth_appliste() returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('nokkel', a.nokkel, 'navn', coalesce(o.app_navn, 'Ny app ' || a.nr), 'fra_app', o.fra_app,
    'bestilt', a.bestilt, 'klar', a.klar is not null, 'lenke', a.lenke, 'levert', a.levert) order by a.nr), '[]'::jsonb)
  from public.elisabeth_apper a
  left join lateral (select x.app_navn, x.fra_app from public.elisabeth_onsker x where x.app = a.nokkel and x.app_navn is not null order by x.opprettet limit 1) o on true
$$;

-- Nøytral beskjed til Tor (kalles av elisabeth-vakt, 07–21). Ett varsel, og en påminnelse hver tredje dag til appen er opprettet.
create or replace function public.elisabeth_nye_apper_varsle(p_nokkel text) returns int language plpgsql security definer set search_path to '' as $$
declare n int;
begin
  if p_nokkel is null or p_nokkel is distinct from (select s.decrypted_secret from vault.decrypted_secrets s where s.name = 'brev_push_cron') then raise exception 'nei'; end if;
  if extract(hour from now() at time zone 'Europe/Oslo') not between 7 and 20 then return 0; end if;
  update public.elisabeth_apper a set varslet = now() where a.klar is null and (a.varslet is null or a.varslet < now() - interval '3 days');
  get diagnostics n = row_count;
  if n > 0 then
    perform public.planlagt_push('En ny app til Elisabeth må opprettes i Google Play Console. Be Claude i Chrome gjøre det (oppskrift: trening/ny-app/README.md).', 'Elisabeths apper');
  end if;
  return n;
end $$;

-- Til chatten som oppretter appen: bare nøklene, aldri navn eller formål.
create or replace function public.elisabeth_nye_apper_venter() returns table (nokkel text, pakke text, navn_i_play text, bestilt timestamptz)
 language sql stable security definer set search_path to '' as $$
  select a.nokkel, 'no.sparhell.' || a.nokkel, 'App ' || a.nr, a.bestilt from public.elisabeth_apper a where a.klar is null order by a.nr
$$;
-- Når første versjon ligger i intern testing: ønsket slippes til byggejobben. p_lenke = lenken testerne bruker for å installere.
create or replace function public.elisabeth_ny_app_klar(p_app text, p_lenke text) returns text language plpgsql security definer set search_path to '' as $$
begin
  if p_lenke is null or p_lenke !~ '^https://play\.google\.com/' then raise exception 'lenken må begynne med https://play.google.com/'; end if;
  update public.elisabeth_apper a set klar = coalesce(a.klar, now()), lenke = p_lenke where a.nokkel = p_app;
  if not found then raise exception 'ukjent app'; end if;
  return 'ok: vakta starter byggingen innen en halv time';
end $$;

revoke all on function public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text), public.elisabeth_appliste(), public.elisabeth_nye_apper_varsle(text),
  public.elisabeth_nye_apper_venter(), public.elisabeth_ny_app_klar(text, text) from public, anon, authenticated;
grant execute on function public.elisabeth_ny_app(uuid, text, text, text, text, uuid[], text), public.elisabeth_appliste(), public.elisabeth_nye_apper_varsle(text) to service_role;
