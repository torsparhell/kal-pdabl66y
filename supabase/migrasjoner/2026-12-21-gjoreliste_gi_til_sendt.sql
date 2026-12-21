-- «Gi til» i Gjøreliste (Tor 21.12.2026): appen gjør oppgaven om til «Send utkastet til X: …» og bestiller et
-- e-postutkast (tasks.hjelp med gi_til, samme kø som «Lag utkastet»). Når den sendte e-posten dukker opp i
-- innsamlingen (rolle = sendt) med samme emne som utkastet, krysses oppgaven av og saken legges under Venter
-- (waiting: hvem = personen, hva = den opprinnelige tittelen, purres om tre dager).
create or replace function public.gjoreliste_gi_til_sendt() returns trigger
language plpgsql security definer set search_path = public, innsamling as $$
declare r record;
begin
  if coalesce(new.rolle, '') <> 'sendt' or coalesce(new.emne, '') = '' then return new; end if;
  for r in
    select t.id, t.hjelp from public.tasks t join innsamling.live_hjelp h on h.task_id = t.id
    where not coalesce(t.done, false) and not coalesce(t.dropped, false)
      and t.hjelp->>'gi_til' is not null
      and coalesce(h.resultat->>'emne', '') <> ''
      and lower(trim(regexp_replace(h.resultat->>'emne', '^\s*((sv|re|vs|fw|fwd)\s*:\s*)+', '', 'i')))
        = lower(trim(regexp_replace(new.emne, '^\s*((sv|re|vs|fw|fwd)\s*:\s*)+', '', 'i')))
  loop
    update public.tasks set done = true, done_at = now(), gjort_av = 'sendt',
      note = left(concat_ws(' – ', note, 'krysset av: e-posten til ' || (r.hjelp->>'gi_til') || ' er sendt'), 500)
      where id = r.id;
    insert into public.waiting (id, who, what, purr)
      values ('gi-' || r.id, r.hjelp->>'gi_til', coalesce(r.hjelp->>'opprinnelig', ''), current_date + 3)
      on conflict (id) do nothing;
  end loop;
  return new;
exception when others then
  return new; -- avkryssingen skal aldri stoppe innsamlingen av e-post
end $$;

revoke execute on function public.gjoreliste_gi_til_sendt() from public, anon, authenticated;

drop trigger if exists gjoreliste_gi_til_sendt on innsamling.epost;
create trigger gjoreliste_gi_til_sendt after insert on innsamling.epost
  for each row execute function public.gjoreliste_gi_til_sendt();
