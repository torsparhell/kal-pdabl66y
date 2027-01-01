-- Varsler fra Lokal KI til iPhone og Mac (Tor 1.1.2027). Bare push-adresser og hvilke hendelsestyper hver enhet vil ha.
create table if not exists public.lokalki_push_enheter (
  token text primary key check (token ~ '^[0-9a-f]{32,200}$'),
  plattform text not null check (plattform in ('iphone','mac')),
  typer text[] not null default '{}',
  ink_typer text[] not null default '{}',
  oppdatert timestamptz not null default now()
);
alter table public.lokalki_push_enheter enable row level security;
create policy owner_all on public.lokalki_push_enheter for all to authenticated using (public.is_owner()) with check (public.is_owner());

create or replace function public.lokalki_push_enhet(p_token text, p_plattform text, p_typer text[], p_ink_typer text[]) returns void
language plpgsql security definer set search_path to '' as $$
begin
  if not public.is_owner() then raise exception 'ikke tilgang' using errcode = '42501'; end if;
  insert into public.lokalki_push_enheter (token, plattform, typer, ink_typer) values (p_token, p_plattform, coalesce(p_typer,'{}'), coalesce(p_ink_typer,'{}'))
  on conflict (token) do update set plattform = excluded.plattform, typer = excluded.typer, ink_typer = excluded.ink_typer, oppdatert = now();
end $$;

-- PC-en (samme nøkkel som for instruksene) via Edge-funksjonen lokalki-push
create or replace function public.lokalki_push_mottakere(p_nokkel text, p_type text, p_ink boolean, p_enhet text default null) returns setof text
language plpgsql security definer set search_path to '' as $$
begin
  if p_nokkel is null or not exists (select 1 from public.lokal_ki_tilgang where id = 1 and nokkel_sha = encode(sha256(convert_to(p_nokkel,'UTF8')),'hex')) then
    raise exception 'ikke tilgang' using errcode = '28000';
  end if;
  return query select e.token from public.lokalki_push_enheter e
    where p_type = any (case when p_ink then e.ink_typer else e.typer end) and (p_enhet is null or e.token = p_enhet);
end $$;

create or replace function public.lokalki_push_fjern(p_nokkel text, p_token text) returns void
language plpgsql security definer set search_path to '' as $$
begin
  if p_nokkel is null or not exists (select 1 from public.lokal_ki_tilgang where id = 1 and nokkel_sha = encode(sha256(convert_to(p_nokkel,'UTF8')),'hex')) then
    raise exception 'ikke tilgang' using errcode = '28000';
  end if;
  delete from public.lokalki_push_enheter where token = p_token;
end $$;

revoke all on function public.lokalki_push_enhet(text,text,text[],text[]) from public, anon;
grant execute on function public.lokalki_push_enhet(text,text,text[],text[]) to authenticated;
revoke all on function public.lokalki_push_mottakere(text,text,boolean,text) from public, anon, authenticated;
revoke all on function public.lokalki_push_fjern(text,text) from public, anon, authenticated;
grant execute on function public.lokalki_push_mottakere(text,text,boolean,text) to service_role;
grant execute on function public.lokalki_push_fjern(text,text) to service_role;
