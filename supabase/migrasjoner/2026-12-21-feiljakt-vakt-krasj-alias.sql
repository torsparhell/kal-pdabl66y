-- feiljakt_vakt() stoppet i punkt 4 (krasjrapporter): aliaset «t» kolliderte med variabelen t (column reference "t" is ambiguous).
-- Feilen kom med endringen 21.12.2026 og ville stoppet hele nattvakta fra natt til 22.12. Aliaset heter nå «dt». Ellers uendret.
-- Migreringen heter feiljakt_vakt_krasj_alias.
do $do$
declare def text := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure);
        gammel text := E'string_agg(distinct case t when ''crashDiagnostics''';
begin
  if position(gammel in def) = 0 then raise exception 'fant ikke krasj-spørringen i feiljakt_vakt'; end if;
  def := replace(def, gammel, E'string_agg(distinct case dt when ''crashDiagnostics''');
  def := replace(def, E'                    else t end, '', '') typer', E'                    else dt end, '', '') typer');
  def := replace(def, 'from krasjrapporter k, jsonb_object_keys(k.data) t', 'from krasjrapporter k, jsonb_object_keys(k.data) dt');
  def := replace(def, E'and t like ''%Diagnostics''', E'and dt like ''%Diagnostics''');
  execute def;
end $do$;
