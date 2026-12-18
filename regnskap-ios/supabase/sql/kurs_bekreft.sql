-- Banklinjer Tor bekrefter til et kurs uten bilag (Tor 13.12.2026, skisse godkjent).
-- Ingenting føres i Fiken. Appen leser lista med regnskap_kurs_linjer_bekreftet() og lagrer med regnskap_kurs_linje_bekreft().
create table if not exists public.regnskap_kurs_linje_bekreftet (
  linje_id bigint primary key,
  kurs_id text not null,
  kurs_tittel text not null,
  kategori text,
  belop numeric,
  dato date,
  laget timestamptz not null default now()
);
alter table public.regnskap_kurs_linje_bekreftet enable row level security;
drop policy if exists owner_all on public.regnskap_kurs_linje_bekreftet;
create policy owner_all on public.regnskap_kurs_linje_bekreftet for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.regnskap_kurs_linje_bekreft(p_linje bigint, p_kurs text, p_tittel text, p_kategori text, p_belop numeric, p_dato date, p_angre boolean default false)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  if p_angre then
    delete from public.regnskap_kurs_linje_bekreftet where linje_id = p_linje;
  else
    insert into public.regnskap_kurs_linje_bekreftet (linje_id, kurs_id, kurs_tittel, kategori, belop, dato)
    values (p_linje, p_kurs, p_tittel, p_kategori, p_belop, p_dato)
    on conflict (linje_id) do update set kurs_id = excluded.kurs_id, kurs_tittel = excluded.kurs_tittel,
      kategori = excluded.kategori, belop = excluded.belop, dato = excluded.dato, laget = now();
  end if;
end $$;

create or replace function public.regnskap_kurs_linjer_bekreftet()
returns jsonb language sql stable security definer set search_path to '' as $$
  select case when public.is_owner() then coalesce(jsonb_agg(jsonb_build_object('linje', linje_id, 'kurs', kurs_id, 'tittel', kurs_tittel,
    'kategori', kategori, 'laget', to_char(laget at time zone 'Europe/Oslo', 'YYYY-MM-DD'))), '[]'::jsonb) else '[]'::jsonb end
  from public.regnskap_kurs_linje_bekreftet;
$$;

-- Kurskostnader (kjøp i Fiken) Tor bekrefter til et kurs én og én (Tor 14.12.2026, skisse valgt: små haker,
-- sveip og Bekreft på kjøpssiden). En bekreftet kostnad står bare på det kurset og vises ikke i andre kurs sine
-- forslagslister. Ingenting føres i Fiken. Nøkkel: kjøpet og beløpet på linja (ett kjøp kan ha flere linjer).
create table if not exists public.regnskap_kurs_kjop_bekreftet (
  kjop_id bigint not null,
  belop numeric not null,
  kurs_id text not null,
  kurs_tittel text not null,
  kategori text,
  laget timestamptz not null default now(),
  primary key (kjop_id, belop)
);
alter table public.regnskap_kurs_kjop_bekreftet enable row level security;
drop policy if exists owner_all on public.regnskap_kurs_kjop_bekreftet;
create policy owner_all on public.regnskap_kurs_kjop_bekreftet for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.regnskap_kurs_kjop_bekreft(p_kjop bigint, p_belop numeric, p_kurs text, p_tittel text, p_kategori text, p_angre boolean default false)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  if p_angre then
    delete from public.regnskap_kurs_kjop_bekreftet where kjop_id = p_kjop and belop = round(p_belop, 2);
  else
    insert into public.regnskap_kurs_kjop_bekreftet (kjop_id, belop, kurs_id, kurs_tittel, kategori)
    values (p_kjop, round(p_belop, 2), p_kurs, p_tittel, p_kategori)
    on conflict (kjop_id, belop) do update set kurs_id = excluded.kurs_id, kurs_tittel = excluded.kurs_tittel,
      kategori = excluded.kategori, laget = now();
  end if;
end $$;

