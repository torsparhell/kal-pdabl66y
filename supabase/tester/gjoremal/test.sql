create function pg_temp.krev(ok boolean, hva text) returns void language plpgsql as $$ begin if ok is not true then raise exception 'FEIL: %', hva; end if; raise notice 'ok: %', hva; end $$;
create function pg_temp.d(n int) returns date language sql as $$ select (now() at time zone 'Europe/Oslo')::date + n $$;
-- Like ord, ulike saker: begge lages
insert into tasks(id, t) values ('a1', 'Purr Kari Nordmann for faktura 10286 (150 kr)'), ('a2', 'Purr Ola Hansen for faktura 10272 (350 kr)'),
  ('a3', 'Les papirene til møtet 4.1'), ('a4', 'Les papirene til møtet 19.1'), ('a5', 'Send gratulasjon til Solveig'), ('a6', 'Send gratulasjon til Magnus');
select pg_temp.krev((select count(*) from tasks) = 6, 'ulike navn, numre og datoer er ulike saker');
-- Samme sak rett inn i tabellen: legges på den åpne, ingenting tapt
insert into tasks(id, t, w, frist, src) values ('e-b', 'Purr Kari Nordmann om faktura 10286', 'Ny påminnelse', pg_temp.d(3), '[{"k":"e-post","mid":"<x>"}]');
select pg_temp.krev(not exists (select 1 from tasks where id = 'e-b') and (select frist = pg_temp.d(3) and w like '%Ny påminnelse%' and src @> '[{"mid":"<x>"}]' from tasks where id = 'a1'), 'samme sak legges på den åpne');
select gjoremal_angre(max(id)) from gjoremal_samme_sak;
select pg_temp.krev(exists (select 1 from tasks where id = 'e-b') and (select frist is null and w is null from tasks where id = 'a1'), 'angret: begge finnes igjen');
-- Det Tor skriver selv, stoppes ikke av sjekken
insert into tasks(id, t, origin) values ('ios1', 'Purr Ola Hansen faktura 10272', 'ios');
select pg_temp.krev(exists (select 1 from tasks where id = 'ios1'), 'Tors egne går alltid inn');
-- gjoremal_ny
select pg_temp.krev(gjoremal_ny('{"t":"Bestill strømavtale hos Elhub","imp":5}')->>'resultat' = 'ny', 'ny sak lages');
select pg_temp.krev((select imp is null and sorteres from tasks where t like 'Bestill strøm%'), 'imp settes aldri');
update tasks set done = true, done_at = now() where t like 'Bestill strøm%';
select pg_temp.krev(gjoremal_ny('{"t":"Bestill ny strømavtale hos Elhub"}')->>'resultat' = 'finnes_lukket', 'gjort sak lages ikke på nytt');
select pg_temp.krev(gjoremal_ny('{"t":"Bestill ny strømavtale hos Elhub","likevel":"gjelder neste år"}')->>'resultat' = 'ny', 'likevel virker');
-- Kjede
insert into tasks(id, t, d, frist, hast) values ('k1', 'Velg farge på båten', null, null, 3), ('k2', 'Kjøp maling', pg_temp.d(9), null, 5), ('k3', 'Mal skroget', pg_temp.d(20), pg_temp.d(6), 7);
select pg_temp.krev(gjoremal_kjede(array['k1','k2','k3'], 'Båten') like 'sak-baten-%', 'kjeden lages');
select pg_temp.krev((select array_agg(steg || '/' || steg_av || '/' || (frist = pg_temp.d(6)) || '/' || hast order by steg) from tasks where id like 'k_') = array['1/3/true/3','2/3/true/5','3/3/true/7'], 'steg, strengeste frist og egen hast');
select pg_temp.krev((select dropped and done_at is null and dropped_at is null from tasks where t = 'Båten'), 'overskriften teller ikke som gjort');
select pg_temp.krev(brev_neste_gjoremal() ? 'k1' and not brev_neste_gjoremal() ? 'k2', 'Brev foreslår bare første steg');
select pg_temp.krev(gjoremal_ny(jsonb_build_object('t', 'Rigg masta', 'steg_etter', 'k3'))->>'resultat' = 'steg', 'steg_etter virker');
select pg_temp.krev((select steg = 4 and steg_av = 4 from tasks where t = 'Rigg masta'), 'nytt steg bakerst');
select pg_temp.krev(gjoremal_kjede_frister() = 0, 'ingen løsnes når fristen er langt unna');
update tasks set d = pg_temp.d(1) where id = 'k3';
select pg_temp.krev(gjoremal_kjede_frister() = 1, 'ett steg løsnes');
select pg_temp.krev((select kjede_id is null from tasks where id = 'k3') and (select steg = 3 from tasks where t = 'Rigg masta'), 'steg med frist i morgen løsnes');
update tasks set done = true where id = 'k1';
select gjoremal_angre(id) from gjoremal_samme_sak where hva in ('kjede', 'losnet') and angret is null order by id desc;
select pg_temp.krev(not exists (select 1 from tasks where kjede_id is not null or t = 'Båten') and (select d is null and frist is null and done from tasks where id = 'k1') and (select d = pg_temp.d(20) from tasks where id = 'k3'), 'alt angret, det gjorte står');
do $$ begin perform gjoremal_kjede(array['k1','k2'], 'x'); raise exception 'FEIL: lukket gjøremål gikk inn'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;

