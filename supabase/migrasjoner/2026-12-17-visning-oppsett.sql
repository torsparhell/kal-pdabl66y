-- Engangskode for installasjonen på Visning (visning/installer.ps1): gir nøklene til Brev-lytteren og Beeper-lytteren
-- én gang, innen 30 minutter. Koden lages av Claude i chatten: select innsamling.lag_engangskode();
create table if not exists innsamling.engangskode (kode text primary key, utloper timestamptz not null, brukt timestamptz);
alter table innsamling.engangskode enable row level security;

create or replace function innsamling.lag_engangskode() returns text
language plpgsql security definer set search_path to '' as $$
declare k text := upper(substr(encode(extensions.gen_random_bytes(6), 'hex'), 1, 10));
begin
  insert into innsamling.engangskode (kode, utloper) values (k, now() + interval '30 minutes');
  return k;
end $$;
revoke execute on function innsamling.lag_engangskode() from public, anon, authenticated;

create or replace function public.visning_oppsett(p_kode text) returns jsonb
language plpgsql security definer set search_path to 'public', 'vault' as $$
begin
  update innsamling.engangskode set brukt = now() where kode = upper(trim(p_kode)) and brukt is null and utloper > now();
  if not found then return '{}'::jsonb; end if;
  return jsonb_build_object(
    'brev_lytter', (select decrypted_secret from vault.decrypted_secrets where name = 'brev_lytter'),
    'beeper_lytter', (select decrypted_secret from vault.decrypted_secrets where name = 'beeper_lytter'));
end $$;
grant execute on function public.visning_oppsett(text) to anon, authenticated;
