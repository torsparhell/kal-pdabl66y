-- Nøklene mellom venner-start og databasen til vennene (Fable 23.12.2026). Kjørt 23.12.2026. Hver nøkkel er laget i sin egen Vault og er aldri flyttet:
-- den andre siden har bare SHA-256. Motstykket: venner/supabase/migrasjoner/2026-12-23-18-dorer-med-nokkel.sql i venneapper.
do $$ begin if not exists (select 1 from vault.secrets where name = 'venneapper_status') then perform vault.create_secret(encode(extensions.gen_random_bytes(32), 'hex'), 'venneapper_status', 'Nøkkelen Edge-funksjonen venner-start viser databasen venneapper (for_tor). Der ligger bare SHA-256 av den, i oppsett.'); end if; end $$;
create or replace function public.venner_status_nokkel() returns text language sql stable security definer set search_path to '' as $f$ select decrypted_secret from vault.decrypted_secrets where name = 'venneapper_status' $f$;
revoke all on function public.venner_status_nokkel() from public, anon, authenticated; grant execute on function public.venner_status_nokkel() to service_role;
create table if not exists public.venner_start_sum(en boolean primary key default true check (en), sum text not null); -- SHA-256 av nøkkelen databasen til vennene viser
alter table public.venner_start_sum enable row level security; revoke all on public.venner_start_sum from anon, authenticated;
create or replace function public.venner_start_ok(p_nokkel text) returns boolean language sql stable security definer set search_path to '' as $f$ select coalesce((select s.sum = encode(sha256(convert_to(p_nokkel, 'UTF8')), 'hex') from public.venner_start_sum s), false) $f$;
revoke all on function public.venner_start_ok(text) from public, anon, authenticated; grant execute on function public.venner_start_ok(text) to service_role;
