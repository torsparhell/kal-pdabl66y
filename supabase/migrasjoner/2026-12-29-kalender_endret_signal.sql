-- Hjemme skal vise en endring i kalenderen med en gang (Tor 29.12.2026: «live-live med push»).
-- Almanakk, Brev og Claude fører hver endring i kalender_logg. Da skrives én liten rad, som veggene alt hører på i sanntid.
-- Bare et tidspunkt: aldri noe om hva som er endret. Feiler signalet, skal loggen likevel føres.
create or replace function public.kalender_endret_signal() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  begin
    insert into public.hjem_innstillinger as h (id, data, updated_at)
    values ('hjem.prove.rn.kalender.endret', jsonb_build_object('v', floor(extract(epoch from clock_timestamp()) * 1000)), clock_timestamp())
    on conflict (id) do update set data = excluded.data, updated_at = excluded.updated_at;
  exception when others then
    raise warning 'kalender_endret_signal: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.kalender_endret_signal() from public, anon, authenticated;
drop trigger if exists kalender_logg_signal on public.kalender_logg;
create trigger kalender_logg_signal after insert on public.kalender_logg for each statement execute function public.kalender_endret_signal();
