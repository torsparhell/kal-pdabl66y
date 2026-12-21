-- Gjøreliste 21.12.2026: utkast knyttet til oppgaven (vises i høyre rute) og Claudes forslag til «Ikke nå».
alter table public.brev_claude_utkast add column if not exists task_id text;
create index if not exists brev_claude_utkast_task_id on public.brev_claude_utkast (task_id);
-- {"tekst": "Etter FU-møtet", "til": "2027-01-08"} – skrives av gjennomgangen, vises øverst i «Ikke nå»-menyen
alter table public.tasks add column if not exists ikke_naa_forslag jsonb;
