create function pg_temp.lik(n text, a text, b text) returns void language plpgsql as $$ begin if a is distinct from b then raise exception '%: fikk %, ventet %', n, a, b; end if; end $$;
create function pg_temp.valg(v jsonb) returns void language sql as $$ insert into public.hjem_innstillinger values ('hjem.prove.rn.ki', jsonb_build_object('v', v), now()) on conflict (id) do update set data = excluded.data $$;
do $$ declare s jsonb; k bigint; begin
  -- Av til han slår den på
  perform pg_temp.lik('av fra start', public.hjem_ki_valg()->>'paa', 'false');
  perform pg_temp.lik('ingen kjøring når den er av', public.hjem_regi_tikk('2026-12-28 06:03+01')::text, '0');
  perform pg_temp.lik('av: ikke lov', public.hjem_ki_start('regi')->>'grunn', 'av');
  -- Tull i raden gjør ingenting galt
  perform pg_temp.valg('{"paa":"ja","modell":"gpt","tider":["25:00","06:00","6:00","06:00",null]}');
  perform pg_temp.lik('bare et ekte ja', public.hjem_ki_valg()->>'paa', 'false');
  perform pg_temp.lik('ukjent modell blir Haiku', public.hjem_ki_valg()->>'modell', 'claude-haiku-5-5');
  perform pg_temp.lik('bare gyldige tider', public.hjem_ki_valg()->>'tider', '["06:00"]');
  -- Én gang per klokkeslett
  perform pg_temp.valg('{"paa":true,"modell":"claude-sonnet-5-6","tider":["06:00","15:00","23:55"]}');
  perform pg_temp.lik('for tidlig', public.hjem_regi_tikk('2026-12-28 05:59+01')::text, '0');
  perform pg_temp.lik('klokka seks', public.hjem_regi_tikk('2026-12-28 06:00+01')::text, '1');
  perform pg_temp.lik('ikke igjen', (public.hjem_regi_tikk('2026-12-28 06:01+01') + public.hjem_regi_tikk('2026-12-28 06:19+01'))::text, '0');
  perform pg_temp.lik('for sent', public.hjem_regi_tikk('2026-12-28 15:21+01')::text, '0');
  perform pg_temp.lik('neste dag', public.hjem_regi_tikk('2026-12-29 06:00+01')::text, '1');
  perform pg_temp.lik('over midnatt', public.hjem_regi_tikk('2026-12-29 00:05+01')::text, '1');
  perform pg_temp.lik('hører til dagen før', (select dag::text from public.hjem_ki_kjoring where plan = '23:55'), '2026-12-28');
  perform pg_temp.lik('sommertid', public.hjem_regi_tikk('2027-07-01 04:00+00')::text, '1');
  perform pg_temp.lik('fire sendt', (select count(*)::text from backup.sendt where tjeneste = 'hjem-regi'), '4');
  -- Start og ferdig
  select min(id) into k from public.hjem_ki_kjoring;
  insert into public.hjem_innstillinger values ('hjem.prove.rn.smart.kort', '{"v":{"tid":1}}', now());
  s := public.hjem_ki_start('regi', k);
  perform pg_temp.lik('Sonnet, uten tvang', (s - 'id' - 'brukt')::text, '{"lov":true,"modell":"claude-sonnet-5-6","tving":false,"tak":9,"meldt":{"tid":1}}'::jsonb::text);
  perform pg_temp.lik('samme kjøring to ganger', public.hjem_ki_start('regi', k)->>'grunn', 'brukt');
  perform public.hjem_ki_ferdig(k, '{"ok":false,"feil":"rart","regi":{"x":1}}');
  perform pg_temp.lik('feil lagrer ingen plan', (select count(*)::text from public.hjem_innstillinger where id like '%smart.regi'), '0');
  perform public.hjem_ki_ferdig(k, '{"ok":true,"regi":{"x":1}}');
  perform pg_temp.lik('ferdig er ferdig', (select count(*)::text from public.hjem_innstillinger where id like '%smart.regi'), '0');
  s := public.hjem_ki_start('regi'); perform public.hjem_ki_ferdig((s->>'id')::bigint, '{"ok":true,"brukt":"claude-haiku-5-5","regi":{"tid":5}}');
  perform pg_temp.lik('planen er lagret', (select data::text from public.hjem_innstillinger where id like '%smart.regi'), '{"v": {"tid": 5}}');
  -- Taket: tre tider og seks til
  for i in 1..7 loop s := public.hjem_ki_start('regi'); perform public.hjem_ki_ferdig((s->>'id')::bigint, '{"ok":true,"brukt":"claude-haiku-5-5"}'); end loop;
  perform pg_temp.lik('dagstaket', public.hjem_ki_start('regi')->>'grunn', 'tak');
  perform pg_temp.lik('flis har sitt eget tak', public.hjem_ki_start('flis')->>'lov', 'true');
  perform pg_temp.valg('{"paa":true,"modell":"claude-sonnet-5-6","tider":["06:00","15:00","19:00","21:00"]}');
  s := public.hjem_ki_start('regi'); perform pg_temp.lik('taket følger valget', s->>'lov', 'true'); perform public.hjem_ki_ferdig((s->>'id')::bigint, '{"ok":true,"brukt":"claude-haiku-5-5"}');
  -- Modellen tas ut av lista
  update public.hjem_ki_modell set paa = false where id = 'claude-sonnet-5-6';
  perform pg_temp.lik('borte: Haiku', public.hjem_ki_valg()->>'modell', 'claude-haiku-5-5');
  update public.hjem_ki_modell set paa = true;
  -- Billetten
  perform pg_temp.lik('riktig billett', public.hjem_regi_billett('engang:hjem_push_nokkel')::text, 'true');
  perform pg_temp.lik('billett til noe annet', public.hjem_regi_billett('engang:annen')::text, 'false');
  perform pg_temp.lik('tull', public.hjem_regi_billett('x')::text, 'false');
  -- Siden
  begin perform public.hjem_ki_status(); raise exception 'alle kunne lese'; exception when others then if sqlerrm <> 'bare for Tor' then raise; end if; end;
  perform set_config('test.eier', 'ja', true);
  s := public.hjem_ki_status();
  perform pg_temp.lik('tre modeller med pris og dato', (select string_agg(concat_ws(' ', x->>'navn', (x->>'inn')::float, (x->>'ut')::float, x->>'dato'), ', ') from jsonb_array_elements(s->'modeller') x), 'Haiku 0.1 0.5 2026-12-28, Sonnet 2 10 2026-12-28, Opus 4 20 2026-12-28');
  perform pg_temp.lik('anslag før målt', s->'tokens'->'regi'->>'n', '0');
  perform pg_temp.lik('anslaget teller tenkingen', s->'tokens'->'regi'->>'ut', '1900');
  perform pg_temp.lik('Haiku tenker ikke', (select x->'tokens'->'regi'->>'ut' from jsonb_array_elements(s->'modeller') x where x->>'navn' = 'Haiku'), '400');
  perform pg_temp.lik('siste', s->'siste'->>'brukt', 'claude-haiku-5-5');
  insert into public.ki_kall (funksjon, modell, status, inn, ut) select 'hjem-regi', 'claude-sonnet-5-6', 200, 100 * g, 10 * g from generate_series(1, 5) g;
  s := public.hjem_ki_status();
  perform pg_temp.lik('målt', s->'tokens'->>'regi', '{"n": 5, "ut": 30, "inn": 300}');
  -- Ny modell uten utlegging
  insert into public.hjem_ki_modell (id, navn) values ('claude-haiku-5-5-ny', 'Ny');
  perform pg_temp.lik('ny modell får prisen til familien', (select ((x->>'inn')::float)::text from jsonb_array_elements(public.hjem_ki_status()->'modeller') x where x->>'navn' = 'Ny'), '0.1');
end $$;
-- Tikket
select pg_temp.lik('delen er med', (position('hjem-regi' in pg_get_functiondef('public.minutt_tikk_kjor()'::regprocedure)) > 0)::text, 'true');
call public.minutt_tikk_kjor();
select pg_temp.lik('ingen feil i tikket', (select count(*)::text from public.cron_tikk_feil), '0');
-- Rettighetene
select pg_temp.lik('appen når bare status', (select string_agg(p.proname, ',' order by p.proname) from pg_proc p where p.proname like 'hjem\_%' and has_function_privilege('authenticated', p.oid, 'execute')), 'hjem_ki_status');
select pg_temp.lik('ingen tabell for anon', (has_table_privilege('anon','public.hjem_ki_modell','select') or has_table_privilege('anon','public.hjem_ki_kjoring','select'))::text, 'false');
select pg_temp.lik('ingen for anon', (select count(*)::text from pg_proc p where p.proname like 'hjem\_%' and has_function_privilege('anon', p.oid, 'execute')), '0');
