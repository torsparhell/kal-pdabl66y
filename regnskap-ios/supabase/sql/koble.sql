-- Regnskap: ÉN serverjobb og ÉN resultattabell for «hvilket bilag hører til hvilken betaling» (12.12.2026).
--
-- regnskap_koble()  (cron :33 og :48, når telefonen sender lest tekst, og når banklinjene lagres)
--   → regnskap_kobling: bilag (kilde innboks / epost / gmail) → banklinje som ikke er ført, eller kjøp/postering som alt er ført.
-- Alt appen viser av koblinger leses herfra. Regnereglene står i regnskap_koble_beregn(), som ikke skriver noe –
-- den kan kjøres når som helst for å se hva reglene ville gitt:  select * from regnskap_koble_beregn();
--
-- Før fantes fem mekanismer som ikke delte svar (regnskap_koble, regnskap_bilag_finn → regnskap_bilag_forslag,
-- regnskap_innboks_auto_fest, regnskap_epost_fort og KlareBilag på telefonen). De fire første er slått sammen her.
--
-- Tre hjelpetabeller som regnskap_koble() tar hensyn til (endres ikke av jobben):
--   regnskap_kobling_claude  – koblinger KI-sjekken fant; går foran reglenes for samme bilag
--   regnskap_kobling_avvist  – feil koblinger; foreslås aldri igjen
--   regnskap_bilag_avvist    – «Ikke dette bilaget» fra appen (e-postforslag per banklinje)

alter table public.regnskap_kobling add column if not exists ekstra jsonb;
comment on column public.regnskap_kobling.ekstra is 'Bare kilde gmail: indekser, filnavn, fra, fra_navn, emne, epost_dato, navn_treff (det appen viser i e-postforslaget).';
create index if not exists posteringer_tx on fiken.posteringer ((data->>'transactionId'));
create index if not exists kjop_tx on fiken.kjop ((data->>'transactionId'));

-- ───────────────────────── 1. Datoen i et bilag ─────────────────────────
create or replace function public.regnskap_dato_i(p text, p_ref date)
 returns date
 language plpgsql
 immutable
 set search_path to ''
as $function$
declare m text[]; y int; d date; q text;
begin
  m := regexp_match(coalesce(p,''), '\((\d{1,2})\.(\d{1,2})(?:\.(\d{2,4}))?\)');
  if m is not null then
    y := coalesce(nullif(m[3],'')::int, extract(year from p_ref)::int);
    if y < 100 then y := y + 2000; end if;
    begin d := make_date(y, m[2]::int, m[1]::int); exception when others then d := null; end;
    if d is not null and m[3] is null and d > p_ref + 30 then d := (d - interval '1 year')::date; end if;
    if d is not null then return d; end if;
  end if;
  -- Sluttdatoen i en periode («22.10.2026 - 21.11.2026») og datoen et internt bilag ble satt sammen, er ikke bilagsdatoen
  q := regexp_replace(coalesce(p,''), '(\d)\s*[-–]\s*\d{1,2}\.\d{1,2}\.(\d{4}|\d{2})(?!\d)', '\1', 'g');
  q := regexp_replace(q, '(satt sammen|laget|opprettet|generert)[^\n]{0,40}?\d{1,2}\.\d{1,2}\.\d{2,4}', '\1', 'gi');
  -- Den datoen som står flest ganger; likt antall gir den siste (Claude 11.12.2026)
  select dd into d from (
    select make_date(case when x[3]::int < 100 then x[3]::int + 2000 else x[3]::int end, x[2]::int, x[1]::int) dd
      from (select array[a[1],a[2],a[3]] x from regexp_matches(q, '(?<!\d)(\d{1,2})\.(\d{1,2})\.(\d{2}|\d{4})(?!\d)', 'g') a
            union all select array[a[1],a[2],a[3]] from regexp_matches(q, '(?<![\d/])(\d{1,2})[/-](\d{1,2})[/-](\d{4})(?![\d/])', 'g') a
            union all select array[a[3],a[2],a[1]] from regexp_matches(q, '(?<!\d)(\d{4})-(\d{2})-(\d{2})(?!\d)', 'g') a) s
     where x[2]::int between 1 and 12 and x[1]::int between 1 and 31
       and (x[2]::int not in (4,6,9,11) or x[1]::int <= 30) and (x[2]::int <> 2 or x[1]::int <= 29)
  ) t where dd between p_ref - 400 and p_ref + 1
  group by dd order by count(*) desc, dd desc limit 1;
  if d is not null then return d; end if;
  -- Ingen dato skrevet med tall: da månedsnavn («7. oktober 2026», «31. okt. 2026», «October 07, 2026», «Aug 11, 2026»).
  -- E-posthoder i videresendte e-poster («Dato: tir. 12. mai 2026 kl. 10:50», «Date: 3 November 2025 at 10:06»,
  -- «Den 7. des. 2026 … skrev») har videresendingsdatoen, ikke bilagsdatoen, og tas ut først (11. og 12.12.2026).
  q := regexp_replace(q, '\m(Dato|Date|Sendt|Sent):[^\n]{0,12}?(\d{1,2}\.? ?[[:alpha:]]{3,9}\.?,? \d{4}|[[:alpha:]]{3,9}\.? \d{1,2},? \d{4})[^\n]{0,6}?(at |kl\.? ?)?\d{1,2}[:.]\d{2}', '', 'gi');
  q := regexp_replace(q, '\m(On|Den) [^\n]{0,60}?\d{4}[^\n]{0,40}?\m(wrote|skrev)\M', '', 'gi');
  select dd into d from (
    select make_date(x[3]::int, x[2]::int, x[1]::int) dd
      from (select array[a[1], ((strpos('janfebmaraprmaijunjulaugsepoktnovdes', replace(replace(replace(lower(left(a[2],3)),'may','mai'),'oct','okt'),'dec','des')) + 2) / 3)::text, a[3]] x
              from regexp_matches(q, '(?<!\d)(\d{1,2})\.? ?(januar|january|februar|february|mars|march|april|mai|may|juni|june|juli|july|august|september|oktober|october|november|desember|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|okt|oct|nov|des|dec)\.?,? (\d{4})(?!\d)', 'gi') a
            union all select array[a[2], ((strpos('janfebmaraprmaijunjulaugsepoktnovdes', replace(replace(replace(lower(left(a[1],3)),'may','mai'),'oct','okt'),'dec','des')) + 2) / 3)::text, a[3]]
              from regexp_matches(q, '\m(january|february|march|april|may|june|july|august|september|october|november|december|jan|feb|mar|apr|jun|jul|aug|sept|sep|oct|nov|dec)\.? (\d{1,2})(?:st|nd|rd|th)?,? (\d{4})(?!\d)', 'gi') a) s
     where x[2]::int between 1 and 12 and x[1]::int between 1 and 31
       and (x[2]::int not in (4,6,9,11) or x[1]::int <= 30) and (x[2]::int <> 2 or x[1]::int <= 29)
  ) t where dd between p_ref - 400 and p_ref + 1
  group by dd order by count(*) desc, dd desc limit 1;
  return d;
