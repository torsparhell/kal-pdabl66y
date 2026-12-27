-- Egen databasebruker for kjøringene på API-kreditten (Tor 20.12.2026: «Ja» til databasebrukeren).
-- Kjøringene leser e-post fra fremmede. Før var de full administrator (Supabase-MCP med SUPABASE_ACCESS_TOKEN): de kunne lese
-- vault og Google-innloggingene og sende data ut. Nå går all SQL fra Claude gjennom Edge-funksjonen kjoring-sql, som logger
-- inn som rollen «kjoring»: lese og skrive vanlige tabeller, men ikke hemmeligheter, ikke Elisabeths data, ikke config
-- (unntatt regnskap-ki-sjekk), ikke sletting, og ingen nettkall ut av databasen til andre enn våre egne tjenester.
-- Rollen og passordet (vault kjoring_db_passord) lages i migrasjonen kjoring_rolle_1 (passordet står ikke her).

-- 1. Tabeller rollen ikke skal se eller skrive
revoke all on public.brev_push_kontoer, public.brev_push_enheter, public.gjoreliste_push_enheter, public.hjem_push_enheter from kjoring;
revoke all on public.vaner_oppsett, public.vaner_kontoer, public.vaner_data, public.vaner_meldinger, public.trening_deling,
  public.trening_delte_okter, public.trening_kudos, public.trening_data, public.trening_meldinger, public.elisabeth_onsker from kjoring;
revoke insert, update on public.planlagt_jobb, public.kreditt_oppsett, public.ki_pris, public.kreditt_avstemming, public.ki_kall,
  public.kreditt_kjoring, public.planlagt_start_logg from kjoring;

-- 2. config: bare raden regnskap-ki-sjekk (KI-sjekkens egen status) kan endres av kjøringene
revoke insert on public.config from kjoring;
create or replace function public.config_kjoring_vern() returns trigger language plpgsql as $$
begin
  if current_user = 'kjoring' and new.id is distinct from 'regnskap-ki-sjekk' then
    raise exception 'Kjøringene kan ikke endre config-raden % (bare regnskap-ki-sjekk)', new.id using errcode = '42501';
  end if;
  return new;
end $$;
drop trigger if exists config_kjoring_vern on public.config;
create trigger config_kjoring_vern before update on public.config for each row execute function public.config_kjoring_vern();

-- 3. Funksjoner som gir hemmeligheter eller kjører fritt: ikke for alle (PUBLIC), bare for rollene som hadde dem
do $$
declare f text;
begin
  foreach f in array array['innsamling.kall(text,jsonb)', 'innsamling.kjor(text[])', 'fiken.send(bigint,text,text,integer)',
      'fiken.les_grunn()', 'fiken.les()', 'innsamling.live_vekk()', 'public.planlagt_tikk()', 'public.brev_google_hemmelighet(uuid)',
      'public.brev_kontoer_synk()', 'public.ki_kall_logg(jsonb)'] loop
    execute format('revoke execute on function %s from public', f);
    execute format('revoke execute on function %s from kjoring', f);
    execute format('grant execute on function %s to service_role', f);
    if f ~ '^(innsamling|fiken)\.' and f <> 'fiken.les()' then
      execute format('grant execute on function %s to anon, authenticated', f);   -- som før (de hadde den via PUBLIC)
    end if;
  end loop;
end $$;

-- 4. planlagt_tikk kjørte SQL fra kolonnen planlagt_jobb.vilkar som administrator. Ingen jobb bruker den (feilmeldinger
--    sjekker selv i skriptet), så den delen er fjernet.
do $$ declare d text := pg_get_functiondef('public.planlagt_tikk()'::regprocedure); a int; b int;
begin
  a := strpos(d, 'if j.vilkar is not null then'); b := strpos(d, 'r := planlagt_start(j.jobb);');
  if a > 0 and b > a then d := left(d, a - 1) || substr(d, b); execute d; end if;
end $$;
alter table public.planlagt_jobb drop column if exists vilkar;

-- 5. Passordet til Edge-funksjonen kjoring-sql (bare service_role)
create or replace function public.kjoring_passord() returns text language sql security definer set search_path = public, vault as $$
  select decrypted_secret from vault.decrypted_secrets where name = 'kjoring_db_passord'
