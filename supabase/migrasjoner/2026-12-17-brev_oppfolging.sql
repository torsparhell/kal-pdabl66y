-- «Påminn meg hvis ingen svarer» lagret på serveren, så Mac og iPhone viser det samme og Claude kan sette dem (Tor 17.12.2026)
create table if not exists public.brev_oppfolging (
  id uuid primary key,
  message_id text not null,
  konto uuid not null,
  emne text not null default '',
  til text not null default '',
  til_adresse text not null default '',
  sendt timestamptz not null default now(),
  frist timestamptz not null,
  ferdig timestamptz,
  endret timestamptz not null default now()
);
alter table public.brev_oppfolging enable row level security;
drop policy if exists owner_all on public.brev_oppfolging;
create policy owner_all on public.brev_oppfolging for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.brev_oppfolging_liste(p_token text)
returns table(id uuid, message_id text, konto uuid, emne text, til text, til_adresse text, sendt timestamptz, frist timestamptz)
language plpgsql security definer set search_path to '' as $$
begin
  perform public._brev_sjekk_token(p_token);
  return query select o.id, o.message_id, o.konto, o.emne, o.til, o.til_adresse, o.sendt, o.frist
    from public.brev_oppfolging o where o.ferdig is null order by o.frist;
end; $$;

create or replace function public.brev_oppfolging_lagre(p_token text, p_id uuid, p_message_id text, p_konto uuid,
  p_emne text, p_til text, p_til_adresse text, p_sendt timestamptz, p_frist timestamptz)
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform public._brev_sjekk_token(p_token);
  insert into public.brev_oppfolging (id, message_id, konto, emne, til, til_adresse, sendt, frist)
  values (p_id, p_message_id, p_konto, coalesce(p_emne, ''), coalesce(p_til, ''), coalesce(p_til_adresse, ''), p_sendt, p_frist)
  on conflict (id) do update set frist = excluded.frist, ferdig = null, endret = now();
end; $$;

create or replace function public.brev_oppfolging_ferdig(p_token text, p_id uuid)
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform public._brev_sjekk_token(p_token);
  update public.brev_oppfolging set ferdig = now(), endret = now() where id = p_id and ferdig is null;
end; $$;
