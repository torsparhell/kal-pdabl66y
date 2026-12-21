-- Brev: Haiku avgjør om en e-post skal til Fiken (Tor 21.12.2026). Kjørt i databasen 21.12.2026.
-- Edge-funksjonen supabase/functions/brev-fiken-sjekk bruker tabellen, instruksen og vedleggsteksten under.

create table if not exists public.brev_fiken_vurdering (
  nokkel text primary key,          -- Message-ID (ellers Brevs egen id)
  til_fiken boolean not null,
  type text,
  sikker boolean,
  hytte text,                       -- lillebu | granholtet | null
  videre_til_hytte boolean,
  grunn text,
  modell text,
  laget timestamptz not null default now()
);
alter table public.brev_fiken_vurdering enable row level security;
drop policy if exists owner_all on public.brev_fiken_vurdering;
create policy owner_all on public.brev_fiken_vurdering for all using (is_owner()) with check (is_owner());

-- Instruksen ligger i config «brev-fiken-instruks» (ikke i koden – offentlig repo). Testet 21.12.2026: 34 av 34
-- ekte e-poster riktig med Haiku 5.5 (Sonnet var ikke bedre). Testoppsettet ligger i skjemaet fikentest.

insert into public.ki_grense (funksjon, maks_time, maks_dogn, notat) values ('brev-fiken-sjekk', 60, 300,
  'Brev: Haiku avgjør om en e-post skal til Fiken (Tor 21.12.2026)') on conflict (funksjon) do nothing;

-- Vedleggsteksten innsamleren alt har lest, slått opp på Message-ID
create or replace function public.brev_fiken_vedleggstekst(p_message_id text) returns text language sql stable security definer set search_path = public, innsamling as $$
  select string_agg('--- ' || v.filnavn || ' ---' || chr(10) || coalesce(left(v.tekst, 6000), '(ingen lesbar tekst)'), chr(10))
  from innsamling.vedlegg v
  where v.epost_id = (select e.id from innsamling.epost e
                      where e.message_id in (p_message_id, trim(both '<>' from p_message_id), '<' || trim(both '<>' from p_message_id) || '>')
                      order by e.hentet_at desc limit 1)
$$;
revoke all on function public.brev_fiken_vedleggstekst(text) from public, anon, authenticated;
