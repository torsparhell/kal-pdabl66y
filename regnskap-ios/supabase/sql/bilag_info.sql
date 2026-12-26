-- Regnskap: felles bilagsvisning (Tor 13.12.2026: «gjør det om til en felles kode som henter utseende og funksjon fra et
-- felles sted», skissen «Bilagsraden – lik på alle stedene» godkjent med «bygg»).
--
-- regnskap_bilag_info() gir appen det samme om hvert åpne bilag uansett hvor det vises: datoen som brukes mot banken
-- (kjøpt / faktura), forfall, når det kom inn, beløpet, når det ble betalt (banklinja koblingen fant), og en kort status.
-- Nøkkel: 'innboks:<document_id>' (Fiken-innboksen) eller 'epost:<vedlegg_id>' (Fra e-post) – samme som regnskap_vedlegg_navn.
--
-- Det Tor retter selv, vinner alltid og overskrives aldri av KI-sjekken:
--   navn  → regnskap_vedlegg_navn med kilde 'tor' (regnskap_bilag_navn_sett)
--   dato  → regnskap_bilag_rettet (regnskap_bilag_dato_sett) – brukes også av regnskap_koble_beregn()
--   beløp → regnskap_innboks_forklaring.belop (finnes fra før, regnskap_innboks_belop)
-- Merket på raden («Sjekk hvem som betaler») kan KI-sjekken sette i regnskap_bilag_merke; ellers regnes det ut her.

create table if not exists public.regnskap_bilag_rettet (
  nokkel text primary key,
  dato date,
  type text check (type in ('kjøpt','faktura')),
  rettet timestamptz not null default now()
);
alter table public.regnskap_bilag_rettet enable row level security;
drop policy if exists owner_all on public.regnskap_bilag_rettet;
create policy owner_all on public.regnskap_bilag_rettet for all using (is_owner()) with check (is_owner());

create table if not exists public.regnskap_bilag_merke (
  nokkel text primary key,
  tekst text not null check (length(tekst) <= 32),
  art text not null default 'sjekk' check (art in ('ok','venter','sjekk')),
  kilde text not null default 'ki',
  laget timestamptz not null default now()
);
alter table public.regnskap_bilag_merke enable row level security;
drop policy if exists owner_all on public.regnskap_bilag_merke;
create policy owner_all on public.regnskap_bilag_merke for all using (is_owner()) with check (is_owner());

create or replace function public.regnskap_bilag_info()
returns jsonb language sql stable security definer set search_path to 'public', 'fiken', 'innsamling', 'pg_temp' as $$
  with
  innb as (
    select 'innboks:' || i.document_id nokkel, 'innboks'::text kilde, i.document_id id, i.opprettet kom_inn,
           coalesce(f.tekst,'') || ' ' || (case when i.navn ~ '^\d{1,2}\.\d{1,2}\.\d{4}-\d{1,2}:\d{2}$' then '' else coalesce(i.navn,'') end) || ' ' || coalesce(i.beskrivelse,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'') tekst,
           case when f.belop is not null then array[abs(f.belop)]
                -- Totalen Haiku leste vinner over tall plukket fra teksten, som i koblingen og «Bilag uten betaling» (kontroll 26.12.2026:
                -- raden sa «Finner ikke beløpet» om bilag med flere tall i teksten, selv om totalen var lest og koblingen brukte den)
                else coalesce(regnskap_ai_belop(s.ai), regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,''))) end belop,
           f.belop is not null belop_sjekket,
           (f.fest_kjop_id is not null or f.fest_bilag_id is not null) fest,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
      from fiken.innboks i
      left join regnskap_innboks_forklaring f on f.document_id = i.document_id
      left join fiken.innboks_skann s on s.document_id = i.document_id
     where i.document_id is not null and i.ubrukt
  ),
  epost as (
    select 'epost:' || v.id, 'epost'::text, v.id, p.dato,
           coalesce(p.emne,'') || ' ' || coalesce(v.filnavn,'') || ' ' || coalesce(v.tekst,''),
           coalesce(regnskap_ai_belop(v.tekst), regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,''))), false, g.fort_postering is not null,
           regnskap_ai_dato(v.tekst, p.dato::date)
      from innsamling.epost p join innsamling.vedlegg v on v.epost_id = p.id
      join regnskap_vedlegg_vurdering g on g.vedlegg_id = v.id and g.hjemme
     where p.konto like 'kasserer' || chr(64) || '%' and p.rolle = 'innboks' and p.dato > now() - interval '120 days'
       and not exists (select 1 from regnskap_sendt s where s.vedlegg_id = v.id and s.svar <> 'sending uvisst')
  ),
  b as (
    select x.*, r.dato rettet_dato, r.type rettet_type,
           x.tekst ~* '\m(faktura|invoice|fakturanr|forfallsdato|forfall)' er_faktura
      from (select * from innb union all select * from epost) x
      left join regnskap_bilag_rettet r on r.nokkel = x.nokkel
  ),
  d as (
    select b.*,
           coalesce(b.rettet_dato, b.aidato, regnskap_dato_i(b.tekst, b.kom_inn::date)) dato,
           coalesce(b.rettet_type, case when b.er_faktura then 'faktura' else 'kjøpt' end) type,
           case when b.er_faktura then regnskap_dato_i(substring(b.tekst from '(?i)forfall[^\n]{0,40}'), b.kom_inn::date + 120) end forfall,
           case when array_length(b.belop, 1) = 1 then b.belop[1] end ett_belop,
           (select k.dato from regnskap_kobling k where k.kilde = b.kilde and k.kilde_id = b.id and k.mal = 'banklinje'
             order by k.laget desc limit 1) betalt,
           (select u.type || '|' || coalesce(u.person,'') from regnskap_uten_betaling u where u.kilde = b.kilde and u.kilde_id = b.id limit 1) ub,
           m.tekst merke, m.art merke_art
      from b left join regnskap_bilag_merke m on m.nokkel = b.nokkel
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'nokkel', nokkel,
    'dato', dato,
    'type', type,
    'dato_rettet', rettet_dato is not null,
    'forfall', forfall,
    'kom_inn', kom_inn,
    'belop', ett_belop,
    'belop_sjekket', belop_sjekket,
    'betalt', betalt,
    'status', coalesce(merke, case
        when betalt is not null then 'Koblet til banklinje'
        when fest then 'Hører til ført kjøp'
        when split_part(ub, '|', 1) = 'utlegg' then 'Utlegg' || coalesce(nullif(' – ' || split_part(split_part(ub, '|', 2), ' ', 1), ' – '), '')
        when split_part(ub, '|', 1) = 'regning' then 'Ikke betalt ennå'
        when ett_belop is null then 'Finner ikke beløpet'
        when dato is null then 'Finner ikke datoen'
        else 'Venter på banklinje' end),
    'status_art', coalesce(merke_art, case
        when betalt is not null or fest then 'ok'
        when ett_belop is null or dato is null then 'sjekk'
        else 'venter' end)
  )), '[]'::jsonb)
  from d
  where is_owner();