create or replace function public.regnskap_kurs_kjop_bekreftet()
returns jsonb language sql stable security definer set search_path to '' as $$
  select case when public.is_owner() then coalesce(jsonb_agg(jsonb_build_object('kjop', kjop_id, 'belop', belop, 'kurs', kurs_id,
    'tittel', kurs_tittel, 'kategori', kategori, 'laget', to_char(laget at time zone 'Europe/Oslo', 'YYYY-MM-DD'))), '[]'::jsonb) else '[]'::jsonb end
  from public.regnskap_kurs_kjop_bekreftet;
$$;

-- Banklinje bekreftet til et kurs → kjøpet den blir ført som (Tor 18.12.2026: Banh Mi XO 2 862 var bekreftet til
-- Pensjonskurset som banklinje uten kvittering; da kvitteringen kom og linja ble ført, forsvant den fra kurset
-- fordi bekreftelsen hang på banklinja, ikke på kjøpet). Bekreftelsen flyttes til regnskap_kurs_kjop_bekreftet:
-- direkte fra appen når den vet kjøpet (p_linje + p_kjop), ellers ved neste lesing ved å finne ett entydig kjøp
-- med betaling fra samme bankkonto, samme dag og samme beløp.
create or replace function public.regnskap_kurs_linje_til_kjop(p_linje bigint default null, p_kjop bigint default null)
returns int language plpgsql security definer set search_path to '' as $$
declare n int := 0;
begin
  if auth.uid() is not null and not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  with par as (
    select l.linje_id, p_kjop kjop_id
      from public.regnskap_kurs_linje_bekreftet l
     where p_linje is not null and p_kjop is not null and l.linje_id = p_linje
    union all
    select l.linje_id, (array_agg(k.purchase_id))[1]
      from public.regnskap_kurs_linje_bekreftet l
      join public.regnskap_banklinjer b on b.linje_id = l.linje_id
      join fiken.kjop k on not coalesce((k.data->>'deleted')::boolean, false)
       and exists (select 1 from jsonb_array_elements(coalesce(k.data->'payments', '[]')) p
                    where p->>'account' = b.konto and (p->>'date')::date = b.dato
                      and (p->>'amount')::bigint = round(abs(b.belop) * 100)::bigint)
       and not exists (select 1 from public.regnskap_kurs_kjop_bekreftet x where x.kjop_id = k.purchase_id)
     where p_linje is null
     group by l.linje_id
    having count(*) = 1
  ), flytt as (
    insert into public.regnskap_kurs_kjop_bekreftet (kjop_id, belop, kurs_id, kurs_tittel, kategori)
    select par.kjop_id, round(abs(coalesce(l.belop, b.belop)), 2), l.kurs_id, l.kurs_tittel, l.kategori
      from par join public.regnskap_kurs_linje_bekreftet l using (linje_id)
      left join public.regnskap_banklinjer b using (linje_id)
    on conflict (kjop_id, belop) do update set kurs_id = excluded.kurs_id, kurs_tittel = excluded.kurs_tittel,
      kategori = excluded.kategori
    returning 1
  ), slett as (
    delete from public.regnskap_kurs_linje_bekreftet l using par where l.linje_id = par.linje_id returning 1
  )
  select count(*) into n from flytt;
  return n;
end $$;

-- Lesingen flytter først bekreftelser på banklinjer som er blitt kjøp (se over)
create or replace function public.regnskap_kurs_kjop_bekreftet()
returns jsonb language plpgsql volatile security definer set search_path to '' as $$
begin
  if not public.is_owner() then return '[]'::jsonb; end if;
  perform public.regnskap_kurs_linje_til_kjop();
  return (select coalesce(jsonb_agg(jsonb_build_object('kjop', kjop_id, 'belop', belop, 'kurs', kurs_id,
    'tittel', kurs_tittel, 'kategori', kategori, 'laget', to_char(laget at time zone 'Europe/Oslo', 'YYYY-MM-DD'))), '[]'::jsonb)
    from public.regnskap_kurs_kjop_bekreftet);
end $$;

-- Hent Fiken nå (etter at Tor har ført en linje), så kjøpet er med på kurset med en gang i stedet for etter neste timeskjøring.
-- Gjør ingenting hvis en henting alt pågår.
create or replace function public.regnskap_fiken_hent_na()
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  if exists (select 1 from fiken.runde where status = 'pågår' and startet > now() - interval '15 minutes') then return; end if;
  perform fiken.start();
end $$;
