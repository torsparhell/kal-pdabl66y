-- Feiljakt 20.12.2026: funksjonene for kjøringene på API-kreditten var åpne for alle (anon og authenticated fikk EXECUTE
-- som standard i Supabase). Med den offentlige publishable-nøkkelen kunne hvem som helst da starte workflowen planlagt-claude.yml
-- (planlagt_start / planlagt_tikk – koster kreditt), sende varsler til Tors telefon (planlagt_push), lese kostnadstallene
-- (kreditt_status / kreditt_helse), kjøre vakta (kreditt_vakt) og prøve nøkler mot claude_proxy_sjekk.
-- Nå: bare service_role (Edge-funksjonene) og eieren (cron). Rollen «kjoring» beholder det kjøringene bruker:
-- planlagt_push, planlagt_start (BRIEF starter avkryss) og kreditt_helse/kreditt_status (ukesjekken).
do $$
declare f text;
begin
  foreach f in array array['public.planlagt_start(text)', 'public.planlagt_push(text,text)', 'public.planlagt_tikk()',
      'public.kreditt_status(integer)', 'public.kreditt_helse(integer)', 'public.kreditt_vakt()', 'public.claude_proxy_sjekk(text)'] loop
    execute format('revoke execute on function %s from public, anon, authenticated', f);
    execute format('grant execute on function %s to service_role', f);
  end loop;
  revoke execute on function public.planlagt_tikk() from kjoring;
  revoke execute on function public.kreditt_vakt() from kjoring;
  revoke execute on function public.claude_proxy_sjekk(text) from kjoring;
  grant execute on function public.planlagt_push(text,text) to kjoring;
  grant execute on function public.planlagt_start(text) to kjoring;
  grant execute on function public.kreditt_helse(integer) to kjoring;
  grant execute on function public.kreditt_status(integer) to kjoring;
end $$;
