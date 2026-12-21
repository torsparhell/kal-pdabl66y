-- Drift 22.12.2026 (feiljakt yt-supabase-2, «hva skriver fiken.les»): 31 MB til disk på 10 timer uten at noe var endret.
-- Årsaken (målt): «insert … on conflict do update … where <ulik>» LÅSER raden som finnes fra før, også når where sier at
-- ingenting er endret. Låsen skrives til disk med hele siden første gang etter hvert sjekkpunkt: 72 kB for én side fra Fiken
-- med 41 uendrede posteringer, og fiken.les leser ca. 27 slike sider i timen. Nå siles uendrede rader bort FØR insert
-- (not exists … is not distinct from …), så bare nye og endrede rader rører tabellen: 0 byte for den samme siden.
-- innboks og fakturaer må fortsatt få nytt rundenummer hver runde (det er slik «borte fra Fiken» oppdages), men «data»
-- skrives ikke på nytt når den er lik.
-- Gamle funksjonstekster: backup.config_arkiv, id 'funksjon-fiken.les…-for-2026-12-22-rett-oppsett-db'.

create or replace function fiken.les()
returns text language plpgsql security definer set search_path to '' as $function$
declare r record; v_json jsonb; v_sider int; i int; k record; v_req bigint; v_tok text;
begin
  for r in
    select f.*, h.status_code, h.content, h.headers, h.error_msg
      from fiken.foresporsel f join net._http_response h on h.id = f.req_id
     where not f.behandlet and f.endepunkt in ('salg','kontakter','kontoer','posteringer')
  loop
    if r.status_code = 429 or r.status_code is null then
      insert into fiken.ko(endepunkt, sti, side, forsok)
      select r.endepunkt, r.sti, r.side, 1 + coalesce((select max(forsok) from fiken.ko), 0)
       where (select count(*) from fiken.ko) < 200;
      update fiken.foresporsel set behandlet = true, status_kode = r.status_code, feil = 'prøver igjen' where req_id = r.req_id;
      continue;
    elsif r.status_code <> 200 then
      update fiken.foresporsel set behandlet = true, status_kode = r.status_code, feil = coalesce(r.error_msg, left(r.content, 300)) where req_id = r.req_id;
      continue;
    end if;
    v_json := r.content::jsonb;
    if r.endepunkt = 'salg' then
      insert into fiken.salg(invoice_id, fakturanr, kunde, kunde_id, utstedt, forfall, belop, netto, tekst, oppgjort, linjer, sist_sett_runde, data)
      select n.invoice_id, n.fakturanr, n.kunde, n.kunde_id, n.utstedt, n.forfall, n.belop, n.netto, n.tekst, n.oppgjort, n.linjer, r.runde, n.data
        from (select (d->>'invoiceId')::bigint invoice_id, (d->>'invoiceNumber')::int fakturanr, d->'customer'->>'name' kunde,
                     (d->'customer'->>'contactId')::bigint kunde_id, (d->>'issueDate')::date utstedt, (d->>'dueDate')::date forfall,
                     (d->>'grossInNok')::numeric/100 belop, (d->>'netInNok')::numeric/100 netto,
                     d->>'invoiceText' tekst, (d->>'settled')::boolean oppgjort, d->'lines' linjer, d as data
                from jsonb_array_elements(v_json) d) n
       where not exists (select 1 from fiken.salg g where g.invoice_id = n.invoice_id
               and (g.fakturanr, g.kunde, g.kunde_id, g.utstedt, g.forfall, g.belop, g.netto, g.tekst, g.oppgjort, g.linjer, g.data)
                   is not distinct from (n.fakturanr, n.kunde, n.kunde_id, n.utstedt, n.forfall, n.belop, n.netto, n.tekst, n.oppgjort, n.linjer, n.data))
      on conflict (invoice_id) do update set fakturanr=excluded.fakturanr, kunde=excluded.kunde, kunde_id=excluded.kunde_id,
         utstedt=excluded.utstedt, forfall=excluded.forfall, belop=excluded.belop, netto=excluded.netto, tekst=excluded.tekst,
         oppgjort=excluded.oppgjort, linjer=excluded.linjer, sist_sett_runde=excluded.sist_sett_runde, data=excluded.data
       where (fiken.salg.fakturanr, fiken.salg.kunde, fiken.salg.kunde_id, fiken.salg.utstedt, fiken.salg.forfall, fiken.salg.belop, fiken.salg.netto, fiken.salg.tekst, fiken.salg.oppgjort, fiken.salg.linjer, fiken.salg.data)
         is distinct from (excluded.fakturanr, excluded.kunde, excluded.kunde_id, excluded.utstedt, excluded.forfall, excluded.belop, excluded.netto, excluded.tekst, excluded.oppgjort, excluded.linjer, excluded.data);
    elsif r.endepunkt = 'kontakter' then
      insert into fiken.kontakter(contact_id, navn, orgnr, epost, kunde, leverandor, inaktiv, sist_sett_runde, data)
      select n.contact_id, n.navn, n.orgnr, n.epost, n.kunde, n.leverandor, n.inaktiv, r.runde, n.data
        from (select (d->>'contactId')::bigint contact_id, d->>'name' navn, d->>'organizationNumber' orgnr, d->>'email' epost,
                     coalesce((d->>'customer')::boolean,false) kunde, coalesce((d->>'supplier')::boolean,false) leverandor,
                     coalesce((d->>'inactive')::boolean,false) inaktiv, d as data
                from jsonb_array_elements(v_json) d) n
       where not exists (select 1 from fiken.kontakter g where g.contact_id = n.contact_id
               and (g.navn, g.orgnr, g.epost, g.kunde, g.leverandor, g.inaktiv, g.data)
                   is not distinct from (n.navn, n.orgnr, n.epost, n.kunde, n.leverandor, n.inaktiv, n.data))
      on conflict (contact_id) do update set navn=excluded.navn, orgnr=excluded.orgnr, epost=excluded.epost, kunde=excluded.kunde,
         leverandor=excluded.leverandor, inaktiv=excluded.inaktiv, sist_sett_runde=excluded.sist_sett_runde, data=excluded.data
       where (fiken.kontakter.navn, fiken.kontakter.orgnr, fiken.kontakter.epost, fiken.kontakter.kunde, fiken.kontakter.leverandor, fiken.kontakter.inaktiv, fiken.kontakter.data)
         is distinct from (excluded.navn, excluded.orgnr, excluded.epost, excluded.kunde, excluded.leverandor, excluded.inaktiv, excluded.data);
    elsif r.endepunkt = 'kontoer' then
      insert into fiken.kontoer(kode, navn, sist_sett_runde)
      select n.kode, n.navn, r.runde
        from (select d->>'code' kode, d->>'name' navn from jsonb_array_elements(v_json) d) n
       where not exists (select 1 from fiken.kontoer g where g.kode = n.kode and g.navn is not distinct from n.navn)
      on conflict (kode) do update set navn=excluded.navn, sist_sett_runde=excluded.sist_sett_runde
       where fiken.kontoer.navn is distinct from excluded.navn;
    elsif r.endepunkt = 'posteringer' then
      insert into fiken.posteringer(journal_entry_id, dato, tekst, type, bank_konto, belop, vedlegg, sist_sett_runde, data)
      select n.journal_entry_id, n.dato, n.tekst, n.type, n.bank_konto, n.belop, n.vedlegg, r.runde, n.data
        from (select (d->>'journalEntryId')::bigint journal_entry_id, (d->>'date')::date dato, d->>'description' tekst, d->>'transactionType' as type,
                     (select l->>'account' from jsonb_array_elements(d->'lines') l where l->>'account' like '19%' limit 1) bank_konto,
                     (select (l->>'amount')::numeric/100 from jsonb_array_elements(d->'lines') l where l->>'account' like '19%' limit 1) belop,
                     jsonb_array_length(coalesce(d->'attachments','[]')) vedlegg, d as data
                from jsonb_array_elements(v_json) d
               where not coalesce((d->>'deleted')::boolean, false)) n
       where not exists (select 1 from fiken.posteringer g where g.journal_entry_id = n.journal_entry_id
               and (g.dato, g.tekst, g.type, g.bank_konto, g.belop, g.vedlegg, g.data)
                   is not distinct from (n.dato, n.tekst, n.type, n.bank_konto, n.belop, n.vedlegg, n.data))
      on conflict (journal_entry_id) do update set dato=excluded.dato, tekst=excluded.tekst, type=excluded.type, bank_konto=excluded.bank_konto,
         belop=excluded.belop, vedlegg=excluded.vedlegg, sist_sett_runde=excluded.sist_sett_runde, data=excluded.data
       where (fiken.posteringer.dato, fiken.posteringer.tekst, fiken.posteringer.type, fiken.posteringer.bank_konto, fiken.posteringer.belop, fiken.posteringer.vedlegg, fiken.posteringer.data)
         is distinct from (excluded.dato, excluded.tekst, excluded.type, excluded.bank_konto, excluded.belop, excluded.vedlegg, excluded.data);
    end if;
    v_sider := coalesce((r.headers->>'fiken-api-page-count')::int, 1);
    if r.side = 0 and v_sider > 1 then
      insert into fiken.ko(endepunkt, sti, side) select r.endepunkt, r.sti, g from generate_series(1, least(v_sider - 1, 60)) g;
    end if;
    update fiken.foresporsel set behandlet = true, status_kode = 200 where req_id = r.req_id;
  end loop;

  perform fiken.les_grunn();

  if not exists (select 1 from fiken.foresporsel where not behandlet) then
    select * into k from fiken.ko order by id limit 1;
    if found then
      delete from fiken.ko where id = k.id;
      if k.forsok < 8 then
        select decrypted_secret into v_tok from vault.decrypted_secrets where name = 'fiken_api_token';
        v_req := net.http_get(url := 'https:/'||'/api.fiken.no/api/v2/companies/lokomotivpersonalets-forening-oslo/' || k.sti
                   || case when k.sti like '%?%' then '&' else '?' end || 'page=' || k.side,
                 headers := jsonb_build_object('Authorization','Bearer '||v_tok), timeout_milliseconds := 30000);
        insert into fiken.foresporsel(req_id, runde, endepunkt, sti, side) values (v_req, null, k.endepunkt, k.sti, k.side);
      end if;
    end if;
  end if;
  return 'ok';
