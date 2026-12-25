-- Budsjett: «Til gjennomgang» teller hver transaksjon én gang (feiljakt 2026-12-25-kode-budsjett-innboks-teller-dobbelt), og en
-- oppdelt transaksjon der en del mangler kategori, teller som «trenger kategori» (2026-12-25-kode-budsjett-del-uten-kategori).
-- Bare disse to stedene i budsjett.oversikt() endres; resten av funksjonen er som før. Rettighetene beholdes.
-- Samme regel for «trenger kategori» står i budsjett-ios/supabase/index.ts («transaksjoner») og Transaksjon.trengerKategori i appen.
do $mig$
declare
  f text := pg_get_functiondef('budsjett.oversikt(date)'::regprocedure);
  uten_gammel text := $$and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id)),
    'ikke_godkjent'$$;
  uten text := $$t.kategori_id is null and t.overforing_konto_id is null and t.kilde <> 'startsaldo'
                      and (not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id)
                        or exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id and d.kategori_id is null and abs(d.belop) > 0.004))$$;
  ikke_godkjent text := $$not t.godkjent
                      and not (t.belop > 0 and t.overforing_par_id is not null and exists (
                        select 1 from budsjett.transaksjoner m join budsjett.kontoer mk on mk.id = m.konto_id
                         where m.id = t.overforing_par_id and not m.godkjent and not mk.lukket))$$;
begin
  if position('til_gjennomgang' in f) > 0 then return; end if;
  if position(uten_gammel in f) = 0 then raise exception 'budsjett.oversikt ser annerledes ut enn ventet'; end if;
  f := replace(f, uten_gammel, $$and (not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id)
                        or exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id and d.kategori_id is null and abs(d.belop) > 0.004))),
    'til_gjennomgang', (select count(*) from budsjett.transaksjoner t join budsjett.kontoer k on k.id = t.konto_id where not k.lukket
                      and (($$ || ikke_godkjent || $$)
                        or (k.pa_budsjett and $$ || uten || $$))),
    'ikke_godkjent'$$);
  execute f;
end $mig$;
