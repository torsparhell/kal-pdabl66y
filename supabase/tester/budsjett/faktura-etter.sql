create function pg_temp.sjekk(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;
select pg_temp.sjekk((select venter_faktura and godkjent from budsjett.transaksjoner where merke = 'ny'), 'regningen skal stå som «venter på faktura» og være godkjent');
select pg_temp.sjekk((select count(*) = 3 from budsjett.transaksjon_deler d join budsjett.transaksjoner t on t.id = d.transaksjon_id where t.merke = 'ny'),
  'regningen skal deles i tre deler, én gang (to samtidige hentinger delte den to ganger)');
select pg_temp.sjekk((select sum(d.belop) = -1333.33 from budsjett.transaksjon_deler d join budsjett.transaksjoner t on t.id = d.transaksjon_id where t.merke = 'ny'),
  'delene skal til sammen være regningen, på øret');
select pg_temp.sjekk((select d.belop = -800.00 from budsjett.transaksjon_deler d join budsjett.transaksjoner t on t.id = d.transaksjon_id
  join budsjett.kategorier k on k.id = d.kategori_id where t.merke = 'ny' and k.navn = 'Dagligvarer'), 'den største kategorien får resten: 60 %');
