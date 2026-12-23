#!/usr/bin/env bash
# Prøver tidtakingen i venner_stans_oppdater på en lokal Postgres med tomme etterligninger. Krever psql som postgres. Rører aldri den ekte databasen.
set -euo pipefail; H=$(cd "$(dirname "$0")/.." && pwd); pg() { su postgres -c "cd /; $1"; }
pg "psql -Xqc 'drop database if exists stanslokal' -c 'create database stanslokal'" 2>/dev/null
{ cat <<'SQL'
do $$ begin create role anon; create role authenticated; create role service_role bypassrls; exception when duplicate_object then null; end $$;
create schema innsamling; create table innsamling.kalendere(rolle text, feil text, sist_ok timestamptz);
create table public.app_feil(id bigserial primary key, tid timestamptz, app text not null, plattform text not null, sted text not null, melding text not null, detaljer jsonb, fra_eier boolean not null default false);
create function public.venner_mac_ledig(p_minutter integer default 40) returns boolean language sql as $$ select current_setting('p.ledig', true) = 'ja' $$;
SQL
cat "$H/migrasjoner/2026-12-23-venner-stans.sql"; cat <<'SQL'
create function kl(min int) returns timestamptz language sql as $$ select '2026-12-23 12:00+01'::timestamptz + make_interval(mins => min) $$;
-- ett blikk etter «min» minutter. liv: minuttet for siste livstegn i kjøringen
create function kall(min int, t boolean, a boolean, k text, s text default 's', liv int default null) returns int language sql as $$ select public.venner_stans_oppdater(jsonb_build_array(jsonb_build_object('app', 'x', 'spor', s, 'teller', t, 'arbeid', a, 'liv', kl(liv), 'kode', k, 'tekst', 'Årsak ' || coalesce(k, '-'))), kl(min)) $$;
do $t$
declare n int; i int; m int;
begin
  -- PC-en av: 0 ved 50 minutter, én beskjed ved 60, og aldri igjen om det samme, heller ikke når årsaken skifter uten at noe har skjedd
  for i in 0..5 loop if kall(i * 10, true, false, 'pc') <> 0 then raise exception 'AVVIK 1: for tidlig'; end if; end loop;
  if kall(60, true, false, 'pc') <> 1 then raise exception 'AVVIK 2'; end if;
  for i in 7..40 loop if kall(i * 10, true, false, case when i > 20 then 'mac' else 'pc' end) <> 0 then raise exception 'AVVIK 3: gjentatt'; end if; end loop;
  if (select melding from public.app_feil) <> 'Ingenting har skjedd på en time. Årsak pc' then raise exception 'AVVIK 4: %', (select melding from public.app_feil); end if;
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
  delete from public.venner_stans; for i in 0..6 loop n := kall(i * 10, true, false, 'feil'); end loop; if n <> 1 then raise exception 'AVVIK 9'; end if;
  perform kall(70, false, true, null); for i in 8..20 loop if kall(i * 10, true, false, 'feil') <> 0 then raise exception 'AVVIK 10'; end if; end loop; if kall(210, true, false, 'kvote') <> 1 then raise exception 'AVVIK 11'; end if;
  -- framdrift (nytt spor) begynner på nytt, tomt rydder, og lange hull teller høyst et kvarter
  if kall(220, true, false, 'kvote', 's2') <> 0 then raise exception 'AVVIK 12a'; end if; if (select minutter <> 0 or meldt is not null from public.venner_stans) then raise exception 'AVVIK 12'; end if;
  perform kall(900, true, false, 'pc', 's2'); if (select minutter from public.venner_stans) <> 15 then raise exception 'AVVIK 13'; end if;
  perform public.venner_stans_oppdater('[]'); if exists (select 1 from public.venner_stans) then raise exception 'AVVIK 14'; end if;
  if public.venner_kalender() <> 'svarer_ikke' then raise exception 'AVVIK 15'; end if; insert into innsamling.kalendere values ('tor', null, now()); if public.venner_kalender() <> 'mote' then raise exception 'AVVIK 16'; end if;
  update innsamling.kalendere set sist_ok = now() - interval '2 hours'; if public.venner_kalender() <> 'svarer_ikke' then raise exception 'AVVIK 17'; end if; perform set_config('p.ledig', 'ja', true); if public.venner_kalender() <> 'ledig' then raise exception 'AVVIK 18'; end if;
  if has_function_privilege('anon', 'public.venner_stans_oppdater(jsonb,timestamptz)', 'execute') or has_table_privilege('anon', 'public.venner_stans', 'select') then raise exception 'AVVIK 19'; end if;
end $t$;
select 'venner_stans: tidtakingen stemmer' svar;
SQL
} | pg "psql -XqtA -v ON_ERROR_STOP=1 -d stanslokal"
pg "psql -Xqc 'drop database stanslokal'"
