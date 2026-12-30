-- Forslag fra Lokal KI (nye apper og rettinger) til kontroll før noe pushes (Tor 30.12.2026).
create table public.lokal_ki_forslag (
  id uuid primary key default gen_random_uuid(), jobb text not null, runde int not null default 1,
  slag text not null check (slag in ('ny','rett')), app text, plattform text, navn text not null, bestilling text not null,
  base text, endring text, kode jsonb, bilder jsonb, oppsummering text, modell text, minutter int,
  status text not null default 'venter' check (status in ('venter','kontrolleres','rettes','godkjent','sendt','avvist')),
  vurdering text, versjon text, laget timestamptz not null default now(), vurdert timestamptz, unique (jobb, runde));
alter table public.lokal_ki_forslag enable row level security;
create policy owner_all on public.lokal_ki_forslag for all to authenticated using (public.is_owner()) with check (public.is_owner());
comment on table public.lokal_ki_forslag is 'Det Muse på PC-en har laget, til kontroll. Reglene: lokal-ki/KONTROLL.md i repoet.';

create table public.lokal_ki_levernokkel (avtrykk text primary key, laget timestamptz not null default now());
alter table public.lokal_ki_levernokkel enable row level security; -- ingen policy: bare funksjonene under leser den
insert into public.lokal_ki_levernokkel (avtrykk) values ('cc87846b394609c770db008185943c427d97f82fc72328b38024bc47ddfb8469');

create or replace function public.lokal_ki_lever(p_nokkel text, p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.lokal_ki_levernokkel where avtrykk = encode(sha256(convert_to(coalesce(p_nokkel,''),'UTF8')),'hex')) then raise exception 'ingen tilgang' using errcode = '42501'; end if;
  if (select count(*) from public.lokal_ki_forslag where laget > now() - interval '1 day') >= 200 then raise exception 'for mange'; end if;
  insert into public.lokal_ki_forslag (jobb, runde, slag, app, plattform, navn, bestilling, base, endring, kode, bilder, oppsummering, modell, minutter)
  values (p->>'jobb', coalesce((p->>'runde')::int,1), p->>'slag', p->>'app', p->>'plattform', p->>'navn', p->>'bestilling', p->>'base', p->>'endring', nullif(p->'kode','null'::jsonb), p->'bilder', p->>'oppsummering', p->>'modell', (p->>'minutter')::int)
  on conflict (jobb, runde) do nothing;
  return jsonb_build_object('ok', true);
end $$;
create or replace function public.lokal_ki_svar(p_nokkel text, p_jobber text[]) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  if not exists (select 1 from public.lokal_ki_levernokkel where avtrykk = encode(sha256(convert_to(coalesce(p_nokkel,''),'UTF8')),'hex')) then raise exception 'ingen tilgang' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('jobb', jobb, 'runde', runde, 'status', status, 'vurdering', vurdering, 'versjon', versjon))
    from (select distinct on (jobb) * from public.lokal_ki_forslag where jobb = any(p_jobber) order by jobb, runde desc) x), '[]'::jsonb);
end $$;
revoke all on function public.lokal_ki_lever(text, jsonb), public.lokal_ki_svar(text, text[]) from public;
grant execute on function public.lokal_ki_lever(text, jsonb), public.lokal_ki_svar(text, text[]) to anon;
revoke all on public.lokal_ki_levernokkel from anon, authenticated; revoke all on public.lokal_ki_forslag from anon;
