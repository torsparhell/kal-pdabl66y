-- Budsjett: «Venter på faktura» står nå i repoet, og kortregningen deles aldri opp to ganger (kontrollrunden 26.12.2026,
-- funn 2026-12-25-gj-budsjett-faktura-sql-ikke-i-repo og 2026-12-25-gj-budsjett-faktura-delt-to-ganger).
-- Kolonnen venter_faktura og funksjonen forelopig_faktura() ble laget rett i databasen 25.12.2026 og fantes ikke her.
-- autokategoriser() i 2026-12-25-budsjett_egne_overforinger.sql er eldre enn den som kjører: den mangler kallet til
-- forelopig_faktura(), og har overføringene etter reglene. Hele teksten under er hentet med pg_get_functiondef 26.12.2026.
-- Eneste endring: en lås øverst i begge, så to samtidige kall går etter hverandre. Den andre ser da delene den første laget.
-- Prøve: bash supabase/tester/budsjett/kjor.sh (lokal, tom Postgres, oppdiktede tall; to kall samtidig).
-- IKKE KJØRT i databasen av kontrollrunden: automatikken stoppet endringen 26.12.2026. Hovedchatten kjører den (apply_migration,
-- navn budsjett_venter_faktura) og tar bort denne linja. Til da er funksjonene i databasen uten låsen.
insert into backup.config_arkiv (id, tekst, oppdatert, version, arkivert)
select 'budsjett-' || p.proname || '-20261226', pg_get_functiondef(p.oid), now(), 1, now()
  from pg_proc p where p.pronamespace = 'budsjett'::regnamespace and p.proname in ('autokategoriser', 'forelopig_faktura');

alter table budsjett.transaksjoner add column if not exists venter_faktura boolean not null default false;

CREATE OR REPLACE FUNCTION budsjett.forelopig_faktura()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'budsjett', 'public', 'pg_temp'
AS $function$
declare t record; r record; rest numeric; del numeric; tot numeric; antall int; i int; storst uuid; n int := 0;
begin
  -- Samme lås som autokategoriser(), for den som kaller denne alene
  perform pg_advisory_xact_lock(hashtext('budsjett.autokategoriser'));
  select sum(d.belop), count(distinct d.kategori_id) into tot, antall from budsjett.transaksjon_deler d join budsjett.transaksjoner x on x.id=d.transaksjon_id
   where x.motpart ilike '%avida%' and not x.venter_faktura and d.kategori_id is not null;
  if coalesce(tot,0) = 0 then return 0; end if;
  for t in select x.id, x.belop from budsjett.transaksjoner x
     where x.kilde='bank' and x.belop < 0 and not x.godkjent and not x.venter_faktura and x.motpart ilike '%avida%' and x.dato >= date '2026-12-01'
       and x.overforing_konto_id is null and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id=x.id)
  loop
    rest := t.belop; i := 0;
    for r in select d.kategori_id, sum(d.belop) b from budsjett.transaksjon_deler d join budsjett.transaksjoner x on x.id=d.transaksjon_id
              where x.motpart ilike '%avida%' and not x.venter_faktura and d.kategori_id is not null group by 1 order by 2 asc loop
      -- minste andel til slutt; den største (første) får resten, så summen stemmer på øret
      i := i + 1;
      if i = 1 then storst := r.kategori_id; else
        del := round(t.belop * r.b / tot, 2); rest := rest - del;
        insert into budsjett.transaksjon_deler(id,transaksjon_id,kategori_id,belop,notat) values (gen_random_uuid(), t.id, r.kategori_id, del, 'Antatt fordeling – venter på faktura');
      end if;
    end loop;
    insert into budsjett.transaksjon_deler(id,transaksjon_id,kategori_id,belop,notat) values (gen_random_uuid(), t.id, storst, rest, 'Antatt fordeling – venter på faktura');
    update budsjett.transaksjoner set godkjent=true, venter_faktura=true, kategori_id=storst, forslag=null, detalj=null,
      notat=coalesce(notat,'Venter på faktura – ført midlertidig på antatte kategorier'), endret=now() where id=t.id;
    n := n + 1;
  end loop;
  return n;
end $function$;
revoke all on function budsjett.forelopig_faktura() from public;

CREATE OR REPLACE FUNCTION budsjett.autokategoriser()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'budsjett', 'public', 'pg_temp'
AS $function$
declare n_rens int; n_regel int; n_sist int; n_par int;
begin
  -- Én om gangen (kontroll 26.12.2026): to samtidige hentinger (iPhone og Mac, eller appen mens den faste hentingen går) så
  -- begge den samme nye kortregningen uten deler, og delte den opp to ganger. Låsen slippes når kallet er ferdig.
  perform pg_advisory_xact_lock(hashtext('budsjett.autokategoriser'));
  -- Nordea-korttekster: «KJØPSDATO : 26.11 Vipps*Bane NOR Kortnr : …» → «Vipps*Bane NOR»
  update budsjett.transaksjoner t
     set motpart = trim(regexp_replace(t.motpart, '^KJ.PSDATO\s*:\s*\d{1,2}\.\d{1,2}\s*(.*?)\s*(Kortnr.*)?$', '\1'))
   where t.kilde = 'bank' and t.motpart ~ '^KJ.PSDATO\s*:';
  get diagnostics n_rens = row_count;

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

  perform budsjett.forelopig_faktura();
  perform budsjett.kortregler();
  -- Tor 24.12.2026: interne overføringer skal ikke til gjennomgang. Koblede par godkjennes automatisk.
  update budsjett.transaksjoner a set godkjent = true, endret = now()
    from budsjett.transaksjoner b
   where b.id = a.overforing_par_id and a.overforing_konto_id is not null and b.overforing_konto_id is not null and not a.godkjent;
  -- Resten får et forslag (kategori + alternativer + undergruppe) som Tor godtar eller endrer.
  perform budsjett.foresla(false);

  return jsonb_build_object('renset', n_rens, 'regel', n_regel, 'som_sist', n_sist, 'overforinger', n_par);
end $function$;
