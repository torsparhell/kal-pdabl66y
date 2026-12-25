-- Budsjett: bare sikre overføringer mellom egne kontoer kobles og godkjennes av seg selv (feiljakt 2026-12-25-kode-budsjett-falske-par
-- og 2026-12-25-kode-budsjett-kortregel-overstyrer).
-- Før holdt det med motsatt beløp på en annen konto innen fire dager. Et kjøp på 500 kr og 500 kr inn fra en venn ble da
-- «overføring», og siden 24.12.2026 godkjennes koblede par automatisk (Tors valg), så ingen så det. Nå må banktekstene vise at
-- det er samme overføring. Det som ikke gjør det, får kategoriforslag og går til gjennomgang som alt annet.
-- Hele teksten står her, også den automatiske godkjenningen fra 24.12.2026 som bare fantes i databasen.
insert into backup.config_arkiv (id, tekst, oppdatert, version, arkivert)
select 'budsjett-' || p.proname || '-20261225', pg_get_functiondef(p.oid), now(), 1, now()
  from pg_proc p where p.pronamespace = 'budsjett'::regnamespace and p.proname in ('autokategoriser', 'kortregler');

create or replace function budsjett.er_egen_overforing(p_ut uuid, p_inn uuid) returns boolean
language sql stable security definer set search_path to 'budsjett', 'public', 'pg_temp' as $f$
  with x as (
    select lower(coalesce(a.motpart, '') || ' ' || coalesce(a.tekst, '')) ut, lower(coalesce(b.motpart, '') || ' ' || coalesce(b.tekst, '')) inn,
           lower(trim(coalesce(a.motpart, ''))) ut_navn, lower(trim(coalesce(b.motpart, ''))) inn_navn,
           ka.type ut_type, kb.type inn_type, lower(coalesce(ka.bank, '')) ut_bank, lower(coalesce(kb.bank, '')) inn_bank,
           -- Norsk kontonummer = de elleve siste sifrene i IBAN
           right(regexp_replace(coalesce(ka.iban, ''), '\D', '', 'g'), 11) ut_nr, right(regexp_replace(coalesce(kb.iban, ''), '\D', '', 'g'), 11) inn_nr
      from budsjett.transaksjoner a join budsjett.kontoer ka on ka.id = a.konto_id,
           budsjett.transaksjoner b join budsjett.kontoer kb on kb.id = b.konto_id
     where a.id = p_ut and b.id = p_inn and a.konto_id <> b.konto_id)
  select coalesce(bool_or(
    -- 1. den ene siden nevner kontonummeret til den andre
       (length(ut_nr) = 11 and replace(inn, '.', '') like '%' || ut_nr || '%')
    or (length(inn_nr) = 11 and replace(ut, '.', '') like '%' || inn_nr || '%')
    -- 2. begge sier overføring, og de har samme referansenummer eller samme klokkeslett
    or (ut ~ 'overf|mobilbank|nettbank' and inn ~ 'overf|mobilbank|nettbank' and (
          exists (select 1 from regexp_matches(ut, '\d{7,}', 'g') m
                   where m[1] !~ '^[0-3]\d[01]\d20\d\d$' and inn like '%' || m[1] || '%')   -- ikke en dato (01072025)
          or substring(ut from 'dato (\d\d\.\d\d\.\d{4} kl\.? ?\d\d\.\d\d(?:\.\d\d)?)') = substring(inn from 'dato (\d\d\.\d\d\.\d{4} kl\.? ?\d\d\.\d\d(?:\.\d\d)?)')))
    -- 3. betaling av kortregning, og banken som fører en slik betaling tilbake
    or (inn_type = 'kredittkort' and ut_type <> 'kredittkort' and (ut_navn = inn_bank or ut_navn ~ '(\mkort|kredittkort)$'))
    or (ut_type = 'kredittkort' and inn_type <> 'kredittkort' and ut_navn like 'tilbakeført%' and (inn_navn = ut_bank or inn_navn ~ '(\mkort|kredittkort)$'))
  ), false) from x
$f$;
revoke all on function budsjett.er_egen_overforing(uuid, uuid) from public;

create or replace function budsjett.kortregler() returns void
language plpgsql security definer set search_path to 'budsjett', 'public', 'pg_temp' as $f$
begin
  -- Bare rader Tor ikke har tatt stilling til: velger han en kategori, er raden godkjent, og valget står
  update budsjett.transaksjoner t set overforing_konto_id = k.id, kategori_id = null, forslag = null, detalj = null, endret = now()
    from budsjett.kontoer f, budsjett.kontoer k
   where f.id = t.konto_id and f.navn = 'Felleskonto' and t.kilde = 'bank' and t.belop < 0 and t.overforing_konto_id is null and not t.godkjent
     and ((t.motpart = 'Bank Norwegian' and k.navn = 'Bank Norwegian') or (t.motpart = 'SEB Kort' and k.navn = 'SAS EuroBonus Mastercard'))
     and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id);

  -- Nye kjøp (uten fast regel) og forslag som sto på Diverse
  update budsjett.transaksjoner t set kategori_id = c.id, forslag = null, detalj = null, endret = now()
    from budsjett.kontoer k, budsjett.kategorier c
   where k.id = t.konto_id and k.navn = 'Bank Norwegian' and c.navn = 'Dagligvarer' and not c.skjult
     and t.belop < 0 and t.overforing_konto_id is null and t.kilde = 'bank' and not t.godkjent
     and (t.kategori_id is null or t.kategori_id in (select id from budsjett.kategorier where navn = 'Diverse'))
     and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id);

  -- Betaling + tilbakeføring opphever hverandre: godkjennes, så bare den gjeldende betalingen står igjen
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

