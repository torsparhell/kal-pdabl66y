-- Oppdiktede data: seks uker der en kontordag gir 20 unna, en helgedag 6, en dag på toget 7. 12 nye om dagen.
-- Uke = mandag–fredag kontor, unntatt annenhver onsdag på toget. Dagene er i mars og april 2031 (ingen ekte vakter).
insert into config(id, tekst) values
 ('dagsmal-knotter', '{"min": 6, "maks": 16, "kapasitet_min": 8, "kapasitet_maks": 14, "strekk": 1.1, "forventet_inn_maks": 6, "min_ned": 3, "lett_dag_faktor": 0.7, "justering": 0}'),
 ('dagsmal-nadd', '{}'), ('gjoreliste-innstillinger', '{}');
create table fasit(dag date primary key, slag text, n int);
insert into fasit select d, slag, case slag when 'kontor' then 20 when 'tog' then 7 else 6 end from (
  select g::date d, case when extract(isodow from g) >= 6 then 'helg' when extract(isodow from g) = 3 and extract(week from g)::int % 2 = 0 then 'tog' else 'kontor' end slag
  from generate_series('2031-03-03'::date, '2031-04-08', '1 day') g) x;
insert into innsamling.kalender(rolle, kalender, tittel, start, slutt)
  select 'tor', case slag when 'tog' then 'Oppdiktet jobbkalender' else 'Oppdiktet kasserer' end, case slag when 'tog' then 'Oppdiktet tur' else 'Kontordag' end,
    dag + time '08:00', dag + time '16:00' from fasit where slag <> 'helg';
-- En stor bunke fra før, og det som kom og ble gjort
insert into tasks(id, t, created_at) select 'gammel-' || g, 'gammel', '2031-02-01 12:00+01' from generate_series(1, 300) g;
insert into tasks(id, t, created_at) select 'ny-' || dag || '-' || g, 'ny', dag + time '10:00' from fasit, generate_series(1, 12) g;
update tasks set done = true, done_at = x.dag + time '09:00' + x.nr * interval '5 minutes' from (
  select t.id, f.dag, t.rn - f.fra nr from (select id, row_number() over (order by id) rn from tasks where id like 'gammel-%' or id < 'ny-2031-03-25') t
  join (select dag, n, sum(n) over (order by dag) - n fra from fasit where dag < '2031-04-08') f on t.rn > f.fra and t.rn <= f.fra + f.n) x where tasks.id = x.id;