exception when others then return null;
end $function$;

-- ───────────────────────── 2. Navnetreff ─────────────────────────
create or replace function public.regnskap_navn_treff(p_linje text, p_bilag text)
 returns boolean
 language sql
 immutable
 set search_path to ''
as $function$
  -- Ord som står i alle kortlinjer (visa, vare, vipps, kurs …) eller i alle føringer (kontant, kvittering, bilag …)
  -- teller ikke som navnetreff (Claude 11.12.2026: tre aviser à 1 kr ble tvetydige; 12.12: også brukt på førte posteringer)
  select exists (select 1 from regexp_split_to_table(lower(coalesce(p_linje,'')), '[^a-zæøå]+') w
                  where length(w) >= 4 and w not in ('overføring','kreditering','kortholder','betaling','oslo','nettbank','varekjøp','limited','emea',
                                                      'visa','vare','vipps','kurs','varer','kort','norge','dublin',
                                                      'kontant','kjøp','salg','faktura','kvittering','kvitteringer','bilag','internt','vippsbilag','betalt',
                                                      'forening','foreningen','lokomotivpersonalets','lokomotivpersonalet','forbund')
                    and position(w in lower(coalesce(p_bilag,''))) > 0);
$function$;

-- ───────────────────────── 3. Banklinjer som alt er ført ─────────────────────────
-- regnskap_banklinjer er et øyeblikksbilde fra sist appen hentet Superføring. Føres en linje i Fiken etterpå,
-- står den fortsatt her som «ikke ført» til appen henter igjen (10. og 11.12.2026: tre kvitteringer ble sendt
-- til Fiken for linjer som alt var ført). fort_id = posteringen som har ført linja: samme bankkonto og beløp,
-- dato ±3 dager, og laget samme dag som eller etter at appen sist så linja. Er to linjer like, regnes bare så
-- mange som ført som det finnes posteringer. Kortkjøp i valuta: Fiken gir både valutabeløpet og kronebeløpet.
-- Appen lagret valutabeløpet til og med 1.38 (EUR 121,85) og kronebeløpet etterpå, så visningen tåler begge:
-- belop_valuta leses fra bankteksten, og belop_nok er det lagrede beløpet eller valutabeløpet ganger kursen.
create or replace view public.regnskap_banklinjer_status with (security_invoker = true) as
with l as (
  select b.*,
         case when b.tekst ~ '(EUR|USD|SEK|DKK|GBP|CHF) [0-9]' and b.tekst !~ 'Kurs: 1\.0000'
              then substring(b.tekst from '(EUR|USD|SEK|DKK|GBP|CHF) [0-9]') end valuta,
         case when b.tekst !~ 'Kurs: 1\.0000' then substring(b.tekst from 'Kurs: ([0-9]+\.[0-9]+)')::numeric end kurs,
         case when b.tekst !~ 'Kurs: 1\.0000'
              then replace(substring(b.tekst from '(?:EUR|USD|SEK|DKK|GBP|CHF) ([0-9]+[.,][0-9]{2})'), ',', '.')::numeric end vbelop
    from public.regnskap_banklinjer b
),
n as (
  select l.*, case when l.valuta is not null and l.kurs is not null and abs(abs(l.belop) - l.vbelop) < 0.005
                   then round(l.vbelop * l.kurs, 2) else abs(l.belop) end nok
    from l
),
t as (
  select l.linje_id,
         array(select p.journal_entry_id from fiken.posteringer p
                where p.bank_konto = l.konto and abs(p.dato - l.dato) <= 3
                  and (p.data->>'createdDate')::date >= l.sett::date
                  and (p.belop = l.belop
                       or (l.valuta is not null and sign(p.belop) = sign(l.belop)
                           and abs(abs(p.belop) - l.nok) <= l.nok * 0.03 + 1))
                order by abs(p.dato - l.dato), p.journal_entry_id) post
    from n l
),
r as (
  select l.*, t.post,
         (select count(*) from n x join t tx on tx.linje_id = x.linje_id
           where x.konto = l.konto and x.belop = l.belop and abs(x.dato - l.dato) <= 3
             and cardinality(tx.post) > 0 and (x.dato, x.linje_id) < (l.dato, l.linje_id))::int foran
    from n l join t using (linje_id)
)
select linje_id, konto, dato, belop, tittel, tekst, mottaker, ignorert, forslag, data, sett, behandlet, valuta, kurs,
       case when foran < cardinality(post) then post[foran + 1] end fort_id,
       case when valuta is not null then vbelop end belop_valuta, nok belop_nok
  from r;
comment on view public.regnskap_banklinjer_status is 'regnskap_banklinjer + fort_id (posteringen som alt har ført linja), valuta/kurs, belop_valuta og belop_nok (kroner, alltid positivt). Åpne linjer = ikke ignorert, ikke behandlet og fort_id is null.';

-- Beløpet Haiku leste i et bilag (JSON fra innboks-skann: {"type":…,"totalbelop":…}). Tor 21.12.2026: tall plukket fra
-- teksten («800 til 1000 kr pr person» i et møtereferat) ga feil kobling. Totalbeløp → bare det. Oppsummering/annet uten
-- totalbeløp → ingen beløp (kobles ikke på beløp). Ellers null → regnskap_belop_i som før.
create or replace function public.regnskap_ai_belop(p text) returns numeric[]
language plpgsql immutable set search_path to '' as $$
declare j jsonb; a int; b int;
begin
  if p is null then return null; end if;
  a := position('{' in p); b := length(p) - position('}' in reverse(p)) + 1;
  if a = 0 or b <= a then return null; end if;
  begin j := substring(p from a for b - a + 1)::jsonb; exception when others then return null; end;
  if jsonb_typeof(j) <> 'object' or not (j ? 'type') then return null; end if;
  if jsonb_typeof(j->'totalbelop') = 'number' and (j->>'totalbelop')::numeric > 0 then
    return array[abs((j->>'totalbelop')::numeric)];
  end if;
  if j->>'type' in ('oppsummering', 'annet') then return '{}'::numeric[]; end if;
  return null;
