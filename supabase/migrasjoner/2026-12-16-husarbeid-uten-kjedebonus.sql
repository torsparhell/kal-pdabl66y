-- Feiljakt 16.12.2026: kjedebonusen (wins chore-* med teksten «Hele kjeden: …») ble telt som husarbeid i dagsmål og ajour.
-- Appene (iPhone/Mac/nett) hopper nå over den; databasen gjør det samme.
CREATE OR REPLACE FUNCTION public.husarbeid_gjort(p_dag date)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- Husarbeid gjort en dag (Tor 15.12.2026): hurtigknapp-trykk uten oppgave (wins chore-*) + husarbeid-oppgaver
  -- (tody-/kjede-) gjort den dagen. Teller som oppgaver unna i dagsmålet, ikke i ajour-farten.
  -- Kjedebonusen er ikke et trykk (feiljakt 16.12.2026).
  select ((select count(*) from wins w where w.d = p_dag and w.id like 'chore-%' and coalesce(w.t,'') not like 'Hele kjeden: %')
        + (select count(*) from tasks t, jsonb_array_elements_text(coalesce(t.log,'[]'::jsonb)) x
           where t.id ~ '^(tody|kjede)-' and x = p_dag::text)
        + (select count(*) from tasks t where t.id ~ '^(tody|kjede)-' and coalesce(t.done,false)
           and (t.done_at at time zone 'Europe/Oslo')::date = p_dag and not coalesce(t.log,'[]'::jsonb) ? p_dag::text))::int;
$function$;
