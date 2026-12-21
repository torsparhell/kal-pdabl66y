-- Feiljakt 2026-12-22-fe-budsjett-1: planlagte transaksjoner ble ført dobbelt på bankkontoer.
-- planlagt_id sier hvilken plan (budsjett.planlagte) raden kommer fra. En manuell rad med planlagt_id er en plassholder
-- som bankens egen rad tar over (Edge-funksjonen budsjett: kobleTilPlanlagt); en bankrad med planlagt_id har alt
-- dekket en plan og brukes ikke en gang til. Ingen fremmednøkkel: en engangsplan slettes når den er ført.
alter table budsjett.transaksjoner add column if not exists planlagt_id uuid;
create index if not exists transaksjoner_planlagt_idx on budsjett.transaksjoner (konto_id, belop) where planlagt_id is not null;
