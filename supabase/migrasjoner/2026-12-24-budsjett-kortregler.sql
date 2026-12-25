-- Historikk (kjørt som budsjett_kortregler_og_tilbakeforinger). Gjeldende tekst: pg_get_functiondef('budsjett.kortregler'::regproc).
-- Kalles av budsjett.autokategoriser() før forslagene.
create or replace function budsjett.kortregler() returns void language plpgsql security definer set search_path = budsjett, public, pg_temp as $f$
begin
  update budsjett.transaksjoner t set overforing_konto_id = k.id, kategori_id = null, forslag = null, detalj = null, endret = now()
    from budsjett.kontoer f, budsjett.kontoer k
   where f.id = t.konto_id and f.navn = 'Felleskonto' and t.kilde = 'bank' and t.belop < 0 and t.overforing_konto_id is null
     and ((t.motpart = 'Bank Norwegian' and k.navn = 'Bank Norwegian') or (t.motpart = 'SEB Kort' and k.navn = 'SAS EuroBonus Mastercard'))
     and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id);
  update budsjett.transaksjoner t set kategori_id = c.id, forslag = null, detalj = null, endret = now()
    from budsjett.kontoer k, budsjett.kategorier c
   where k.id = t.konto_id and k.navn = 'Bank Norwegian' and c.navn = 'Dagligvarer' and not c.skjult
     and t.belop < 0 and t.overforing_konto_id is null and t.kilde = 'bank' and not t.godkjent
     and (t.kategori_id is null or t.kategori_id in (select id from budsjett.kategorier where navn = 'Diverse'))
     and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id);
  with rev as (
    select r.id r_id, r.overforing_par_id r_par, r.konto_id, r.belop, r.dato from budsjett.transaksjoner r
     where r.motpart ilike 'Tilbakeført%' and r.overforing_par_id is not null and not r.godkjent),
  opph as (
    select distinct on (rev.r_id) rev.r_id, rev.r_par, o.id o_id, o.overforing_par_id o_par from rev
      join budsjett.transaksjoner o on o.konto_id = rev.konto_id and o.belop = -rev.belop and o.dato <= rev.dato
       and rev.dato - o.dato <= 5 and o.overforing_par_id is not null and not o.godkjent and o.id <> rev.r_par
     order by rev.r_id, o.dato, o.id)
  update budsjett.transaksjoner t set godkjent = true, endret = now()
    from opph where t.id in (opph.r_id, opph.r_par, opph.o_id, opph.o_par);
end $f$;
revoke all on function budsjett.kortregler() from public;
