-- Beredskap 22.12.2026: krasjrapporter tar imot rader uten innlogging. Vakta kopierte versjonsteksten og feltnavnene rett inn i
-- feiljakt_funn. Nå godtas bare de fire MetricKit-typene og versjoner som «1.2.3 (45)», og data som ikke er et objekt, stopper ikke vakta.
do $m$
declare d text; n int;
  kjente constant text := 'dt in (''crashDiagnostics'',''hangDiagnostics'',''diskWriteExceptionDiagnostics'',''cpuExceptionDiagnostics'')'
    || ' and (k.versjon is null or k.versjon ~ ''^[0-9][0-9.]{0,19}( \([0-9]{1,8}\))?$'')';
begin
  select pg_get_functiondef('public.feiljakt_vakt'::regproc) into d;
  n := (length(d) - length(replace(d, 'dt like ''%Diagnostics''', ''))) / length('dt like ''%Diagnostics''');
  if n <> 2 then raise exception 'Vakta er ikke som ventet (filter: %)', n; end if;
  d := replace(d, 'dt like ''%Diagnostics''', kjente);
  n := (length(d) - length(replace(d, 'jsonb_object_keys(k.data) dt', ''))) / length('jsonb_object_keys(k.data) dt');
  if n <> 2 then raise exception 'Vakta er ikke som ventet (nøkler: %)', n; end if;
  d := replace(d, 'jsonb_object_keys(k.data) dt', 'jsonb_object_keys(case when jsonb_typeof(k.data) = ''object'' then k.data else ''{}''::jsonb end) dt');
  d := replace(d, 'jsonb_object_keys(g.data) gt', 'jsonb_object_keys(case when jsonb_typeof(g.data) = ''object'' then g.data else ''{}''::jsonb end) gt');
  execute d;
end $m$;
