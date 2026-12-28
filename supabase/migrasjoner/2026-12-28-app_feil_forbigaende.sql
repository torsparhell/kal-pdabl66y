-- Forbigående feil (nettbrudd, tidsavbrudd) merkes uten Claude, unntatt når de går igjen 3 dager på 7 døgn (Tor 27.12.2026).
-- Funksjonene lå bare i databasen; her er de slik de gjelder fra 28.12.2026.
-- Rettet 28.12.2026: «Feil på serveren» alene er Budsjetts tekst for 500, en ekte feil, og regnes ikke lenger som forbigående.
-- Windows-Budsjett bruker samme tekst for alt fra 500 og opp, så 502–504 kjennes igjen på koden i detaljene.
-- Gammel versjon: backup.funksjoner, tatt 28.12.2026.

create or replace function public.app_feil_er_forbigaende(m text)
returns boolean
language sql
immutable
as $function$
  select coalesce(m, '') ~* '(svarte ikke i tide|feilkode -10(01|04|05|09)|tok for lang tid|tidsavbrudd|timed out|mistet nettverksforbindelsen|forbindelsen brøt|ingen nettforbindelse|network connection was lost|offline|svarte 50[234]|bad gateway|^\s*avbrutt\.?\s*$|: avbrutt\.?\s*$)'
$function$;

create or replace function public.app_feil_er_forbigaende(m text, d jsonb)
returns boolean
language sql
immutable
as $function$
  select public.app_feil_er_forbigaende(m)
      or (coalesce(m, '') ~* 'feil på serveren' and coalesce(d::text, '') ~* '(\(feil |kode )50[234]\M')
$function$;

create or replace function public.app_feil_forbigaende_rydd()
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'pg_temp'
as $function$
declare n_rydd int; n_igjen int;
begin
  -- Stadig tilbakevendende = samme app og sted med forbigående feil på 3 ulike dager siste 7 døgn: da får Claude se den.
  with gjentatt as (
    select app, sted from app_feil
    where fra_eier and tid > now() - interval '7 days' and app_feil_er_forbigaende(melding, detaljer)
    group by app, sted having count(distinct (tid at time zone 'Europe/Oslo')::date) >= 3
  )
  update app_feil f set behandlet = now(),
    behandling = 'forbigående (automatisk, uten Claude): nettbrudd eller tidsavbrudd som ikke går igjen'
  where f.behandlet is null and f.fra_eier and app_feil_er_forbigaende(f.melding, f.detaljer)
    and not exists (select 1 from gjentatt g where g.app is not distinct from f.app and g.sted is not distinct from f.sted);
  get diagnostics n_rydd = row_count;
  select count(*) into n_igjen from app_feil where behandlet is null and fra_eier;
  return jsonb_build_object('ryddet', n_rydd, 'igjen', n_igjen);
end $function$;

revoke all on function public.app_feil_er_forbigaende(text) from public, anon, authenticated;
revoke all on function public.app_feil_er_forbigaende(text, jsonb) from public, anon, authenticated;
revoke all on function public.app_feil_forbigaende_rydd() from public, anon, authenticated;
grant execute on function public.app_feil_er_forbigaende(text) to service_role;
grant execute on function public.app_feil_er_forbigaende(text, jsonb) to service_role;
grant execute on function public.app_feil_forbigaende_rydd() to service_role;
