-- Jobbene på MacBooken kjører koden til vennene og spør selv om den er ledig, med en billett (venner-start/plasser.ts). Her telles svarene:
-- høyst tolv per kjøring, så ingen kan følge med på når Tor er i møte. Ryddes av seg selv.
create table if not exists public.venner_billett (run bigint primary key, brukt integer not null default 0, forst timestamptz not null default now());
alter table public.venner_billett enable row level security; revoke all on public.venner_billett from public, anon, authenticated;
create or replace function public.venner_billett_bruk(p_run bigint) returns boolean language plpgsql security definer set search_path to '' as $f$
declare n integer;
begin
  delete from public.venner_billett where forst < now() - interval '2 days';
  insert into public.venner_billett(run, brukt) values (p_run, 1) on conflict (run) do update set brukt = public.venner_billett.brukt + 1 returning brukt into n;
  return n <= 12;
end $f$;
revoke all on function public.venner_billett_bruk(bigint) from public, anon, authenticated; grant execute on function public.venner_billett_bruk(bigint) to service_role;
