-- Tor 11.12.2026: e-postindeksen leser alle postkassene, også e-post uten vedlegg, og begge fortegn.
-- Nøkkelen (uid) i regnskap_epost_lest/_vedlegg/_bilag_forslag/_bilag_avvist er nå nr * 10 000 000 000 + IMAP-uid.
-- Kasserer-kontoen har nr 0, så gamle rader og appen virker som før.
create table if not exists public.regnskap_epost_konto (
  nr int primary key,
  konto_id uuid not null unique references public.brev_push_kontoer(konto_id) on delete cascade,
  navn text not null,
  aktiv boolean not null default true
);
alter table public.regnskap_epost_konto enable row level security;
drop policy if exists owner_all on public.regnskap_epost_konto;
create policy owner_all on public.regnskap_epost_konto for all using (public.is_owner()) with check (public.is_owner());

insert into public.regnskap_epost_konto (nr, konto_id, navn)
select x.nr, k.konto_id, x.navn from (values
  (0, 'kasserer' || chr(64) || '%', 'Kasserer'),
  (1, 'torsparhell' || chr(64) || '%', 'Gmail TorSparhell'),
  (2, 'batblib' || chr(64) || '%', 'Gmail Batblib'),
  (3, 'tor' || chr(64) || 'sparhell%', 'Sparhell.no'),
  (4, 'post' || chr(64) || 'jernbanekonferansen%', 'Jernbanekonferansen')) x(nr, m, navn)
join public.brev_push_kontoer k on lower(k.epost) like x.m
on conflict (nr) do nothing;

alter table public.regnskap_epost_lest add column if not exists konto int not null default 0;
alter table public.regnskap_epost_lest add column if not exists imap_uid bigint;
update public.regnskap_epost_lest set imap_uid = uid where imap_uid is null;
comment on column public.regnskap_epost_lest.uid is 'nr * 1e10 + IMAP-uid (nr fra regnskap_epost_konto, kasserer = 0)';
comment on column public.regnskap_epost_vedlegg.indeks is '-1 = selve e-postteksten (gjøres om til PDF ved visning / sending til Fiken)';

-- Søket: begge fortegn, e-post uten vedlegg når emnet ser ut som kvittering/ordre/utbetaling
create or replace function public.regnskap_epostsok_lag()
 returns text language sql stable as $function$
  with v as (select distinct dato::date - 30 a, dato::date + 10 b from public.regnskap_banklinjer
             where not coalesce(ignorert, false) and belop <> 0 and coalesce(tekst,'') !~* 'vipps'),
  g as (select a, b, sum(ny) over (order by a) grp from (select a, b, case when a <= max(b) over (order by a rows between unbounded preceding and 1 preceding) then 0 else 1 end ny from v) x),
  r as (select min(a) a, max(b) b from g group by grp)
  select '-in:sent -in:drafts -category:social -category:forums '
      || '{ (has:attachment -category:promotions (filename:pdf OR filename:xml) (kvittering OR faktura OR receipt OR invoice OR ordrebekreftelse OR utlegg OR refusjon OR reiseregning OR bilag OR betalt OR paid OR kjøp OR order OR utbetaling OR erstatning)) '
      || '(has:attachment -category:promotions (filename:jpg OR filename:jpeg OR filename:png OR filename:heic)) '
      || '(subject:(kvittering OR receipt OR ordrebekreftelse OR "order confirmation" OR bestilling OR ordre OR order OR faktura OR invoice OR betaling OR payment OR utbetaling OR erstatning OR refusjon OR "takk for kjøpet" OR "takk for handelen")) } '
      || '{' || string_agg(format('(after:%s before:%s)', to_char(a,'YYYY/MM/DD'), to_char(b,'YYYY/MM/DD')), ' ' order by a) || '}'
  from r $function$;

-- Koblingen: begge fortegn; e-postteksten (indeks -1) bare alene, og ekte vedlegg foretrekkes
create or replace function public.regnskap_bilag_finn()
 returns integer language plpgsql security definer set search_path to 'public' as $function$
declare n int;
begin
  delete from public.regnskap_bilag_forslag;
  with linjer as (
    select linje_id, dato::date dato, abs(belop) b, belop < 0 ut, lower(coalesce(mottaker,'') || ' ' || coalesce(tekst,'')) hvem
    from public.regnskap_banklinjer where not coalesce(ignorert, false) and belop <> 0 and coalesce(tekst,'') !~* 'vipps'),
  v as (
    select v.uid, v.indeks, v.filnavn, coalesce(v.total, v.belop[1]) tot
    from public.regnskap_epost_vedlegg v join public.regnskap_epost_lest e using (uid)
    where not e.til_fiken
      and (v.sha256 is null or (not exists (select 1 from fiken.kjop_vedlegg_hash h where h.sha256 = v.sha256)
                                and not exists (select 1 from fiken.innboks_skann s where s.sha256 = v.sha256)))),
  kand as (
    select uid, array[indeks] indekser, array[filnavn] filnavn, tot from v where tot is not null
    union all
    select uid, array_agg(indeks order by indeks), array_agg(filnavn order by indeks), sum(tot) from v
    where indeks >= 0
    group by uid having count(*) >= 2 and count(*) = count(tot)),
  k as (
    select l.linje_id, l.dato, l.hvem, k.*, e.dato edato, e.fra, e.fra_navn, e.emne,
      abs(e.dato::date - l.dato) avstand,
      exists (select 1 from regexp_split_to_table(lower(coalesce(e.fra_navn,'') || ' ' || split_part(coalesce(e.fra,''), chr(64), 1)), '[^a-zæøå]+') w
              where length(w) >= 4 and position(w in l.hvem) > 0) navn_treff
    from linjer l join kand k on abs(k.tot - l.b) < 0.005
    join public.regnskap_epost_lest e on e.uid = k.uid
    where e.dato::date between l.dato - 60 and l.dato + 20
      and not exists (select 1 from public.regnskap_bilag_avvist a where a.linje_id = l.linje_id and a.uid = k.uid)
      and not (l.ut and exists (select 1 from fiken.kjop kj where abs(kj.belop - l.b) < 0.005 and kj.dato between e.dato::date - 45 and e.dato::date + 45))),
  r as (
    select *, row_number() over (partition by linje_id order by navn_treff desc, (indekser[1] < 0), cardinality(indekser), avstand) rl,
              row_number() over (partition by uid order by navn_treff desc, (indekser[1] < 0), avstand) ru
    from k)
  insert into public.regnskap_bilag_forslag (linje_id, uid, indekser, filnavn, fra, fra_navn, emne, epost_dato, belop, navn_treff)
  select linje_id, uid, indekser, filnavn, fra, fra_navn, emne, edato, tot, navn_treff from r where rl = 1 and ru = 1;
  get diagnostics n = row_count;
  return n;
end $function$;

update public.config set tekst = public.regnskap_epostsok_lag(), oppdatert = now() where id = 'regnskap-epostsok';;

-- Samme dag (migrasjon regnskap_bilag_finn_eposttekst_krav): e-postteksten (indeks -1) foreslås bare når emnet ser ut
-- som kvittering/faktura/utbetaling (kvittering|receipt|ordre|order|bestilling|faktura|invoice|betaling|payment|utbetal|
-- erstatning|refusjon|kjøp|purchase) eller avsenderen står på banklinja – filteret ligger i r-steget i regnskap_bilag_finn().
