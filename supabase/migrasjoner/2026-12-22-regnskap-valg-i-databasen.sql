-- Tors valg i Regnskap som før bare lå på enheten (feiljakt 2026-12-22-ko-regnskap-56), så iPhone og Mac ser det samme.
-- Skriver ingenting i Fiken.
--   regnskap_valg             – «slag» + nøkkel → verdi: knyttet (kjøp → «kurs-id|kategori»), vfventer (viderefaktureringslinjer som
--                               venter til neste faktura), ikkekontingent (banklinjer som ikke er kontingent).
--                               Tas et valg bort, står raden igjen med verdi null, så en enhet som flytter opp gamle valg første
--                               gang, ikke legger det tilbake.
--   regnskap_konto_flyttet    – kjøp flyttet til en annen konto med internt bilag. Edge-funksjonen «regnskap» (omfor med kjop_id)
--                               reserverer raden FØR den fører, så samme flytting aldri føres to ganger fra to enheter.
--   regnskap_omfort           – interne bilag med fast nøkkel (Vipps-overføringer): ført én gang, også ved nytt forsøk.
create table if not exists public.regnskap_valg (
  slag text not null check (slag in ('knyttet', 'vfventer', 'ikkekontingent')),
  nokkel text not null,
  verdi text,
  endret timestamptz not null default now(),
  primary key (slag, nokkel)
);
create table if not exists public.regnskap_konto_flyttet (
  kjop_id bigint primary key,
  kode text not null,
  navn text,
  dato date,
  fra text,
  status text not null default 'fort' check (status in ('forer', 'fort', 'uvisst')),
  oppdatert timestamptz not null default now()
);
create table if not exists public.regnskap_omfort (
  nokkel text primary key,
  status text not null default 'forer' check (status in ('forer', 'fort', 'uvisst')),
  fiken_id text,
  oppdatert timestamptz not null default now()
);
do $$
declare t text;
begin
  foreach t in array array['regnskap_valg', 'regnskap_konto_flyttet', 'regnskap_omfort'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists owner_all on public.%I', t);
    execute format('create policy owner_all on public.%I for all using (public.is_owner()) with check (public.is_owner())', t);
  end loop;
end $$;

-- Alt på én gang. Kjører med innloggingens egne rettigheter: RLS avgjør hva som vises.
create or replace function public.regnskap_valg_hent()
returns jsonb language sql stable set search_path to '' as $$
  select jsonb_build_object(
    'valg', coalesce((select jsonb_object_agg(s.slag, s.v) from (
        select slag, jsonb_object_agg(nokkel, verdi) v from public.regnskap_valg where verdi is not null group by slag) s), '{}'::jsonb),
    'flyttet', coalesce((select jsonb_object_agg(kjop_id::text, jsonb_build_object('kode', kode, 'navn', navn, 'dato', coalesce(dato::text, '')))
        from public.regnskap_konto_flyttet), '{}'::jsonb))
$$;

-- p_rader: {nøkkel: verdi}, null = tatt bort. p_bare_nye: første gang en enhet flytter opp det den hadde – databasen vinner.
create or replace function public.regnskap_valg_lagre(p_slag text, p_rader jsonb, p_bare_nye boolean default false)
returns integer language plpgsql set search_path to '' as $$
declare n int;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  if p_bare_nye then
    insert into public.regnskap_valg (slag, nokkel, verdi)
    select p_slag, e.key, e.value from jsonb_each_text(p_rader) e where e.value is not null
    on conflict (slag, nokkel) do nothing;
  else
    insert into public.regnskap_valg as g (slag, nokkel, verdi)
    select p_slag, e.key, e.value from jsonb_each_text(p_rader) e
    on conflict (slag, nokkel) do update set verdi = excluded.verdi, endret = now() where g.verdi is distinct from excluded.verdi;
  end if;
  get diagnostics n = row_count;
  return n;
end $$;

-- Første gang: flyttingene enheten husket. {kjøp: {kode, navn, dato}}
create or replace function public.regnskap_konto_flyttet_opp(p_rader jsonb)
returns integer language plpgsql set search_path to '' as $$
declare n int;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  insert into public.regnskap_konto_flyttet (kjop_id, kode, navn, dato)
  select e.key::bigint, e.value->>'kode', e.value->>'navn', nullif(e.value->>'dato', '')::date
    from jsonb_each(p_rader) e where e.key ~ '^\d+$' and e.value->>'kode' ~ '^\d{4}$'
  on conflict (kjop_id) do nothing;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function public.regnskap_valg_hent() from public, anon;
revoke all on function public.regnskap_valg_lagre(text, jsonb, boolean) from public, anon;
revoke all on function public.regnskap_konto_flyttet_opp(jsonb) from public, anon;
grant execute on function public.regnskap_valg_hent() to authenticated;
grant execute on function public.regnskap_valg_lagre(text, jsonb, boolean) to authenticated;
grant execute on function public.regnskap_konto_flyttet_opp(jsonb) to authenticated;
