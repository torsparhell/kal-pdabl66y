-- Kontroll av de faste kjøringene 22.12.2026 (ko-kjoringer)
-- 1) Tors regler om gjøremål leses av alle delene, fra stedet de bor
-- 2) Samme faktura registrert to ganger i Fiken vises (LO 201755, 416 kr, ble betalt to ganger 21.12.2026)
-- 3) En kjøring som feilet før Claude kom i gang, prøves igjen
-- 4) Nettsidesjekken startes når svaret fra nettsiden er kommet, ikke etter klokka

-- 1 ---------------------------------------------------------------------------------------------------------------
create or replace function public.regler_gjoremal(p_for text default 'daglig')
returns text language sql stable set search_path to 'public' as $f$
  -- Plukker linjene ORDRETT, så hver regel fortsatt bor ett sted. chat-sekretar leses av chattene, listen nederst i
  -- instruks-time av timesjekken og instruks-felles av de daglige delene; de andre så dem ikke.
  -- p_for: daglig (har instruks-felles), time (har instruks-time), live (Edge epost-live, har bare utsnitt av instruks-time)
  with l as (
    select 1 r, n, x from config c, regexp_split_to_table(c.tekst, E'\n') with ordinality t(x, n)
     where c.id = 'chat-sekretar' and x ~ '^- (SJEKK FØR NYTT GJØREMÅL|Gjøremål|GJØREMÅL|Møter og sakslister|Forslag og notater)'
    union all
    select 2, n, x from config c, regexp_split_to_table(c.tekst, E'\n') with ordinality t(x, n)
     where c.id = 'instruks-time' and p_for in ('daglig', 'live') and x ~ '^- '
       and (p_for = 'daglig' or x ~ '^- (Orgperm|Titler)')
    union all
    select 3, n, x from config c, regexp_split_to_table(c.tekst, E'\n') with ordinality t(x, n)
     where c.id = 'instruks-felles' and p_for in ('time', 'live')
       and x ~ '^- (ALDRI GJØREMÅL|STRYKEGRUNNER|INGEN KVOTE|Én oppgave per sak|Ting som bare er greit)'
    union all
    select 4, 1, '- Det Claude har lært (config gjoreliste-laert): ' || c.tekst from config c
     where c.id = 'gjoreliste-laert' and p_for in ('time', 'live') and btrim(c.tekst) not in ('', '[]'))
  select 'TORS REGLER OM GJØREMÅL (gjelder alle kjøringene; er to uenige, gjelder den med nyest dato):' || E'\n' || string_agg(x, E'\n' order by r, n) from l
$f$;
revoke all on function public.regler_gjoremal(text) from public, anon, authenticated;
grant execute on function public.regler_gjoremal(text) to kjoring, service_role;

-- 2 ---------------------------------------------------------------------------------------------------------------
create or replace view fiken.doble_regninger as
select k.leverandor, k.data->>'identifier' as fakturanr, k.belop, count(*)::int as antall,
       count(*) filter (where k.betalt)::int as betalte, min(k.dato) as dato, max(k.forfall) as forfall,
       array_agg(k.purchase_id order by k.purchase_id) as purchase_ids
  from fiken.kjop k
 where coalesce(btrim(k.data->>'identifier'), '') <> '' and coalesce(k.leverandor, '') not in ('', 'cash_purchase')
   and k.borte_sett is null and k.belop > 0
 group by 1, 2, 3 having count(*) > 1;
comment on view fiken.doble_regninger is 'Samme leverandør, fakturanummer og beløp registrert mer enn én gang (22.12.2026). Innboks-delen leser den hver morgen.';
revoke all on fiken.doble_regninger from public;
grant select on fiken.doble_regninger to kjoring, service_role;

