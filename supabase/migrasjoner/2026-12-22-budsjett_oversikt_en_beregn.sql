-- Feiljakt 2026-12-22-yt-budsjett-4: budsjett.oversikt() kjørte beregn() to ganger per kall (direkte og inne i
-- klar_til_fordeling) og fylte to midlertidige tabeller. Nå: én beregn(), resultatet holdes i minnet (CTE), og
-- «Klar til fordeling» regnes med samme formel fra det samme resultatet. Tallene er uendret: hele svaret er
-- sammenlignet før og etter for 22 måneder (2025-06 til 2027-03) i en transaksjon som ble rullet tilbake –
-- 0 ulike, også som tekst. Målt: ca. 141 ms -> 53 ms per kall på varm tilkobling.
-- Den gamle teksten ligger i backup.config_arkiv («funksjon:budsjett.oversikt(date) før 2026-12-22-yt-budsjett-4»).
-- budsjett.klar_til_fordeling() står urørt (brukes andre steder).
create or replace function budsjett.oversikt(p_maned date)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'budsjett', 'public'
as $function$
declare v_m date := date_trunc('month', p_maned)::date; v jsonb;
begin
  -- beregn() kjøres ÉN gang per kall (før to: her og inne i klar_til_fordeling), og resultatet holdes i minnet
  -- i stedet for i to midlertidige tabeller (feiljakt 2026-12-22-yt-budsjett-4). «Klar til fordeling» regnes
  -- med samme formel som budsjett.klar_til_fordeling(), fra det samme resultatet.
  with ov as materialized (select * from budsjett.beregn(v_m)),
       sn as materialized (select * from budsjett.snitt12(v_m))
  select jsonb_build_object(
    'maned', v_m,
    'klar_til_fordeling', round(
        coalesce((select sum(p.belop) from budsjett.budsjettposteringer p join budsjett.kategorier k on k.id = p.kategori_id
                  where k.spesial = 'inntekt' and not p.intern_overforing and p.maned <= v_m), 0)
      - coalesce((select sum(f.belop) from budsjett.fordeling f), 0)
      - coalesce((select sum(b.kontant_over) from ov b where b.maned < v_m), 0), 2),
    'inntekt_maned', coalesce((select sum(p.belop) from budsjett.budsjettposteringer p join budsjett.kategorier k on k.id = p.kategori_id
                     where k.spesial = 'inntekt' and p.maned = v_m and not p.intern_overforing), 0),
    'ukategorisert', (select count(*) from budsjett.transaksjoner t join budsjett.kontoer k on k.id = t.konto_id
                      where k.pa_budsjett and not k.lukket and t.kategori_id is null and t.overforing_konto_id is null and t.kilde <> 'startsaldo'
                      and not exists (select 1 from budsjett.transaksjon_deler d where d.transaksjon_id = t.id)),
    'ikke_godkjent', (select count(*) from budsjett.transaksjoner t join budsjett.kontoer k on k.id = t.konto_id where not t.godkjent and not k.lukket),
    'grupper', coalesce((
      select jsonb_agg(g order by g.sortering) from (
        select gr.id, gr.navn, gr.sortering,
          (select jsonb_agg(jsonb_build_object(
              'id', k.id, 'navn', k.navn, 'spesial', k.spesial, 'kort_konto_id', k.kort_konto_id,
              'fordelt', coalesce(b.fordelt, 0), 'aktivitet', coalesce(b.aktivitet, 0),
              'tilgjengelig', coalesce(b.tilgjengelig, 0),
              'kreditt_over', coalesce(b.kreditt_over, 0),
              'mal_type', k.mal_type, 'mal_belop', k.mal_belop, 'mal_dato', k.mal_dato,
              'mal_behov', budsjett.mal_behov(k.id, v_m, coalesce(b.fordelt, 0), coalesce(b.tilgjengelig, 0)),
              'snitt12', case when k.spesial is null then coalesce(s.snitt, 0) end,
              'notat', k.notat) order by k.sortering, k.navn)
           from budsjett.kategorier k left join ov b on b.kategori_id = k.id and b.maned = v_m
             left join sn s on s.kategori_id = k.id
           where k.gruppe_id = gr.id and not k.skjult and k.spesial is distinct from 'inntekt') as kategorier
        from budsjett.kategorigrupper gr where not gr.skjult) g), '[]'::jsonb),
    'kontoer', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', k.id, 'navn', k.navn, 'type', k.type, 'pa_budsjett', k.pa_budsjett, 'bank', k.bank,
        'saldo', coalesce((select sum(t.belop) from budsjett.transaksjoner t where t.konto_id = k.id), 0),
        'saldo_bank', k.saldo_bank, 'saldo_tid', k.saldo_tid, 'koblet', k.eb_konto_uid is not null or k.manuell,
        'kobling_gyldig_til', (select bk.gyldig_til from budsjett.bankkoblinger bk where bk.id = k.kobling_id))
        order by k.pa_budsjett desc, k.sortering, k.navn)
      from budsjett.kontoer k where not k.lukket), '[]'::jsonb)
  ) into v;
  return v;
end $function$;