$$;
revoke all on function public.kjoring_passord() from public, anon, authenticated, kjoring;
grant execute on function public.kjoring_passord() to service_role;

-- 6. Det rollen ble nektet (så manglende tilganger blir funnet og rettet, og forsøk på noe ulovlig blir sett)
create table if not exists public.kjoring_nektet (
  id bigserial primary key,
  tid timestamptz not null default now(),
  jobb text,
  kode text,
  melding text,
  sporring text
);
alter table public.kjoring_nektet enable row level security;
drop policy if exists owner_all on public.kjoring_nektet;
create policy owner_all on public.kjoring_nektet for all to authenticated using (is_owner()) with check (is_owner());
revoke all on public.kjoring_nektet from kjoring;

-- 7. Bryter: 'kjoring' (vanlig) eller 'admin' (gammel måte, bare hvis noe viktig stopper): update kreditt_oppsett set db_bruker = 'admin';
alter table public.kreditt_oppsett add column if not exists db_bruker text not null default 'kjoring' check (db_bruker in ('kjoring', 'admin'));

-- 8. Funksjoner: mange er låst til service_role (gjennomgangen 12.12.2026). Rollen får kjøre dem som verken leser vault,
--    kaller nettet eller kjører dynamisk SQL, og som ikke hører til Home Assistant, Elisabeths apper, push eller Brev-lytteren –
--    pluss de fire instruksene bruker (regnskap_ki_konto_kjor, mote_send, fiken.les, innsamling.kjor).
--    Kjørt som migrasjonen kjoring_rolle_3_funksjoner. Nye funksjoner kjøringene trenger: grant execute on function ... to kjoring;
--    (det som blir nektet, står i public.kjoring_nektet).

-- 9. Politikk-fanen (20.12.2026, migrasjonen politikk_hent): artikkelteksten hentes av Edge politikk-hent, ikke av Claude.
--    kjoring kan bare oppdatere utvalgte kolonner i politikk_kilder, aldri lenke (ellers en vei ut via politikk-hent).

-- 10. Første morgen (21.12.2026, migrasjonen kjoring_rolle_brief_tilganger): BRIEF får skrive sine egne config-rader
--     bakgrunn og hjemme-mal (vernet i config_kjoring_vern), public.gjoreliste_push_antall() erstatter lesing av
--     gjoreliste_push_enheter, og ukesjekken får lese kjoring_nektet.

-- 10. Første morgen (21.12.2026): kjøringen «nettside» fikk ikke skrive kvittering (typen manglet i sjekken),
--     og BRIEF fikk ikke telle push-enhetene. Tokenene er hemmelige, så bare kolonnen «oppdatert» er åpen (nok til count(*)).
alter table public.kjoringer drop constraint kjoringer_type_check;
alter table public.kjoringer add constraint kjoringer_type_check check (type = any (array['morgen','ettermiddag','uke','tody','chat','annet','innboks','kalender','brief','time','avkryss','feiljakt','rydding','kvoteanalyse','oppsettsjekk','design','nettside','ki-sjekk','feilmeldinger','ukesjekk']));
grant select (oppdatert) on public.gjoreliste_push_enheter to kjoring;

-- 11. Tor 21.12.2026: ingen utkast på nettsiden. Forslag til innlegg lagres internt og står i gjøremålet.
create table if not exists public.nettside_utkast (
  id bigint generated always as identity primary key, nettsted text not null default 'oslo.lokmann.no',
  tittel text not null, tekst text not null, grunnlag text,
  status text not null default 'ny' check (status in ('ny','lagt_inn','droppet')), task_id text, laget timestamptz not null default now());
alter table public.nettside_utkast enable row level security;
create policy owner_all on public.nettside_utkast for all to authenticated using (true) with check (true);
grant select, insert, update on public.nettside_utkast to kjoring;

-- 12. 27.12.2026: byggfeil-kjøringen fikk ikke lese saken sin i bygg_vakt (25.12).
grant select, update on public.bygg_vakt to kjoring;

-- 13. Tor 27.12.2026: forbigående feil (nettbrudd, tidsavbrudd) merkes uten Claude, unntatt når de går igjen 3 dager på 7 døgn.
--     Funksjonene app_feil_er_forbigaende(text) og app_feil_forbigaende_rydd() ble lagt inn med apply_migration samme dag.
