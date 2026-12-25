#!/usr/bin/env bash
# Prøver tidtakingen i venner_stans_oppdater på en lokal Postgres med tomme etterligninger. Krever psql som postgres. Rører aldri den ekte databasen.
set -euo pipefail; H=$(cd "$(dirname "$0")/.." && pwd); pg() { su postgres -c "cd /; $1"; }
pg "psql -Xqc 'drop database if exists stanslokal' -c 'create database stanslokal'" 2>/dev/null
{ cat <<'SQL'
do $$ declare x text; begin foreach x in array array['anon','authenticated','service_role','kjoring'] loop if not exists (select 1 from pg_roles where rolname = x) then execute format('create role %I', x); end if; end loop; end $$;
SQL
# Gjøremålene: de ekte funksjonene, mot tomme tabeller (som i tester/gjoremal/kjor.sh)
sed '/^create role /d' "$H/tester/gjoremal/grunnlag.sql"; cat "$H"/migrasjoner/2026-12-22-gjoremal_{samme_sak,arkivert}.sql; sed '/^-- Instruksene/,$d' "$H/migrasjoner/2026-12-22-gjoremal_gjort.sql"; cat "$H/migrasjoner/2026-12-22-gjoremal_sosken.sql"
cat <<'SQL'
create table innsamling.kalendere(rolle text, feil text, sist_ok timestamptz);
create table public.app_feil(id bigserial primary key, tid timestamptz, app text not null, plattform text not null, sted text not null, melding text not null, detaljer jsonb, fra_eier boolean not null default false);
create function public.venner_mac_ledig(p_minutter integer default 40) returns boolean language sql as $$ select current_setting('p.ledig', true) = 'ja' $$;
SQL
cat "$H/migrasjoner/2026-12-23-venner-stans.sql" "$H/migrasjoner/2026-12-23-venner-stans-gjoremal.sql" "$H/migrasjoner/2026-12-23-venner-feil-gjoremal.sql" "$H/migrasjoner/2026-12-24-venner-stans-hurtigkassene.sql"; cat <<'SQL'
create function kl(min int) returns timestamptz language sql as $$ select '2026-12-23 12:00+01'::timestamptz + make_interval(mins => min) $$;
-- ett blikk etter «min» minutter. liv: minuttet for siste livstegn i kjøringen
create function kall(min int, t boolean, a boolean, k text, s text default 's', liv int default null) returns int language sql as $$ select public.venner_stans_oppdater(jsonb_build_array(jsonb_build_object('app', 'x', 'spor', s, 'teller', t, 'arbeid', a, 'liv', kl(liv), 'kode', k, 'tekst', 'Årsak ' || coalesce(k, '-'))), kl(min)) $$;
create function to_ting(apper text[], k text, a boolean) returns jsonb language sql as $$ select jsonb_agg(jsonb_build_object('app', q, 'spor', 's', 'teller', k is not null, 'arbeid', a, 'liv', null, 'kode', k, 'tekst', 'Årsak')) from unnest(apper) q $$;
do $t$
declare n int; i int; m int;
begin
  -- PC-en av: 0 ved 50 minutter, ett gjøremål ved 60, og aldri igjen om det samme. Ingenting i app_feil
  for i in 0..5 loop if kall(i * 10, true, false, 'pc') <> 0 then raise exception 'AVVIK 1: for tidlig'; end if; end loop;
  if kall(60, true, false, 'pc') <> 1 then raise exception 'AVVIK 2'; end if;
  for i in 7..40 loop if kall(i * 10, true, false, 'pc') <> 0 then raise exception 'AVVIK 3: gjentatt'; end if; end loop;
  if exists (select 1 from public.app_feil) or (select count(*) <> 1 or max(t) <> 'Slå på PC-en' or max(w) <> 'Vennenes apper venter på den.' or max(note) is not null or bool_or(sorteres) from public.tasks where not done and not dropped) then raise exception 'AVVIK 4: %', (select jsonb_agg(to_jsonb(q)) from public.tasks q); end if;
  -- PC-en er på, men nå er Macen av: gjøremålet byttes. Så blir kalenderen borte i et møte: det står. Så går det igjen: borte av seg selv
  if kall(405, true, false, 'mac') <> 1 then raise exception 'AVVIK 4a'; end if; if (select string_agg(q.t, '|') from public.tasks q) is distinct from 'Åpne MacBooken og sett på strøm' then raise exception 'AVVIK 4b: %', (select string_agg(q.t, '|') from public.tasks q); end if;
  perform kall(406, false, false, null); if (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK 4c: borte mens vi ikke vet'; end if; perform kall(407, false, true, null); if exists (select 1 from public.tasks) or exists (select 1 from public.venner_stans_gjoremal) then raise exception 'AVVIK 4d: ikke fjernet'; end if;
  -- hurtigkassene svarer ikke: rådet er omstart. Er PC-en så helt borte på vanlig vis, byttes det
  delete from public.venner_stans; for i in 0..6 loop n := kall(i * 10, true, false, 'pc_liten'); end loop; if n <> 1 or (select string_agg(q.t || '|' || q.w, '#') from public.tasks q) is distinct from 'Start PC-en på nytt|Den eller hurtigkassene på den svarer ikke, og vennenes apper venter.' or exists (select 1 from public.app_feil) then raise exception 'AVVIK liten 1: %', (select jsonb_agg(to_jsonb(q)) from public.tasks q); end if;
  n := kall(65, true, false, 'pc'); if n <> 1 or (select string_agg(q.t, '|') from public.tasks q) is distinct from 'Slå på PC-en' then raise exception 'AVVIK liten 2'; end if; perform kall(66, false, true, null); if exists (select 1 from public.tasks) then raise exception 'AVVIK liten 3'; end if;
  -- arbeid, så ny stans av samme slag: ny beskjed etter en ny time
  perform kall(410, false, true, null); for i in 42..46 loop if kall(i * 10, true, false, 'pc') <> 0 then raise exception 'AVVIK 5'; end if; end loop; if kall(470, true, false, 'pc') <> 1 then raise exception 'AVVIK 6'; end if;
  -- fem feilede runder over tre timer: 26 minutter arbeid og ti minutter pause om og om igjen. Ingen beskjed
  delete from public.venner_stans; n := 0;
  for i in 0..18 loop m := i * 10; n := n + kall(m, m % 36 >= 26, m % 36 < 26, case when m % 36 >= 26 then 'feil' end); end loop; if n <> 0 then raise exception 'AVVIK runder 1: %', n; end if;
  -- det samme når ingen av blikkene treffer mens det jobbes: siste livstegn i kjøringen teller
  delete from public.venner_stans; n := 0; for i in 0..18 loop n := n + kall(i * 10, true, false, 'feil', 's', greatest(i * 10 / 36 * 36 - 3, 0)); end loop; if n <> 0 then raise exception 'AVVIK runder 2: %', n; end if;
  -- ett langt steg på tre timer er også livstegn
  delete from public.venner_stans; for i in 0..18 loop if kall(i * 10, false, true, null, 's', 0) <> 0 then raise exception 'AVVIK langt steg'; end if; end loop;
  -- stille etter siste runde: én beskjed, en time etter siste livstegn
  delete from public.venner_stans; perform kall(0, false, true, null); perform kall(10, true, false, 'feil', 's', 8); for i in 2..6 loop if kall(i * 10, true, false, 'feil', 's', 8) <> 0 then raise exception 'AVVIK etter runde 1'; end if; end loop; if kall(70, true, false, 'feil', 's', 8) <> 1 then raise exception 'AVVIK etter runde 2'; end if;
  -- møte teller ikke, men nullstiller heller ikke
  delete from public.venner_stans; perform kall(0, true, false, 'mac'); for i in 1..4 loop perform kall(i * 10, true, false, 'mac'); end loop; for i in 5..20 loop if kall(i * 10, false, false, null) <> 0 then raise exception 'AVVIK 7'; end if; end loop;
  if kall(210, true, false, 'mac') <> 0 or kall(220, true, false, 'mac') <> 1 then raise exception 'AVVIK 8'; end if;
  -- feiler det likt igjen etter nytt arbeid, er det samme stans. En annen årsak er en ny
  delete from public.venner_stans; for i in 0..6 loop n := kall(i * 10, true, false, 'feil'); end loop; if n <> 1 then raise exception 'AVVIK 9'; end if; if not exists (select 1 from public.app_feil where melding = 'Ingenting har skjedd på en time. Årsak feil') or exists (select 1 from public.tasks where not done and not dropped) then raise exception 'AVVIK 9b: feil Claude skal rette, er ikke et gjøremål'; end if;
  perform kall(70, false, true, null); for i in 8..20 loop if kall(i * 10, true, false, 'feil') <> 0 then raise exception 'AVVIK 10'; end if; end loop; if kall(210, true, false, 'kvote') <> 1 then raise exception 'AVVIK 11'; end if;
  -- framdrift (nytt spor) begynner på nytt, tomt rydder, og lange hull teller høyst et kvarter
  if kall(220, true, false, 'kvote', 's2') <> 0 then raise exception 'AVVIK 12a'; end if; if (select minutter <> 0 or meldt is not null from public.venner_stans) then raise exception 'AVVIK 12'; end if;
  perform kall(900, true, false, 'pc', 's2'); if (select minutter from public.venner_stans) <> 15 then raise exception 'AVVIK 13'; end if;
  perform public.venner_stans_oppdater('[]'); if exists (select 1 from public.venner_stans) then raise exception 'AVVIK 14'; end if;
  -- to apper venter på den samme PC-en: ett gjøremål, og det står til begge går. Krysset av for hånd: ikke igjen før det stopper på nytt
  delete from public.venner_stans; delete from public.tasks; delete from public.venner_stans_gjoremal;
  for i in 0..6 loop perform public.venner_stans_oppdater(to_ting('{x,y}', 'pc', false), kl(i * 10)); end loop; if (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK 20'; end if;
  perform public.venner_stans_oppdater(to_ting('{y}', 'pc', false), kl(70)); if (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK 21'; end if; update public.tasks set done = true, done_at = now();
  for i in 8..20 loop perform public.venner_stans_oppdater(to_ting('{y}', 'pc', false), kl(i * 10)); end loop; if (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK 22: laget igjen'; end if;
  perform public.venner_stans_oppdater(to_ting('{y}', null, true), kl(210)); if (select count(*) from public.tasks where done) <> 1 then raise exception 'AVVIK 23: det han har gjort, er borte'; end if;
  for i in 22..28 loop perform public.venner_stans_oppdater(to_ting('{y}', 'pc', false), kl(i * 10)); end loop; if (select count(*) <> 1 or max(note) is not null from public.tasks where not done) then raise exception 'AVVIK 24: ny stans, nytt gjøremål uten ekstra tekst'; end if;
  -- fantes det fra før, er det Tors, og røres ikke
  delete from public.venner_stans; delete from public.tasks; delete from public.venner_stans_gjoremal; insert into public.tasks(id, t, origin) values ('tors', 'Slå på PC-en', 'app'); for i in 0..6 loop perform public.venner_stans_oppdater(to_ting('{y}', 'pc', false), kl(i * 10)); end loop; perform public.venner_stans_oppdater('[]', kl(80));
  if (select string_agg(id, ',') from public.tasks) is distinct from 'tors' then raise exception 'AVVIK 25'; end if;
  if public.venner_kalender() <> 'svarer_ikke' then raise exception 'AVVIK 15'; end if; insert into innsamling.kalendere values ('tor', null, now()); if public.venner_kalender() <> 'mote' then raise exception 'AVVIK 16'; end if;
  update innsamling.kalendere set sist_ok = now() - interval '2 hours'; if public.venner_kalender() <> 'svarer_ikke' then raise exception 'AVVIK 17'; end if; perform set_config('p.ledig', 'ja', true); if public.venner_kalender() <> 'ledig' then raise exception 'AVVIK 18'; end if;
  if has_function_privilege('anon', 'public.venner_stans_oppdater(jsonb,timestamptz)', 'execute') or has_table_privilege('anon', 'public.venner_stans', 'select') then raise exception 'AVVIK 19'; end if;
  -- kjeden har gitt opp, eller noe er galt hos Tor: ett gjøremål per kode, aldri doble, borte av seg selv, og ikke igjen for det samme når Tor har krysset av
  delete from public.tasks; delete from public.venner_stans_gjoremal; n := public.venner_gjoremal_oppdater('[{"kode": "stoppet", "nr": 5}, {"kode": "innlogging", "nr": 4}, {"kode": "disk_pc", "nr": 6}, {"kode": "disk_mac", "nr": 7}, {"kode": "kopi", "nr": 1}, {"kode": "ukjent", "nr": 9}]');
  if n <> 5 or (select count(*) from public.tasks where p = 'oppsett' and not done and not sorteres and note is null) <> 5 then raise exception 'AVVIK gitt opp 1: % %', n, (select string_agg(q.t, '|') from public.tasks q); end if;
  n := public.venner_gjoremal_oppdater('[{"kode": "stoppet", "nr": 8}]'); if n <> 0 or (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK gitt opp 2'; end if;
  update public.tasks set done = true, done_at = now(); n := public.venner_gjoremal_oppdater('[{"kode": "stoppet", "nr": 8}]'); if n <> 0 or (select count(*) from public.tasks) <> 1 then raise exception 'AVVIK gitt opp 3: laget igjen for det samme'; end if;
  n := public.venner_gjoremal_oppdater('[{"kode": "stoppet", "nr": 9}]'); if n <> 1 or (select count(*) from public.tasks where not done and note is null) <> 1 then raise exception 'AVVIK gitt opp 4: noe nytt stoppet'; end if;
  begin perform public.venner_gjoremal_oppdater('{}'); raise exception 'AVVIK gitt opp 5'; exception when raise_exception then if sqlerrm like 'AVVIK%' then raise; end if; end;
  n := public.venner_gjoremal_oppdater('[]'); if exists (select 1 from public.tasks where not done) or not exists (select 1 from public.tasks where done) or exists (select 1 from public.venner_feil_gjoremal) then raise exception 'AVVIK gitt opp 6'; end if;
  insert into public.tasks(id, t, origin) values ('tors2', 'Frigjør plass på PC-en', 'app'); perform public.venner_gjoremal_oppdater('[{"kode": "disk_pc", "nr": 1}]'); perform public.venner_gjoremal_oppdater('[]'); if not exists (select 1 from public.tasks where id = 'tors2') or (select count(*) from public.tasks where not done) <> 1 then raise exception 'AVVIK gitt opp 7: Tors eget'; end if;
  if has_function_privilege('anon', 'public.venner_gjoremal_oppdater(jsonb)', 'execute') or has_table_privilege('authenticated', 'public.venner_feil_gjoremal', 'select') then raise exception 'AVVIK gitt opp 8'; end if;
end $t$;
select 'venner_stans: tidtakingen stemmer' svar;
SQL
} | pg "psql -XqtA -v ON_ERROR_STOP=1 -d stanslokal"
pg "psql -Xqc 'drop database stanslokal'"