end $$;

-- Datoen Haiku leste i et skannet bilag (feltet «dato» i samme JSON som regnskap_ai_belop). Den vinner over datoer plukket
-- fra teksten, der filnavnet («Skann 2026-12-08.pdf») og lesedagen også står (feiljakt 2026-12-25-regnskap-dato-fra-filnavn).
-- Samme grenser som regnskap_dato_i: høyst 400 dager før og én dag etter at bilaget kom inn. Ellers null.
create or replace function public.regnskap_ai_dato(p text, p_ref date) returns date
language plpgsql immutable set search_path to '' as $$
declare m text[]; d date;
begin
  m := regexp_match(coalesce(p,''), '"dato"\s*:\s*"(\d{4})-(\d{2})-(\d{2})"');
  if m is null then return null; end if;
  begin d := make_date(m[1]::int, m[2]::int, m[3]::int); exception when others then return null; end;
  if d between p_ref - 400 and p_ref + 1 then return d; end if;
  return null;
end $$;
revoke all on function public.regnskap_ai_dato(text, date) from public;
grant execute on function public.regnskap_ai_dato(text, date) to authenticated, kjoring;

-- ───────────────────────── 4. Regnereglene (skriver ingenting) ─────────────────────────
-- p_alle = true tar med alle bilag som finnes (også brukte innboksbilag og alle kasserer-vedlegg med tekst) – bare til testing.
-- FASIT ER DATABASEN (feiljakt 2026-12-22-fe-regnskap-06): teksten under er hentet uendret med pg_get_functiondef 22.12.2026.
-- Endrer du funksjonen med replace i databasen, før den nye teksten inn her i samme commit.
-- Det teksten ikke sier selv:
--  * regnskap_epost_dublett (21.12.2026): et e-postvedlegg som er samme fil (sha256) som et bilag i Fiken-innboksen
--    eller på et kjøp, regnes ikke som eget bilag her. regnskap_koble() lar det følge tvillingen (se der).
--  * Det Haiku leste (totalbeløpet, regnskap_ai_belop) vinner over tall plukket fra teksten (Tor 21.12.2026: et møtereferat
--    med «800 til 1000 kr pr person» ble foreslått festet på et kjøp på 800 kr).
--  * Datoen Tor har rettet i appen vinner (regnskap_bilag_rettet, Tor 13.12.2026 – se bilag_info.sql).
--    Deretter datoen i forklaringen, så den Haiku leste (regnskap_ai_dato), og til slutt datoen i teksten og filnavnet.
CREATE OR REPLACE FUNCTION public.regnskap_koble_beregn(p_alle boolean DEFAULT false)
 RETURNS TABLE(kilde text, kilde_id bigint, mal text, mal_id bigint, belop numeric, dato date, tekst text, grunn text, ekstra jsonb)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'fiken', 'innsamling'
