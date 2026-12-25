-- Budsjett: en overføring vises og telles én gang til gjennomgang, og paringen går før forslagene
-- (et forslag på mottakersiden hindret paringen, så samme betaling sto to ganger).
insert into backup.config_arkiv (id, tekst, oppdatert, version, arkivert)
select 'budsjett-' || p.proname || '-20261224', pg_get_functiondef(p.oid), now(), 1, now()
  from pg_proc p where p.pronamespace = 'budsjett'::regnamespace and p.proname in ('autokategoriser', 'oversikt');

do $mig$
declare d text; blokk text; a int; b int;
begin
  d := pg_get_functiondef('budsjett.autokategoriser'::regproc);
  a := position('  -- Overføringer mellom egne kontoer: motsatt' in d);
  b := position('  return jsonb_build_object(' in d);
  if a = 0 or b = 0 or position('  -- Resten får et forslag' in d) = 0 then raise exception 'fant ikke blokkene'; end if;
  blokk := substring(d from a for b - a);
  d := overlay(d placing '' from a for b - a);
  blokk := blokk || $k$  -- Rader som alt peker på den andre kontoen, kobles også når mottakersiden har fått et forslag.
  with c as (
    select a.id a_id, b.id b_id, a.konto_id a_k, abs(b.dato - a.dato) dd
      from budsjett.transaksjoner a
      join budsjett.transaksjoner b on b.konto_id = a.overforing_konto_id and b.belop = -a.belop and abs(b.dato - a.dato) <= 4
     where a.overforing_par_id is null and b.overforing_par_id is null and not a.godkjent and not b.godkjent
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

$k$;
  d := replace(d, '  -- Resten får et forslag', blokk || '  -- Resten får et forslag');
  execute d;

  d := pg_get_functiondef((select oid from pg_proc where proname = 'oversikt' and pronamespace = 'budsjett'::regnamespace));
  if position('where not t.godkjent and not k.lukket),' in d) = 0 then raise exception 'fant ikke tellingen'; end if;
  d := replace(d, 'where not t.godkjent and not k.lukket),', $k$where not t.godkjent and not k.lukket
                      and not (t.belop > 0 and t.overforing_par_id is not null and exists (
                        select 1 from budsjett.transaksjoner m join budsjett.kontoer mk on mk.id = m.konto_id
                         where m.id = t.overforing_par_id and not m.godkjent and not mk.lukket))),$k$);
  execute d;
end $mig$;
select budsjett.autokategoriser();
