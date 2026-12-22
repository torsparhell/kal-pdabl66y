-- Sluttkontroll 22.12.2026 (slutt-server-3): gjøremål som Claude skilte fra hverandre i én og samme e-post, er ulike gjøremål.
-- De har samme kilde, så sjekken for samme sak la dem oppå hverandre når titlene lignet litt (0,35). Tor vil ikke ha noen kvote på ekte
-- gjøremål. epost-live setter gjoremal.sosken til id-ene den nettopp laget av samme e-post, og de regnes ikke som samme sak.
-- Helt lik tittel stoppes fortsatt.
do $m$
declare d text := pg_get_functiondef('public.skip_duplicate_task()'::regprocedure);
  a constant text := 'for tr in select * from public.gjoremal_sjekk(new.t, new.w, new.src, new.id) s where s.sikker loop';
begin
  if position('gjoremal.sosken' in d) > 0 then return; end if;
  if length(d) - length(replace(d, a, '')) <> length(a) then raise exception 'skip_duplicate_task er ikke som ventet'; end if;
  execute replace(d, a, 'for tr in select * from public.gjoremal_sjekk(new.t, new.w, new.src, new.id) s
      where s.sikker and not s.id = any(string_to_array(coalesce(current_setting(''gjoremal.sosken'', true), ''''), '','')) loop');
end $m$;
