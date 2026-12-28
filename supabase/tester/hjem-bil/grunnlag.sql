-- Det migrasjonene bygger på, med oppdiktede data
create role anon; create role authenticated; create role service_role;
create function public.is_owner() returns boolean language sql stable as $$ select current_setting('request.jwt.claims', true)::jsonb ->> 'sub' = '00000000-0000-4000-8000-000000000001' $$;
create table public.hjem_innstillinger (id text primary key, data jsonb, updated_at timestamptz default now());
alter table public.hjem_innstillinger enable row level security;
create policy owner_all on public.hjem_innstillinger for all to authenticated using (public.is_owner());
grant all on public.hjem_innstillinger to authenticated;
create table public.hjem_server (id text primary key, data jsonb, endret timestamptz);
create table public.hjem_bil_venter (en boolean);
create table public.hjem_bil_skjermer (id text primary key check (id ~ '^[0-9a-f]{32}$'), navn text not null, nokkel text not null, laget timestamptz not null default now(), sist timestamptz);
grant all on public.hjem_bil_skjermer to service_role;
insert into public.hjem_server values ('hus', '{"knapper": 1, "bil": {}}', now());
