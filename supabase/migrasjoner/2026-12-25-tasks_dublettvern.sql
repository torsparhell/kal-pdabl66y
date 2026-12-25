-- Vern mot at to opprydninger stryker hver sin «dublett» (Tor 25.12.2026: fontene-vannbyttet forsvant).
-- 20.12 ble Tody-oppgaven strøket som dublett av fontvann, 22.12 fontvann som dublett av Tody-oppgaven.
create or replace function public.tasks_dublettvern()
 returns trigger language plpgsql security definer set search_path to 'public'
as $function$
declare
  claims jsonb := nullif(current_setting('request.jwt.claims', true), '')::jsonb;
  tvilling text;
begin
  -- Claude og faste kjøringer (ingen innlogging). Tor i appene stoppes aldri.
  if claims is null and coalesce(new.dropped, false) and not coalesce(old.dropped, false) then
    if exists (select 1 from paaminnelse_kobling k where k.id = new.id) then
      raise exception 'Kan ikke stryke %: den er koblet til en påminnelse Tor selv har valgt. Stryk dubletten i stedet. Har Tor bedt om å fjerne akkurat denne, slett raden i paaminnelse_kobling først.', new.id;
    end if;
    if new.stryk_grunn ~* '^(dobbelt|dublett)' then
      tvilling := substring(new.stryk_grunn from '«(.*)»');
      if tvilling is not null
         and exists (select 1 from tasks where t = tvilling and id <> new.id)
         and not exists (select 1 from tasks where t = tvilling and id <> new.id and not coalesce(dropped, false)) then
        raise exception 'Kan ikke stryke % som dublett: «%» er også strøket, så ingen ville stått igjen.', new.id, tvilling;
      end if;
    end if;
  end if;
  -- Tody-skriptet skal ikke hente tilbake en oppgave som er strøket som dublett
  if claims->>'role' = 'anon' and coalesce(old.dropped, false) and not coalesce(new.dropped, false)
     and old.stryk_grunn ~* '^(dobbelt|dublett)' then
    new.dropped := true;
    new.dropped_at := old.dropped_at;
  end if;
  return new;
end $function$;

revoke all on function public.tasks_dublettvern() from public, anon, authenticated;
drop trigger if exists tasks_aa_dublettvern on public.tasks;
create trigger tasks_aa_dublettvern before update of dropped on public.tasks
  for each row execute function public.tasks_dublettvern();