$$;
grant execute on function public.regnskap_bilag_info() to authenticated;

-- Tor retter datoen (null = tilbake til datoen appen fant). Koblingen regnes ut på nytt med en gang.
create or replace function public.regnskap_bilag_dato_sett(p_nokkel text, p_dato date, p_type text default null)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_owner() then raise exception 'ikke tilgang'; end if;
  if p_dato is null and p_type is null then
    delete from regnskap_bilag_rettet where nokkel = p_nokkel;
  else
    insert into regnskap_bilag_rettet (nokkel, dato, type) values (p_nokkel, p_dato, p_type)
      on conflict (nokkel) do update set dato = excluded.dato, type = coalesce(excluded.type, regnskap_bilag_rettet.type), rettet = now();
  end if;
  perform public.regnskap_koble_merk();   -- som i databasen: koblingen kjøres i bakgrunnen (feiljakt 13.12.2026)
end $$;
grant execute on function public.regnskap_bilag_dato_sett(text, date, text) to authenticated;

-- Tor gir bilaget navn – gjelder på alle enheter og i KI-sjekken (før: bare på telefonen). Tomt = tilbake til appens navn.
create or replace function public.regnskap_bilag_navn_sett(p_nokkel text, p_navn text)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if not is_owner() then raise exception 'ikke tilgang'; end if;
  if coalesce(trim(p_navn), '') = '' then
    delete from regnskap_vedlegg_navn where nokkel = p_nokkel and kilde = 'tor';
  else
    insert into regnskap_vedlegg_navn (nokkel, navn, kilde, laget) values (p_nokkel, trim(p_navn), 'tor', now())
      on conflict (nokkel) do update set navn = excluded.navn, kilde = 'tor', laget = now();
  end if;
end $$;
grant execute on function public.regnskap_bilag_navn_sett(text, text) to authenticated;

-- Navnene Tor har gitt, så appen kan vise dem på alle enheter
create or replace function public.regnskap_bilag_navn_alle()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce(jsonb_object_agg(nokkel, navn), '{}'::jsonb) from regnskap_vedlegg_navn
   where is_owner() and (nokkel like 'innboks:%' or nokkel like 'epost:%' or nokkel like 'kjop:%');  -- kjop: = kjøpssiden (13.12.2026)
$$;
grant execute on function public.regnskap_bilag_navn_alle() to authenticated;

-- KI-sjekken kan ikke overskrive Tors navn
create or replace function public.regnskap_vedlegg_navn_vern() returns trigger language plpgsql as $$
begin
  if tg_op = 'UPDATE' and old.kilde = 'tor' and coalesce(new.kilde,'') <> 'tor' then return old; end if;
  return new;
end $$;
drop trigger if exists vern_tors_navn on public.regnskap_vedlegg_navn;
create trigger vern_tors_navn before update on public.regnskap_vedlegg_navn
  for each row execute function public.regnskap_vedlegg_navn_vern();

-- Kjøp som alt står på en faktura i Fiken (Tor 13.12.2026): lik linjetekst og likt beløp eller halvparten
-- (delte kostnader som Make), faktura laget etter kjøpet. Forslagslista på kurset hopper over dem.
create or replace function public.regnskap_kjop_fakturert()
 returns jsonb
 language sql stable security definer
 set search_path to ''
as $f$
  select coalesce(jsonb_agg(distinct k.purchase_id), '[]'::jsonb)
  from fiken.kjop k
  cross join lateral jsonb_array_elements(k.data->'lines') kl
  join fiken.fakturaer f on f.utstedt >= k.dato
  cross join lateral jsonb_array_elements(f.data->'lines') fl
  where public.is_owner()
    and k.dato > current_date - 550
    and length(trim(kl->>'description')) >= 6
    and lower(trim(kl->>'description')) = lower(trim(fl->>'description'))
    and (coalesce((kl->>'netPrice')::numeric,0) + coalesce((kl->>'vat')::numeric,0))
        in ((fl->>'gross')::numeric, 2 * (fl->>'gross')::numeric);
$f$;
grant execute on function public.regnskap_kjop_fakturert() to authenticated;
