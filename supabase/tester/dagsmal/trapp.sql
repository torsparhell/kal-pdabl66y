-- Trappa (2026-12-22-dagsmal_trapp.sql). Kjøres etter test.sql i samme base, med oppdiktede dager.
create temp table tr as select '{"paa": true, "fra": "2031-04-09", "start": {"kontor": 40, "hverdag": 20, "tog": 14, "mote": 13, "helg": 8, "ferie": 8, "helligdag": 3}, "steg": 0.05, "horisont": 45, "tak": 2.5}'::jsonb j;
insert into tasks(id, t, created_at) select 'apen-' || g, 'x', '2031-04-01' from generate_series(1, 200) g;
create function pg_temp.niva(t text, dag date default '2031-04-20') returns numeric language sql as $$ select (dagsmal_trapp(dag, 'tog', (select j from tr), 16, 0.7, 0.6)->'niva'->>t)::numeric $$;
create function pg_temp.dag(d date, t text, nadd boolean, topp numeric default 999) returns void language sql as $$
  insert into dagsmal_dager(dag, dagtype, dagtype_fast, ferdig, nadd_ny, vist, grunnlag) values (d, t, t, true, nadd, 'ny', jsonb_build_object('trapp', jsonb_build_object('topp', jsonb_build_object(t, topp))))
  on conflict (dag) do update set dagtype = excluded.dagtype, dagtype_fast = excluded.dagtype_fast, ferdig = true, nadd_ny = excluded.nadd_ny, vist = 'ny', grunnlag = excluded.grunnlag $$;

select pg_temp.krev((dagsmal_trapp('2031-04-09', k, j, 16, 0.7, 0.6)->>'mal')::int = (j->'start'->>k)::int, 'starter på tallet Tor sa ja til: ' || k || ' ' || (j->'start'->>k)) from tr, jsonb_object_keys(j->'start') k;
select pg_temp.dag('2031-04-09', 'tog', true);
select pg_temp.krev(pg_temp.niva('tog') = 14.7 and pg_temp.niva('kontor') = 40, 'nådd på en togdag: bare togdagen går 5 % opp');
select pg_temp.dag('2031-04-10', 'tog', false), pg_temp.dag('2031-04-11', 'tog', false), pg_temp.dag('2031-04-12', 'tog', false);
select pg_temp.krev(pg_temp.niva('tog') = 14.7, 'tre dager uten å nå målet: står stille, ikke ned');
select pg_temp.dag('2031-04-13', 'helligdag', true), pg_temp.dag('2031-04-14', 'ferie', true);
select pg_temp.krev(pg_temp.niva('helligdag') = 3 and pg_temp.niva('ferie') = 8 and pg_temp.niva('tog') = 14.7, 'ferie og helligdag flytter ikke trappa');
select pg_temp.dag('2031-04-15', 'tog', true, 15), pg_temp.dag('2031-04-16', 'tog', true, 14);
select pg_temp.krev(pg_temp.niva('tog') = 15, 'ikke høyere enn det som trengs, og ikke ned når behovet synker');
select pg_temp.krev((a->'topp'->>'kontor')::numeric > (b->'topp'->>'kontor')::numeric, 'flere ekte nye gir høyere topp (' || (b->'topp'->>'kontor') || ' -> ' || (a->'topp'->>'kontor') || '), uten tak på antallet')
  from tr, dagsmal_trapp('2031-04-20', 'tog', j, 24, 0.7, 0.6) a, dagsmal_trapp('2031-04-20', 'tog', j, 12, 0.7, 0.6) b;

-- Hele veien: natta setter målet, appene får det, og det kan slås av
update config set tekst = (jsonb_set(tekst::jsonb, '{ny,trapp}', (select j from tr), true) || '{"modell":"ny"}')::text where id = 'dagsmal-knotter';
update dagsmal_dager set dagtype_fast = 'tog' where dag = '2031-04-16';
insert into dagsmal_dager(dag, dagtype, dagtype_fast) values ('2031-04-17', 'tog', 'tog');
select dagsmal_beregn('2031-04-17', true);
select pg_temp.krev(mal_ny between 14 and 16 and dagsmal_for(0, dag) = mal_ny and dagsmal_for(90, dag) = mal_ny and vist = 'ny' and grunnlag->'trapp'->>'formel' is not null, 'målet appene får er trappas: ' || mal_ny) from dagsmal_dager where dag = '2031-04-17';
alter function dagsmal_trapp(date, text, jsonb, numeric, numeric, numeric) rename to dagsmal_trapp_borte;
select dagsmal_beregn('2031-04-17', true);
select pg_temp.krev(mal_ny = 14 and (select count(*) from feiljakt_funn where nokkel = 'dagsmal-trapp-feilet') = 1, 'feiler trappa: startnivået, og det meldes') from dagsmal_dager where dag = '2031-04-17';
alter function dagsmal_trapp_borte(date, text, jsonb, numeric, numeric, numeric) rename to dagsmal_trapp;
update config set tekst = jsonb_set(tekst::jsonb, '{ny,trapp,paa}', 'false')::text where id = 'dagsmal-knotter';
select dagsmal_beregn('2031-04-17', true);
select pg_temp.krev(coalesce(grunnlag->'trapp', 'null') = 'null', 'slått av: formelen styrer igjen, målet er ' || mal_ny) from dagsmal_dager where dag = '2031-04-17';
