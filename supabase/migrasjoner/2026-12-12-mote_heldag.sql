-- Møter: eget felt for heldagsmøter (feiljakt 2026-12-07-gj-b29-10, Tor 12.12.2026).
-- Før ble møter uten klokkeslett lagret kl. 12:00, og appene skjulte klokkeslettet for ALLE møter kl. 12.
-- Nå: heldag = true → appene viser bare organet. heldag = false → «organ · kl. HH:MM», også kl. 12.
alter table public.mote_moter add column if not exists heldag boolean not null default false;

-- Eksisterende møter kl. 12:00 Oslo-tid uten sluttid har ingen tegn på klokkeslett (dato fra protokoll/e-post):
-- de blir heldag, så de ser ut som før. Møter kl. 12:00 med sluttid (fra kalenderinvitasjon eller program) har et
-- ekte klokkeslett og får vist «kl. 12:00».
update public.mote_moter set heldag = true
where start is not null and slutt is null
  and extract(hour from start at time zone 'Europe/Oslo') = 12
  and extract(minute from start at time zone 'Europe/Oslo') = 0;
