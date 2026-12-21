-- Regnskap: regnskap_data() – alt appen leser i ett kall (Fiken-kopiene, innboksen, e-postvedleggene).
-- Lagt i repoet 22.12.2026 (feiljakt 2026-12-22-fe-regnskap-06 og -01); før fantes den bare i databasen.
-- Teksten er databasens (pg_get_functiondef). Endrer du den der, før den nye teksten inn her i samme commit.

CREATE OR REPLACE FUNCTION public.regnskap_data()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v jsonb;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  select jsonb_build_object(
    'hentet', (select max(ferdig) from fiken.runde where status = 'ok'),
    'bank', coalesce((select jsonb_agg(jsonb_build_object('navn', navn, 'kontokode', kontokode, 'kontonr', kontonr,
              'avstemt_saldo', avstemt_saldo, 'avstemt_dato', avstemt_dato) order by kontokode)
              from fiken.bankkontoer where not coalesce(inaktiv,false)), '[]'),
    'a_betale', coalesce((select jsonb_agg(to_jsonb(a) || jsonb_build_object(
        'linjer', (select jsonb_agg(jsonb_build_object('tekst', l->>'description', 'konto', l->>'account',
                    'belop', (coalesce((l->>'netPrice')::numeric,0) + coalesce((l->>'vat')::numeric,0)) / 100))
                   from jsonb_array_elements(k.data->'lines') l),
        'kid', k.data->>'kid', 'type', k.data->>'kind',
        'bilag', (select jsonb_agg(jsonb_build_object('navn', att->>'filename',
                    'sti', '/filer/' || (att->>'uuid') || '/' || (att->>'filename')))
                   from jsonb_array_elements(coalesce(k.data->'purchaseAttachments', '[]')) att))
        order by a.forfall nulls last)
      from fiken.a_betale a left join fiken.kjop k on k.purchase_id = a.purchase_id), '[]'),
    'laering', fiken.laering_json(),
    'utestaende', fiken.utestaende_json(),
    'innboks', coalesce((select jsonb_agg(jsonb_build_object('document_id', document_id, 'navn', coalesce((select vn.navn from public.regnskap_vedlegg_navn vn where vn.nokkel = 'innboks:' || innboks_ubrukt.document_id), navn), 'beskrivelse', beskrivelse,
              'filnavn', filnavn, 'opprettet', opprettet,
              'forklaring', coalesce((select f.tekst from public.regnskap_innboks_forklaring f where f.document_id = innboks_ubrukt.document_id),
                case when fiken.er_svarstoy(innboks_ubrukt.filnavn, innboks_ubrukt.opprettet)
                     then 'Ditt eget svar uten vedlegg, med Fiken på kopi. Ser ikke ut som et bilag. Sveip til venstre for å slette det fra Fiken.' end),
              'svarstoy', fiken.er_svarstoy(innboks_ubrukt.filnavn, innboks_ubrukt.opprettet),
              'belop', (select f.belop from public.regnskap_innboks_forklaring f where f.document_id = innboks_ubrukt.document_id),
              'kilde_info', public.regnskap_innboks_kilde_json(innboks_ubrukt.document_id),
              'uten_betaling', (select jsonb_build_object('belop', u.belop, 'dato', u.dato, 'person', u.person, 'kontakt_id', u.kontakt_id, 'grunn', u.grunn, 'type', u.type) from public.regnskap_uten_betaling u where u.kilde = 'innboks' and u.kilde_id = innboks_ubrukt.document_id),
              'bank_linje', (select k.mal_id from public.regnskap_kobling k where k.kilde = 'innboks' and k.kilde_id = innboks_ubrukt.document_id and k.mal = 'banklinje'),
              'fest_kjop', coalesce((select jsonb_build_object('id', k.purchase_id, 'dato', k.dato, 'leverandor', k.leverandor, 'belop', k.belop,
                    'tekst', coalesce(nullif(k.beskrivelse,''), k.data->'lines'->0->>'description'))
                 from public.regnskap_innboks_forklaring f join fiken.kjop k on k.purchase_id = f.fest_kjop_id
                where f.document_id = innboks_ubrukt.document_id),
              (select jsonb_build_object('id', f.fest_bilag_id, 'bilag', true, 'dato', f.fest_bilag->>'dato',
                    'tekst', f.fest_bilag->>'tekst', 'belop', (f.fest_bilag->>'belop')::numeric)
                 from public.regnskap_innboks_forklaring f
                where f.document_id = innboks_ubrukt.document_id and f.fest_bilag_id is not null))) order by opprettet desc) from fiken.innboks_ubrukt), '[]'),
    'monstre', coalesce((select jsonb_agg(to_jsonb(m)) from fiken.monstre m), '[]'),
    'kontoer', coalesce((select jsonb_agg(jsonb_build_object('kode', kode, 'navn', navn) order by kode) from fiken.kontoer), '[]'),
    'kontakter', coalesce((select jsonb_agg(jsonb_build_object('id', contact_id, 'navn', navn, 'orgnr', orgnr, 'epost', epost,
              'kunde', kunde, 'leverandor', leverandor) order by navn) from fiken.kontakter where not inaktiv), '[]'),
    'salg', coalesce((select jsonb_agg(jsonb_build_object('id', invoice_id, 'nr', fakturanr, 'kunde', kunde, 'kunde_id', kunde_id,
              'kunde_epost', data->'customer'->>'email',
              'utstedt', utstedt, 'forfall', forfall, 'belop', belop, 'netto', netto, 'tekst', tekst, 'oppgjort', oppgjort,
              'deres_ref', nullif(data->>'yourReference',''), 'var_ref', nullif(data->>'ourReference',''),
              'ordre_ref', nullif(data->>'orderReference',''),
              'sendt_via', (select string_agg(distinct d->>'dispatchType', ', ') from jsonb_array_elements(coalesce(data->'dispatches','[]')) d),
              'linjer', coalesce((select jsonb_agg(jsonb_build_object('tekst', coalesce(nullif(l->>'description',''), l->>'productName'),
                    'antall', (l->>'quantity')::numeric, 'enhetspris', (l->>'unitPrice')::numeric/100,
                    'netto', (l->>'net')::numeric/100, 'mva', fiken.mva_fra_linje(l), 'konto', l->>'incomeAccount',
                    'produkt_id', (l->>'productId')::bigint)) from jsonb_array_elements(linjer) l), '[]'))
              order by utstedt desc, fakturanr desc) from fiken.salg), '[]'),
    'epost', coalesce((select jsonb_agg(e order by e->>'dato' desc) from (
              select jsonb_build_object('id', p.id, 'dato', p.dato, 'fra_navn', p.fra_navn, 'fra', p.fra, 'emne', p.emne,
                'utdrag', left(p.tekst, 400),
                'vedlegg', (select jsonb_agg(jsonb_build_object('id', v.id, 'filnavn', v.filnavn, 'mime', v.mime,
                    'storrelse', v.storrelse, 'tekst', left(v.tekst, 3000), 'grunn', (select g.grunn from public.regnskap_vedlegg_vurdering g where g.vedlegg_id = v.id),
                    'vurdert', exists (select 1 from public.regnskap_vedlegg_vurdering g where g.vedlegg_id = v.id),
                    'sendt', (select s.svar from public.regnskap_sendt s where s.vedlegg_id = v.id and s.svar <> 'sending uvisst')) order by v.id)
                  from innsamling.vedlegg v where v.epost_id = p.id and v.sti is not null and not public.regnskap_epost_dublett(v.id::text)
                    and not exists (select 1 from public.regnskap_vedlegg_vurdering g where g.vedlegg_id = v.id and (not g.hjemme or g.fort_postering is not null)))) e
                from innsamling.epost p
               where p.konto like 'kasserer' || chr(64) || '%' and p.rolle = 'innboks'
                 and p.dato > now() - interval '120 days' and p.vedlegg_antall > 0
                 and exists (select 1 from innsamling.vedlegg v where v.epost_id = p.id and v.sti is not null and not public.regnskap_epost_dublett(v.id::text)
                             and not exists (select 1 from public.regnskap_vedlegg_vurdering g where g.vedlegg_id = v.id and (not g.hjemme or g.fort_postering is not null))
                             and (v.mime like 'application/pdf%' or v.mime like 'image/%' or v.filnavn ~* '\.(pdf|xml|jpe?g|png)$'))) x), '[]')
  ) into v;
  return v;
end $function$;
revoke all on function public.regnskap_data() from public, anon;
grant execute on function public.regnskap_data() to authenticated, kjoring;