end $function$;

create or replace function fiken.les_grunn()
returns text language plpgsql security definer set search_path to '' as $function$
declare r record; v_json jsonb; v_sider int; i int; v_runde record; v_ant int := 0;
begin
  for r in
    select f.*, h.status_code, h.content, h.headers, h.error_msg, h.timed_out
      from fiken.foresporsel f join net._http_response h on h.id = f.req_id
     where not f.behandlet
     order by f.req_id
  loop
    v_ant := v_ant + 1;
    if r.status_code is distinct from 200 then
      update fiken.foresporsel set behandlet = true, status_kode = r.status_code,
             feil = coalesce(r.error_msg, left(r.content, 500)) where req_id = r.req_id;
      continue;
    end if;
    v_json := r.content::jsonb;

    if r.endepunkt = 'innboks' then
      -- rundenummeret må skrives hver runde (slik oppdages bilag som er borte fra Fiken); «data» bare når den er endret
      insert into fiken.innboks(document_id, navn, beskrivelse, filnavn, opprettet, url, ubrukt, sist_sett_runde, borte_siden, data)
      select (d->>'documentId')::bigint, d->>'name', d->>'description', d->>'filename', (d->>'createdAt')::timestamptz,
             d->>'documentUrlWithFikenNormalUserCredentials', true, r.runde, null, d
        from jsonb_array_elements(v_json) d
      on conflict (document_id) do update set navn = excluded.navn, beskrivelse = excluded.beskrivelse,
             ubrukt = true, sist_sett_runde = excluded.sist_sett_runde, borte_siden = null,
             data = case when fiken.innboks.data is distinct from excluded.data then excluded.data else fiken.innboks.data end
       where (fiken.innboks.navn, fiken.innboks.beskrivelse, fiken.innboks.ubrukt, fiken.innboks.sist_sett_runde, fiken.innboks.borte_siden, fiken.innboks.data)
         is distinct from (excluded.navn, excluded.beskrivelse, true, excluded.sist_sett_runde, null::timestamptz, excluded.data);

    elsif r.endepunkt = 'kjop' then
      insert into fiken.kjop(purchase_id, nummer, dato, forfall, leverandor, belop, betalt, oppgjort, beskrivelse, sist_sett_runde, data)
      select n.purchase_id, n.nummer, n.dato, n.forfall, n.leverandor, n.belop, n.betalt, n.oppgjort, n.beskrivelse, r.runde, n.data
        from (select (d->>'purchaseId')::bigint purchase_id, d->>'identifier' nummer, (d->>'date')::date dato, (d->>'dueDate')::date forfall,
                     coalesce(d->'supplier'->>'name', d->>'kind') leverandor,
                     (select sum(coalesce((l->>'netPrice')::numeric,0) + coalesce((l->>'vat')::numeric,0)) from jsonb_array_elements(d->'lines') l) / 100 belop,
                     (d->>'paid')::boolean betalt, (d->>'settled')::boolean oppgjort,
                     (select string_agg(l->>'description', '; ') from jsonb_array_elements(d->'lines') l) beskrivelse, d as data
                from jsonb_array_elements(v_json) d
               where not coalesce((d->>'deleted')::boolean, false)) n
       where not exists (select 1 from fiken.kjop g where g.purchase_id = n.purchase_id
               and (g.nummer, g.dato, g.forfall, g.leverandor, g.belop, g.betalt, g.oppgjort, g.beskrivelse, g.data)
                   is not distinct from (n.nummer, n.dato, n.forfall, n.leverandor, n.belop, n.betalt, n.oppgjort, n.beskrivelse, n.data))
      on conflict (purchase_id) do update set nummer = excluded.nummer, dato = excluded.dato, forfall = excluded.forfall,
             leverandor = excluded.leverandor, belop = excluded.belop, betalt = excluded.betalt, oppgjort = excluded.oppgjort,
             beskrivelse = excluded.beskrivelse, sist_sett_runde = excluded.sist_sett_runde, data = excluded.data
       where (fiken.kjop.nummer, fiken.kjop.dato, fiken.kjop.forfall, fiken.kjop.leverandor, fiken.kjop.belop, fiken.kjop.betalt, fiken.kjop.oppgjort, fiken.kjop.beskrivelse, fiken.kjop.data)
         is distinct from (excluded.nummer, excluded.dato, excluded.forfall, excluded.leverandor, excluded.belop, excluded.betalt, excluded.oppgjort, excluded.beskrivelse, excluded.data);

    elsif r.endepunkt = 'fakturaer' then
      -- som innboks: rundenummeret må skrives hver runde (slik oppdages fakturaer som er oppgjort); «data» bare når den er endret
      insert into fiken.fakturaer(invoice_id, fakturanr, kunde, utstedt, forfall, belop, tekst, oppgjort, oppgjort_sett, sist_sett_runde, data)
      select (d->>'invoiceId')::bigint, (d->>'invoiceNumber')::int, d->'customer'->>'name', (d->>'issueDate')::date,
             (d->>'dueDate')::date, (d->>'grossInNok')::numeric / 100, d->>'invoiceText', false, null, r.runde, d
        from jsonb_array_elements(v_json) d
      on conflict (invoice_id) do update set kunde = excluded.kunde, forfall = excluded.forfall, belop = excluded.belop,
             tekst = excluded.tekst, oppgjort = false, oppgjort_sett = null, sist_sett_runde = excluded.sist_sett_runde,
             data = case when fiken.fakturaer.data is distinct from excluded.data then excluded.data else fiken.fakturaer.data end
       where (fiken.fakturaer.kunde, fiken.fakturaer.forfall, fiken.fakturaer.belop, fiken.fakturaer.tekst, fiken.fakturaer.oppgjort, fiken.fakturaer.oppgjort_sett, fiken.fakturaer.sist_sett_runde, fiken.fakturaer.data)
         is distinct from (excluded.kunde, excluded.forfall, excluded.belop, excluded.tekst, false, null::timestamptz, excluded.sist_sett_runde, excluded.data);

    elsif r.endepunkt = 'bankkontoer' then
      insert into fiken.bankkontoer(bank_account_id, navn, kontokode, kontonr, avstemt_saldo, avstemt_dato, inaktiv, sist_sett_runde, data)
      select n.bank_account_id, n.navn, n.kontokode, n.kontonr, n.avstemt_saldo, n.avstemt_dato, n.inaktiv, r.runde, n.data
        from (select (d->>'bankAccountId')::bigint bank_account_id, d->>'name' navn, d->>'accountCode' kontokode, d->>'bankAccountNumber' kontonr,
                     (d->>'reconciledBalance')::numeric / 100 avstemt_saldo, (d->>'reconciledDate')::date avstemt_dato,
                     (d->>'inactive')::boolean inaktiv, d as data
                from jsonb_array_elements(v_json) d) n
       where not exists (select 1 from fiken.bankkontoer g where g.bank_account_id = n.bank_account_id
               and (g.navn, g.avstemt_saldo, g.avstemt_dato, g.inaktiv, g.data)
                   is not distinct from (n.navn, n.avstemt_saldo, n.avstemt_dato, n.inaktiv, n.data))
      on conflict (bank_account_id) do update set navn = excluded.navn, avstemt_saldo = excluded.avstemt_saldo,
             avstemt_dato = excluded.avstemt_dato, inaktiv = excluded.inaktiv, sist_sett_runde = excluded.sist_sett_runde, data = excluded.data
       where (fiken.bankkontoer.navn, fiken.bankkontoer.avstemt_saldo, fiken.bankkontoer.avstemt_dato, fiken.bankkontoer.inaktiv, fiken.bankkontoer.data)
         is distinct from (excluded.navn, excluded.avstemt_saldo, excluded.avstemt_dato, excluded.inaktiv, excluded.data);
    end if;

    -- flere sider: legg dem i kø fra side 0
    v_sider := coalesce((r.headers->>'fiken-api-page-count')::int, 1);
    if r.side = 0 and v_sider > 1 then
      for i in 1 .. least(v_sider - 1, 20) loop
        perform fiken.send(r.runde, r.endepunkt, r.sti, i);
      end loop;
    end if;

    update fiken.foresporsel set behandlet = true, status_kode = 200 where req_id = r.req_id;
  end loop;

  -- avslutt runder der alt er behandlet
  for v_runde in
    select ru.id,
           bool_and(f.status_kode = 200) as alt_ok,
           bool_and(f.status_kode = 200) filter (where f.endepunkt = 'innboks') as innboks_ok,
           bool_and(f.status_kode = 200) filter (where f.endepunkt = 'fakturaer') as fakt_ok
      from fiken.runde ru join fiken.foresporsel f on f.runde = ru.id
     where ru.status = 'pågår'
     group by ru.id
    having bool_and(f.behandlet)
  loop
    if v_runde.innboks_ok then
      update fiken.innboks set ubrukt = false, borte_siden = now()
       where ubrukt and coalesce(sist_sett_runde, 0) < v_runde.id;
    end if;
    if v_runde.fakt_ok then
      update fiken.fakturaer set oppgjort = true, oppgjort_sett = now()
       where not oppgjort and coalesce(sist_sett_runde, 0) < v_runde.id;
    end if;
    update fiken.runde set ferdig = now(), status = case when v_runde.alt_ok then 'ok' else 'feilet' end,
           merknad = (select string_agg(endepunkt || ' ' || coalesce(status_kode::text,'?') || ': ' || left(coalesce(feil,''),120), '; ')
                        from fiken.foresporsel where runde = v_runde.id and status_kode is distinct from 200)
     where id = v_runde.id;
  end loop;

  delete from fiken.runde where startet < now() - interval '14 days';
  return v_ant || ' svar lest';
end $function$;
