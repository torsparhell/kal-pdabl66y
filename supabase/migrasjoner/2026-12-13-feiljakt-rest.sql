-- Feiljakt-rest 13.12.2026 (chat): funnene som sto som «sett» etter feiljakten.
-- referat_sessions.lagret_at (mote-opptak-sent / -opptak-updated)
alter table public.referat_sessions add column if not exists lagret_at timestamptz not null default now();
create or replace function public.referat_sessions_lagret() returns trigger language plpgsql as $$
begin new.lagret_at := now(); return new; end $$;
drop trigger if exists referat_sessions_lagret on public.referat_sessions;
create trigger referat_sessions_lagret before insert or update on public.referat_sessions
  for each row execute function public.referat_sessions_lagret();
create index if not exists referat_sessions_lagret_at on public.referat_sessions (lagret_at);
-- brev_videresendt: enhet + sendt (brev-videresend-tapt)
alter table public.brev_videresendt add column if not exists enhet text, add column if not exists sendt boolean not null default true;
-- regnskap_ki_sett (regnskap-ki-aldri-ny), se regnskap-ios/supabase/sql/ki_sjekk.sql
-- regnskap_sendt_rydd + cron regnskap-sendt-rydd (regnskap-sender-skjult), se regnskap-ios/supabase/sql/sendt_rydd.sql
