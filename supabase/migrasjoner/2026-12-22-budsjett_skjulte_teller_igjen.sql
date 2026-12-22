-- Kjørt 22.12.2026 kl. 08:14 som migrasjonen budsjett_skjulte_teller_igjen; lagt inn i repoet etterpå (ko-supabase).
-- Kommer ETTER 2026-12-22-budsjett_skjulte_teller_ikke.sql, selv om filnavnet sorteres før.
-- Tor 22.12.2026: gamle kjøp skal telle i budsjettallene selv om kontoen er skjult. Tilbakefører den delen av fe-budsjett-5.
-- «Skjul» holder fortsatt kontoen ute av kontolista, bankhentingen og Til gjennomgang (tellerne i oversikt()).
create or replace view budsjett.posteringer as
 SELECT t.id AS transaksjon_id, t.konto_id, t.dato,
    date_trunc('month'::text, t.dato::timestamp with time zone)::date AS maned,
    COALESCE(d.kategori_id, t.kategori_id) AS kategori_id,
    COALESCE(d.belop, t.belop) AS belop,
    k.type = 'kredittkort'::text AS er_kort,
    COALESCE(ok.pa_budsjett, false) AS intern_overforing,
    t.overforing_konto_id, t.kilde
   FROM budsjett.transaksjoner t
     JOIN budsjett.kontoer k ON k.id = t.konto_id AND k.pa_budsjett
     LEFT JOIN budsjett.transaksjon_deler d ON d.transaksjon_id = t.id
     LEFT JOIN budsjett.kontoer ok ON ok.id = t.overforing_konto_id;
create or replace view budsjett.budsjettposteringer as
 SELECT p.transaksjon_id, p.konto_id, p.dato, p.maned, p.kategori_id, p.belop, p.er_kort, p.intern_overforing, p.overforing_konto_id, p.kilde
   FROM budsjett.posteringer p WHERE p.dato >= budsjett.startdato()
UNION ALL
 SELECT NULL::uuid, k.id, budsjett.startdato(),
    date_trunc('month'::text, budsjett.startdato()::timestamp with time zone)::date,
    ( SELECT kategorier.id FROM budsjett.kategorier WHERE kategorier.spesial = 'inntekt'::text LIMIT 1),
    sum(t.belop), false, false, NULL::uuid, 'startsaldo'::text
   FROM budsjett.transaksjoner t
     JOIN budsjett.kontoer k ON k.id = t.konto_id AND k.pa_budsjett AND k.type <> 'kredittkort'::text
  WHERE t.dato < budsjett.startdato()
  GROUP BY k.id
 HAVING sum(t.belop) <> 0::numeric;
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('budsjett.historikk(integer)'::regprocedure);
  n := replace(d, 'ko.pa_budsjett and not ko.lukket', 'ko.pa_budsjett');
  if n = d then raise exception 'historikk: fant ikke teksten'; end if;
  execute n;
end $$;
