set client_min_messages = notice;
set timezone = 'Europe/Oslo';
create or replace function pg_temp.krev(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; raise notice 'ok: %', hva; end $$;

-- Dagtyper
insert into innsamling.kalender(rolle, kalender, tittel, start, slutt, heldag, mitt_svar) values
 ('tor','Oppdiktet jobbkalender','Natt','2031-05-05 22:00','2031-05-06 06:00',false,null),
 ('tor','Oppdiktet jobbkalender','Medarbeidersamtale','2031-05-07 11:00','2031-05-07 12:00',false,null),
 ('tor','Oppdiktet kasserer','Styremøte','2031-05-08 09:00','2031-05-08 15:00',false,'accepted'),
 ('tor','Oppdiktet kasserer','Kontordag','2031-05-08 09:00','2031-05-08 15:00',false,null),
 ('tor','Oppdiktet kasserer','Møte A','2031-05-09 09:00','2031-05-09 11:00',false,null),
 ('tor','Oppdiktet kasserer','Møte B','2031-05-09 09:30','2031-05-09 11:00',false,null),
 ('tor','Oppdiktet kasserer','Styremøte','2031-05-12 09:00','2031-05-12 15:00',false,'declined'),
 ('forening','Leder','Styremøte','2031-05-13 09:00','2031-05-13 15:00',false,null),
 ('tor','Oppdiktet privat','Hytta','2031-05-19 00:00','2031-05-23 00:00',true,null),
 ('tor','Oppdiktet jobbkalender','Frikjøp søkt','2031-05-26 00:00','2031-05-27 00:00',true,null),
 ('tor','Oppdiktet jobbkalender','Tidlig','2031-05-26 06:00','2031-05-26 14:00',false,null),
 ('tor','Oppdiktet jobbkalender','Frikjøp','2031-05-27 00:00','2031-05-28 00:00',true,null),
 ('tor','Oppdiktet jobbkalender','Tidlig','2031-05-27 06:00','2031-05-27 14:00',false,null),
 ('tor','Oppdiktet jobbkalender','Tidlig','2031-12-24 06:00','2031-12-24 14:00',false,null);
select pg_temp.krev(dagsmal_dagtype(d::date) = t, d || ' er ' || t || ', ble ' || dagsmal_dagtype(d::date)) from (values
 ('2031-05-05','hverdag'),('2031-05-06','tog'),('2031-05-07','hverdag'),('2031-05-08','mote'),('2031-05-09','hverdag'),('2031-05-10','helg'),
 ('2031-05-12','hverdag'),('2031-05-13','hverdag'),('2031-05-20','ferie'),('2031-05-23','hverdag'),('2031-05-26','tog'),('2031-05-27','kontor'),('2031-12-24','helligdag')) v(d, t);
select pg_temp.krev(array_agg(d::date order by d) = array['2027-01-01','2027-03-25','2027-03-26','2027-03-27','2027-03-28','2027-03-29','2027-05-01','2027-05-06',
  '2027-05-15','2027-05-16','2027-05-17','2027-12-24','2027-12-25','2027-12-26','2027-12-31']::date[], 'helligdagene i 2027')
  from generate_series('2027-01-01'::date,'2027-12-31','1 day') d where dagsmal_helligdag(d::date);

-- Kjør modellen natt for natt
create temp table gml(dag date, plan jsonb);
do $$ declare d date; begin
  for d in select generate_series('2031-03-03'::date, '2031-04-08', '1 day') loop
    perform dagsmal_beregn(d, true); insert into gml select d, tekst::jsonb from config where id = 'dagsmal-plan';
  end loop; end $$;

-- I skygge: planen appene leser, er den gamle, og hver natt er lagret
select pg_temp.krev(not exists (select 1 from gml where plan ? 'modell') and (select (tekst::jsonb->>'maks')::int from config where id = 'dagsmal-plan') = 16, 'skygge endrer ikke planen');
select pg_temp.krev((select count(*) from dagsmal_dager where mal_ny is not null and plan_gammel is not null) = 37, 'alle nettene er lagret med begge');
-- Husarbeid én gang. 2 trykk + 1 oppgave + kjedebonus (teller ikke) + 1 lagt bort + 100 løse poeng (2 oppgaver à 35–50) + 1 svar
insert into wins(id, t, d, pts) values ('chore-a','Oppvask','2031-04-07',10), ('chore-b','Søppel','2031-04-07',10), ('chore-c','Hele kjeden: kveld','2031-04-07',25),
  ('utsatt-x-2031-04-07','Lagt bort','2031-04-07',5), ('losepoeng','Annet','2031-04-07',100), ('brev-svar-1','Svar','2031-04-07',10);
insert into tasks(id, t, created_at, done, done_at) values ('tody-1','Støvsuge','2031-04-01 10:00+02', true, '2031-04-07 18:00+02');
select pg_temp.krev((r->>'husarbeid')::int = 3 and (r->>'gjoremal')::int = 20 and (r->>'unna')::int = 20 + 3 + 1 + 1 + (r->>'lose')::int and (r->>'lose')::int > 0,
  'husarbeid teller én gang: ' || r::text) from dagsmal_resultat('2031-04-07') r;
select pg_temp.krev((r->>'avvik')::int = 0, 'husarbeid talt likt i gjoreliste_status og modellen (avvik ' || (r->>'avvik') || ')') from dagsmal_resultat('2031-04-07') r;

-- Lærdommen treffer fasiten (kontor 20, helg 6 = 0,3, tog 7 = 0,35), og målene står i riktig rekkefølge
select pg_temp.krev(tempo between 18 and 23, 'tempoet er rundt 20, ble ' || tempo) from dagsmal_dager where dag = '2031-04-08';
select pg_temp.krev(dagsmal_faktor('dagtype','helg') between 0.25 and 0.36, 'helgefaktoren er rundt 0,3, ble ' || dagsmal_faktor('dagtype','helg'));
select pg_temp.krev((select avg(mal_ny) from dagsmal_dager where dagtype = 'helg' and dag > '2031-03-15') < 0.5 * (select avg(mal_ny) from dagsmal_dager where dagtype = 'kontor' and dag > '2031-03-15'), 'helgemålet er under halvparten av kontormålet');
select pg_temp.krev(avg(nadd_ny::int) >= 0.9, 'jevne dager når målet') from dagsmal_dager where ferdig and dag > '2031-03-10';
select pg_temp.krev(bool_and(mal_ny between 3 and 40), 'målet er innenfor grensene') from dagsmal_dager;

-- Avkryssinger i bunker: 120 på én dag, ti sekunder mellom. Fullt i dagsmålet, 0,75 i tempoet, aldri borte.
create temp table t0 as select tempo, kontormal, plan_ajour, mal_ny from dagsmal_dager where dag = '2031-04-08';
insert into tasks(id, t, created_at, done, done_at) select 'rydd-' || g, 'gammel', '2031-01-01', true, '2031-04-07 12:00+02'::timestamptz + g * interval '10 seconds' from generate_series(1, 120) g;
insert into tasks(id, t, created_at, done, done_at, gjort_av) select 'serv-' || g, 'gammel', '2031-01-01', true, '2031-04-07 16:00+02'::timestamptz + g * interval '1 second', 'regnskap' from generate_series(1, 6) g;
select pg_temp.krev((r->>'bunke')::int between 120 and 141 and (r->>'unna')::int > 145, 'bunken teller fullt i dagsmålet: ' || r::text) from dagsmal_resultat('2031-04-07') r;
select dagsmal_skygge('2031-04-08');
select pg_temp.krev(d.tempo > 1.02 * t0.tempo and d.tempo < 1.5 * t0.tempo, 'rekorddagen løfter tempoet litt: ' || t0.tempo || ' -> ' || d.tempo) from dagsmal_dager d, t0 where d.dag = '2031-04-08';
select pg_temp.krev(d.kontormal <= 1.051 * t0.kontormal, 'men målet stiger høyst 5 % av en rekorddag: ' || t0.kontormal || ' -> ' || d.kontormal) from dagsmal_dager d, t0 where d.dag = '2031-04-08';

-- Regnestykket alene: tempo 40, 15 nye om dagen, 80 åpne, fem kontordager (1) og to helgedager (0,3) i uka
create function pg_temp.regn(apne numeric, forrige numeric default null, dager int default null, frister jsonb default null, tempo numeric default 40, inn numeric default 15) returns jsonb language sql as $$
  select dagsmal_regn(apne, inn, tempo, 0.8, array_agg(case when g % 7 >= 5 then 0.3 else 1 end order by g), array_agg(1.0 order by g), forrige, dager, frister, '{"andel": 0.65, "tak": 0.8}') from generate_series(0, 119) g $$;
create temp table g0 as select (r->>'kontormal')::numeric m, (r->>'dager')::int d from pg_temp.regn(80) r;
select pg_temp.krev(m between 20 and 26.01 and d between 10 and 60, 'utgangspunktet: ' || m || ' på en kontordag, ajour om ' || d || ' dager') from g0;
select pg_temp.krev((r->>'kontormal')::numeric <= m + 0.01 and (r->>'dager')::int < d - 1, 'rekorddag (40 unna mer): målet stiger ikke, datoen kommer nærmere: ' || r::text) from g0, pg_temp.regn(80 - 40, m, d) r;
select pg_temp.krev((r->>'kontormal')::numeric - m between 0 and 0.25 * m, 'to svake dager (30 flere åpne): litt opp, ingen vegg: ' || r::text) from g0, pg_temp.regn(80 + 30, m, d - 1) r;
select pg_temp.krev((r->>'kontormal')::numeric <= 0.8 * 40, 'en måned borte (300 flere åpne): datoen flyttes ut, målet holder seg under taket: ' || r::text) from g0, pg_temp.regn(80 + 300, m, d) r;
select pg_temp.krev((r->>'dager') is null and (r->>'kontormal')::numeric <= 0.8 * 40, 'kommer det inn mer enn han rekker: ingen dato, men et mål han når: ' || r::text) from g0, pg_temp.regn(80, m, d, null, 40, 40) r;
select pg_temp.krev(abs((r->>'kontormal')::numeric - m) < 1, 'en vanlig dag: målet står stille: ' || r::text) from g0, pg_temp.regn(80 + 15 - m * 0.8, m, d) r;
select pg_temp.krev((r->>'kontormal')::numeric > m and (r->>'kontormal')::numeric <= 32, 'frist hever målet, men ikke over taket: ' || r::text) from g0, pg_temp.regn(80, m, d, '[{"dager": 1, "antall": 45}]') r;
select pg_temp.krev((a->>'kontormal') = (b->>'kontormal'), 'tempoet endrer ikke målet når behovet er det samme') from g0, pg_temp.regn(80, m, d, null, 40) a, pg_temp.regn(80, m, d, null, 44) b;

-- Bryteren: samme mål i alle appene uansett hvor mange nye som kommer, og tilbake igjen
update config set tekst = (tekst::jsonb || '{"modell":"ny"}')::text where id = 'dagsmal-knotter';
select dagsmal_beregn('2031-04-08', true);
select pg_temp.krev(dagsmal_for(0, '2031-04-08') = mal_ny and dagsmal_for(60, '2031-04-08') = mal_ny and vist = 'ny', 'bryteren gir det nye målet (' || mal_ny || ')') from dagsmal_dager where dag = '2031-04-08';
select pg_temp.krev((tekst::jsonb->>'poeng_per_oppgave') is not null and (tekst::jsonb->>'ajour') is not null, 'resten av planen er med') from config where id = 'dagsmal-plan';
select pg_temp.krev((select plan_gammel->>'maks' from dagsmal_dager where dag = '2031-04-08') = '16', 'den gamle planen lagres fortsatt');
-- Feiler den nye, får Tor den gamle planen
alter function dagsmal_skygge(date, jsonb, boolean) rename to dagsmal_skygge_borte;
select dagsmal_beregn('2031-04-08', true);
select pg_temp.krev(not (tekst::jsonb ? 'modell') and tekst::jsonb->>'maks' = '16', 'feil i den nye gir den gamle planen') from config where id = 'dagsmal-plan';
select pg_temp.krev(count(*) = 1, 'og det meldes i feilregisteret') from feiljakt_funn where nokkel = 'dagsmal-ny-modell-feilet';
create function dagsmal_skygge(date, jsonb) returns jsonb language sql as $$ select '{"modell":"ny","min":null}'::jsonb $$;
select dagsmal_beregn('2031-04-08', true);
select pg_temp.krev(not (tekst::jsonb ? 'modell') and tekst::jsonb->>'maks' = '16', 'en plan uten mål gir også den gamle') from config where id = 'dagsmal-plan';
drop function dagsmal_skygge(date, jsonb);
alter function dagsmal_skygge_borte(date, jsonb, boolean) rename to dagsmal_skygge;
update config set tekst = (tekst::jsonb || '{"modell":"gammel"}')::text where id = 'dagsmal-knotter';
select dagsmal_beregn('2031-04-08', true);
select pg_temp.krev(not (tekst::jsonb ? 'modell'), 'tilbake til den gamle') from config where id = 'dagsmal-plan';
