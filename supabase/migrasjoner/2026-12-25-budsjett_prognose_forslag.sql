-- Budsjett «Framover»: tomt beløp = «bruk appens forslag igjen fra denne måneden» (feiljakt 2026-12-25-kode-budsjett-videre-ikke-angre).
-- Et beløp Tor setter, gjelder alle månedene etter. Før kunne det bare tas bort i måneden det ble satt, og den vises ikke
-- lenger når den er passert.
alter table budsjett.prognose alter column belop drop not null;
comment on column budsjett.prognose.belop is 'Beløpet gjelder fra denne måneden til neste rad. Null = tilbake til forslaget fra denne måneden.';
