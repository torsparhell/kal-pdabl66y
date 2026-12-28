-- 28.12.2026: veggskjermen får beskjed når klokka trykkes, i stedet for å spørre hvert 3. sekund hele døgnet.
-- Angre: alter publication supabase_realtime drop table public.hjem_vegg_opplas;
alter publication supabase_realtime add table public.hjem_vegg_opplas;
