-- Claude-steget i kreditt-jobbene med Bash flyttet til egen maskin uten SUPABASE_ACCESS_TOKEN (25.12.2026).
-- Edge-funksjonen planlagt-dor henter tilstanden og proxy-nøkkelen og tar imot resultatet.
alter table public.kreditt_kjoring add column if not exists tilstand jsonb;
alter table public.kreditt_kjoring add column if not exists resultat jsonb;

create or replace function public.claude_proxy_nokkel() returns text
language sql stable security definer set search_path = public, vault, pg_temp as
$$ select decrypted_secret from vault.decrypted_secrets where name = 'claude_proxy_nokkel' $$;
revoke all on function public.claude_proxy_nokkel() from public, anon, authenticated;
grant execute on function public.claude_proxy_nokkel() to service_role;
