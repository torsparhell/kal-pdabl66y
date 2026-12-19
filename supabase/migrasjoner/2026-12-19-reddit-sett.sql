-- Registeret over Reddit-innlegg Tor har sett (Tors verktøy, Reddit-modulen). Flyttet fra nettleserens IndexedDB
-- til Supabase 19.12.2026 (Tor: «har du ikke tilgang på databasen?»), så Claude kan sjekke det og alle Chrome-kontoene deler det.
-- Bare Edge-funksjonen reddit-sett skriver og leser (service-nøkkel + Tors private nøkkel). RLS med owner_all som de andre.
create table if not exists public.reddit_sett (
  id text primary key,                 -- t3_xxxxx
  url text,                            -- normalisert lenke (imgur.com/abc.jpg, youtu.be/xyz), null for tekst/galleri
  hi bigint, lo bigint,                -- fingeravtrykk (dHash, 2 × 32 bit) av miniatyren; null = uten
  tittel text, sub text,
  grunn text not null default 'sett',  -- sett | duplikat
  duplikat_av text,                    -- id-en det lignet på (bare for duplikat)
  tid timestamptz not null default now()
);
create index if not exists reddit_sett_tid on public.reddit_sett (tid);
alter table public.reddit_sett enable row level security;
drop policy if exists owner_all on public.reddit_sett;
create policy owner_all on public.reddit_sett for all using (is_owner()) with check (is_owner());

-- Nøkkelen: bare SHA-256 av Tors private nøkkel lagres her (selve nøkkelen ligger i utviklerkopien på PC-en,
-- reddit-nokkel.txt, eller limes inn i innstillingene). Edge-funksjonen sammenligner hashen.
create table if not exists public.reddit_nokkel (sha256 text primary key, laget timestamptz not null default now());
alter table public.reddit_nokkel enable row level security;
drop policy if exists owner_all on public.reddit_nokkel;
create policy owner_all on public.reddit_nokkel for all using (is_owner()) with check (is_owner());
