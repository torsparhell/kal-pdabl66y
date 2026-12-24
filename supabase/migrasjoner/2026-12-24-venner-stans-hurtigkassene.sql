-- Venter småjobbene på hurtigkassene (venner-liten) og ingenting annet går på PC-en, kan PC-en likevel være på. Da er «Slå på PC-en» feil råd.
do $m$
declare d text; fra constant text := $$"mac": {"t": "Åpne MacBooken og sett på strøm"$$;
begin
  select pg_get_functiondef('public.venner_stans_oppdater(jsonb, timestamptz)'::regprocedure) into strict d;
  if (length(d) - length(replace(d, fra, ''))) / length(fra) <> 1 or position('"pc_liten"' in d) > 0 then raise exception 'venner_stans_oppdater er ikke som ventet'; end if;
  execute replace(d, fra, $$"pc_liten": {"t": "Start PC-en på nytt", "w": "Den eller hurtigkassene på den svarer ikke, og vennenes apper venter.", "c": "Hjemme"}, $$ || fra);
end $m$;
