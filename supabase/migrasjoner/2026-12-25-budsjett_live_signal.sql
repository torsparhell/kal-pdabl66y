-- Budsjett: «noe er endret» skyves til appen (Supabase Realtime), så den slipper å spørre serveren hvert 4. sekund
-- (feiljakt 2026-12-25-kode-budsjett-stempel-kvote: 900 kall i timen, taket er 500 000 i måneden for alle appene).
-- Meldingen er tom og privat: bare eieren får høre på emnet «budsjett». Selve dataene hentes som før gjennom Edge-funksjonen.
create or replace function budsjett.live_signal() returns trigger
language plpgsql security definer set search_path to '' as $f$
begin
  if exists (select 1 from rader) then
    begin
      perform realtime.send('{}'::jsonb, 'endret', 'budsjett', true);
    exception when others then null; -- signalet skal aldri stoppe en lagring
    end;
  end if;
  return null;
end $f$;
revoke all on function budsjett.live_signal() from public;

drop trigger if exists live_signal_ny on budsjett.transaksjoner;
drop trigger if exists live_signal_endret on budsjett.transaksjoner;
drop trigger if exists live_signal_slettet on budsjett.transaksjoner;
create trigger live_signal_ny after insert on budsjett.transaksjoner
  referencing new table as rader for each statement execute function budsjett.live_signal();
create trigger live_signal_endret after update on budsjett.transaksjoner
  referencing new table as rader for each statement execute function budsjett.live_signal();
create trigger live_signal_slettet after delete on budsjett.transaksjoner
  referencing old table as rader for each statement execute function budsjett.live_signal();

drop policy if exists budsjett_live on realtime.messages;
create policy budsjett_live on realtime.messages for select to authenticated
  using (extension = 'broadcast' and (select realtime.topic()) = 'budsjett' and (select public.is_owner()));
