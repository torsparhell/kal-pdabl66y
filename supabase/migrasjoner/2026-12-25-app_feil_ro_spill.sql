-- Ro og Spill manglet i lista i feil_inn, så app_feil avviste alt de sendte, og meldingene ble borte (etter-ro-01, 25.12.2026).
-- Resten av regelen er uendret.
do $$
declare w text;
begin
  select with_check into w from pg_policies where schemaname = 'public' and tablename = 'app_feil' and policyname = 'feil_inn';
  if position('''ro''::text' in w) = 0 then w := replace(w, 'ARRAY[''gjoreliste''::text', 'ARRAY[''ro''::text, ''gjoreliste''::text'); end if;
  if position('''spill''::text' in w) = 0 then w := replace(w, 'ARRAY[''ro''::text', 'ARRAY[''spill''::text, ''ro''::text'); end if;
  if position('''ro''::text' in w) = 0 or position('''spill''::text' in w) = 0 then raise exception 'fant ikke lista i feil_inn'; end if;
  execute 'alter policy feil_inn on public.app_feil with check (' || w || ')';
end $$;
