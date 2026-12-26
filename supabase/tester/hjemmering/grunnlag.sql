-- Det minste som trengs for å prøve Hjemme-ringen og bonusen: tabellene, innloggingen (auth-funksjonene til Supabase) og
-- funksjonene SLIK DE VAR i databasen før 26.12.2026 (avskrift av pg_get_functiondef). Bare oppdiktede data.
create schema auth;
create function auth.role() returns text language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'role', '') $$;
create function auth.uid() returns uuid language sql stable as $$ select (nullif(current_setting('request.jwt.claims', true), '')::jsonb->>'sub')::uuid $$;
create function auth.jwt() returns jsonb language sql stable as $$ select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb) $$;

create table public.tasks (id text primary key, t text, done boolean default false, done_at timestamptz, log jsonb default '[]'::jsonb);
create table public.wins (id text primary key, t text, d date, pts integer, src text, at timestamptz default now());
create table public.chore_log (id uuid primary key default gen_random_uuid(), chore text, at timestamptz default now(), task_id text,
                               log_day date, run text, kind text, pts integer, label text);
create table public.config (id text primary key, tekst text);

-- Eieren i testene er en oppdiktet bruker
create function public.is_owner() returns boolean language sql stable set search_path to '' as $$
  select coalesce((select auth.uid()) = '00000000-0000-4000-8000-000000000001'::uuid, false) $$;

CREATE OR REPLACE FUNCTION public.hjemme_mal(p_dag date)
 RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
  select greatest(1, coalesce((c.tekst::jsonb->'dager'->>p_dag::text)::int, (c.tekst::jsonb->>'standard')::int, 1))
  from (select (select tekst from config where id = 'hjemme-mal') tekst) c;
$function$;

CREATE OR REPLACE FUNCTION public.husarbeid_gjort(p_dag date)
 RETURNS integer LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
  select case when coalesce(auth.role(), '') in ('authenticated', 'anon') and not public.is_owner() then 0 else
         ((select count(*) from wins w where w.d = p_dag and w.id like 'chore-%' and coalesce(w.t,'') not like 'Hele kjeden: %')
        + (select count(*) from tasks t, jsonb_array_elements_text(coalesce(t.log,'[]'::jsonb)) x
           where t.id ~ '^(tody|kjede)-' and x = p_dag::text)
        + (select count(*) from tasks t where t.id ~ '^(tody|kjede)-' and coalesce(t.done,false)
           and (t.done_at at time zone 'Europe/Oslo')::date = p_dag and not coalesce(t.log,'[]'::jsonb) ? p_dag::text))::int end;
$function$;

CREATE OR REPLACE FUNCTION public.hjemme_bonus_sjekk(p_dag date)
 RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if p_dag is null then return; end if;
  if public.husarbeid_gjort(p_dag) >= public.hjemme_mal(p_dag) then
    insert into wins (id, t, d, pts, src) values ('hjemme-' || p_dag, 'Hjemme-målet nådd', p_dag, 25, 'hjemme-bonus')
    on conflict (id) do nothing;
  else
    delete from wins where id = 'hjemme-' || p_dag;
  end if;
end $function$;

CREATE OR REPLACE FUNCTION public.hjemme_bonus_trigger()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
begin
  if tg_table_name = 'chore_log' then
    perform public.hjemme_bonus_sjekk(coalesce(new.log_day, old.log_day)::date);
  elsif coalesce(new.id, old.id) ~ '^(tody|kjede)-' then
    perform public.hjemme_bonus_sjekk((now() at time zone 'Europe/Oslo')::date);
    if new.done and new.done_at is not null then
      perform public.hjemme_bonus_sjekk((new.done_at at time zone 'Europe/Oslo')::date);
    end if;
  end if;
  return null;
end $function$;

CREATE OR REPLACE FUNCTION public.chore_win()
 RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public', 'pg_temp'
AS $function$
declare nm text; p int;
begin
  if tg_op = 'INSERT' then
    p := coalesce(new.pts, 18);
    if new.task_id is null and p > 0 then
      nm := coalesce(new.label, new.chore);
      insert into wins(id, t, d, pts, src) values ('chore-'||new.id, nm, new.log_day, p, 'hurtigknapp') on conflict (id) do nothing;
    end if;
    return new;
  else
    delete from wins where id = 'chore-'||old.id;
    return old;
  end if;
end $function$;

CREATE TRIGGER chore_win_del AFTER DELETE ON public.chore_log FOR EACH ROW EXECUTE FUNCTION chore_win();
CREATE TRIGGER chore_win_ins AFTER INSERT ON public.chore_log FOR EACH ROW EXECUTE FUNCTION chore_win();
CREATE TRIGGER hjemme_bonus AFTER INSERT OR DELETE ON public.chore_log FOR EACH ROW EXECUTE FUNCTION hjemme_bonus_trigger();
CREATE TRIGGER hjemme_bonus AFTER UPDATE OF done, log ON public.tasks FOR EACH ROW WHEN ((new.id ~ '^(tody|kjede)-'::text)) EXECUTE FUNCTION hjemme_bonus_trigger();
