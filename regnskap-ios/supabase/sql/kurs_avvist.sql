-- Forslag Tor har avvist på kurssiden (Tor 14.12.2026). Før lå de bare på telefonen (UserDefaults «kursBilagAvvist-v1»),
-- så det som var avvist på iPhone, ikke var avvist på Macen. Nøkkelen er appens egen:
--   «<kurs-id>|f-<forslag>», «<kurs-id>|l-<linje>», «<kurs-id>|t-…», «<kurs-id>|<bilag>» = ikke aktuell for det kurset
--   «*|kjop-<kjøp>», «*|linje-<banklinje>» = «Aldri kurs»: avvist på alle kurs (står nederst i rødt, kan angres)
-- Ingenting føres i Fiken. Appen leser med regnskap_kurs_avvist() og lagrer med regnskap_kurs_avvis().
create table if not exists public.regnskap_kurs_avvist (
  nokkel text primary key,
  laget timestamptz not null default now()
);
alter table public.regnskap_kurs_avvist enable row level security;
drop policy if exists owner_all on public.regnskap_kurs_avvist;
create policy owner_all on public.regnskap_kurs_avvist for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.regnskap_kurs_avvis(p_nokler text[], p_angre boolean default false)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  if p_angre then
    delete from public.regnskap_kurs_avvist where nokkel = any(p_nokler);
  else
    insert into public.regnskap_kurs_avvist (nokkel) select unnest(p_nokler) on conflict (nokkel) do nothing;
  end if;
end $$;

create or replace function public.regnskap_kurs_avvist()
returns jsonb language sql stable security definer set search_path to '' as $$
  select case when public.is_owner() then coalesce(jsonb_agg(nokkel), '[]'::jsonb) else '[]'::jsonb end
  from public.regnskap_kurs_avvist;
$$;