AS $function$
  with
  -- ── Bilagene: Fiken-innboksen og vedlegg i kasserer-e-posten ──
  innb as (
    select 'innboks'::text kilde, i.document_id id, i.opprettet::date mottatt,
           coalesce(f.tekst,'') || ' ' || (case when i.navn ~ '^\d{1,2}\.\d{1,2}\.\d{4}-\d{1,2}:\d{2}$' then '' else coalesce(i.navn,'') end) || ' ' || coalesce(i.beskrivelse,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,'') tekst,
           case when f.belop is not null then array[abs(f.belop)]
                else coalesce(regnskap_ai_belop(s.ai), regnskap_belop_i(coalesce(f.tekst,'') || ' ' || coalesce(s.tekst,'') || ' ' || coalesce(f.tlf_tekst,''))) end belop,
           f.belop is not null bekreftet,
           regexp_replace(coalesce(nullif(i.navn,''), i.filnavn), '\.[A-Za-z0-9]{2,5}$', '') stamme,
           f.belop fbelop,
           case when regnskap_dato_i(f.tekst, i.opprettet::date) is null then regnskap_ai_dato(s.ai, i.opprettet::date) end aidato
      from fiken.innboks i
      left join regnskap_innboks_forklaring f on f.document_id = i.document_id
      left join fiken.innboks_skann s on s.document_id = i.document_id
     where i.document_id is not null and (p_alle or i.ubrukt)
  ),
  epost as (
    select 'epost'::text, v.id, p.dato::date,
           coalesce(p.emne,'') || ' ' || coalesce(p.fra_navn,'') || ' ' || coalesce(v.filnavn,'') || ' ' || coalesce(v.tekst,''),
           coalesce(regnskap_ai_belop(v.tekst), regnskap_belop_i(coalesce(v.tekst,'') || ' ' || coalesce(p.emne,''))), false, null::text, null::numeric,
           regnskap_ai_dato(v.tekst, p.dato::date)
      from innsamling.epost p join innsamling.vedlegg v on v.epost_id = p.id
      left join regnskap_vedlegg_vurdering g on g.vedlegg_id = v.id
     where not regnskap_epost_dublett(v.id::text) and p.konto like 'kasserer' || chr(64) || '%' and p.rolle = 'innboks'
       and ((g.hjemme and p.dato > now() - interval '120 days'
             and not exists (select 1 from regnskap_sendt s where s.vedlegg_id = v.id and s.svar <> 'sending uvisst'))
            or (p_alle and p.dato > now() - interval '400 days' and length(coalesce(v.tekst,'')) > 30))
  ),
  bilag as (
    select b.*, coalesce((select r.dato from regnskap_bilag_rettet r where r.nokkel = b.kilde || ':' || b.id), b.aidato, regnskap_dato_i(b.tekst, b.mottatt)) tdato,
           -- lange tall i bilaget (KID, fakturanummer) – sammenlignes med KID-en i betalingen
           array(select m[1] from regexp_matches(b.tekst, '(?<!\d)(\d{7,25})(?!\d)', 'g') m) nums
      from (select * from innb union all select * from epost) b
  ),
  vindu as (
    select b.*, coalesce(b.tdato - 3, b.mottatt - 120) fra, coalesce(b.tdato + 10, b.mottatt + 10) til,
           coalesce(b.tdato, b.mottatt) ref
      from bilag b
  ),
  -- ── Banklinjene fra øyeblikksbildet. fort_id satt = linja er ført siden appen sist hentet ──
  linjer as (
    select * from regnskap_banklinjer_status
     where not coalesce(ignorert, false) and not coalesce(behandlet, false)
  ),
  bank as (
    select v.kilde, v.id, l.linje_id mal_id, case when l.belop_nok = any(v.belop) then l.belop_nok else l.belop_valuta end belop,
           l.dato::date dato, coalesce(l.tittel, l.tekst) tekst, v.bekreftet,
           (l.dato::date between v.fra and v.til) naer, nt.navn, l.fort_id
      -- Kortkjøp i valuta: bilaget kan stå i kroner eller i valutaen. Valutabeløpet teller bare når bilaget er i samme valuta
      -- (12.12.2026: Netflix 119 kr ≠ Google EUR 119)
      from vindu v join linjer l on (cardinality(v.belop) <= 6 or v.bekreftet) and l.belop_nok = any(v.belop)
        or (l.belop_valuta = any(v.belop)
            and v.tekst ~* (case l.valuta when 'EUR' then 'EUR|€' when 'USD' then 'USD|\$' when 'GBP' then 'GBP|£' else l.valuta end))
      cross join lateral (select regnskap_navn_treff(coalesce(l.tittel,'') || ' ' || coalesce(l.mottaker,'') || ' ' || coalesce(l.tekst,''), v.tekst) navn) nt
     where (l.dato::date between v.fra and v.til
            -- Betalt senere enn kvitteringsdatoen (Vipps-oppgjør o.l.): opptil 45 dager når navnet på linja står i bilaget (Claude 11.12.2026)
            or (l.dato::date between v.fra and v.ref + 45 and nt.navn))
       -- Småbeløp (1 kr-prøveabonnement) bare når beløpet er bekreftet eller navnet treffer (Claude 11.12.2026)
       and (l.belop_nok >= 10 or v.bekreftet or nt.navn)
       and (v.tdato is not null or nt.navn)
       and not exists (select 1 from regnskap_kobling_avvist a where a.kilde = v.kilde and a.kilde_id = v.id and a.mal_id = l.linje_id)
  ),
  -- Flere kandidater: navnetreff slår ikke-navnetreff, og linje innenfor datovinduet slår linje som bare er med på navnet (Claude 11.12.2026)
  bank_beste as (
    select b.* from bank b
     where not exists (select 1 from bank x where x.kilde = b.kilde and x.id = b.id
                         and ((x.navn and not b.navn) or (x.navn = b.navn and x.naer and not b.naer)))
  ),
  bank_entydig as (
    select b.kilde, b.id, b.mal_id, b.belop, b.dato, b.tekst, b.fort_id from bank_beste b
     where (select count(*) from bank_beste x where x.kilde = b.kilde and x.id = b.id) = 1
       and (select count(*) from bank_beste x where x.mal_id = b.mal_id) = 1
  ),
  -- ── Alt som er ført: bankposteringer (med kjøpet bak) og kjøpene selv (ubetalte og API-kjøp har ikke beløp på posteringen).
  --    Bare de lette kolonnene leses for alle rader; kjøpet og antall bilag hentes bare for de få med riktig beløp
  --    (indeksene fiken.posteringer_tx og fiken.kjop_tx) – ellers tar jobben flere sekunder ──
  post as materialized (
    select p.journal_entry_id, p.dato, p.tekst, abs(p.belop) belop, p.vedlegg,
           substring(p.tekst from 'kid/melding ([0-9]{7,25})') kid
      from fiken.posteringer p where p.belop is not null
  ),
  fa as (
    select v.kilde, v.id, p.journal_entry_id, p.dato pdato, p.tekst ptekst, p.belop, p.vedlegg, p.kid
      from vindu v join post p on (p.belop = any(v.belop) and (cardinality(v.belop) <= 6 or v.bekreftet)) or (p.kid is not null and p.kid = any(v.nums))
  ),
  maal as (
    select a.kilde, a.id, case when k.purchase_id is not null then 'kjop' else 'postering' end mal,
           coalesce(k.purchase_id, a.journal_entry_id) mal_id, a.belop, a.pdato, k.dato kdato, a.kid, k.nummer,
           regexp_replace(coalesce(a.ptekst,''), '^(Kjøp|Salg), kontant: |^Betaling sendt med betalingsfil.*$|^Kjøp registrert via API$|Epost-emne: ?', '', 'g')
             || ' ' || coalesce(nullif(k.leverandor,'cash_purchase'),'') || ' ' || coalesce(k.beskrivelse,'') navn,
           case when k.purchase_id is not null and coalesce(k.leverandor,'cash_purchase') <> 'cash_purchase'
                then k.leverandor || coalesce(': ' || nullif(k.beskrivelse,''), '') else a.ptekst end vis,
           greatest(coalesce(tv.vedlegg, 0), a.vedlegg) vedlegg
      from fa a
      left join lateral (select p2.data->>'transactionId' tx from fiken.posteringer p2 where p2.journal_entry_id = a.journal_entry_id) t on true
      left join lateral (select k1.purchase_id, k1.dato, k1.nummer, k1.leverandor, k1.beskrivelse from fiken.kjop k1
                          where k1.data->>'transactionId' = t.tx limit 1) k on true
      left join lateral (select max(p3.vedlegg) vedlegg from fiken.posteringer p3 where p3.data->>'transactionId' = t.tx) tv on true
    union all
    select v.kilde, v.id, 'kjop', k.purchase_id, abs(k.belop), null, k.dato, null, k.nummer,
           coalesce(nullif(k.leverandor,'cash_purchase'),'') || ' ' || coalesce(k.beskrivelse,''),
           coalesce(nullif(k.leverandor,'cash_purchase') || ': ', '') || coalesce(k.beskrivelse,''),
           coalesce(jsonb_array_length(k.data->'purchaseAttachments'), 0)
      from vindu v join fiken.kjop k on abs(k.belop) = any(v.belop) and (cardinality(v.belop) <= 6 or v.bekreftet)
  ),
  fk0 as (
    select v.kilde, v.id, v.fra, v.til, v.ref, v.bekreftet, m.mal, m.mal_id, m.belop, m.pdato, m.kdato, m.vis, m.vedlegg,
           -- Sterkt treff: KID-en i betalingen står i bilaget, eller kjøpets fakturanummer står i bilaget og beløpet er likt
           -- (10.12.2026: CargoNet har samme beløp hver måned – bare KID-en skiller dem)
           (coalesce(m.kid = any(v.nums), false)
             or coalesce(m.nummer ~ '[0-9]' and length(m.nummer) >= 4 and m.belop = any(v.belop)
                  and v.tekst ~ ('(?<![0-9A-Za-z])' || regexp_replace(m.nummer, '([^A-Za-z0-9 ])', '\\\1', 'g') || '(?![0-9A-Za-z])'), false)) sterk,
           regnskap_navn_treff(m.navn, v.tekst) navn
      from maal m join vindu v on v.kilde = m.kilde and v.id = m.id
  ),
  fk as (
    select x.kilde, x.id, x.mal, x.mal_id, max(x.belop) belop, min(x.pdato) pdato, min(x.kdato) kdato, max(x.vis) vis, max(x.vedlegg) vedlegg,
           bool_or(x.sterk) sterk, bool_or(x.navn) navn,
           min(least(abs(coalesce(x.pdato, x.kdato) - x.ref), abs(coalesce(x.kdato, x.pdato) - x.ref))) avstand
      from fk0 x
     where x.sterk
        or ((coalesce(x.pdato between x.fra - 30 and x.til + 30, false) or coalesce(x.kdato between x.fra - 30 and x.til + 30, false))
            and (x.belop >= 100 or x.bekreftet))
     group by 1, 2, 3, 4
  ),
  -- Uten KID/fakturanummer og uten navnetreff teller bare bankposteringer, og en betalingsfil-betaling uten bilag
  -- bare når datoen er innen 3 dager (11.12.2026: TU-kvitteringen 29.10 ble koblet til en annen betaling på 299 kr 20.12)
  fort as (
    select f.* from fk f
     where (f.sterk or f.navn or (f.pdato is not null and (f.avstand <= 3 or f.vedlegg > 0)))
       and not exists (select 1 from regnskap_kobling_avvist a where a.kilde = f.kilde and a.kilde_id = f.id and a.mal_id = f.mal_id)
  ),
  fort_topp as (
    select f.* from fort f
     where not exists (select 1 from fort x where x.kilde = f.kilde and x.id = f.id
                         and (x.sterk::int, x.navn::int) > (f.sterk::int, f.navn::int))
  ),
  -- Med KID/fakturanummer eller navnetreff: flere med samme beløp → den med dato nærmest bilagsdatoen; ulike beløp → ingen.
  -- Bare beløpet til felles: kobles bare når det er den eneste kandidaten.
  fort_valgt as (
    select f.* from fort_topp f
     where (((f.sterk or f.navn)
             and (select count(distinct x.belop) from fort_topp x where x.kilde = f.kilde and x.id = f.id) = 1
             and not exists (select 1 from fort_topp x where x.kilde = f.kilde and x.id = f.id and x.mal_id <> f.mal_id and x.avstand <= f.avstand))
            or (not f.sterk and not f.navn
                and (select count(*) from fort x where x.kilde = f.kilde and x.id = f.id) = 1))
       and not exists (select 1 from bank_entydig b where b.kilde = f.kilde and b.id = f.id)
  ),
  -- ── Navnet på innboksbilaget passer med ett kjøp (tidligere regnskap_innboks_auto_fest) ──
  nf as (
    select v.kilde, v.id, k.purchase_id mal_id, abs(k.belop) belop, k.dato,
           coalesce(nullif(k.leverandor,'cash_purchase') || ': ', '') || coalesce(k.beskrivelse,'') vis,
           count(*) over (partition by v.id) ant
      from vindu v join fiken.kjop k
        on k.purchase_id >= v.id - 500000000
       and (v.fbelop is null or abs(abs(k.belop) - abs(v.fbelop)) < 0.005)
       and ((length(coalesce(k.beskrivelse,'')) >= 8 and (v.stamme ilike '%' || k.beskrivelse || '%' or k.beskrivelse ilike '%' || v.stamme || '%'))
         or (length(coalesce(k.leverandor,'')) >= 8 and k.leverandor <> 'cash_purchase' and v.stamme ilike '%' || k.leverandor || '%'))
     where v.kilde = 'innboks' and length(v.stamme) >= 8
       and not exists (select 1 from regnskap_innboks_forklaring x where x.fest_kjop_id = k.purchase_id and x.document_id <> v.id)
       and not exists (select 1 from regnskap_kobling_avvist a where a.kilde = v.kilde and a.kilde_id = v.id and a.mal_id = k.purchase_id)
  ),
  -- ── E-postvedlegg i alle postkassene (regnskap_epost_vedlegg) → banklinje (tidligere regnskap_bilag_finn) ──
  glinjer as (
    select linje_id, dato::date dato, belop_nok b, belop_valuta vb, belop < 0 ut, valuta, lower(coalesce(mottaker,'') || ' ' || coalesce(tekst,'')) hvem
      from linjer where fort_id is null and belop <> 0 and coalesce(tekst,'') !~* 'vipps'
  ),
  gv as (
    select v.uid, v.indeks, v.filnavn, coalesce(v.total, v.belop[1]) tot
      from regnskap_epost_vedlegg v join regnskap_epost_lest e using (uid)
     where not e.til_fiken
       and (v.sha256 is null or (not exists (select 1 from fiken.kjop_vedlegg_hash h where h.sha256 = v.sha256)
                                 and not exists (select 1 from fiken.innboks_skann s where s.sha256 = v.sha256)))
  ),
  gkand as (
    select uid, array[indeks] indekser, array[filnavn] filnavn, tot from gv where tot is not null
    union all
    select uid, array_agg(indeks order by indeks), array_agg(filnavn order by indeks), sum(tot) from gv
     where indeks >= 0 group by uid having count(*) >= 2 and count(*) = count(tot)
  ),
  gk as (
    select l.linje_id, l.dato, l.valuta, c.uid, c.indekser, c.filnavn, c.tot, e.dato edato, e.fra, e.fra_navn, e.emne, e.konto ekonto,
           abs(e.dato::date - l.dato) avstand,
           exists (select 1 from regexp_split_to_table(lower(coalesce(e.fra_navn,'') || ' ' || split_part(coalesce(e.fra,''), chr(64), 1)), '[^a-zæøå]+') w
                    where length(w) >= 4 and position(w in l.hvem) > 0) navn_treff
      from glinjer l join gkand c on abs(c.tot - l.b) < 0.005 or abs(c.tot - l.vb) < 0.005
      join regnskap_epost_lest e on e.uid = c.uid
     where e.dato::date between l.dato - 60 and l.dato + 20
       and not exists (select 1 from regnskap_bilag_avvist a where a.linje_id = l.linje_id and a.uid = c.uid)
       and not (l.ut and exists (select 1 from fiken.kjop kj where abs(kj.belop - l.b) < 0.005 and kj.dato between e.dato::date - 45 and e.dato::date + 45))
  ),
  gr as (
    select g.*, row_number() over (partition by g.linje_id order by g.navn_treff desc, (g.indekser[1] < 0), cardinality(g.indekser), g.avstand) rl,
                row_number() over (partition by g.uid order by g.navn_treff desc, (g.indekser[1] < 0), g.avstand) ru
      from gk g
     where (g.indekser[1] >= 0 or g.navn_treff
            or g.emne ~* '(kvittering|receipt|ordre|order|bestilling|faktura|invoice|betaling|payment|utbetal|erstatning|refusjon|kjøp|purchase)')
       -- Private postkasser og kortkjøp i valuta: bare når avsenderen står i bankteksten (12.12.2026: Netflix 119 kr → Google EUR 119)
       and (g.navn_treff or (coalesce(g.ekonto, 0) = 0 and g.valuta is null))
  )
  select b.kilde, b.id, 'banklinje'::text, b.mal_id, b.belop, b.dato, b.tekst,
         'Samme beløp som banklinja ' || to_char(b.dato, 'FMDD.FMMM') || ', ikke ført ennå', null::jsonb
    from bank_entydig b where b.fort_id is null
  union all
  -- Banklinja bilaget hører til, er ført siden appen sist hentet: da er det føringen som vises
  select b.kilde, b.id, case when k.purchase_id is not null then 'kjop' else 'postering' end, coalesce(k.purchase_id, p.journal_entry_id),
         b.belop, p.dato, p.tekst,
         'Alt ført ' || to_char(p.dato, 'FMDD.FMMM') || ' med samme beløp'
           || case when greatest(coalesce(t.vedlegg, 0), p.vedlegg) > 0 then ' og bilag' else ', uten bilag' end, null::jsonb
    from bank_entydig b join fiken.posteringer p on p.journal_entry_id = b.fort_id
    left join lateral (select k1.purchase_id from fiken.kjop k1 where k1.data->>'transactionId' = p.data->>'transactionId' limit 1) k on true
    left join lateral (select max(p3.vedlegg) vedlegg from fiken.posteringer p3 where p3.data->>'transactionId' = p.data->>'transactionId') t on true
   where not exists (select 1 from regnskap_kobling_avvist a where a.kilde = b.kilde and a.kilde_id = b.id
                      and a.mal_id = coalesce(k.purchase_id, p.journal_entry_id))
  union all
  select f.kilde, f.id, f.mal, f.mal_id, f.belop, coalesce(f.pdato, f.kdato), f.vis,
         'Alt ført ' || to_char(coalesce(f.pdato, f.kdato), 'FMDD.FMMM')
           || case when f.sterk then ' – samme KID eller fakturanummer' else ' med samme beløp' end
           || case when f.vedlegg > 0 then ' og bilag' else ', uten bilag' end, null::jsonb
    from fort_valgt f
  union all
  select n.kilde, n.id, 'kjop', n.mal_id, n.belop, n.dato, n.vis, 'navnet passer med kjøpet', null::jsonb
    from nf n
   where n.ant = 1
     and not exists (select 1 from bank_entydig b where b.kilde = n.kilde and b.id = n.id)
     and not exists (select 1 from fort_valgt f where f.kilde = n.kilde and f.id = n.id)
  union all
  select 'gmail', g.uid, 'banklinje', g.linje_id, g.tot, g.dato, g.emne,
         'Samme beløp i e-post ' || to_char(g.edato, 'FMDD.FMMM') || case when g.navn_treff then ' fra samme navn som på banklinja' else '' end,
         jsonb_build_object('indekser', g.indekser, 'filnavn', g.filnavn, 'fra', g.fra, 'fra_navn', g.fra_navn, 'emne', g.emne,
                            'epost_dato', g.edato, 'navn_treff', g.navn_treff)
    from gr g where g.rl = 1 and g.ru = 1
