-- Søkestien i to funksjoner med utvidede rettigheter slutter nå med pg_temp (26.12.2026, funn gj-supabase-sokesti-uten-pg-temp;
-- regelen står i supabase/README.md «Søkesti i funksjoner med utvidede rettigheter»). Før lette Postgres først blant midlertidige
-- tabeller, som kjøringene får lage, så dublettvernet for gjøremål kunne lures. Bare innstillingen endres, ikke koden i funksjonene.
alter function public.tasks_dublettvern() set search_path to public, pg_temp;
alter function public.elisabeth_versjonsvarsel() set search_path to public, pg_temp;
