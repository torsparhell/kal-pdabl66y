-- Kjørt 23.12.2026. Krever 2026-12-23-elisabeth-nye-apper.sql og 2026-12-23-elisabeth-apper-logg.sql. Utlegging og angring: trening/ny-app/README.md.
-- Elisabeth velger app-ikonet til en ny app blant tre tegnede forslag i chatten (Tor 23.12.2026).
--  * Tegningene ligger bare her. Bare hun kan lese dem, og bare Edge-funksjonene kan skrive. Ikonet hun valgte, havner i koden til appen.
--  * Bryteren er den samme som før (nye_apper.paa). «ikon_fra» = første versjon av hver app som kan vise forslagene. Uten den tilbys ikke nye apper der.
--  * Ingen tabell appene bruker i dag, blir låst eller endret.
set local lock_timeout = '3s';

-- Hold tabellen utenfor endringsloggen og øyeblikksbildene FØR den lages, som elisabeth_husk: hendelsesvakta kobler ellers på logging med en gang,
-- og da kunne kjøringene og Tors innlogging lest hva appen er til, og sett tegningene.
do $v$
declare f text; g text;
begin
  if pg_get_viewdef('public.tors_endringer'::regclass) !~ 'elisabeth_apper' then raise exception 'kjør 2026-12-23-elisabeth-apper-logg.sql først'; end if;
  f := pg_get_functiondef('backup.koble_vern()'::regprocedure);
  if f !~ 'elisabeth_ikoner' then
    g := replace(f, $q$c.relname in ('elisabeth_husk', $q$, $q$c.relname in ('elisabeth_husk', 'elisabeth_ikoner', $q$);
    if g = f then raise exception 'koble_vern er endret – legg inn unntaket for elisabeth_ikoner for hånd'; end if; execute g;
  end if;
  f := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  if f !~ 'elisabeth_ikoner' then
    g := replace(f, $q$c.relname in ('endringslogg', 'elisabeth_husk')$q$, $q$c.relname in ('endringslogg', 'elisabeth_husk', 'elisabeth_ikoner')$q$);
    if g = f then raise exception 'ta_oyeblikk er endret – legg inn unntaket for elisabeth_ikoner for hånd'; end if; execute g;
  end if;
end $v$;

create table if not exists public.elisabeth_ikoner (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  fra_app text not null check (fra_app ~ '^(vaner|loft|hard75|symptomer|mat|e[0-9]{1,3})$'),
  melding uuid not null,                     -- svaret i chatten forslagene vises under
  nr int not null check (nr > 0),            -- tallet hun ser og kan skrive
  for_app text not null,                     -- hva slags app det er tegnet til (til Claude i chatten)
  navn text not null check (char_length(navn) between 1 and 24),
  bakgrunn text not null check (bakgrunn ~ '^#[0-9A-F]{6}$'),
  lag jsonb not null check (jsonb_typeof(lag) = 'array' and octet_length(lag::text) < 100000),
  mono text not null check (mono ~ '^[MLZ0-9.,-]+$' and length(mono) <= 16000),
  tema text,
  svg text not null check (length(svg) <= 5000),  -- det Claude leverte, til bruk når ett forslag skal justeres. Vises og brukes aldri direkte
  app text unique,                           -- appen den ble valgt til (e1 …)
  lukket timestamptz,                        -- kan ikke velges lenger
  hentet text,                               -- app:kjøring, den siste byggejobben som hentet tegningen
  levert timestamptz,                        -- er ute i en utgave av appen
  opprettet timestamptz not null default now()
);
create unique index if not exists elisabeth_ikoner_apne on public.elisabeth_ikoner (user_id, fra_app, nr) where app is null and lukket is null;
create index if not exists elisabeth_ikoner_melding on public.elisabeth_ikoner (melding);
alter table public.elisabeth_ikoner enable row level security;
drop policy if exists ikoner_les_egen on public.elisabeth_ikoner;
create policy ikoner_les_egen on public.elisabeth_ikoner for select to authenticated using (user_id = (select auth.uid()));
revoke all on public.elisabeth_ikoner from anon, authenticated, kjoring;
grant select on public.elisabeth_ikoner to authenticated;
grant select, insert, update, delete on public.elisabeth_ikoner to service_role;

do $v$ begin
  if exists (select 1 from pg_trigger where tgrelid = 'public.elisabeth_ikoner'::regclass and tgfoid in ('public.logg_endring'::regproc, 'backup.foer_truncate'::regproc)) then raise exception 'tabellen fikk logging likevel'; end if;
end $v$;

-- Setter ikonet på en app hun har bestilt. Nummeret er det hun ser i chatten hun skriver i. «valgt»: følger med når appen lages.
-- «bestilt»: byggejobben hadde alt hentet det forrige, eller appen er hos henne. Da legges det et ønske i kø, så byttet aldri går tapt.
create or replace function public.elisabeth_velg_ikon(p_user uuid, p_app text, p_fra text, p_nr int, p_tekst text default null) returns text language plpgsql security definer set search_path to '' as $$
declare i uuid; hentet_ text; levert_ boolean;
begin
  select a.levert is not null into levert_ from public.elisabeth_apper a where a.nokkel = p_app and a.eier = p_user;
  if not found then raise exception 'ukjent app'; end if;
  select x.id into i from public.elisabeth_ikoner x where x.user_id = p_user and x.fra_app = p_fra and x.nr = p_nr and x.app is null and x.lukket is null for update;
  if not found then raise exception 'ukjent ikon'; end if;
  -- Henter byggejobben akkurat nå, venter vi på raden, og ser at den er hentet
  update public.elisabeth_ikoner x set app = null, lukket = now() where x.app = p_app returning x.hentet into hentet_;
  update public.elisabeth_ikoner x set app = p_app where x.id = i;
  if hentet_ is null and not levert_ then return 'valgt'; end if;
  insert into public.elisabeth_onsker (user_id, app, fra_app, tekst, oppgave) values (p_user, p_app, p_fra, left(coalesce(nullif(p_tekst, ''), 'Nytt ikon'), 40000),
    'Hun har valgt et nytt app-ikon. Legg det inn med trening/ny-app/ikon.py (se trening/ny-app/regler.md). Bare ikonet, med mindre hun også ba om noe annet.');
  return 'bestilt';
end $$;
-- Tegningen til byggejobben. Samme kjøring får den samme hver gang, også når hun har valgt en annen imens.
create or replace function public.elisabeth_hent_ikon(p_app text, p_kjoring text) returns jsonb language plpgsql security definer set search_path to '' as $$
declare r public.elisabeth_ikoner;
begin
  select * into r from public.elisabeth_ikoner x where x.hentet = p_app || ':' || p_kjoring order by x.opprettet limit 1;
  if not found then
    update public.elisabeth_ikoner x set hentet = p_app || ':' || p_kjoring where x.app = p_app and x.levert is null returning * into r;
    if not found then return null; end if;
  end if;
  return jsonb_build_object('bakgrunn', r.bakgrunn, 'lag', r.lag, 'mono', r.mono, 'tema', r.tema);
end $$;
create or replace function public.elisabeth_ikon_levert(p_app text, p_kjoring text) returns void language sql security definer set search_path to '' as $$
  update public.elisabeth_ikoner x set levert = now() where x.hentet = p_app || ':' || p_kjoring and x.levert is null $$;
-- Bestillingen med ikonet, i én kjøring: finnes ikke ikonet, blir ingenting bestilt. Uten p_ikon (tegningen sviktet) tegner byggejobben det.
create or replace function public.elisabeth_ny_app_ikon(p_user uuid, p_fra text, p_navn text, p_tekst text, p_oppgave text, p_meldinger uuid[], p_lovet text, p_ikon int)
 returns text language plpgsql security definer set search_path to '' as $$
declare app_ text;
begin
  app_ := public.elisabeth_ny_app(p_user, p_fra, p_navn, p_tekst, p_oppgave, p_meldinger, p_lovet);
  -- Kom den samme bestillingen to ganger, er ikonet alt satt
  if p_ikon is not null and not exists (select 1 from public.elisabeth_ikoner x where x.app = app_ and x.user_id = p_user and x.fra_app = p_fra and x.nr = p_ikon) then
    perform public.elisabeth_velg_ikon(p_user, app_, p_fra, p_ikon, null);
  end if;
  return app_;
end $$;
revoke all on function public.elisabeth_velg_ikon(uuid, text, text, int, text), public.elisabeth_hent_ikon(text, text), public.elisabeth_ikon_levert(text, text),
  public.elisabeth_ny_app_ikon(uuid, text, text, text, text, uuid[], text, int) from public, anon, authenticated;
grant execute on function public.elisabeth_velg_ikon(uuid, text, text, int, text), public.elisabeth_hent_ikon(text, text), public.elisabeth_ikon_levert(text, text),
  public.elisabeth_ny_app_ikon(uuid, text, text, text, text, uuid[], text, int) to service_role;

-- Bryteren svarer også med ikon_fra
do $d$
declare d text; e text;
begin
  d := pg_get_functiondef('public.elisabeth_nye_apper_bryter'::regproc);
  e := replace(d, $q$then j->'lenke_fra' else '{}'::jsonb end);$q$, $q$then j->'lenke_fra' else '{}'::jsonb end, 'ikon_fra', case when jsonb_typeof(j->'ikon_fra') = 'object' then j->'ikon_fra' else '{}'::jsonb end);$q$);
  if e = d then raise exception 'bryteren: fant ikke lenke_fra'; end if; execute e;
end $d$;
update public.vaner_oppsett set verdi = (verdi::jsonb || '{"ikon_fra":{}}')::text where nokkel = 'nye_apper' and not (verdi::jsonb ? 'ikon_fra');
-- Tegningen er ett til tre Claude-kall per runde. Egen kvote, så den aldri spiser av chatten. (Kjørt med 20 i timen, hevet til 45 for hånd 23.12.2026. Døgntaket er uendret.)
insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values ('elisabeth-ikon', 45, 60, 'Tegner ikonforslag til nye apper i Elisabeths chat') on conflict (funksjon) do nothing;
