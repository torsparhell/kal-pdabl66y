-- «Ring meg» (Tor 23.12.2026): kort navn til anropsskjermen, laget av Haiku i gjoreliste-push.
alter table public.tasks add column if not exists ringtittel text;

create or replace function public.gjoreliste_ringtittel_bestill() returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.ring is true and (tg_op = 'INSERT' or new.t is distinct from old.t
      or (old.ring is distinct from true and new.ringtittel is null)) then
    begin
      perform backup.nettkall_send('gjoreliste-push', '', jsonb_build_object('ringtittel', new.id), 30000);
    exception when others then
      raise warning 'ringtittel: %', sqlerrm;  -- oppgaven lagres uansett
    end;
  end if;
  return new;
end $$;
drop trigger if exists tasks_ringtittel on public.tasks;
create trigger tasks_ringtittel after insert or update of t, ring on public.tasks
  for each row execute function public.gjoreliste_ringtittel_bestill();
revoke all on function public.gjoreliste_ringtittel_bestill() from public, anon, authenticated;
