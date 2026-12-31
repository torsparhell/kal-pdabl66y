-- Nyttårslista: oppgaver lagt til fra Hjem lages også i Tody (kjørt i basen 31.12.2026). Midlertidig.
create sequence if not exists public.hjem_nyttaar_rekke start 100;
grant usage on sequence public.hjem_nyttaar_rekke to authenticated;
alter table public.hjem_nyttaar alter column rekke set default nextval('public.hjem_nyttaar_rekke');
alter table public.hjem_nyttaar add column if not exists til_tody boolean not null default false, add column if not exists tody_ny_frist text;
create or replace function public.hjem_nyttaar_ny() returns trigger language plpgsql security definer set search_path to '' as $$
begin
  perform realtime.send('{}'::jsonb, 'gjort', 'tody-live', false);
  return null;
exception when others then return null;
end $$;
revoke all on function public.hjem_nyttaar_ny() from public, anon, authenticated;
create trigger hjem_nyttaar_ny after insert on public.hjem_nyttaar for each row when (new.til_tody) execute function public.hjem_nyttaar_ny();
create or replace function public.tody_nye_vil(p_token text) returns jsonb language plpgsql security definer set search_path to '' as $$
begin
  perform public._tody_sjekk_token(p_token);
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'tekst', tekst) order by rekke) from public.hjem_nyttaar where til_tody and not done), '[]'::jsonb);
end $$;
create or replace function public.tody_nye_lagt(p_token text, p_id uuid, p_navn text, p_frist text default null) returns void language plpgsql security definer set search_path to '' as $$
begin
  perform public._tody_sjekk_token(p_token);
  update public.hjem_nyttaar set til_tody = false, tody_navn = p_navn, tody_ny_frist = p_frist where id = p_id;
end $$;
revoke all on function public.tody_nye_lagt(text, uuid, text, text) from public;
grant execute on function public.tody_nye_vil(text), public.tody_nye_lagt(text, uuid, text, text) to anon;
-- i tillegg: tody_nye_lagre regner ikke den fristen en ny oppgave får ved oppretting som et kryss
-- (betingelsen «v is distinct from r.tody_ny_frist»), og raden hjem.tillatt fikk siden «nyttaar»
-- under sider, fjernet av cron-jobben «nyttaar-side-bort» kl. 16 31.12.
