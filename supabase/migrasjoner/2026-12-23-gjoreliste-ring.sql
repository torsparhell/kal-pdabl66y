-- «Ring meg» (Tor 23.12.2026): oppgaver iPhonen ringer om når Tor drar hjemmefra.
-- Hjemmets posisjon ligger i config «gjoreliste_hjem» og føres aldri i repoet (offentlig).
alter table public.tasks add column if not exists ring boolean;

-- Slår på ringing for huskebeskjeder som kommer i en melding. Bare når ingen har valgt før (ring er null).
create or replace function public.gjoreliste_ring_forslag() returns trigger
language plpgsql set search_path to 'public', 'pg_temp' as $$
declare tekst text := lower(coalesce(new.t,'') || ' ' || coalesce(new.w,'') || ' ' || coalesce(new.src::text,''));
begin
  if new.ring is null and (
       (lower(coalesce(new.src::text,'')) ~ '(melding|messenger|sms|signal|imessage)'
        and (tekst ~ '\mhusk' or (tekst ~ 'elisabeth' and tekst ~ '(skoop|søppel|ta med)')))
       or lower(coalesce(new.t,'')) ~ '(hent.*pakk|pakk.*(hent|kommet)|post i butikk)')
  then new.ring := true; end if;
  return new;
end $$;
drop trigger if exists tasks_ring_forslag on public.tasks;
create trigger tasks_ring_forslag before insert on public.tasks
  for each row execute function public.gjoreliste_ring_forslag();
revoke all on function public.gjoreliste_ring_forslag() from public, anon, authenticated;
-- Butikkene Handle ringer ved, ligger i config «handle_butikker» (JSON: navn og søk), ikke i repoet.
