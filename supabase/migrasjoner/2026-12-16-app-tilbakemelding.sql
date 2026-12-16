-- «Claude»-knappen i appene (Tor 16.12.2026, Brev Windows først): feil, ønsker, design, integrasjoner og
-- synk som Tor melder med stemmen. Lagres bare – bygges samlet når Tor sier «bygg tilbakemeldingene» i en chat.
-- Skjermbildet ligger i Storage-bøtta tilbakemelding (bilde_sti).
create table if not exists public.app_tilbakemelding (
  id uuid primary key default gen_random_uuid(),
  opprettet timestamptz not null default now(),
  app text not null,
  plattform text not null,
  type text not null default 'ønske',          -- feil | ønske | design | integrasjon | felles | synk | annet
  tittel text not null,
  tekst text not null,                          -- Claudes ryddede beskrivelse
  tale text,                                    -- det Tor sa, ordrett slik NB-Whisper hørte det
  skjerm text,                                  -- vindu og visning da Tor trykket
  pek jsonb,                                    -- [{ord, x, y, element}] der musa var da Tor sa «her», «dette» …
  elementer text,                               -- knapper/felt under musa
  bilde_sti text,
  versjon text,
  status text not null default 'venter',        -- venter | bygget | droppet
  bygget_i text,
  owner uuid default auth.uid()
);
alter table public.app_tilbakemelding enable row level security;
drop policy if exists owner_all on public.app_tilbakemelding;
create policy owner_all on public.app_tilbakemelding for all using (public.is_owner()) with check (public.is_owner());
create index if not exists app_tilbakemelding_status on public.app_tilbakemelding (status, opprettet desc);

insert into storage.buckets (id, name, public) values ('tilbakemelding', 'tilbakemelding', false)
on conflict (id) do nothing;
