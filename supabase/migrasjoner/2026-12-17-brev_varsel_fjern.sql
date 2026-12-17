-- Varsler fjernes på iPhone når e-posten arkiveres/leses på Mac (Tor 17.12.2026).
-- Appen legger inn e-post-ID-ene; brev-push (hvert minutt) sender et stille push til enhetene, som fjerner varslene.
create table if not exists public.brev_varsel_fjern (
  id bigserial primary key,
  ider text[] not null,
  tid timestamptz not null default now()
);
alter table public.brev_varsel_fjern enable row level security;
drop policy if exists owner_all on public.brev_varsel_fjern;
create policy owner_all on public.brev_varsel_fjern for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.brev_varsel_fjern(p_token text, p_ider text[])
returns void language plpgsql security definer set search_path to '' as $$
begin
  perform public._brev_sjekk_token(p_token);
  if coalesce(array_length(p_ider, 1), 0) = 0 then return; end if;
  insert into public.brev_varsel_fjern (ider) values (p_ider[1:200]);
  -- Ber en pågående push-kjøring ta én runde til, så det går fort
  update public.brev_push_laas set igjen = true where id = 1 and til > now();
end; $$;

create or replace function public.brev_varsel_fjern_hent(p_nokkel text)
returns text[] language plpgsql security definer set search_path to 'public', 'vault' as $$
declare ut text[];
begin
  if p_nokkel is null or p_nokkel <> (select decrypted_secret from vault.decrypted_secrets where name = 'brev_push_cron') then
    raise exception 'feil nøkkel';
  end if;
  with slettet as (delete from public.brev_varsel_fjern returning ider, tid)
  select array_agg(distinct i) into ut from slettet, unnest(ider) i where tid > now() - interval '1 day';
  return coalesce(ut, '{}');
end; $$;