-- 3 ---------------------------------------------------------------------------------------------------------------
create or replace function public.planlagt_tikk()
returns text language plpgsql security definer set search_path to 'public' as $function$
declare
  j record; t text; s timestamptz; l record; ok boolean; r bigint; ut text := '';
  idag date := (now() at time zone 'Europe/Oslo')::date;
begin
  for j in select * from planlagt_jobb where aktiv loop
    foreach t in array j.tider loop
      for s in select ((d::date + t::time) at time zone 'Europe/Oslo') from (values (idag - 1), (idag)) v(d) loop
        continue when s > now() or s < now() - interval '40 minutes' or s < coalesce(j.aktiv_fra, '-infinity');
        continue when j.dager is not null and not (extract(isodow from s at time zone 'Europe/Oslo')::int = any(j.dager));
        select * into l from planlagt_start_logg where jobb = j.jobb and planlagt_start_logg.slot = s;
        if l is null then
          r := planlagt_start(j.jobb);
          insert into planlagt_start_logg (jobb, slot, status, forsok, sist_forsok, request_id) values (j.jobb, s, 'sendt', 1, now(), r);
          ut := ut || j.jobb || ' ';
        elsif l.status = 'sendt' then
          if exists (select 1 from net._http_response h where h.id = l.request_id and h.status_code = 200)
             or exists (select 1 from kreditt_kjoring k where k.jobb = j.jobb and k.startet >= l.sist_forsok - interval '1 minute') then
            update planlagt_start_logg set status = 'ok' where jobb = j.jobb and planlagt_start_logg.slot = s;
          elsif l.sist_forsok < now() - interval '3 minutes' then
            if l.forsok >= 3 then
              update planlagt_start_logg set status = 'gitt_opp', notat = 'startet ikke etter 3 forsøk' where jobb = j.jobb and planlagt_start_logg.slot = s;
            else
              r := planlagt_start(j.jobb);
              update planlagt_start_logg set forsok = forsok + 1, sist_forsok = now(), request_id = r where jobb = j.jobb and planlagt_start_logg.slot = s;
              ut := ut || j.jobb || '(igjen) ';
            end if;
          end if;
        elsif l.status = 'ok' and l.forsok < 3 and l.sist_forsok < now() - interval '20 minutes'
              and not exists (select 1 from kreditt_kjoring k where k.jobb = j.jobb and k.startet >= l.sist_forsok - interval '1 minute') then
          r := planlagt_start(j.jobb);
          update planlagt_start_logg set status = 'sendt', forsok = forsok + 1, sist_forsok = now(), request_id = r,
            notat = 'GitHub startet ikke – prøvde igjen' where jobb = j.jobb and planlagt_start_logg.slot = s;
          ut := ut || j.jobb || '(github igjen) ';
        -- Feilet før Claude gjorde noe (0 USD: API-et avviste første kall, som 21.12.2026 kl. 15:42 og 19:11): prøv igjen etter
        -- ca. 5 og 15 minutter. Har den kostet noe, kan den ha skrevet noe, og da kjøres den ikke på nytt av seg selv.
        elsif l.status = 'ok' and l.forsok < 3 and l.sist_forsok < now() - (l.forsok * l.forsok * interval '5 minutes')
              and (select k.status = 'feilet' and coalesce(k.kost_usd, 0) = 0 and k.ferdig is not null from kreditt_kjoring k
                    where k.jobb = j.jobb and k.startet >= l.sist_forsok - interval '1 minute' order by k.startet desc limit 1) then
          r := planlagt_start(j.jobb);
          update planlagt_start_logg set status = 'sendt', forsok = forsok + 1, sist_forsok = now(), request_id = r,
            notat = 'feilet før Claude kom i gang – prøvde igjen' where jobb = j.jobb and planlagt_start_logg.slot = s;
          ut := ut || j.jobb || '(feilet, igjen) ';
        end if;
      end loop;
    end loop;
  end loop;
  delete from planlagt_start_logg where planlagt_start_logg.slot < now() - interval '60 days';
  return nullif(trim(ut), '');