$function$;

-- ───────────────────────── 5. Jobben ─────────────────────────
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

-- ───────────────────────── 6. Det appen og de andre jobbene kaller (uendret utad) ─────────────────────────
-- E-postforslagene per banklinje leses nå fra regnskap_kobling (kilde gmail)
create or replace function public.regnskap_bilag_forslag_alle()
 returns json
 language sql
 stable
as $function$
  select coalesce(json_agg(json_build_object('linje_id', mal_id, 'uid', kilde_id, 'indekser', ekstra->'indekser', 'filnavn', ekstra->'filnavn',
    'fra', ekstra->>'fra', 'fra_navn', ekstra->>'fra_navn', 'emne', ekstra->>'emne', 'epost_dato', ekstra->>'epost_dato', 'belop', belop,
    'navn_treff', (ekstra->>'navn_treff')::boolean)), '[]'::json)
  from public.regnskap_kobling where kilde = 'gmail' $function$;

create or replace function public.regnskap_bilag_avvis(p_linje bigint, p_uid bigint)
 returns void
 language sql
as $function$
  insert into public.regnskap_bilag_avvist (linje_id, uid) values (p_linje, p_uid) on conflict do nothing;
  delete from public.regnskap_kobling where kilde = 'gmail' and kilde_id = p_uid and mal_id = p_linje; $function$;

