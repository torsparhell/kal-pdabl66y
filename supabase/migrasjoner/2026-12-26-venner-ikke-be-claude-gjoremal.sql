-- Vennenes apper: aldri gjøremål om å «be Claude» (26.12.2026, funn gj-venner-be-claude-gjoremal; regelen «ALDRI GJØREMÅL OM Å BE CLAUDE», Tor 17.12.2026).
-- Før: «stoppet» og «kopi» ble gjøremål som het «Be Claude i en chat …». Nå føres de i feilregisteret (feiljakt_funn, nøkkel venner-stoppet / venner-kopi),
-- der Claude finner dem selv. Går det over, lukkes funnet hvis ingen har begynt på det. Det Tor må gjøre selv (innlogging, full disk) er fortsatt gjøremål;
-- innloggingsteksten ber ham ikke lenger «be Claude».
-- Kopi av den gamle funksjonen: backup.config_arkiv, id «fn-venner_gjoremal_oppdater-2026-12-26».
insert into backup.config_arkiv (id, tekst, arkivert)
select 'fn-venner_gjoremal_oppdater-2026-12-26', pg_get_functiondef('public.venner_gjoremal_oppdater(jsonb)'::regprocedure), now()
where not exists (select 1 from backup.config_arkiv where id = 'fn-venner_gjoremal_oppdater-2026-12-26');
create or replace function public.venner_gjoremal_oppdater(p jsonb) returns integer language plpgsql security definer set search_path to '' as $f$
declare x record; r public.venner_feil_gjoremal; g jsonb; s jsonb; n int := 0;
  tekster jsonb := '{"innlogging": {"t": "Forny innloggingen Claude bygger vennenes apper med", "w": "Ingenting bygges før det er gjort.", "c": "PC"},
    "disk_pc": {"t": "Frigjør plass på PC-en", "w": "Disken er full, og vennenes apper venter.", "c": "Hjemme"}, "disk_mac": {"t": "Frigjør plass på MacBooken", "w": "Disken er full, og vennenes iPhone-apper venter.", "c": "PC"}}';
  funn jsonb := '{"stoppet": "En av vennenes apper har stoppet og går ikke videre av seg selv. Se hvorfor i kjeden til vennene (venner-start, tor_gjoremal) og rett det.",
    "kopi": "Sikkerhetskopien av vennenes apper: den siste kopien ble ikke tatt, eller kopien er blitt stor. Se venner-kopi og rett det."}';
begin
  if jsonb_typeof(p) is distinct from 'array' then raise exception 'ventet en liste'; end if; -- svarer ikke databasen skikkelig, røres ingenting
  perform pg_advisory_xact_lock(4715);
  for x in select y->>'kode' kode, (y->>'nr')::bigint nr from jsonb_array_elements(p) y where (tekster ? (y->>'kode') or funn ? (y->>'kode')) and (y->>'nr')::bigint is not null loop
    select * into r from public.venner_feil_gjoremal where kode = x.kode;
    if funn ? x.kode then   -- til Claude i feilregisteret, aldri til Tor som gjøremål
      if r.kode is not null and x.nr <= r.nr then continue; end if;
      perform public.feiljakt_meld('venner-' || x.kode, 'middels', funn->>x.kode);
      update public.feiljakt_funn set app = 'Venneapper' where nokkel = 'venner-' || x.kode and app is null;
      insert into public.venner_feil_gjoremal(kode, nr, task_id) values (x.kode, x.nr, 'funn:venner-' || x.kode) on conflict (kode) do update set nr = excluded.nr, task_id = excluded.task_id, laget = now();
      continue;
    end if;
    if r.kode is not null and (x.nr <= r.nr or exists (select 1 from public.tasks t where t.id = r.task_id and not coalesce(t.done, false) and not coalesce(t.dropped, false))) then
      update public.venner_feil_gjoremal set nr = greatest(nr, x.nr) where kode = x.kode; continue; end if;
    s := (tekster->x.kode) || jsonb_build_object('id', 'venner-' || x.kode || '-' || x.nr, 'p', 'oppsett', 'm', 2, 'hast', 12, 'sorteres', false, 'src', jsonb_build_array(jsonb_build_object('k', 'oppsett', 'who', 'Vennenes apper', 't', 'Noe har stoppet')));
    g := public.gjoremal_ny(s);
    if g->>'resultat' = 'finnes_lukket' then g := public.gjoremal_ny(s || '{"likevel": "det har skjedd igjen"}'); if g->>'resultat' = 'ny' then update public.tasks set note = null where id = g->>'id'; end if; end if;
    if g->>'resultat' = 'ny' then insert into public.venner_feil_gjoremal(kode, nr, task_id) values (x.kode, x.nr, g->>'id') on conflict (kode) do update set nr = excluded.nr, task_id = excluded.task_id, laget = now(); n := n + 1; end if;
  end loop;
  for r in select * from public.venner_feil_gjoremal q where not exists (select 1 from jsonb_array_elements(p) y where y->>'kode' = q.kode) loop
    if r.task_id like 'funn:%' then
      update public.feiljakt_funn set status = 'rettet', retting = 'Gikk over av seg selv (venner_gjoremal_oppdater).' where nokkel = substr(r.task_id, 6) and status = 'ny';
    else
      delete from public.tasks where id = r.task_id and not coalesce(done, false) and not coalesce(dropped, false);
    end if;
    delete from public.venner_feil_gjoremal where kode = r.kode;
  end loop;
  return n;
end $f$;
revoke all on function public.venner_gjoremal_oppdater(jsonb) from public, anon, authenticated;
grant execute on function public.venner_gjoremal_oppdater(jsonb) to service_role;
