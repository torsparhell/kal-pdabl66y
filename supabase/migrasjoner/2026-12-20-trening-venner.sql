-- Løft iOS (designgjennomgangen 20.12.2026): venneliste der du godtar og fjerner venner.
-- En venneforespørsel er en rad i trening_deling med status 'forespurt' som den som VIL SE (ser) skriver.
-- Den gir ingen tilgang (delt_les krever 'godtatt'); bare den som deler (deler) kan godta den.
alter table public.trening_deling drop constraint if exists trening_deling_status_check;
alter table public.trening_deling add constraint trening_deling_status_check check (status in ('godtatt', 'stoppet', 'forespurt'));
drop policy if exists deling_be_om on public.trening_deling;
create policy deling_be_om on public.trening_deling for insert with check (ser = auth.uid() and status = 'forespurt');
drop policy if exists deling_forlat on public.trening_deling;
create policy deling_forlat on public.trening_deling for delete using (ser = auth.uid());

-- Visningsnavn i vennelista (bare navnet, ingen andre data).
create table if not exists public.trening_navn (
  id uuid primary key default auth.uid(),
  navn text not null,
  oppdatert timestamptz not null default now()
);
alter table public.trening_navn enable row level security;
drop policy if exists navn_les on public.trening_navn;
drop policy if exists navn_skriv on public.trening_navn;
create policy navn_les on public.trening_navn for select using (
  id = auth.uid() or exists (select 1 from public.trening_deling d
    where (d.deler = auth.uid() and d.ser = trening_navn.id) or (d.ser = auth.uid() and d.deler = trening_navn.id)));
create policy navn_skriv on public.trening_navn for all using (id = auth.uid()) with check (id = auth.uid());
grant select, insert, update, delete on public.trening_navn to authenticated;
