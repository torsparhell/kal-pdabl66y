-- Har kjeden til vennene gitt opp noe, eller er noe galt hos Tor (innloggingen til Claude, en full disk, sikkerhetskopien), blir det et gjøremål i
-- Gjøreliste (gjennomgangen 23.12.2026, funn D). Før ble det bare en rad i app_feil. Raden kommer fortsatt, til Claude.
-- venner-start spør databasen til vennene hva som er stoppet akkurat nå: [{"kode": …, "nr": …}] (tor_gjoremal). Ingen navn, apper eller innhold.
-- Ett gjøremål per kode. Det fjernes av seg selv når det går igjen. Har Tor krysset av, kommer det ikke igjen før noe nytt stopper (nr stiger).
create table if not exists public.venner_feil_gjoremal (kode text primary key, nr bigint not null, task_id text not null, laget timestamptz not null default now());
alter table public.venner_feil_gjoremal enable row level security; revoke all on public.venner_feil_gjoremal from public, anon, authenticated;

create or replace function public.venner_gjoremal_oppdater(p jsonb) returns integer language plpgsql security definer set search_path to '' as $f$
declare x record; r public.venner_feil_gjoremal; g jsonb; s jsonb; n int := 0;
  tekster jsonb := '{"innlogging": {"t": "Forny innloggingen Claude bygger vennenes apper med", "w": "Ingenting bygges før det er gjort. Be Claude hjelpe deg i en chat.", "c": "PC"},
    "disk_pc": {"t": "Frigjør plass på PC-en", "w": "Disken er full, og vennenes apper venter.", "c": "Hjemme"}, "disk_mac": {"t": "Frigjør plass på MacBooken", "w": "Disken er full, og vennenes iPhone-apper venter.", "c": "PC"},
    "stoppet": {"t": "Be Claude i en chat se hvorfor en av vennenes apper har stoppet", "w": "Den går ikke videre av seg selv.", "c": "PC"},
    "kopi": {"t": "Be Claude i en chat rette sikkerhetskopien av vennenes apper", "w": "Den siste kopien ble ikke tatt, eller kopien er blitt stor.", "c": "PC"}}';
begin
  if jsonb_typeof(p) is distinct from 'array' then raise exception 'ventet en liste'; end if; -- svarer ikke databasen skikkelig, røres ingenting
  perform pg_advisory_xact_lock(4715);
  for x in select y->>'kode' kode, (y->>'nr')::bigint nr from jsonb_array_elements(p) y where tekster ? (y->>'kode') and (y->>'nr')::bigint is not null loop
    select * into r from public.venner_feil_gjoremal where kode = x.kode;
    if r.kode is not null and (x.nr <= r.nr or exists (select 1 from public.tasks t where t.id = r.task_id and not coalesce(t.done, false) and not coalesce(t.dropped, false))) then
      update public.venner_feil_gjoremal set nr = greatest(nr, x.nr) where kode = x.kode; continue; end if;
    s := (tekster->x.kode) || jsonb_build_object('id', 'venner-' || x.kode || '-' || x.nr, 'p', 'oppsett', 'm', 2, 'hast', 12, 'sorteres', false, 'src', jsonb_build_array(jsonb_build_object('k', 'oppsett', 'who', 'Vennenes apper', 't', 'Noe har stoppet')));
    g := public.gjoremal_ny(s);
    if g->>'resultat' = 'finnes_lukket' then g := public.gjoremal_ny(s || '{"likevel": "det har skjedd igjen"}'); if g->>'resultat' = 'ny' then update public.tasks set note = null where id = g->>'id'; end if; end if;
    if g->>'resultat' = 'ny' then insert into public.venner_feil_gjoremal(kode, nr, task_id) values (x.kode, x.nr, g->>'id') on conflict (kode) do update set nr = excluded.nr, task_id = excluded.task_id, laget = now(); n := n + 1; end if;
  end loop;
  for r in select * from public.venner_feil_gjoremal q where not exists (select 1 from jsonb_array_elements(p) y where y->>'kode' = q.kode) loop
    delete from public.tasks where id = r.task_id and not coalesce(done, false) and not coalesce(dropped, false);
    delete from public.venner_feil_gjoremal where kode = r.kode;
  end loop;
  return n;
end $f$;
revoke all on function public.venner_gjoremal_oppdater(jsonb) from public, anon, authenticated;
grant execute on function public.venner_gjoremal_oppdater(jsonb) to service_role;
