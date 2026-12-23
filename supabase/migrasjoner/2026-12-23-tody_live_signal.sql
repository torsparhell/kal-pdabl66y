-- Tody live (Tor 23.12.2026): signal til Windows-PC-en når husarbeid krysses av, så Tody oppdateres med en gang.
create or replace function public.tody_live_signal() returns trigger language plpgsql security definer set search_path to '' as $f$
begin
  begin
    perform realtime.send('{}'::jsonb, 'gjort', 'tody-live', false);
  exception when others then null; -- signalet skal aldri stoppe et kryss
  end;
  return null;
end $f$;
revoke all on function public.tody_live_signal() from public, anon, authenticated;
drop trigger if exists tody_live_signal on public.tasks;
create trigger tody_live_signal after update of done, log on public.tasks
for each row when (new.id like 'tody-%' and (new.done is distinct from old.done or new.log is distinct from old.log))
execute function public.tody_live_signal();