-- Edge regnskap-epostindeks, telefonen (bilder ferdig lest) og lagringen av banklinjer kaller fortsatt denne: nå kjører den hele jobben
create or replace function public.regnskap_bilag_finn()
 returns integer
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
begin
  -- Tor 13.12.2026: aldri to koblingsjobber samtidig (appen, e-postindeksen og banklinje-triggeren kalte den
  -- oppå hverandre, 22–27 s hver, og appens egne kall fikk tidsavbrudd). Kjører en alt, gir den samme svaret.
  if pg_try_advisory_xact_lock(hashtext('regnskap_koble')) then
    perform public.regnskap_koble();
  end if;
  return (select count(*) from public.regnskap_kobling where kilde = 'gmail');
end $function$;

create or replace function public.regnskap_kurs_kandidater()
 returns jsonb
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v jsonb;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  select jsonb_build_object(
    'kjop', coalesce((select jsonb_agg(jsonb_build_object(
        'handel', k.purchase_id, 'dato', k.dato, 'leverandor', k.leverandor, 'tekst', k.beskrivelse,
        'konto', k.data->'lines'->0->>'account', 'belop', k.belop,
        'vedlegg', coalesce(jsonb_array_length(k.data->'purchaseAttachments'), 0),
        'fra', k.data->'payments'->0->>'account',
        'betalt', k.data->'payments'->0->>'date', 'forfall', k.forfall) order by k.dato)
      from fiken.kjop k
      where k.dato > current_date - 400 and coalesce((k.data->>'deleted')::boolean, false) = false
        and not exists (select 1 from jsonb_array_elements(k.data->'lines') l
                        where l->>'account' = '6864' or (l->>'account' like '68%' and l->>'description' ilike '%kurs%'))), '[]'),
    'bilag', coalesce((select jsonb_agg(distinct mal_id) from public.regnskap_kobling where mal = 'banklinje'), '[]')
  ) into v;
  return v;
