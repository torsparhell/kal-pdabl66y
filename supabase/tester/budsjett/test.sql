insert into budsjett.kontoer (navn, type, bank, iban) values
  ('Felleskonto', 'brukskonto', 'Nordea', 'NO0011111111111'), ('Sparing', 'sparekonto', 'Nordea', 'NO0022222222222'),
  ('Annen bruks', 'brukskonto', 'Nordea', 'NO0033333333333'), ('Bank Norwegian', 'kredittkort', 'Bank Norwegian', 'NO0044444444444'),
  ('SAS EuroBonus Mastercard', 'kredittkort', 'SAS EuroBonus Mastercard', 'SE9955'), ('Nordea Gold', 'kredittkort', 'Nordea', null);
insert into budsjett.kategorier (navn) values ('Dagligvarer'), ('Diverse'), ('Gaver');
create function pg_temp.ny(p_merke text, p_konto text, p_dato date, p_belop numeric, p_motpart text, p_tekst text default null) returns void language sql as $$
  insert into budsjett.transaksjoner (merke, konto_id, dato, belop, motpart, tekst)
  select p_merke, k.id, p_dato, p_belop, p_motpart, p_tekst from budsjett.kontoer k where k.navn = p_konto $$;
create function pg_temp.par(a text, b text) returns boolean language sql as $$
  select count(*) = 2 and bool_and(x.godkjent) from budsjett.transaksjoner x join budsjett.transaksjoner y on y.id = x.overforing_par_id
   where (x.merke, y.merke) in ((a, b), (b, a)) $$;
create function pg_temp.sjekk(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;

-- Ekte overføringer, slik bankene skriver dem
select pg_temp.ny('ref-ut', 'Felleskonto', '2026-01-15', -2000, 'KARI TEST', '66700000001 OVERFØRSEL OPPDRAGSBELØP 2.000,00');
select pg_temp.ny('ref-inn', 'Sparing', '2026-01-15', 2000, 'KARI TEST', '66700000001 OVERFØRSEL KARI TEST');
select pg_temp.ny('kl-ut', 'Sparing', '2026-02-20', -700, 'KARI TEST', 'MOBILBANK DATO 20.02.2026 KL. 20.34.00 UTFØRT AV: KARI');
select pg_temp.ny('kl-inn', 'Felleskonto', '2026-02-20', 700, 'KARI TEST', 'MOBILBANK DATO 20.02.2026 KL. 20.34.00 KARI TEST');
select pg_temp.ny('nr-ut', 'Annen bruks', '2026-03-01', -900, 'Betaling');
select pg_temp.ny('nr-inn', 'Bank Norwegian', '2026-03-02', 900, 'Fra 33333333333');
select pg_temp.ny('kort-ut', 'Felleskonto', '2026-03-10', -1200, 'Nordea Kredittkort');
select pg_temp.ny('kort-inn', 'Nordea Gold', '2026-03-10', 1200, 'Innbetaling');
-- Falske par: samme beløp, men ikke samme overføring
select pg_temp.ny('kjop', 'Nordea Gold', '2026-04-01', -500, 'BLOMSTERBUTIKKEN');
select pg_temp.ny('venn', 'Felleskonto', '2026-04-03', 500, 'OLA VENN', 'MOBILBANK DATO 03.04.2026 KL. 09.00.00 OLA VENN');
select pg_temp.ny('regning', 'Felleskonto', '2026-05-01', -300, 'RØRLEGGER', 'OVERFØRT NETTBETALING 0610001 01052026 KL.10.00');
select pg_temp.ny('venn2', 'Sparing', '2026-05-01', 300, 'OLA VENN', 'OVERFØRT NETTBETALING 0610002 01052026 KL.11.00');
-- Betaling til kortet der Tor har valgt en kategori selv, og én han ikke har rørt
select pg_temp.ny('valgt', 'Felleskonto', '2026-06-01', -50, 'Bank Norwegian');
update budsjett.transaksjoner set godkjent = true, kategori_id = (select id from budsjett.kategorier where navn = 'Gaver') where merke = 'valgt';
select pg_temp.ny('urort', 'Felleskonto', '2026-06-02', -60, 'SEB Kort');
select budsjett.autokategoriser();

select pg_temp.sjekk(pg_temp.par('ref-ut', 'ref-inn'), 'samme referansenummer skal kobles og godkjennes');
select pg_temp.sjekk(pg_temp.par('kl-ut', 'kl-inn'), 'samme klokkeslett i mobilbanken skal kobles');
select pg_temp.sjekk(pg_temp.par('nr-ut', 'nr-inn'), 'kontonummeret til avsenderen skal kobles');
select pg_temp.sjekk(pg_temp.par('kort-ut', 'kort-inn'), 'kortregning skal kobles');
select pg_temp.sjekk((select bool_and(not godkjent and overforing_konto_id is null) from budsjett.transaksjoner where merke in ('kjop', 'venn', 'regning', 'venn2')), 'kjøp og penger fra en venn er ikke overføring');
select pg_temp.sjekk((select kategori_id is not null and overforing_konto_id is null from budsjett.transaksjoner where merke = 'valgt'), 'kategorien Tor valgte, skal stå');
select pg_temp.sjekk((select overforing_konto_id is not null and godkjent from budsjett.transaksjoner where merke = 'urort'), 'urørt kortbetaling blir overføring');

-- Motposten på kortet kommer dagen etter, når betalingen alt er godkjent
select pg_temp.ny('sen', 'SAS EuroBonus Mastercard', '2026-06-03', 60, null, 'Inbetalning');
select budsjett.autokategoriser();
select pg_temp.sjekk(pg_temp.par('urort', 'sen'), 'motposten som kommer senere, skal kobles');

-- Signalet: ett per setning som faktisk endrer noe
truncate realtime.messages;
update budsjett.transaksjoner set detalj = 'x' where merke = 'kjop';
update budsjett.transaksjoner set detalj = 'x' where merke = 'finnes ikke';
delete from budsjett.transaksjoner where merke = 'venn2';
select pg_temp.sjekk((select count(*) = 2 and bool_and(private and topic = 'budsjett') from realtime.messages), 'ett privat signal per endring');
insert into budsjett.prognose (maned, kategori_id, belop) select '2027-01-01', id, null from budsjett.kategorier limit 1;
