do $$
declare a text := repeat('a', 32); b text := repeat('b', 32); c text := repeat('c', 32);
begin
  set local role service_role;
  assert not public.hjem_bil_meld_inn(a, 'x', 'k', 0) and not public.hjem_bil_meld_inn(a, 'x', 'k', null), 'lukket';
  assert public.hjem_bil_meld_inn(a, 'x', 'k', 2) and public.hjem_bil_meld_inn(b, 'x', 'k', 2), 'to får plass';
  assert not public.hjem_bil_meld_inn(c, 'x', 'k', 2), 'den tredje er for mye';
  assert public.hjem_bil_meld_inn(a, 'x', 'k', 2), 'en som er inne, er inne';
  assert (select count(*) from public.hjem_bil_skjermer) = 2;
  reset role;
  assert not has_function_privilege('authenticated', 'public.hjem_bil_meld_inn(text, text, text, integer)', 'execute') and not has_function_privilege('anon', 'public.hjem_bil_meld_inn(text, text, text, integer)', 'execute'), 'bare serveren';
end $$;
-- Appene skriver veggene, men ikke de to radene de bare leser
do $$
declare x text; nei int := 0;
begin
  perform set_config('request.jwt.claims', '{"sub": "00000000-0000-4000-8000-000000000001"}', true);
  set local role authenticated;
  insert into public.hjem_innstillinger (id, data) values ('hjem.prove.rn.vegg.x.Tor.borte', '{"v": []}') on conflict (id) do update set data = excluded.data;
  foreach x in array array['hjem.prove.rn', 'hjem.tillatt', 'claude-sjekk'] loop
    begin insert into public.hjem_innstillinger (id, data) values (x, '{"v": {}}'); exception when insufficient_privilege then nei := nei + 1; end;
  end loop;
  begin update public.hjem_innstillinger set id = 'hjem.tillatt'; exception when insufficient_privilege then nei := nei + 1; end;
  assert nei = 4, nei::text;
end $$;