end $function$;

-- «Les selv» og kontoforslagene ser bare på banklinjer som faktisk er åpne
create or replace function public.regnskap_les_selv_aktuell(p_emne text, p_filnavn text, p_dato timestamp with time zone)
 returns boolean
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select coalesce(p_emne, '') !~* '\*\*\*spam'
    and (coalesce(p_emne, '') || ' ' || coalesce(p_filnavn, '')) ~* '\m(kvittering|faktura|receipt|invoice|ordre|order|bestilling|betaling|utlegg|refusjon|reiseregning|bilag|kjøp|purchase|billett)'
    and exists (select 1 from public.regnskap_banklinjer_status b
                where not coalesce(b.behandlet, false) and not coalesce(b.ignorert, false) and b.fort_id is null
                  and b.dato between (p_dato::date - 20) and (p_dato::date + 60))
$function$;

create or replace function public.regnskap_ki_konto_grunnlag()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public', 'fiken'
as $function$
  select jsonb_build_object(
    'linjer', coalesce((select jsonb_agg(jsonb_build_object(
        'id', b.linje_id, 'dato', b.dato, 'belop', sign(b.belop) * b.belop_nok, 'bank', b.tittel, 'tekst', b.tekst, 'mottaker', b.mottaker,
        'bilag', (select jsonb_agg(jsonb_build_object(
            'navn', coalesce((select n.navn from regnskap_vedlegg_navn n where n.nokkel like k.kilde||':'||k.kilde_id||'%' limit 1), i.navn, k.tekst),
            'fiken_beskrivelse', i.beskrivelse,
            'innhold', left(coalesce(f.tlf_tekst, s.tekst), 700)))
          from regnskap_kobling k
          left join fiken.innboks i on k.kilde='innboks' and i.document_id=k.kilde_id
          left join fiken.innboks_skann s on k.kilde='innboks' and s.document_id=k.kilde_id
          left join regnskap_innboks_forklaring f on k.kilde='innboks' and f.document_id=k.kilde_id
          where k.mal='banklinje' and k.mal_id=b.linje_id and k.kilde <> 'gmail')
      ) order by b.dato) from regnskap_banklinjer_status b
      where not coalesce(b.behandlet,false) and not coalesce(b.ignorert,false)
        -- ikke linjer som er ført siden appen sist hentet, og ikke overføringer mellom foreningens egne kontoer (12.12.2026)
        and b.fort_id is null
        and (coalesce(b.tittel,'') || ' ' || coalesce(b.tekst,'')) !~* 'Lokomotivpersonalets Forening Oslo'
        and b.dato >= date_trunc('year', now()) - interval '1 year'), '[]'::jsonb),
    'historikk', coalesce((select jsonb_agg(jsonb_build_object('leverandor', leverandor, 'konto', konto, 'antall', antall, 'tekst', siste_tekst))
        from fiken.monstre), '[]'::jsonb),
    'kontoer', coalesce((select jsonb_agg(jsonb_build_object('kode', kode, 'navn', navn) order by kode)
        from fiken.kontoer where kode ~ '^[3-8][0-9]{3}$'), '[]'::jsonb)
  );
$function$;

