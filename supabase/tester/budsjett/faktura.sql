-- «Venter på faktura»: en ny kortregning deles opp etter de forrige, på øret. Oppdiktede tall.
create function pg_temp.sjekk(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;
-- Forrige regning, som Tor har delt opp selv: 600 på Dagligvarer, 300 på Diverse, 100 på Gaver
insert into budsjett.transaksjoner (merke, konto_id, dato, belop, motpart, godkjent)
  select 'forrige', id, '2026-11-20', -1000, 'AVIDA FINANS AB', true from budsjett.kontoer where navn = 'Felleskonto';
insert into budsjett.transaksjon_deler (transaksjon_id, kategori_id, belop)
  select t.id, k.id, v.belop from budsjett.transaksjoner t, (values ('Dagligvarer', -600), ('Diverse', -300), ('Gaver', -100)) v(navn, belop)
    join budsjett.kategorier k on k.navn = v.navn where t.merke = 'forrige';
-- Den nye regningen, rett fra banken
insert into budsjett.transaksjoner (merke, konto_id, dato, belop, motpart)
  select 'ny', id, '2026-12-20', -1333.33, 'AVIDA FINANS AB' from budsjett.kontoer where navn = 'Felleskonto';
