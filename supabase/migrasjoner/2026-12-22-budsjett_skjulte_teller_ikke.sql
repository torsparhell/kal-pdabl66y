-- Feiljakt 2026-12-22-fe-budsjett-5: en skjult konto (kontoer.lukket) skal ikke telle i budsjettet og ikke vises til gjennomgang.
-- Før holdt «Skjul» kontoen bare ute av kontolista og bankhentingen; posteringene telte fortsatt.
-- Nå: skjult = utenfor budsjettet (som pa_budsjett = false) i posteringer, startsaldo, tellerne i oversikten og inntektshistorikken.
-- En overføring fra en åpen konto til en skjult konto er dermed ikke lenger «intern».
-- «Vis igjen» i appen tar kontoen inn igjen – ingenting slettes.
create or replace view budsjett.posteringer as
 SELECT t.id AS transaksjon_id,
    t.konto_id,
    t.dato,
    date_trunc('month'::text, t.dato::timestamp with time zone)::date AS maned,
    COALESCE(d.kategori_id, t.kategori_id) AS kategori_id,
    COALESCE(d.belop, t.belop) AS belop,
    k.type = 'kredittkort'::text AS er_kort,
    COALESCE(ok.pa_budsjett AND NOT ok.lukket, false) AS intern_overforing,
    t.overforing_konto_id,
    t.kilde
   FROM budsjett.transaksjoner t
     JOIN budsjett.kontoer k ON k.id = t.konto_id AND k.pa_budsjett AND NOT k.lukket
     LEFT JOIN budsjett.transaksjon_deler d ON d.transaksjon_id = t.id
     LEFT JOIN budsjett.kontoer ok ON ok.id = t.overforing_konto_id;

create or replace view budsjett.budsjettposteringer as
 SELECT p.transaksjon_id, p.konto_id, p.dato, p.maned, p.kategori_id, p.belop, p.er_kort, p.intern_overforing, p.overforing_konto_id, p.kilde
   FROM budsjett.posteringer p
  WHERE p.dato >= budsjett.startdato()
UNION ALL
 SELECT NULL::uuid AS transaksjon_id,
    k.id AS konto_id,
    budsjett.startdato() AS dato,
    date_trunc('month'::text, budsjett.startdato()::timestamp with time zone)::date AS maned,
    ( SELECT kategorier.id FROM budsjett.kategorier WHERE kategorier.spesial = 'inntekt'::text LIMIT 1) AS kategori_id,
    sum(t.belop) AS belop,
    false AS er_kort,
    false AS intern_overforing,
    NULL::uuid AS overforing_konto_id,
    'startsaldo'::text AS kilde
   FROM budsjett.transaksjoner t
     JOIN budsjett.kontoer k ON k.id = t.konto_id AND k.pa_budsjett AND NOT k.lukket AND k.type <> 'kredittkort'::text
  WHERE t.dato < budsjett.startdato()
  GROUP BY k.id
 HAVING sum(t.belop) <> 0::numeric;

-- Tellerne i oversikten og inntektshistorikken: samme regel. Funksjonene endres på stedet, så resten står urørt.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('budsjett.oversikt(date)'::regprocedure);
  n := replace(d, 'where k.pa_budsjett and t.kategori_id is null', 'where k.pa_budsjett and not k.lukket and t.kategori_id is null');
  n := replace(n, '(select count(*) from budsjett.transaksjoner t where not t.godkjent)',
                  '(select count(*) from budsjett.transaksjoner t join budsjett.kontoer k on k.id = t.konto_id where not t.godkjent and not k.lukket)');
  if n = d and d not like '%not k.lukket and t.kategori_id is null%' then raise exception 'oversikt: fant ikke teksten som skulle byttes'; end if;
  execute n;
  d := pg_get_functiondef('budsjett.historikk(integer)'::regprocedure);
  n := replace(d, 'and t.overforing_konto_id is null and ko.pa_budsjett', 'and t.overforing_konto_id is null and ko.pa_budsjett and not ko.lukket');
  if n = d and d not like '%ko.pa_budsjett and not ko.lukket%' then raise exception 'historikk: fant ikke teksten som skulle byttes'; end if;
  execute n;
end $$;
