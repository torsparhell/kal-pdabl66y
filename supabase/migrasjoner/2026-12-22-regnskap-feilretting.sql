-- Feilrettinger etter gjennomgangen natt til 22.12.2026 (feiljakt 2026-12-22-fe-regnskap-01, -07, -08, -10, -14).
-- Funksjonstekstene står også i regnskap-ios/supabase/sql/ (koble.sql, data.sql, ki_sjekk.sql) – de er fasit.
-- Gamle tekster: backup.config_arkiv, id «fn-<navn>-2026-12-22».
--
-- 01: samme fil (sha256) som e-postvedlegg og i Fiken sto dobbelt i Innboks med «Til Fiken» på e-postraden.
--     regnskap_data skjuler nå e-postkopien mens tvillingen ligger i Fiken, og regnskap_tvilling_folg merker den
--     «alt ført» når tvillingen er ført (kjørt av regnskap_koble og av Edge-funksjonen regnskap ved føring).
--     Ny cron innboks-skann-kjop: fingeravtrykk av vedlegg på kjøp (bare nedlasting og hashing, ingen KI) – før ble
--     modusen aldri kjørt av seg selv, så «fila ligger på et kjøp» traff bare for 11 av 27 kjøp siste 30 dager.
-- 07: cron innboks-skann-time starter også for bilag der lesingen feilet (nytt forsøk hver time i tre døgn).
-- 08: regnskap_ki_status teller ikke e-postvedlegg innboks-skann aldri leser (over 4,5 MB eller uten fil) som «leser».
-- 10: det som står på ventelista for grundig KI-sjekk regnes som nytt i regnskap_ki_sjekk_start og er med i grunnlaget.
-- 14: regnskap_nye_bilag_sjekk merker bare at koblingen trengs.

CREATE OR REPLACE FUNCTION public.regnskap_tvilling_folg()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
-- Samme fil (sha256) som e-postvedlegg og i Fiken (feiljakt 2026-12-22-fe-regnskap-01). Mens tvillingen ligger ubrukt i
-- Fiken-innboksen, skjuler regnskap_data e-postvedlegget (regnskap_epost_dublett). Når tvillingen er ført, merkes
-- e-postvedlegget «alt ført» her, så det ikke kommer tilbake i Innboks med «Til Fiken» og kan føres en gang til.
-- To kilder: fila ligger på et kjøp i Fiken (fiken.kjop_vedlegg_hash), eller innboksbilaget ble ført eller festet fra
-- appen (regnskap_festet: document_id → kjop:N eller bilag:N; Edge-funksjonen regnskap skriver den før innboksraden fjernes).
-- Fører ingenting i Fiken – setter bare merket appen leser.
declare n int;
begin
  if auth.uid() is not null and not is_owner() then raise exception 'Ikke tilgang'; end if;
  insert into regnskap_vedlegg_vurdering (vedlegg_id, hjemme, grunn, vurdert_at, vurdert_av, fort_postering, fort_grunn)
  select distinct on (v.id) v.id, true, 'Samme fil som et bilag som alt er ført', v.laget, 'dublett', x.fort_id, x.grunn
    from innsamling.vedlegg v
    join innsamling.epost p on p.id = v.epost_id and p.konto like 'kasserer' || chr(64) || '%'
    join lateral (
      select h.purchase_id fort_id, 'Samme fil ligger på kjøpet i Fiken' grunn, 1 rang
        from fiken.kjop_vedlegg_hash h where h.sha256 = v.sha256 and h.purchase_id is not null
      union all
      select substring(f.mal from '\d+$')::bigint, 'Samme fil ble ført fra Fiken-innboksen', 2
        from regnskap_festet f join fiken.innboks_skann s on s.document_id = f.document_id
       where s.sha256 = v.sha256 and f.mal ~ '^(kjop|bilag):\d+$'
    ) x on true
   where v.sha256 is not null and length(v.sha256) = 64
     and not exists (select 1 from regnskap_vedlegg_vurdering g
                      where g.vedlegg_id = v.id and (not g.hjemme or g.fort_postering is not null))
   order by v.id, x.rang, x.fort_id desc
  on conflict (vedlegg_id) do update set fort_postering = excluded.fort_postering, fort_grunn = excluded.fort_grunn
   where regnskap_vedlegg_vurdering.hjemme and regnskap_vedlegg_vurdering.fort_postering is null;
  get diagnostics n = row_count;
  return n;
end $function$;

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

