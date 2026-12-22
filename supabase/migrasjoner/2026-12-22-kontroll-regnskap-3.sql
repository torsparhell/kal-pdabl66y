-- Kontroll runde tre av Regnskap (feiljakt 2026-12-22-ko-regnskap-49 til -53). Skriver ingenting i Fiken.
-- 49: er et ubetalt kjøp slettet i Fiken, ble regningsraden og gjøremålet «Godkjenn betalingen til …» stående. Nå strykes gjøremålet
--     og raden fjernes (den ligger i endringsloggen). En søknad som pekte på kjøpet, kommer tilbake i lista i stedet for å være skjult.
-- 50: over ti forsvunne kjøp på en gang røres fortsatt ikke, men det skrives i cron_tikk_feil (en gang i døgnet) i stedet for å ties om.
-- 51: regnskap_vipps_for_linje: to oppgjør med samme beløp innen fem dager kunne byttes om. Står utbetalingsnummeret i bankteksten,
--     teller bare det nummeret.
-- 52: regnskap_regning_for_kjop låser som regnskap_regning_ny, så to samtidige kall ikke gir to rader og to gjøremål. Beløpet i
--     gjøremålet skrives på norsk (1 250,00), ikke engelsk (1,250.00).
-- 53: regnskap_soknader: «Sv:» eller tomt emne talte som treff på et vilkårlig kjøp med samme beløp, og søknaden ble skjult.
-- Gamle funksjonstekster: backup.config_arkiv, id 'funksjon-<navn>-for-2026-12-22-kontroll-3'.
do $do$
declare d text; f text; a text; b text;
begin
  foreach f in array array['fiken.kjop_borte(bigint)','public.regnskap_regninger_sjekk()','public.regnskap_vipps_for_linje(numeric, date, text)',
      'public.regnskap_regning_for_kjop(bigint, text, numeric, date)','public.regnskap_regning_gjoremal(public.regnskap_regninger)','public.regnskap_soknader()'] loop
    insert into backup.config_arkiv (id, tekst, arkivert)
    select 'funksjon-' || f || '-for-2026-12-22-kontroll-3', pg_get_functiondef(f::regprocedure), now()
     where not exists (select 1 from backup.config_arkiv where id = 'funksjon-' || f || '-for-2026-12-22-kontroll-3');
  end loop;

  execute $f$
  create or replace function public.regnskap_regning_slettet() returns integer language plpgsql security definer set search_path to '' as $body$
  declare n int;
  begin
    -- Kjøpet er slettet i Fiken (fiken.kjop_slettet) og finnes ikke lenger: ingenting å betale
    update public.tasks t set dropped = true, stryk_grunn = 'Kjøpet er slettet i Fiken'
      from public.regnskap_regninger rg
     where rg.oppgave_id = t.id and not coalesce(t.done, false) and not coalesce(t.dropped, false)
       and exists (select 1 from fiken.kjop_slettet s where s.purchase_id = rg.kjop_id)
       and not exists (select 1 from fiken.kjop k where k.purchase_id = rg.kjop_id);
    delete from public.regnskap_regninger rg
     where exists (select 1 from fiken.kjop_slettet s where s.purchase_id = rg.kjop_id)
       and not exists (select 1 from fiken.kjop k where k.purchase_id = rg.kjop_id);
    get diagnostics n = row_count;
    update public.regnskap_soknad so set kjop_id = null, utkast_id = null, registrert_at = null
     where exists (select 1 from fiken.kjop_slettet s where s.purchase_id = so.kjop_id)
       and not exists (select 1 from fiken.kjop k where k.purchase_id = so.kjop_id);
    return n;
  end $body$ $f$;
  revoke all on function public.regnskap_regning_slettet() from public, anon, authenticated;

  -- 49 + 50
  d := pg_get_functiondef('fiken.kjop_borte(bigint)'::regprocedure);
  a := 'if coalesce(cardinality(v_borte), 0) = 0 or cardinality(v_borte) > 10 then return 0; end if;';
  b := $x$if cardinality(v_borte) > 10 and not exists (select 1 from public.cron_tikk_feil where del = 'fiken-kjop-borte' and tid > now() - interval '1 day') then
    insert into public.cron_tikk_feil (del, feil) values ('fiken-kjop-borte', cardinality(v_borte) || ' kjøp er borte fra svaret fra Fiken – ingenting er fjernet');
  end if;
  $x$ || a;
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'kjop_borte: fant ikke grensen'; end if;
  d := replace(d, a, b);
  a := 'delete from fiken.kjop where purchase_id = any(v_borte);';
  if (length(d) - length(replace(d, a, ''))) <> length(a) then raise exception 'kjop_borte: fant ikke slettingen'; end if;
  execute replace(d, a, a || E'\n  perform public.regnskap_regning_slettet();  -- ko-regnskap-49');

  d := pg_get_functiondef('public.regnskap_regninger_sjekk()'::regprocedure);
  a := '-- Betalt eller sendt til banken: gjøremålet er gjort';
  if position(a in d) = 0 then raise exception 'regninger_sjekk: fant ikke stedet'; end if;
  execute replace(d, a, 'perform public.regnskap_regning_slettet();' || E'\n  ' || a);

  -- 51
  d := pg_get_functiondef('public.regnskap_vipps_for_linje(numeric, date, text)'::regprocedure);
  a := $x$where (coalesce(p_tekst,'') ~ ('Utb\.?\s*' || v.utbetalingsnr::text) and v.netto = p_belop)
       or (v.netto = p_belop and abs(v.utbetalt - p_dato) <= 5)$x$;
  if position(a in d) = 0 then raise exception 'vipps_for_linje: fant ikke vilkåret'; end if;
  execute replace(d, a, $x$where v.netto = p_belop
      and case when p_tekst ~ 'Utb\.?\s*\d' then (regexp_match(p_tekst, 'Utb\.?\s*(\d+)'))[1] = v.utbetalingsnr::text
               else abs(v.utbetalt - p_dato) <= 5 end$x$);

  -- 52
  d := pg_get_functiondef('public.regnskap_regning_for_kjop(bigint, text, numeric, date)'::regprocedure);
  a := 'select id into r from regnskap_regninger where kjop_id = p_kjop';
  if position(a in d) = 0 then raise exception 'regning_for_kjop: fant ikke oppslaget'; end if;
  execute replace(d, a, $x$perform pg_advisory_xact_lock(hashtext('regnskap_regning_ny:' || p_kjop));$x$ || E'\n  ' || a);
  d := pg_get_functiondef('public.regnskap_regning_gjoremal(public.regnskap_regninger)'::regprocedure);
  a := $x$to_char(r.belop, 'FM999G999G990D00')$x$;
  if position(a in d) = 0 then raise exception 'regning_gjoremal: fant ikke beløpet'; end if;
  execute replace(d, a, $x$translate(to_char(r.belop, 'FM999G999G990D00'), ',.', ' ,')$x$);

  -- 53
  d := pg_get_functiondef('public.regnskap_soknader()'::regprocedure);
  a := $x$and (k.data::text ilike '%' || split_part(s.emne, ' ', 1) || '%'
          or k.data::text ilike '%' || regexp_replace(s.person, '^.* ', '') || '%')$x$;
  if position(a in d) = 0 then raise exception 'soknader: fant ikke vilkåret'; end if;
  execute replace(d, a, $x$and ((length(split_part(regexp_replace(s.emne, '^\s*((re|sv|svar|vs|fw|fwd)\s*:\s*)+', '', 'i'), ' ', 1)) >= 5
           and k.data::text ilike '%' || split_part(regexp_replace(s.emne, '^\s*((re|sv|svar|vs|fw|fwd)\s*:\s*)+', '', 'i'), ' ', 1) || '%'
           and not exists (select 1 from public.regnskap_soknad o where o.message_id <> s.message_id and o.kjop_id is null and o.belop = s.belop))
          or (length(regexp_replace(btrim(s.person), '^.* ', '')) >= 3 and k.data::text ilike '%' || regexp_replace(btrim(s.person), '^.* ', '') || '%'))$x$);
end $do$;
