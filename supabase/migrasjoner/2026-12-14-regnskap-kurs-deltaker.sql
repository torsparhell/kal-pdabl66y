-- Påmeldte på kursene fra påmeldingsarkene i Google Disk (Tor 14.12.2026, skisse «Hvorfor Drammen»).
-- Fylles av KI-sjekken (og Claude i chat) fra arkene «Påmelding <kurs> (Svar)». Appen viser grunnlaget på kjøpssiden:
-- hvorfor en kostnad skal faktureres en annen forening (påmeldt derfra + egen linje på fakturaen).
create table if not exists public.regnskap_kurs_deltaker (
  ark_id text not null,
  navn text not null,
  ark_navn text not null,
  kurs_start date not null,
  forening text,
  overnatting text,
  pameldt text,
  laget timestamptz not null default now(),
  primary key (ark_id, navn)
);
alter table public.regnskap_kurs_deltaker enable row level security;
drop policy if exists owner_all on public.regnskap_kurs_deltaker;
create policy owner_all on public.regnskap_kurs_deltaker for all using (public.is_owner()) with check (public.is_owner());

-- Grunnlaget for én kostnad i et kjøp: linja med samme beløp, og den påmeldte som står i linjeteksten.
create or replace function public.regnskap_kjop_hvorfor(p_kjop bigint, p_belop numeric)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  k record; l jsonb; d record;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  select purchase_id, dato, leverandor, data into k from fiken.kjop where purchase_id = p_kjop;
  if k.purchase_id is null then return null; end if;
  select x into l from jsonb_array_elements(k.data->'lines') x
   where abs((x->>'netPrice')::numeric / 100 - abs(p_belop)) < 0.01 limit 1;
  if l is null then return null; end if;
  select * into d from public.regnskap_kurs_deltaker t
   where t.kurs_start between k.dato::date - 90 and k.dato::date + 30
     and length(trim(t.navn)) > 3
     and lower(regexp_replace(l->>'description', '\s+', ' ', 'g')) like '%' || lower(regexp_replace(trim(t.navn), '\s+', ' ', 'g')) || '%'
   order by abs(t.kurs_start - k.dato::date) limit 1;
  return jsonb_build_object(
    'linje', l->>'description',
    'linjer', jsonb_array_length(k.data->'lines'),
    'leverandor', k.leverandor,
    'dato', k.dato,
    'navn', d.navn, 'forening', d.forening, 'overnatting', d.overnatting,
    'pameldt', d.pameldt, 'ark_id', d.ark_id, 'ark_navn', d.ark_navn);
end $$;
