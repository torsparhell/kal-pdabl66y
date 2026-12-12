-- Møter: indeks for arkivsøket (mote_arkiv_sok, brukt av «Claude følger med» / Edge-funksjonen mote-vakt).
-- Før: to_tsvector av hele teksten for alle saker, møter og dokumenter ved hvert søk (ca. 440 ms).
-- Nå: GIN-indeks på det samme uttrykket, så bare treffene leses. Svaret er det samme som før.
-- Kjørt 12.12.2026 med apply_migration (navn: mote_arkiv_sok_indeks).
--
-- Hvorfor uttrykksindeks og ikke lagret kolonne (generated/trigger):
-- backup.angre_sletting og backup.gjenopprett_tabell setter inn «select *» fra lagrede rader,
-- og Postgres nekter å sette inn verdier i generated-kolonner. En ekstra tsvector-kolonne ville
-- også gjort endringsloggen og øyeblikksbildene dobbelt så store. Indeksen gir samme fart uten det.
-- (mote_saker.sok er allerede en generated-kolonne – se merknaden i rapporten.)

-- Teksten som søkes i, én funksjon per tabell (samme tekst som funksjonen alltid har brukt).
create or replace function public.mote_arkiv_tekst_sak(sammendrag text, forslag text, vedtak text, utfall text, mine_notater text, tekst_md text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select concat_ws(E'\n', 'Kort: ' || sammendrag, 'Forslag: ' || forslag, 'Vedtak: ' || vedtak, 'Fra referatet: ' || utfall,
    'TORS NOTAT: ' || nullif(mine_notater, ''), left(tekst_md, 4000))
$$;

create or replace function public.mote_arkiv_tekst_mote(sammendrag text, mine_notater text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select concat_ws(E'\n', 'Sammendrag: ' || sammendrag, 'TORS NOTAT: ' || nullif(mine_notater, ''))
$$;

create or replace function public.mote_arkiv_tekst_dok(sammendrag text, tekst_md text)
returns text language sql immutable parallel safe set search_path = '' as $$
  select concat_ws(E'\n', 'Sammendrag: ' || sammendrag, left(tekst_md, 6000))
$$;

create index if not exists mote_saker_arkiv_sok_idx on public.mote_saker using gin
  (to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_sak(sammendrag, forslag, vedtak, utfall, mine_notater, tekst_md)));
create index if not exists mote_moter_arkiv_sok_idx on public.mote_moter using gin
  (to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_mote(sammendrag, mine_notater)));
create index if not exists mote_dokumenter_arkiv_sok_idx on public.mote_dokumenter using gin
  (to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_dok(sammendrag, tekst_md)));

-- Søket: hver del filtrerer med indeksuttrykket mot spørringen (beregnet én gang).
-- Opptakene (referat_sessions, Referat-appens tabell, noen få rader) søkes som før.
create or replace function public.mote_arkiv_sok(ord text[], unntatt uuid default null, n int default 8)
returns table(kilde text, id text, tittel text, organ text, dato timestamptz, tekst text, rang real)
language sql stable security definer set search_path = public as $$
  with q as materialized (
    select to_tsquery('norwegian', string_agg(quote_literal(lower(o)) || ':*', ' | ')) q
    from unnest(ord) o where length(o) >= 3
  ),
  rader as (
    select 'sak'::text kilde, s.id::text id, m.tittel || ' – sak ' || coalesce(s.nr,'') || ' ' || s.tittel tittel, m.organ, m.start dato,
      public.mote_arkiv_tekst_sak(s.sammendrag, s.forslag, s.vedtak, s.utfall, s.mine_notater, s.tekst_md) tekst,
      to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_sak(s.sammendrag, s.forslag, s.vedtak, s.utfall, s.mine_notater, s.tekst_md)) v
    from mote_saker s join mote_moter m on m.id = s.mote_id
    where (unntatt is null or s.mote_id <> unntatt)
      and to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_sak(s.sammendrag, s.forslag, s.vedtak, s.utfall, s.mine_notater, s.tekst_md)) @@ (select q from q)
    union all
    select 'møte', m.id::text, m.tittel, m.organ, m.start,
      public.mote_arkiv_tekst_mote(m.sammendrag, m.mine_notater),
      to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_mote(m.sammendrag, m.mine_notater))
    from mote_moter m
    where (unntatt is null or m.id <> unntatt)
      and to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_mote(m.sammendrag, m.mine_notater)) @@ (select q from q)
    union all
    select 'dokument', d.id::text, d.filnavn, m.organ, coalesce(d.mottatt, d.opprettet),
      public.mote_arkiv_tekst_dok(d.sammendrag, d.tekst_md),
      to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_dok(d.sammendrag, d.tekst_md))
    from mote_dokumenter d left join mote_moter m on m.id = d.mote_id
    where (unntatt is null or d.mote_id is distinct from unntatt)
      and to_tsvector('norwegian'::regconfig, public.mote_arkiv_tekst_dok(d.sammendrag, d.tekst_md)) @@ (select q from q)
    union all
    select 'opptak', r.id, coalesce(r.data->>'title','Opptak'), m.organ, (r.data->>'created')::timestamptz,
      left(r.data->'summary'->>'summary', 6000),
      to_tsvector('norwegian', left(r.data->'summary'->>'summary', 6000))
    from referat_sessions r left join mote_moter m on m.id::text = r.data->>'mote_id'
    where not coalesce(r.deleted,false) and r.data->'summary'->>'summary' is not null
      and (unntatt is null or r.data->>'mote_id' is distinct from unntatt::text)
      and to_tsvector('norwegian', left(r.data->'summary'->>'summary', 6000)) @@ (select q from q)
  )
  select r.kilde, r.id, r.tittel, r.organ, r.dato,
    ts_headline('norwegian', r.tekst, q.q, 'MaxWords=60, MinWords=20, MaxFragments=3, FragmentDelimiter=" … ", StartSel="", StopSel=""'),
    ts_rank(r.v, q.q)
  from rader r, q
  where r.tekst is not null
  order by 7 desc, r.dato desc nulls last
  limit n;
$$;
