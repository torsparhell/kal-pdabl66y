-- Samme app ble logget med flere skrivemåter (brev/Brev, regnskap/Regnskap, tors-verktoy/Tors verktøy), så
-- kvoteanalysen måtte legge sammen for hånd (Tor 18.12.2026). Kjørt med apply_migration «kvotelogg_appnavn».
create or replace function public.kvotelogg_appnokkel(a text) returns text language sql immutable as
$$ select lower(translate(replace(btrim(a), '-', ' '), 'øæåØÆÅ', 'oaaoaa')) $$;

create or replace function public.kvotelogg_appnavn() returns trigger language plpgsql set search_path = public as $f$
declare kjent text;
begin
  if new.app is null or btrim(new.app) = '' then return new; end if;
  select app into kjent from kvotelogg
   where app is not null and kvotelogg_appnokkel(app) = kvotelogg_appnokkel(new.app)
   group by app order by (app <> lower(app)) desc, count(*) desc limit 1;
  if kjent is not null then new.app := kjent; end if;
  return new;
end $f$;
drop trigger if exists kvotelogg_appnavn on public.kvotelogg;
create trigger kvotelogg_appnavn before insert or update of app on public.kvotelogg for each row execute function public.kvotelogg_appnavn();

with k as (select app, kvotelogg_appnokkel(app) n, count(*) c from kvotelogg where app is not null group by 1,2),
     best as (select distinct on (n) n, app from k order by n, (app <> lower(app)) desc, c desc)
update kvotelogg q set app = best.app from best where kvotelogg_appnokkel(q.app) = best.n and q.app <> best.app;