CREATE OR REPLACE FUNCTION public.regnskap_koble()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
declare n int;
begin
  if auth.uid() is not null and not is_owner() then raise exception 'Ikke tilgang'; end if;
  delete from regnskap_kobling where true;

  insert into regnskap_kobling (kilde, kilde_id, mal, mal_id, belop, dato, tekst, grunn, ekstra)
  select kilde, kilde_id, mal, mal_id, belop, dato, tekst, grunn, ekstra from regnskap_koble_beregn(false);
  get diagnostics n = row_count;

  -- KI-sjekkens treff (regnskap_kobling_claude) går foran reglenes for samme bilag (Claude 10.12.2026).
  -- Peker treffet på en banklinje som er ført siden, vises føringen i stedet (12.12.2026).
  delete from regnskap_kobling k using regnskap_kobling_claude c where c.kilde = k.kilde and c.kilde_id = k.kilde_id;
  insert into regnskap_kobling (kilde, kilde_id, mal, mal_id, belop, dato, tekst, grunn)
  select c.kilde, c.kilde_id,
         case when s.fort_id is null then c.mal when kj.purchase_id is not null then 'kjop' else 'postering' end,
         case when s.fort_id is null then c.mal_id else coalesce(kj.purchase_id, s.fort_id) end,
         c.belop, c.dato, c.tekst,
         c.grunn || case when s.fort_id is not null then ' – banklinja er ført siden' else '' end
    from regnskap_kobling_claude c
    left join regnskap_banklinjer_status s on c.mal = 'banklinje' and s.linje_id = c.mal_id and s.fort_id is not null
    left join fiken.posteringer po on po.journal_entry_id = s.fort_id
    left join fiken.kjop kj on kj.data->>'transactionId' = po.data->>'transactionId'
   where not exists (select 1 from regnskap_kobling_avvist a where a.kilde = c.kilde and a.kilde_id = c.kilde_id
                      and a.mal_id in (c.mal_id, coalesce(kj.purchase_id, s.fort_id)));

  -- Fikens egen kobling (Claude 17.12.2026): har Fiken selv festet et innboksdokument til en uført banklinje
  -- (data.innboksDel.dokument.id, «Før med bilag»), skal bilaget vises på linja selv om reglene ikke fant det
  -- (f.eks. et bilde som ikke er lest ennå). Bare når verken linja eller dokumentet er koblet fra før.
  insert into regnskap_kobling (kilde, kilde_id, mal, mal_id, belop, dato, tekst, grunn)
  select distinct on ((b.data#>>'{innboksDel,dokument,id}')::bigint)
         'innboks', (b.data#>>'{innboksDel,dokument,id}')::bigint, 'banklinje', b.linje_id, abs(b.belop), b.dato, b.tekst,
         'Fiken har selv koblet bilaget til banklinja ' || to_char(b.dato, 'FMDD.FMMM')
    from regnskap_banklinjer b
    join fiken.innboks i on i.document_id = (b.data#>>'{innboksDel,dokument,id}')::bigint and i.borte_siden is null
   where b.data#>>'{innboksDel,dokument,id}' is not null
     and coalesce(b.behandlet, false) = false and coalesce(b.ignorert, false) = false
     and not exists (select 1 from regnskap_kobling k where k.mal = 'banklinje' and k.mal_id = b.linje_id)
     and not exists (select 1 from regnskap_kobling k where k.kilde = 'innboks' and k.kilde_id = i.document_id)
     and not exists (select 1 from regnskap_kobling_avvist a where a.kilde = 'innboks' and a.kilde_id = i.document_id and a.mal_id = b.linje_id)
   order by (b.data#>>'{innboksDel,dokument,id}')::bigint, b.dato;

  -- Det appen leser andre steder: «fest på kjøpet» i innboksen og «alt ført» på e-postvedlegg
  insert into regnskap_innboks_forklaring (document_id, fest_kjop_id, auto, laget)
  select kilde_id, mal_id, grunn, now() from regnskap_kobling where kilde = 'innboks' and mal = 'kjop'
  on conflict (document_id) do update set fest_kjop_id = excluded.fest_kjop_id, auto = excluded.auto
   where regnskap_innboks_forklaring.fest_kjop_id is null and regnskap_innboks_forklaring.fest_bilag_id is null;
  insert into regnskap_innboks_forklaring (document_id, fest_bilag_id, fest_bilag, auto, laget)
  select kilde_id, mal_id, jsonb_build_object('dato', dato, 'tekst', tekst, 'belop', belop), grunn, now()
    from regnskap_kobling where kilde = 'innboks' and mal = 'postering'
  on conflict (document_id) do update set fest_bilag_id = excluded.fest_bilag_id, fest_bilag = excluded.fest_bilag, auto = excluded.auto
   where regnskap_innboks_forklaring.fest_kjop_id is null and regnskap_innboks_forklaring.fest_bilag_id is null;
  update regnskap_vedlegg_vurdering g set fort_postering = k.mal_id, fort_grunn = k.grunn
    from regnskap_kobling k where k.kilde = 'epost' and k.mal in ('kjop','postering') and g.vedlegg_id = k.kilde_id
     and g.fort_postering is distinct from k.mal_id;
  -- Samme fil i e-post og i Fiken (feiljakt 2026-12-22-fe-regnskap-01): e-postvedlegget følger tvillingen som er ført
  perform regnskap_tvilling_folg();
  -- Kvitteringer uten betaling fra foreningens kontoer (Tor 12.12.2026)
  perform regnskap_uten_betaling_merk();
  return n;
end $function$;

CREATE OR REPLACE FUNCTION public.regnskap_ki_status()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with k as (select max(coalesce(ferdig, startet)) t from regnskap_ki_kjoring where feil is null and ferdig is not null),
       b as (select ferdig t, oppsummering from regnskap_ki_sjekk_kjoring where ferdig is not null order by ferdig desc limit 1),
       d as (select ferdig t, oppsummering, detaljer from regnskap_ki_sjekk_kjoring where ferdig is not null and noe_nytt order by ferdig desc limit 1),
       v as (select * from regnskap_grundig_venter())
  select jsonb_build_object(
    'sist', extract(epoch from greatest((select t from k), (select t from b)))::bigint,
    'billig', extract(epoch from (select t from b))::bigint,
    'dyr', extract(epoch from (select t from d))::bigint,
    'oppsummering', (select oppsummering from b),
    'dyr_oppsummering', (select oppsummering from d),
    'jobber', exists(select 1 from regnskap_ki_kjoring where ferdig is null and startet > now() - interval '5 minutes')
              or exists(select 1 from regnskap_ki_sjekk_kjoring where ferdig is null and startet > now() - interval '30 minutes'),
    'feil', (select feil from regnskap_ki_kjoring where ferdig is not null order by id desc limit 1),
    'live_sist', extract(epoch from (select max(ferdig) from regnskap_live_ko))::bigint,
    'live_venter', (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)),
    'grundig_sist', extract(epoch from (select t from d))::bigint,
    'grundig_oppsummering', (select oppsummering from d),
    'grundig_detaljer', coalesce((select detaljer from d), '[]'::jsonb),
    'grundig_jobber', regnskap_grundig_kjorer(),
    'grundig_auto', extract(epoch from (select min(ferdig) + interval '30 minutes' from v))::bigint,
    'venter', coalesce((select jsonb_agg(jsonb_build_object('navn', navn, 'hvorfor', hvorfor)) from v), '[]'::jsonb),
    'leser', (select count(*) from fiken.innboks i where i.borte_siden is null and i.ubrukt
                and not exists (select 1 from fiken.innboks_skann s where s.document_id = i.document_id))
           + (select count(*) from innsamling.vedlegg x join regnskap_vedlegg_vurdering r on r.vedlegg_id = x.id and r.hjemme
               where x.mime ~* 'pdf|image' and x.ki_lest is null
                 and coalesce(x.storrelse, 0) <= 4500000 and x.sti is not null
                 and length(regexp_replace(coalesce(x.tekst, ''), '<!--.*?-->', '', 'g')) < 40)
           + (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)))
  where public.is_owner();
$function$;

CREATE OR REPLACE FUNCTION public.regnskap_ki_sjekk_start(p_kilde text DEFAULT 'planlagt'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
declare
  siste timestamptz;
  siste_kjop bigint;
  n_innboks int; n_epost int; n_bank int; n_kjop int; n_venter int;
  maks bigint;
  ny_id bigint;
  alt jsonb;
begin
  select coalesce(max(startet), now() - interval '4 days') into siste from regnskap_ki_sjekk_kjoring where ferdig is not null;
  select max(maks_kjop) into siste_kjop from regnskap_ki_sjekk_kjoring;
  select max(purchase_id) into maks from fiken.kjop;

  select count(*) into n_innboks from fiken.innboks_ubrukt where forst_sett > siste;
  select count(*) into n_epost from innsamling.vedlegg v
    join regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
    where greatest(v.laget, r.vurdert_at) > siste;
  select count(*) into n_bank from jsonb_array_elements(regnskap_ki_konto_grunnlag()->'linjer') l
    where not exists (select 1 from regnskap_ki_konto k where k.linje_id = (l->>'id')::bigint)
      and not exists (select 1 from regnskap_ki_sett s where s.linje_id = l->>'id');
  select count(*) into n_kjop from fiken.kjop where siste_kjop is not null and purchase_id > siste_kjop;

  -- Det live lot stå (ventelista Tor ser i appen) er også «nytt»: ellers skrev en kjøring «Ingenting nytt», og lista ble
  -- tømt uten at noe var sjekket (feiljakt 2026-12-22-fe-regnskap-10).
  select count(*) into n_venter from regnskap_grundig_venter();

  alt := jsonb_build_object('siden', siste, 'innboks', n_innboks, 'epost', n_epost,
                            'banklinjer', n_bank, 'kjop', n_kjop, 'kjop_over', siste_kjop, 'venter', n_venter);

  if n_innboks + n_epost + n_bank + n_kjop + n_venter = 0 then
    insert into regnskap_ki_sjekk_kjoring (kilde, ferdig, noe_nytt, nytt, oppsummering, maks_kjop)
      values (p_kilde, now(), false, alt, 'Ingenting nytt', maks);
    return alt || jsonb_build_object('nytt', false);
  end if;

  insert into regnskap_ki_sjekk_kjoring (kilde, noe_nytt, nytt, maks_kjop)
    values (p_kilde, true, alt, maks) returning id into ny_id;
  return alt || jsonb_build_object('nytt', true, 'kjoring_id', ny_id);
end $function$;

CREATE OR REPLACE FUNCTION public.regnskap_ki_sjekk_grunnlag(p_siden timestamp with time zone, p_kjop_over bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
-- Bare det nye og uløste, kort, i ÉN spørring, så KI-sjekken slipper å lete seg fram med mange oppslag
-- (Tor 18.12.2026: kvotebruken). Banklinjer er «nye» når KI-kontoforslaget ikke har sett dem.
-- Det som står på ventelista for grundig KI-sjekk (regnskap_grundig_venter) er med uansett alder (feiljakt 2026-12-22-fe-regnskap-10).
with gv as materialized (select kilde, kilde_id from public.regnskap_grundig_venter())
select jsonb_build_object(
  'innboks', coalesce((select jsonb_agg(jsonb_build_object(
      'id', u.document_id, 'navn', coalesce(n.navn, u.navn), 'navn_fra', n.kilde, 'opprettet', u.opprettet::date,
      'belop', f.belop, 'les', left(coalesce(s.ai, f.tlf_tekst, s.tekst, ''), 400)) order by u.forst_sett)
    from fiken.innboks_ubrukt u
    left join public.regnskap_vedlegg_navn n on n.nokkel = 'innboks:' || u.document_id
    left join public.regnskap_innboks_forklaring f on f.document_id = u.document_id
    left join fiken.innboks_skann s on s.document_id = u.document_id
   where (u.forst_sett > p_siden or exists (select 1 from gv where gv.kilde = 'innboks' and gv.kilde_id = u.document_id::text)) and f.fest_kjop_id is null and f.fest_bilag_id is null
     and not exists (select 1 from public.regnskap_kobling k where k.kilde = 'innboks' and k.kilde_id::text = u.document_id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.kilde = 'innboks' and k.kilde_id::text = u.document_id::text)), '[]'),
  'epost', coalesce((select jsonb_agg(jsonb_build_object('id', v.id, 'fil', v.filnavn, 'les', left(coalesce(v.tekst, ''), 400)))
    from innsamling.vedlegg v join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id and r.hjemme
   where (greatest(v.laget, r.vurdert_at) > p_siden or exists (select 1 from gv where gv.kilde = 'epost' and gv.kilde_id = v.id::text)) and r.fort_postering is null and not public.regnskap_epost_dublett(v.id::text)
     and not exists (select 1 from public.regnskap_kobling k where k.kilde in ('epost','gmail') and k.kilde_id::text = v.id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.kilde in ('epost','gmail') and k.kilde_id::text = v.id::text)), '[]'),
  'banklinjer', coalesce((select jsonb_agg(jsonb_build_object('id', b.linje_id, 'konto', b.konto, 'dato', b.dato, 'belop', b.belop,
      'tekst', left(concat_ws(' · ', b.tittel, b.mottaker, b.tekst), 160)) order by b.dato)
    from public.regnskap_banklinjer b
    left join public.regnskap_banklinjer_status st on st.linje_id = b.linje_id
   where not coalesce(b.ignorert, false) and st.fort_id is null
     and not exists (select 1 from public.regnskap_ki_konto kk where kk.linje_id = b.linje_id)
     and not exists (select 1 from public.regnskap_kobling k where k.mal = 'banklinje' and k.mal_id::text = b.linje_id::text)
     and not exists (select 1 from public.regnskap_kobling_claude k where k.mal = 'banklinje' and k.mal_id::text = b.linje_id::text)), '[]'),
  'kurskjop', coalesce((select jsonb_agg(jsonb_build_object('id', k.purchase_id, 'dato', k.dato, 'belop', k.belop,
      'tekst', (select string_agg(l->>'description', ' | ') from jsonb_array_elements(k.data->'lines') l),
      'fil', k.data->'purchaseAttachments'->0->>'filename', 'gjelder', g.kilde, 'kurs_ref', g.kurs_ref,
      'tor_bekreftet', (select jsonb_agg(jsonb_build_object('kurs', b.kurs_tittel, 'kategori', b.kategori)) from public.regnskap_kurs_kjop_bekreftet b where b.kjop_id = k.purchase_id)))
    from fiken.kjop k left join public.regnskap_kurs_gjelder g on g.purchase_id = k.purchase_id
   where p_kjop_over is not null and k.purchase_id > p_kjop_over and g.fra is null
     and exists (select 1 from jsonb_array_elements(k.data->'lines') l where l->>'account' = '6864')), '[]'),
  'nye_koblinger', coalesce((select jsonb_agg(jsonb_build_object('kilde', k.kilde, 'kilde_id', k.kilde_id, 'mal', k.mal,
      'mal_id', k.mal_id, 'belop', k.belop, 'grunn', left(coalesce(k.grunn, ''), 120)))
    from public.regnskap_kobling k where k.laget > p_siden), '[]')
)
where public.is_owner() or auth.uid() is null
$function$;

CREATE OR REPLACE FUNCTION public.regnskap_nye_bilag_sjekk()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
-- Etter «Nytt bilag» i appen. Koblingen kjøres IKKE inne i appens kall (8 s grense; den tok over 8 s i 5 av 189 kjøringer,
-- og da ble også innbokshentingen rullet tilbake) – den bare merkes, og cron regnskap-koble kjører den innen ett minutt
-- (samme løsning som 13.12.2026 for regnskap_bilag_finn). Feiljakt 2026-12-22-fe-regnskap-14.
begin
  if not is_owner() then raise exception 'Ikke tilgang'; end if;
  perform fiken.hent_innboks();
  perform regnskap_koble_merk();
  return jsonb_build_object('koblet', null, 'ki', 'startet');
end $function$;

revoke all on function public.regnskap_tvilling_folg() from public, anon, authenticated;
grant execute on function public.regnskap_tvilling_folg() to kjoring;

select cron.unschedule('innboks-skann-time');
select cron.schedule('innboks-skann-time', '*/2 * * * *', $c$select net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/innboks-skann', body := '{"modus":"innboks","maks":15}'::jsonb, headers := jsonb_build_object('content-type','application/json','x-nokkel',(select decrypted_secret from vault.decrypted_secrets where name='innboks_rydd')), timeout_milliseconds := 150000) where exists (select 1 from fiken.innboks i left join fiken.innboks_skann s on s.document_id = i.document_id where i.borte_siden is null and (s.document_id is null or (s.feil is not null and s.feil <> 'for stor for AI' and coalesce(s.sist_forsokt, s.skannet) <= now() - interval '1 hour' and s.skannet >= now() - interval '3 days')))$c$);

select cron.schedule('innboks-skann-kjop', '4-59/10 * * * *', $c$select net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/innboks-skann', body := '{"modus":"kjop","maks":15}'::jsonb, headers := jsonb_build_object('content-type','application/json','x-nokkel',(select decrypted_secret from vault.decrypted_secrets where name='innboks_rydd')), timeout_milliseconds := 150000) where exists (select 1 from fiken.kjop k, jsonb_array_elements(coalesce(k.data->'purchaseAttachments', '[]'::jsonb)) a where k.dato >= '2025-12-01' and not exists (select 1 from fiken.kjop_vedlegg_hash h where h.uuid = a->>'uuid'))$c$);
