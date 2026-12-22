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