create or replace function budsjett.autokategoriser() returns jsonb
language plpgsql security definer set search_path to 'budsjett', 'public', 'pg_temp' as $f$
declare n_rens int; n_regel int; n_sist int; n_par int;
begin
  -- Nordea-korttekster: «KJØPSDATO : 26.11 Vipps*Bane NOR Kortnr : …» → «Vipps*Bane NOR»
  update budsjett.transaksjoner t
     set motpart = trim(regexp_replace(t.motpart, '^KJ.PSDATO\s*:\s*\d{1,2}\.\d{1,2}\s*(.*?)\s*(Kortnr.*)?$', '\1'))
   where t.kilde = 'bank' and t.motpart ~ '^KJ.PSDATO\s*:';
  get diagnostics n_rens = row_count;

  update budsjett.transaksjoner t
     set kategori_id = r.kategori_id, motpart = coalesce(r.nytt_motpartnavn, t.motpart), endret = now()
    from (select distinct on (t2.id) t2.id tid, rr.kategori_id, rr.nytt_motpartnavn
            from budsjett.transaksjoner t2
            join budsjett.regler rr on t2.motpart ilike '%' || rr.monster || '%' or t2.tekst ilike '%' || rr.monster || '%'
           where t2.kategori_id is null and t2.overforing_konto_id is null and not t2.godkjent and t2.kilde = 'bank'
           order by t2.id, rr.prioritet, length(rr.monster) desc) r
   where t.id = r.tid;
  get diagnostics n_regel = row_count;

  update budsjett.transaksjoner t set kategori_id = s.kategori_id, endret = now()
    from (select distinct on (t2.id) t2.id tid, x.kategori_id
            from budsjett.transaksjoner t2
            join budsjett.transaksjoner x on x.motpart = t2.motpart and x.kategori_id is not null and x.godkjent and x.id <> t2.id
           where t2.kategori_id is null and t2.overforing_konto_id is null and not t2.godkjent and t2.kilde = 'bank'
           order by t2.id, x.dato desc) s
   where t.id = s.tid;
  get diagnostics n_sist = row_count;
  -- Overføringer mellom egne kontoer: motsatt beløp på en annen egen konto innen 4 dager, én-til-én, og banktekstene viser
  -- at det er samme overføring (er_egen_overforing). Uten den siste prøven ble et kjøp og en tilfeldig innbetaling et par.
  with c as (
    select a.id a_id, b.id b_id, a.konto_id a_k, b.konto_id b_k, abs(b.dato - a.dato) dd
      from budsjett.transaksjoner a
      join budsjett.transaksjoner b on b.konto_id <> a.konto_id and b.belop = -a.belop and abs(b.dato - a.dato) <= 4
     where a.belop < 0 and a.kilde <> 'startsaldo' and b.kilde <> 'startsaldo'
       and a.overforing_par_id is null and b.overforing_par_id is null
       and a.kategori_id is null and b.kategori_id is null and not a.godkjent and not b.godkjent
       and budsjett.er_egen_overforing(a.id, b.id)),
  p1 as (select distinct on (a_id) * from c order by a_id, dd, b_id),
  p as (select distinct on (b_id) * from p1 order by b_id, dd, a_id)
  update budsjett.transaksjoner t set
    overforing_konto_id = case when t.id = p.a_id then p.b_k else p.a_k end,
    overforing_par_id = case when t.id = p.a_id then p.b_id else p.a_id end, endret = now()
  from p where t.id = p.a_id or t.id = p.b_id;
  get diagnostics n_par = row_count;

  -- Rader som alt peker på den andre kontoen, kobles også når mottakersiden har fått et forslag. Raden som peker, er godkjent
  -- fra før (triggeren godkjenn_overforing), så det kreves bare at mottakersiden ikke er det – ellers ble en kortbetaling som
  -- kom på kortet dagen etter, aldri koblet og gikk til gjennomgang.
  with c as (
    select a.id a_id, b.id b_id, a.konto_id a_k, abs(b.dato - a.dato) dd
      from budsjett.transaksjoner a
      join budsjett.transaksjoner b on b.konto_id = a.overforing_konto_id and b.belop = -a.belop and abs(b.dato - a.dato) <= 4
     where a.overforing_par_id is null and b.overforing_par_id is null and not b.godkjent
       and (b.overforing_konto_id is null or b.overforing_konto_id = a.konto_id)
       and (a.belop < 0 or b.overforing_konto_id is null)
       and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = b.id)),
  p1 as (select distinct on (a_id) * from c order by a_id, dd, b_id),
  p as (select distinct on (b_id) * from p1 order by b_id, dd, a_id)
  update budsjett.transaksjoner t set
    overforing_par_id = case when t.id = p.a_id then p.b_id else p.a_id end,
    overforing_konto_id = case when t.id = p.b_id then p.a_k else t.overforing_konto_id end,
    kategori_id = null, forslag = null, detalj = null, endret = now()
  from p where t.id = p.a_id or t.id = p.b_id;

  perform budsjett.kortregler();
  -- Tor 24.12.2026: interne overføringer skal ikke til gjennomgang. Koblede par godkjennes automatisk.
  update budsjett.transaksjoner a set godkjent = true, endret = now()
    from budsjett.transaksjoner b
   where b.id = a.overforing_par_id and a.overforing_konto_id is not null and b.overforing_konto_id is not null and not a.godkjent;
  -- Resten får et forslag (kategori + alternativer + undergruppe) som Tor godtar eller endrer.
  perform budsjett.foresla(false);

  return jsonb_build_object('renset', n_rens, 'regel', n_regel, 'som_sist', n_sist, 'overforinger', n_par);
end $f$;
