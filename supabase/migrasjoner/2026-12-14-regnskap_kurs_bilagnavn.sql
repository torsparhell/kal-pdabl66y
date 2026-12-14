-- Regnskap: regnskap_kurs() gir også filnavnet på første bilag ('bilagnavn'), så rader og kjøpssiden kan vise stedet
-- for kontantkjøp («2026-10-15 Tuk Tuk Thai Thaitec 3627 kr.jpg» → «Tuk Tuk Thai»). Tor 14.12.2026, siste skisse.
-- Bekreftelse per kurskostnad: se regnskap-ios/supabase/sql/kurs_bekreft.sql (regnskap_kurs_kjop_bekreftet).
CREATE OR REPLACE FUNCTION public.regnskap_kurs()
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
declare v jsonb;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  select jsonb_build_object(
    'kostnader', coalesce((select jsonb_agg(jsonb_build_object(
        'handel', k.purchase_id, 'dato', k.dato, 'leverandor', k.leverandor,
        'tekst', l->>'description', 'konto', l->>'account',
        'belop', (coalesce((l->>'netPrice')::numeric,0) + coalesce((l->>'vat')::numeric,0)) / 100,
        'uten_bilag', jsonb_array_length(coalesce(k.data->'purchaseAttachments','[]'::jsonb)) = 0,
        'bilagnavn', k.data->'purchaseAttachments'->0->>'filename',
        'betalt', k.data->'payments'->0->>'date', 'forfall', k.forfall,
        'gjelder_fra', g.fra, 'gjelder_til', g.til, 'gjelder_kilde', case when g.fra is not null then g.kilde end) order by k.dato)
      from fiken.kjop k cross join lateral jsonb_array_elements(k.data->'lines') l
      left join public.regnskap_kurs_gjelder g on g.purchase_id = k.purchase_id
      where k.dato > current_date - 550
        and (l->>'account' = '6864' or (l->>'account' like '68%' and l->>'description' ilike '%kurs%'))), '[]'),
    'epost', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'dato', e.dato, 'fra', e.fra_navn, 'emne', e.emne,
        'tekst', left(e.tekst, 1500)) order by e.dato desc)
      from innsamling.epost e
      where e.konto = 'kasserer' || chr(64) || 'oslo.lokmann.no' and e.dato > now() - interval '550 days'
        and (e.emne ilike '%kurs%' or ((e.fra_navn ilike '%odin%' or e.fra_navn ilike '%grenne%' or e.fra_navn ilike '%studieutvalg%')
             and e.tekst ilike '%kurs%'))), '[]'),
    'oslo', coalesce((select jsonb_agg(jsonb_build_object('handel', o.handel, 'tekst', o.tekst, 'belop', o.belop))
      from public.regnskap_kurs_oslo o), '[]')
  ) into v;
  return v;
end $function$;
