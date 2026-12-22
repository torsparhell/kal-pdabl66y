-- Kjøp som er slettet i Fiken, ble stående i speilet for alltid (kontroll 22.12.2026, feiljakt 2026-12-22-ko-regnskap-29).
-- Fiken tar dem bare ut av lista (purchases), og posteringene kommer med «deleted» eller blir borte. Funnet: et kjøp på 220 000 kr
-- (30.3.2026) som var slettet og ført på nytt, sto to ganger. Følger: kurs, «alt ført» og tilbakebetaling regnet med det slettede.
-- Nå: mangler et kjøp i to hele hentinger på rad (minst 30 min imellom), flyttes det til fiken.kjop_slettet.
-- Ingenting endres i Fiken. Gammel tekst: backup.config_arkiv «fn-fiken-les(_grunn)-ko-2026-12-22».
insert into backup.config_arkiv (id, tekst, oppdatert, version)
select 'fn-fiken-' || p.proname || '-ko-2026-12-22', pg_get_functiondef(p.oid), '2026-12-22', 1
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
 where n.nspname = 'fiken' and p.proname in ('les', 'les_grunn')
   and not exists (select 1 from backup.config_arkiv a where a.id = 'fn-fiken-' || p.proname || '-ko-2026-12-22');

alter table fiken.kjop add column if not exists borte_sett timestamptz;
create table if not exists fiken.kjop_slettet (
  purchase_id bigint primary key, slettet timestamptz not null default now(), kjop jsonb not null, posteringer jsonb
);
alter table fiken.kjop_slettet enable row level security;
revoke all on fiken.kjop_slettet from anon, authenticated;

create or replace function fiken.kjop_borte(p_runde bigint) returns int
language plpgsql set search_path to '' as $f$
declare v_fra date; v_sider int; v_svar int; v_ider bigint[]; v_borte bigint[]; v_tx text[]; v_je bigint[];
begin
  -- Bare en hel henting teller: alle sidene må være svart
  select min(substring(f.sti from 'dateGe=(\d{4}-\d{2}-\d{2})')::date), max(coalesce((h.headers->>'fiken-api-page-count')::int, 1)), count(distinct f.side)
    into v_fra, v_sider, v_svar
    from fiken.foresporsel f join net._http_response h on h.id = f.req_id
   where f.runde = p_runde and f.endepunkt = 'kjop' and f.status_kode = 200;
  if v_fra is null or v_svar < v_sider then return 0; end if;
  with svar as materialized (
    select h.content from fiken.foresporsel f join net._http_response h on h.id = f.req_id
     where f.runde = p_runde and f.endepunkt = 'kjop' and f.status_kode = 200)
  select array_agg((d->>'purchaseId')::bigint) into v_ider
    from svar cross join lateral jsonb_array_elements(svar.content::jsonb) d where not coalesce((d->>'deleted')::boolean, false);
  if coalesce(cardinality(v_ider), 0) = 0 then return 0; end if;

  update fiken.kjop set borte_sett = null where borte_sett is not null and purchase_id = any(v_ider);
  select array_agg(purchase_id), array_agg(data->>'transactionId') into v_borte, v_tx
    from fiken.kjop where dato >= v_fra and borte_sett < now() - interval '30 minutes' and not (purchase_id = any(v_ider));
  update fiken.kjop set borte_sett = now() where dato >= v_fra and borte_sett is null and not (purchase_id = any(v_ider));
  -- Mange på en gang er mer sannsynlig en feil i svaret enn slettinger: ikke rør noe
  if coalesce(cardinality(v_borte), 0) = 0 or cardinality(v_borte) > 10 then return 0; end if;

  select coalesce(array_agg(journal_entry_id), '{}') into v_je from fiken.posteringer where data->>'transactionId' = any(v_tx);
  insert into fiken.kjop_slettet (purchase_id, kjop, posteringer)
  select k.purchase_id, to_jsonb(k), (select jsonb_agg(to_jsonb(p)) from fiken.posteringer p where p.data->>'transactionId' = k.data->>'transactionId')
    from fiken.kjop k where k.purchase_id = any(v_borte)
  on conflict (purchase_id) do nothing;
  delete from fiken.posteringer where journal_entry_id = any(v_je);
  delete from fiken.kjop where purchase_id = any(v_borte);
  -- Bilag som sto som «alt ført» på det slettede kjøpet, skal vurderes på nytt – ellers var kvitteringen skjult uten å være ført
  update public.regnskap_vedlegg_vurdering set fort_postering = null, fort_grunn = null where fort_postering = any(v_borte || v_je);
  update public.regnskap_innboks_forklaring set fest_kjop_id = null, auto = null where fest_kjop_id = any(v_borte);
  update public.regnskap_innboks_forklaring set fest_bilag_id = null, fest_bilag = null, auto = null where fest_bilag_id = any(v_je);
  delete from public.regnskap_festet where mal in (select 'kjop:' || x from unnest(v_borte) x union all select 'bilag:' || x from unnest(v_je) x);
  delete from fiken.kjop_vedlegg_hash where purchase_id = any(v_borte);
  perform public.regnskap_koble_merk();
  return cardinality(v_borte);
end $f$;
revoke all on function fiken.kjop_borte(bigint) from public, anon, authenticated;

do $do$
declare d text; ny text;
begin
  d := pg_get_functiondef('fiken.les_grunn()'::regprocedure);
  if d not like '%kjop_borte%' then
    ny := replace(d, E'filter (where f.endepunkt = ''fakturaer'') as fakt_ok',
                     E'filter (where f.endepunkt = ''fakturaer'') as fakt_ok,\n           bool_and(f.status_kode = 200) filter (where f.endepunkt = ''kjop'') as kjop_ok');
    if ny = d then raise exception 'les_grunn: fant ikke fakt_ok'; end if;
    d := ny;
    ny := replace(d, E'    update fiken.runde set ferdig = now(), status = case when v_runde.alt_ok',
                     E'    if v_runde.kjop_ok then\n'
                  || E'      -- Kjøp som er slettet i Fiken (2026-12-22-ko-regnskap-29). En feil her stopper aldri synken.\n'
                  || E'      begin perform fiken.kjop_borte(v_runde.id);\n'
                  || E'      exception when others then insert into public.cron_tikk_feil (del, feil) values (''fiken-kjop-borte'', left(sqlerrm, 500)); end;\n'
                  || E'    end if;\n'
                  || E'    update fiken.runde set ferdig = now(), status = case when v_runde.alt_ok');
    if ny = d then raise exception 'les_grunn: fant ikke avslutningen'; end if;
    execute ny;
  end if;
  -- Posteringer Fiken selv merker som slettet
  d := pg_get_functiondef('fiken.les()'::regprocedure);
  if d not like '%slettede posteringer%' then
    ny := replace(d, E'    elsif r.endepunkt = ''posteringer'' then\n',
                     E'    elsif r.endepunkt = ''posteringer'' then\n'
                  || E'      -- slettede posteringer ut av speilet (2026-12-22-ko-regnskap-29)\n'
                  || E'      delete from fiken.posteringer g using jsonb_array_elements(v_json) s\n'
                  || E'       where coalesce((s->>''deleted'')::boolean, false) and g.journal_entry_id = (s->>''journalEntryId'')::bigint;\n'
                  || E'      if found then perform public.regnskap_koble_merk(); end if;\n');
    if ny = d then raise exception 'les: fant ikke posteringer'; end if;
    execute ny;
  end if;
end $do$;