-- Arkivert e-post = gjort: samme e-post eller tråd gir ikke gjøremålet på nytt, en ny e-post gjør det
delete from tasks; delete from gjoremal_samme_sak;
insert into tasks(id, t, done, done_at, gjort_av, src) values ('ark', 'Svar Kari om dugnaden', true, now() - interval '1 hour', 'arkivert', '[{"k":"e-post","at":"1.1 kl. 09:00","t":"Dugnad i vår","mid":"<m1>"}]'),
  ('vanlig', 'Kjøp planker', true, now() - interval '1 hour', 'tor', '[{"k":"e-post","mid":"<v1>"}]');
insert into tasks_epost values ('ark', '<m1>', 'trad1'), ('vanlig', '<v1>', 'trad2');
insert into innsamling.epost values ('<m1>', 'trad1', now() - interval '3 hours', false), ('<m0>', 'trad1', now() - interval '5 hours', false), ('<m2>', 'trad1', now() - interval '5 minutes', true),
  ('<m3>', 'trad1', now() - interval '61 minutes', true), ('<m4>', 'trad1', now() - interval '2 minutes', false), ('<v2>', 'trad2', now() - interval '2 hours', false);
insert into tasks(id, t, src) values ('e-1', 'Svar Kari om dugnaden', '[{"k":"e-post","mid":"<m1>"}]'), ('e-2', 'Finn dato til dugnad', '[{"k":"e-post","url":"https://x/#search/rfc822msgid:%3Cm1%3E"}]'),
  ('e-3', 'Meld deg på dugnaden', '[{"k":"e-post","mid":"<m0>"}]'), ('kal-1', 'Dugnad: ta med rake', '[{"k":"e-post","at":"1.1 kl. 09:00","t":"Kari: Dugnad i vår"}]');
select pg_temp.krev((select count(*) from tasks) = 2 and (select count(*) from gjoremal_samme_sak where hva = 'sperret') = 4, 'arkivert: samme e-post (mid, lenke, tidspunkt) og eldre i tråden stoppes og logges');
select pg_temp.krev(gjoremal_ny('{"t":"Svar Kari om dugnaden","src":[{"k":"e-post","mid":"<m1>"}]}')->>'resultat' = 'finnes_lukket', 'gjoremal_ny sier det samme');
insert into tasks(id, t, src) values ('e-4', 'Svar Kari om ny dugnadsdato', '[{"k":"e-post","mid":"<m2>"}]');
select pg_temp.krev(exists (select 1 from tasks where id = 'e-4'), 'ny e-post i tråden gir gjøremål');
delete from tasks where id = 'e-4';
insert into tasks(id, t, src) values ('e-5', 'Bestill container', '[{"k":"e-post","mid":"<m3>"}]'), ('e-6', 'Send regning for grus', '[{"k":"e-post","mid":"<m4>"}]'), ('e-7', 'Hent hengeren', '[{"k":"e-post","mid":"<ukjent>"}]'),
  ('kal-2', 'Lag kaffe til møtet', '[{"k":"kalender","t":"Dugnad"},{"k":"e-post","mid":"<m1>"}]'), ('e-8', 'Mål opp gjerdet', '[{"k":"e-post","mid":"<v2>"}]'), ('kal-3', 'Vask bilen', '[]'), ('norgespris-2027', 'Oppdiktet unntak', '[{"k":"e-post","mid":"<m1>"}]');
