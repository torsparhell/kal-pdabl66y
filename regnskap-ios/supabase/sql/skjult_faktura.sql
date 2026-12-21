-- Ubetalte fakturaer skjult fra Oppfølging til saken er avklart (Tor 14.12.2026).
-- fiken.utestaende_json() hopper over fakturaene i denne tabellen.
-- Første rad: 10251 (Vy, gammel husleiefaktura 2025) er erstattet av 10262, som Vy godkjente 24.11.2026.
create table if not exists public.regnskap_skjult_faktura (
  invoice_id bigint primary key,
  grunn text not null,
  skjult_at timestamptz not null default now()
);
alter table public.regnskap_skjult_faktura enable row level security;
drop policy if exists owner_all on public.regnskap_skjult_faktura;
create policy owner_all on public.regnskap_skjult_faktura for all using (public.is_owner()) with check (public.is_owner());

-- fiken.utestaende_json() hopper over fakturaene i tabellen (hentet fra databasen 21.12.2026, så fila er fasit)
CREATE OR REPLACE FUNCTION fiken.utestaende_json()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
select coalesce(jsonb_agg(x order by x->>'forfall'), '[]') from (
 select to_jsonb(u) || jsonb_build_object(
  'rest', coalesce((s.data->'sale'->>'outstandingBalance')::numeric/100, u.belop),
  'kid', s.data->'sale'->>'kid',
  'sale_id', (s.data->'sale'->>'saleId')::bigint,
  'kunde_id', s.kunde_id,
  'epost', coalesce(nullif(s.data->'customer'->>'email',''),
     (select cp->>'email' from jsonb_array_elements(coalesce(s.data->'customer'->'contactPerson','[]')) cp
       where coalesce(cp->>'email','') <> '' and cp->>'email' not like 'kasserer' || chr(64) || '%' limit 1)),
  'orgnr', s.data->'customer'->>'organizationNumber',
  'sendt', (select jsonb_agg(d->>'date' order by d->>'date') from jsonb_array_elements(coalesce(s.data->'dispatches','[]')) d),
  'linjer', (select jsonb_agg(coalesce(nullif(l->>'description',''), l->>'productName')) from jsonb_array_elements(coalesce(s.linjer,'[]')) l),
  'bilag', (select jsonb_agg(jsonb_build_object('navn', a->>'filename', 'sti', '/filer/' || (a->>'uuid') || '/' || (a->>'filename')))
            from jsonb_array_elements(coalesce(s.data->'sale'->'saleAttachments','[]')) a),
  'tidligere', (select jsonb_build_object('antall', count(*),
        'betalt', count(*) filter (where (t.data->'sale'->>'outstandingBalance')::numeric = 0),
        'snitt_dager', round(avg(((t.data->'sale'->'salePayments'->0->>'date')::date - t.forfall)) filter (where jsonb_array_length(coalesce(t.data->'sale'->'salePayments','[]')) > 0)))
      from fiken.salg t where t.kunde_id = s.kunde_id and t.invoice_id <> u.invoice_id and t.utstedt < u.utstedt)
 ) x
 from fiken.utestaende u left join fiken.salg s using (invoice_id)
 where coalesce((s.data->'sale'->>'outstandingBalance')::numeric, 1) <> 0
   and not exists (select 1 from public.regnskap_skjult_faktura h where h.invoice_id = u.invoice_id)
) y(x);
$function$;