-- regnskap_tilbakebetaling leser regnskap_kobling uten e-postforslagene (gmail). Før ble funksjonen rettet med regex på
-- pg_get_functiondef, som ikke gjorde noe hvis mønsteret ikke traff (gjennomgang 21.12.2026, gk-regnskap-3-16).
-- Nå står hele definisjonen her, hentet fra databasen 21.12.2026.
CREATE OR REPLACE FUNCTION public.regnskap_tilbakebetaling(p_belop numeric, p_dato date, p_navn text[])
 RETURNS TABLE(purchase_id bigint, nummer text, dato date, leverandor text, fakturanr text, konto text, tekst text, betalt_dato date, betalt_belop numeric, dobbel boolean, annet_kjop_id bigint, annet_nummer text, annet_fakturanr text, annet_konto text, annet_betalt_dato date, utlegg_merknad text, har_bilag boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'fiken'
AS $function$
  with navn as (
    select distinct regexp_replace(regexp_replace(lower(x), '\m(as|asa|ans|da|sa)\M', '', 'g'), '[^a-zæøå0-9]', '', 'g') as n
    from unnest(coalesce(p_navn, '{}')) x
  ), navn2 as (select n from navn where length(n) >= 3),
  betalinger as (
    select k.purchase_id, k.nummer, k.dato, k.leverandor, k.data->>'identifier' as fakturanr,
           k.data->'lines'->0->>'account' as konto, k.data->'lines'->0->>'description' as tekst,
           (p->>'date')::date as betalt_dato, (p->>'amount')::numeric / 100 as betalt_belop,
           regexp_replace(regexp_replace(lower(k.leverandor), '\m(as|asa|ans|da|sa)\M', '', 'g'), '[^a-zæøå0-9]', '', 'g') as lev
    from fiken.kjop k cross join lateral jsonb_array_elements(coalesce(k.data->'payments', '[]')) p
    where public.is_owner()
  ), treff as (
    select b.* from betalinger b
    where abs(b.betalt_belop - abs(p_belop)) <= 1
      and b.betalt_dato between p_dato - 400 and p_dato
      and exists (select 1 from navn2 where b.lev like '%' || navn2.n || '%' or navn2.n like '%' || b.lev || '%')
      and length(b.lev) >= 3
  ),
  -- Tor 11.12.2026: et par (samme beløp ut og inn) som er koblet sammen med interne bilag – f.eks. et privat kjøp
  -- på foreningens kort som Tor betalte tilbake. Innbetalingen føres tilbake på kontoen utbetalingen ble ført på,
  -- så de to går i null. Bilaget for innbetalingen finnes alt (har_bilag).
  alle_k as (select kilde, kilde_id, mal, mal_id, belop, dato, tekst, laget from regnskap_kobling where kilde <> 'gmail'
             union all select kilde, kilde_id, mal, mal_id, belop, dato, tekst, laget from regnskap_kobling_claude),
  par as (
    select distinct on (p.journal_entry_id)
           p.journal_entry_id as pid, p.dato as pdato,
           coalesce(nullif(ku.tekst, ''), 'utbetalingen') as plev,
           (select l->>'account' from jsonb_array_elements(p.data->'lines') l
             where (l->>'account') !~ '^19' order by abs((l->>'amount')::numeric) desc limit 1) as pkonto,
           p.tekst as ptekst, abs(p.belop) as pbelop,
           ki.kilde = 'innboks' as pbilag
    from alle_k ki
    join alle_k ku on ku.laget = ki.laget and ku.mal = 'banklinje' and ku.mal_id <> ki.mal_id
                  and abs(ku.belop - ki.belop) <= 1 and ku.dato <= ki.dato
    join fiken.posteringer p on p.dato = ku.dato and p.belop < 0 and abs(abs(p.belop) - ku.belop) <= 1
    where public.is_owner() and ki.mal = 'banklinje' and ki.dato = p_dato and abs(ki.belop - abs(p_belop)) <= 1
    order by p.journal_entry_id desc
  )
  select * from (
    select p.pid, null::text, p.pdato, p.plev, null::text, p.pkonto, p.ptekst, p.pdato, p.pbelop,
           false, null::bigint, null::text, null::text, null::text, null::date, null::text, p.pbilag
    from par p where p.pkonto is not null
    union all
    select t.purchase_id, t.nummer, t.dato, t.leverandor, t.fakturanr, t.konto, t.tekst, t.betalt_dato, t.betalt_belop,
           a.purchase_id is not null,
           a.purchase_id, a.nummer, a.fakturanr, a.konto, a.betalt_dato,
           (select u.merknad from public.regnskap_utlegg u
             where regexp_replace(regexp_replace(lower(u.mottaker), '\m(as|asa|ans|da|sa)\M', '', 'g'), '[^a-zæøå0-9]', '', 'g') = t.lev
               and abs(u.belop - t.betalt_belop) <= 1 limit 1),
           false
    from treff t
    left join lateral (
      select b2.* from betalinger b2
      where b2.lev = t.lev and b2.purchase_id <> t.purchase_id
        and abs(b2.betalt_belop - t.betalt_belop) <= 1
        and abs(b2.betalt_dato - t.betalt_dato) <= 60
      order by abs(b2.betalt_dato - t.betalt_dato) limit 1
    ) a on true
  ) x
  order by 17 desc, 10 desc, 8 desc
$function$;

-- regnskap_uten_betaling_merk: hele definisjonen står i uten_betaling.sql (et bilag er ikke «uten betaling» når kjøpet
-- alt er registrert i fiken.kjop).

-- ───────────────────────── 7. Rydding ─────────────────────────
drop function if exists public.regnskap_innboks_auto_fest();
drop function if exists public.regnskap_epost_fort();
drop table if exists public.regnskap_bilag_forslag;

-- ── Koblingen kjøres aldri inne i appens kall (Tor 13.12.2026) ──
-- Lagring av banklinjer, e-postindeksen, bildene fra telefonen, tlf_tekst og dato_sett kjørte regnskap_koble() (1–25 s)
-- inne i kallet, og appens kall fikk tidsavbrudd (57014). Nå merker de bare behovet (regnskap_koble_merk), og
-- cron-jobben «regnskap-koble» (hvert minutt) kjører regnskap_koble_ved_behov(). «regnskap-koble-fast» merker kl. :33 og :48.
create table if not exists public.regnskap_koble_behov (id int primary key default 1 check (id = 1), siden timestamptz not null default now());
alter table public.regnskap_koble_behov enable row level security;
-- Låsekø (Claude 17.12.2026, Tor: «dette tar sykt lang tid i Regnskap»): ved_behov slettet rad 1 og holdt låsen mens
-- koblingen kjørte (opptil 72 s), så merk() – og dermed regnskap_banklinjer_lagre via triggeren – ventet like lenge
-- og fikk 57014. Nå en kø uten unik nøkkel: innsetting venter aldri, og merker som ikke er committet ennå blir liggende
-- til neste kjøring.
create table if not exists public.regnskap_koble_merker (id bigserial primary key, tid timestamptz not null default now());
alter table public.regnskap_koble_merker enable row level security;
revoke all on public.regnskap_koble_merker from anon, authenticated;

create or replace function public.regnskap_koble_merk() returns void
 language sql security definer set search_path to 'public'
as $f$ insert into public.regnskap_koble_merker default values; $f$;

create or replace function public.regnskap_bilag_finn()
 returns integer language plpgsql security definer set search_path to 'public'
as $function$
begin
  perform public.regnskap_koble_merk();
  return (select count(*) from public.regnskap_kobling where kilde = 'gmail');
end $function$;

create or replace function public.regnskap_bilag_finn_trigger() returns trigger
 language plpgsql security definer set search_path to 'public'
as $f$ begin perform public.regnskap_koble_merk(); return null; end $f$;

create or replace function public.regnskap_koble_ved_behov() returns void
 language plpgsql security definer set search_path to 'public'
as $f$
declare n int;
begin
  if not pg_try_advisory_xact_lock(hashtext('regnskap_koble')) then return; end if;
  with d as (delete from public.regnskap_koble_merker returning 1) select count(*) into n from d;
  -- gammel merke-rad (før 17.12.2026) teller også
  delete from public.regnskap_koble_behov where id = 1;
  if found or n > 0 then perform public.regnskap_koble(); end if;
end $f$;
-- Bare cron og triggere (som eier) skal kjøre disse – ikke appene eller den offentlige nøkkelen (feiljakt 13.12.2026)
revoke execute on function public.regnskap_koble_merk() from public, anon, authenticated;
revoke execute on function public.regnskap_koble_ved_behov() from public, anon, authenticated;
-- cron: select cron.alter_job(20, schedule := '* * * * *', command := 'select public.regnskap_koble_ved_behov()');
--       select cron.schedule('regnskap-koble-fast', '33,48 * * * *', 'select public.regnskap_koble_merk()');
-- regnskap_banklinjer_lagre skriver bare linjer som faktisk er endret (where … is distinct from …).

-- ───────── Samme fil i e-post og i Fiken: e-postvedlegget følger tvillingen (22.12.2026) ─────────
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
revoke all on function public.regnskap_tvilling_folg() from public, anon, authenticated;
grant execute on function public.regnskap_tvilling_folg() to kjoring;
