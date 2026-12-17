-- Gjøreliste: hvorfor en oppgave er lagt bort (Tor 17.12.2026).
-- Kjøringene skjuler oppgaver som ikke kan gjøres ennå og skriver en kort grunn her,
-- som vises i «Lagt bort» (f.eks. «Bursdagen er 16.1.»).
-- Grunnen tømmes av seg selv når snooze endres uten at grunnen endres samtidig
-- («Ikke nå», «Hent tilbake», ny dato), så den aldri blir stående feil.
alter table public.tasks add column if not exists snooze_grunn text;

create or replace function public.tasks_snooze_grunn_tom()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.snooze is distinct from old.snooze
     and new.snooze_grunn is not distinct from old.snooze_grunn then
    new.snooze_grunn := null;
  end if;
  return new;
end $$;

drop trigger if exists tasks_snooze_grunn_tom on public.tasks;
create trigger tasks_snooze_grunn_tom before update on public.tasks
  for each row execute function public.tasks_snooze_grunn_tom();
