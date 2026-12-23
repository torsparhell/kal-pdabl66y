-- Når det er Tor som må gjøre noe (en maskin er av, kalenderen er frakoblet, kvoten er brukt opp), blir beskjeden et gjøremål i Gjøreliste i stedet
-- for en rad i app_feil (Tor 23.12.2026). Ett gjøremål per årsak, også når flere apper venter på det samme. Det fjernes av seg selv når årsaken er
-- borte. Bare gjøremål laget her fjernes: fantes saken i lista fra før, står Tors eget, og har han krysset av eller strøket det, røres det ikke.
-- Feil Claude skal rette, går fortsatt bare i app_feil.
create table if not exists public.venner_stans_gjoremal (kode text primary key, task_id text not null, laget timestamptz not null default now());
alter table public.venner_stans_gjoremal enable row level security; revoke all on public.venner_stans_gjoremal from public, anon, authenticated;

create or replace function public.venner_stans_oppdater(p jsonb, p_naa timestamptz default now()) returns integer language plpgsql security definer set search_path to '' as $f$
declare x jsonb; r public.venner_stans; g record; s jsonb; n int := 0; samme text[] := array['feil','kvote','butikk','apple','mac_opptatt'];
  tor jsonb := '{"pc": {"t": "Slå på PC-en", "w": "Vennenes apper venter på den.", "c": "Hjemme"}, "mac": {"t": "Åpne MacBooken og sett på strøm", "w": "Vennenes iPhone-apper venter på den.", "c": "PC"},
    "kalender": {"t": "Koble til kalenderen igjen", "w": "MacBooken bygger ikke for vennene før den svarer.", "c": "PC"}, "kvote": {"t": "Sjekk Claude-kvoten", "w": "Den er brukt opp, og vennenes apper venter.", "c": "PC"}}';
begin
  perform pg_advisory_xact_lock(4715); -- to kall samtidig skal ikke gi to beskjeder
  delete from public.venner_stans s where not exists (select 1 from jsonb_array_elements(p) y where y->>'app' = s.app and y->>'spor' = s.spor);
  for x in select * from jsonb_array_elements(p) loop
    select * into r from public.venner_stans where app = x->>'app';
    if r.app is null then insert into public.venner_stans(app, spor, sist, liv) values (x->>'app', x->>'spor', p_naa, (x->>'liv')::timestamptz); continue; end if;
    -- høyst et kvarter om gangen: spørres det sjeldnere, vet vi ikke hva som skjedde imellom
    if (x->>'teller')::boolean then r.minutter := r.minutter + least(greatest(extract(epoch from p_naa - r.sist) / 60, 0), 15); end if;
    if (x->>'arbeid')::boolean then r.minutter := 0; r.jobbet := true; end if;
    if (x->>'liv')::timestamptz > coalesce(r.liv, '-infinity') then r.jobbet := true; r.liv := (x->>'liv')::timestamptz; r.minutter := case when (x->>'teller')::boolean then least(greatest(extract(epoch from p_naa - (x->>'liv')::timestamptz) / 60, 0), 15) else 0 end; end if;
    -- samme stans meldes én gang. Skifter det Tor må gjøre (PC-en er på, men nå er Macen av), byttes gjøremålet
    if (x->>'teller')::boolean and r.minutter >= 60 and (r.meldt is null or r.jobbet and (r.meldt <> x->>'kode' or not r.meldt = any(samme)) or tor ? (x->>'kode') and r.meldt <> x->>'kode') then
      if tor ? (x->>'kode') then
        if not exists (select 1 from public.venner_stans_gjoremal q join public.tasks t on t.id = q.task_id and not coalesce(t.done, false) and not coalesce(t.dropped, false) where q.kode = x->>'kode') then
          s := tor->(x->>'kode') || jsonb_build_object('id', 'venner-' || (x->>'kode') || '-' || floor(extract(epoch from p_naa))::bigint, 'p', 'oppsett', 'm', 2, 'hast', 12, 'sorteres', false,
            'src', jsonb_build_array(jsonb_build_object('k', 'oppsett', 'who', 'Vennenes apper', 't', 'Ingenting har skjedd på en time')));
          select q into g from (select public.gjoremal_ny(s) q) z;
          -- gjort eller fjernet sist det skjedde: nå er det av igjen
          if g.q->>'resultat' = 'finnes_lukket' then select q into g from (select public.gjoremal_ny(s || '{"likevel": "det har skjedd igjen"}') q) z; update public.tasks set note = null where id = g.q->>'id'; end if;
          if g.q->>'resultat' = 'ny' then insert into public.venner_stans_gjoremal(kode, task_id, laget) values (x->>'kode', g.q->>'id', p_naa) on conflict (kode) do update set task_id = excluded.task_id, laget = excluded.laget; end if;
        end if;
      else
        insert into public.app_feil(tid, app, plattform, sted, melding, detaljer, fra_eier) values (p_naa, 'Venneapper', 'server', left(r.app, 40), left('Ingenting har skjedd på en time. ' || (x->>'tekst'), 300), jsonb_build_object('stans', x->>'kode'), false);
      end if;
      r.meldt := x->>'kode'; r.jobbet := false; n := n + 1;
    end if;
    update public.venner_stans set minutter = r.minutter, sist = p_naa, kode = x->>'kode', meldt = r.meldt, jobbet = r.jobbet, liv = r.liv where app = r.app;
  end loop;
  -- Går det igjen, er gjøremålet borte. Vet vi ikke (kode tom: møte, eller mellom to steg), står det
  for g in select * from public.venner_stans_gjoremal q where not exists (select 1 from public.venner_stans v where v.meldt = q.kode and not v.jobbet and coalesce(v.kode, q.kode) = q.kode) loop
    delete from public.tasks where id = g.task_id and not coalesce(done, false) and not coalesce(dropped, false);
    delete from public.venner_stans_gjoremal where kode = g.kode;
  end loop;
  return n;
end $f$;