end $function$;

-- 4 ---------------------------------------------------------------------------------------------------------------
-- GitHub startet svarjobben (nettside-ko.yml) nesten tre timer for sent 21.12.2026, så kl. 09:11 lå bare gårsdagens svar der.
create or replace function public.nettside_svar_kom()
returns trigger language plpgsql security definer set search_path to 'public' as $f$
begin
  if new.kilde = 'fast' and new.status = 'ferdig'
     and extract(isodow from now() at time zone 'Europe/Oslo') = 1
     and exists (select 1 from planlagt_jobb where jobb = 'nettside' and aktiv)
     and not exists (select 1 from kjoringer where type = 'nettside' and status in ('ok', 'pågår')
                      and (startet at time zone 'Europe/Oslo')::date = (now() at time zone 'Europe/Oslo')::date) then
    perform planlagt_start('nettside');
  end if;
  return null;
exception when others then
  raise warning 'nettside_svar_kom: %', sqlerrm;   -- svaret skal lagres uansett; reserven tar sjekken
  return null;
end $f$;
revoke all on function public.nettside_svar_kom() from public, anon, authenticated;
drop trigger if exists nettside_svar_kom_ny on public.wp_ko;
create trigger nettside_svar_kom_ny after insert on public.wp_ko for each row when (new.kilde = 'fast' and new.status = 'ferdig') execute function public.nettside_svar_kom();
drop trigger if exists nettside_svar_kom on public.wp_ko;
create trigger nettside_svar_kom after update of status on public.wp_ko for each row
  when (new.kilde = 'fast' and new.status = 'ferdig' and old.status is distinct from 'ferdig') execute function public.nettside_svar_kom();
update public.planlagt_jobb set tider = array['12:11'],
  notat = 'Mandagssjekk av oslo.lokmann.no – startes når svaret ligger i wp_ko (trigger nettside_svar_kom), 12:11 er reserve (22.12.2026)'
   , aktiv_fra = now()   -- ellers melder vakta reservetiden som «skippet» for forrige mandag
 where jobb = 'nettside';

-- Foreningens planer for 2027 inn i de faste dokumentene kalenderdelen leser (var bare 2026)
insert into innsamling.drive_faste (id, navn, hvorfor) values
 ('1PQe-LNu4pJFqNDMp6ICWevjW3SfZ6XQHoUzjtcje0ck', 'Aktivitetsplan 2027', 'foreningens aktivitetsplan for 2027 – kalenderdelen punkt 4 (ÅRET)'),
 ('14MGDXCZIDy3SMpMtlIApkNlQ2IxlvxXgBVpthLm0eWg', 'Kurs og konferanser 2027', 'foreningens kurs i 2027 – kalenderdelen punkt 4 (ÅRET)')
on conflict (id) do nothing;

-- 5 ---------------------------------------------------------------------------------------------------------------
-- Vakta melder ikke en kjøring som feilet og ble tatt igjen innen 45 minutter (migreringen kreditt_helse_tatt_igjen)
do $do$
declare d text := pg_get_functiondef('public.kreditt_helse(integer)'::regprocedure);
  a text := 'and (status is not null or startet < now() - interval ''50 minutes'') loop';
begin
  if position('k2.jobb = kreditt_kjoring.jobb' in d) > 0 then return; end if;
  if (length(d) - length(replace(d, a, ''))) / length(a) <> 1 then raise exception 'fant ikke stedet i kreditt_helse'; end if;
  execute replace(d, a, 'and (status is not null or startet < now() - interval ''50 minutes'')
             and not exists (select 1 from kreditt_kjoring k2 where k2.jobb = kreditt_kjoring.jobb and k2.status = ''ok''
                              and k2.startet > kreditt_kjoring.startet and k2.startet < kreditt_kjoring.startet + interval ''45 minutes'') loop');
end $do$;
