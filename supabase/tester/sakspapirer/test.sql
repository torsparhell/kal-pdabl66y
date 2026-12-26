do $$
declare k text; n text := repeat('n', 48); l jsonb;
begin
  assert public.papirer_liste(n) is null and public.papirer_liste(null) is null, 'ingen nøkkel registrert';
  assert not public.papirer_registrer(repeat('a', 64), n), 'ingen kode er åpen';
  k := public.papirer_apne(); assert k ~ '^[0-9a-f]{64}$';
  assert not public.papirer_registrer(repeat('a', 64), n), 'feil kode'; assert not public.papirer_registrer(k, 'kort'), 'kort nøkkel';
  assert public.papirer_registrer(k, n), 'riktig kode'; assert not public.papirer_registrer(k, repeat('m', 48)), 'koden virker én gang';
  assert public.papirer_liste(repeat('m', 48)) is null and public.papirer_fil(repeat('m', 48), '00000000-0000-4000-8000-000000000001') is null, 'feil nøkkel';
  l := public.papirer_liste(n); assert jsonb_array_length(l) = 3, l::text;
  assert l->0 = '{"id":"00000000-0000-4000-8000-000000000001","organ":"Styret, Prøvelaget","dato":"2026-11-05","filnavn":"sak.pdf","merke":"f-abc","bytes":7,"tekst":false}', l::text;
  assert l->1->>'organ' is null and l->1->>'merke' = 't-' || md5('Blåbær') and (l->1->>'bytes')::int = 8, l::text;
  assert l::text !~ 'innhold|2026/', 'verken innhold eller sti i lista';
  assert public.papirer_fil(n, '00000000-0000-4000-8000-000000000001') = '{"sti":"2026/a/sak.pdf","tekst":null}';
  assert public.papirer_fil(n, '00000000-0000-4000-8000-000000000002')->>'tekst' = 'Blåbær'; assert public.papirer_fil(n, '00000000-0000-4000-8000-000000000003') = '{}';
  k := public.papirer_apne(); assert public.papirer_liste(n) is not null, 'ny kode stenger ikke den gamle nøkkelen';
  update public.papirer_tilgang set kode_til = now() - interval '1 second'; assert not public.papirer_registrer(k, repeat('m', 48)), 'koden er gått ut';
  perform public.papirer_steng(); assert public.papirer_liste(n) is null, 'trukket tilbake';
  assert not has_function_privilege('anon', 'public.papirer_liste(text)', 'execute') and not has_function_privilege('authenticated', 'public.papirer_apne()', 'execute')
    and not has_function_privilege('anon', 'public.papirer_registrer(text,text)', 'execute') and not has_table_privilege('anon', 'public.papirer_tilgang', 'select'), 'lukket';
  assert has_function_privilege('service_role', 'public.papirer_fil(text,uuid)', 'execute');
end $$;