select pg_temp.krev((select count(*) from tasks where not done) = 7, 'lages: ligger i innboksen, kom etter arkiveringen, ukjent, egen kilde i tillegg, ikke arkivert, uten kilde, unntaket');
select gjoremal_angre(min(id)) from gjoremal_samme_sak where hva = 'sperret';
select pg_temp.krev(exists (select 1 from tasks where id = 'e-1'), 'stoppet gjøremål kan hentes fram');

-- Gjort uten gjøremål føres én gang, på riktig dag
delete from tasks; delete from tasks_epost;
insert into tasks(id, t) values ('ap', 'Bestill container til dugnaden');
create temp table g as select date_trunc('hour', now() - interval '4 days') tid;
create function pg_temp.gjort(t text, mid text, ekstra jsonb default '{}') returns text language sql as $$ select gjoremal_gjort(jsonb_build_object('t', t, 'gjort', (select tid from g), 'src', jsonb_build_array(jsonb_build_object('k', 'e-post', 'mid', mid))) || ekstra)->>'resultat' $$;
select pg_temp.krev(pg_temp.gjort('Ordnet avtale med trelasten', '<g1>') = 'ført', 'gjort uten gjøremål føres');
select pg_temp.krev((select done and done_at = tid and created_at = tid and gjort_av = 'claude' and d = (tid at time zone 'Europe/Oslo')::date from tasks, g where t like 'Ordnet avtale%'), 'riktig dato, og teller inn og unna samme dag');
select pg_temp.krev(pg_temp.gjort('Ordnet avtale med trelasten', '<g9>') = 'finnes' and pg_temp.gjort('Fikk konto hos Byggern', '<g1>') = 'finnes', 'én gang per sak: samme tittel eller samme e-post');
select pg_temp.krev(pg_temp.gjort('Bestilte container til dugnaden', '<g2>') = 'krysset_av', 'ligger saken åpen, krysses den av');
select pg_temp.krev((select done and done_at = tid from tasks, g where id = 'ap') and (select count(*) from tasks) = 2, 'og ingen dublett');
insert into wins values ('x20310101-gjerde', 'Malte gjerdet mot veien', (select (tid at time zone 'Europe/Oslo')::date from g));
select pg_temp.krev(pg_temp.gjort('Malte gjerdet mot veien', '<g3>') = 'finnes', 'alt ført i wins: ikke igjen');
do $$ begin perform gjoremal_gjort('{"t":"Noe","gjort":"2020-01-01"}'); raise exception 'FEIL: gammel dato gikk inn'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;
do $$ begin perform gjoremal_gjort(jsonb_build_object('t', 'Noe', 'gjort', now())); raise exception 'FEIL: uten kilde gikk inn'; exception when others then if sqlerrm like 'FEIL%' then raise; end if; end $$;

-- Flere gjøremål fra samme e-post er ulike, også når titlene ligner (gjoremal.sosken settes av epost-live). Lik tittel stoppes fortsatt
delete from tasks; delete from tasks_epost; delete from gjoremal_samme_sak;
insert into tasks(id, t, src) values ('e-a', 'Les budsjettforslaget fra hagelaget', '[{"k":"e-post","mid":"<s1>"}]');
begin; select set_config('gjoremal.sosken', 'e-a', true);
insert into tasks(id, t, src) values ('e-b', 'Kommenter budsjettforslaget fra hagelaget', '[{"k":"e-post","mid":"<s1>"}]'), ('e-c', 'Les budsjettforslaget fra hagelaget', '[{"k":"e-post","mid":"<s1>"}]'); commit;
select pg_temp.krev((select string_agg(id, ',' order by id) from tasks) = 'e-a,e-b', 'to ulike fra samme e-post blir to, lik tittel blir én');
insert into tasks(id, t, src) values ('e-d', 'Kommentere budsjettforslaget fra hagelaget', '[{"k":"e-post","mid":"<s1>"}]');
select pg_temp.krev((select count(*) from tasks) = 2 and exists (select 1 from gjoremal_samme_sak where ny_rad->>'id' = 'e-d' and task_id in ('e-a', 'e-b')), 'uten søsken: samme sak legges på det åpne, og det kan finnes igjen');
insert into tasks(id, t) values ('b-1', 'Betal faktura 10272 til trelasten'), ('b-2', 'Betal faktura 10286 til trelasten');
select pg_temp.krev((select count(*) from tasks where id like 'b-%') = 2, 'to fakturaer er to gjøremål');
