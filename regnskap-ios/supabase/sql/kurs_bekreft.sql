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
