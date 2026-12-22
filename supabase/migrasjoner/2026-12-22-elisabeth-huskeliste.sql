-- Huskelista (Tor 22.12.2026 kl. 13:06): Claude i chattene til Elisabeths apper ser bare de 30 siste meldingene, og glemte valg hun
-- hadde gjort før det. Én kort liste per bruker og app med varige valg om APPEN. Aldri helse eller andre private ting.
-- Taket (25 linjer, 2000 tegn), renskingen og slettingen ligger her, så verken live-svaret eller byggekjeden kan gå rundt dem.
-- Personvern: bare hun selv og tjenesten når tabellen. Ingen endringslogg og ingen øyeblikksbilder – «glem det» sletter på ordentlig.

-- 1) Hold tabellen utenfor angre-vernet FØR den lages (hendelsesvakta kobler ellers på logg og bilder med en gang).
do $$
declare f text; g text;
begin
  f := pg_get_functiondef('backup.koble_vern()'::regprocedure);
  if f !~ 'elisabeth_husk' then
    g := replace(f, 'c.relname in (''brev_push_laas''', 'c.relname in (''elisabeth_husk'', ''brev_push_laas''');
    if g = f then raise exception 'koble_vern er endret – legg inn unntaket for elisabeth_husk for hånd'; end if;
    execute g;
  end if;
  f := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  if f !~ 'elisabeth_husk' then
    g := replace(f, 'c.relname = ''endringslogg'')', 'c.relname in (''endringslogg'', ''elisabeth_husk''))');
    if g = f then raise exception 'ta_oyeblikk er endret – legg inn unntaket for elisabeth_husk for hånd'; end if;
    execute g;
  end if;
end $$;

create table if not exists public.elisabeth_husk (
  nr bigint generated always as identity primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  app text not null check (app in ('vaner', 'loft', 'hard75', 'symptomer')),
  linje text not null check (char_length(linje) between 3 and 160 and linje !~ '[[:cntrl:]<>]'),
  dato date not null default (now() at time zone 'Europe/Oslo')::date,
  bygget boolean not null default false
);
create unique index if not exists elisabeth_husk_en on public.elisabeth_husk (user_id, app, lower(linje));
alter table public.elisabeth_husk enable row level security;
revoke all on public.elisabeth_husk from public, anon, authenticated, kjoring;
grant select, delete on public.elisabeth_husk to authenticated;
drop policy if exists elisabeth_husk_les_egen on public.elisabeth_husk;
create policy elisabeth_husk_les_egen on public.elisabeth_husk for select to authenticated using (user_id = (select auth.uid()));
drop policy if exists elisabeth_husk_slett_egen on public.elisabeth_husk;
create policy elisabeth_husk_slett_egen on public.elisabeth_husk for delete to authenticated using (user_id = (select auth.uid()));

-- 2) Taket. Gjelder alle, også den som skriver rett i tabellen.
create or replace function public.elisabeth_husk_tak() returns trigger language plpgsql security definer set search_path to '' as $$
declare n int; t int;
begin
  perform pg_advisory_xact_lock(hashtextextended('elisabeth_husk:' || new.user_id || ':' || new.app, 0));
  select count(*), coalesce(sum(char_length(h.linje)), 0) into n, t from public.elisabeth_husk h
   where h.user_id = new.user_id and h.app = new.app and h.nr <> new.nr;
  if n >= 25 or t + char_length(new.linje) > 2000 then raise exception using errcode = 'P0H01', message = 'huskelista er full'; end if;
  return new;
end $$;
create or replace trigger elisabeth_husk_tak before insert or update on public.elisabeth_husk for each row execute function public.elisabeth_husk_tak();

-- 3) Den eneste veien inn for tjenesten. p = {"legg_til":[{"tekst","erstatter":[nr],"apper":[app]}],"glem":[nr],"glem_alt":bool,"bygget":[nr]}
-- Svarer bare med tall. Samme linje i flere av appene hennes regnes som ett valg: glemmes eller erstattes den, gjelder det der også.
create or replace function public.elisabeth_husk_endre(p_user uuid, p_app text, p jsonb) returns jsonb
 language plpgsql security definer set search_path to '' as $$
declare
  a text; e jsonb; l text; mal text[]; ut text[]; n int; lagt int := 0; glemt int := 0; avvist int := 0; privat int := 0; full_ int := 0;
  apper constant text[] := array['vaner', 'loft', 'hard75', 'symptomer'];
  -- Sikkerhetsnett bak instruksen: det som handler om henne og ikke om appen, lagres ikke.
  privat_ constant text := '\m(vondt|migrene|hodepine|kvalm|mensen|menstruasjon|gravid|prevensjon|depri|angst|trist|sliten|utslitt|stresset|syk|sykdom|sykmeld|diagnos|medisin|tablett|legen|legetime|psykolog|terapi|slanke|overvekt|undervekt|kroppen min|sexliv|krangl|skilsmisse)|\m(jeg|hun|elisabeth)\M.{0,15}\m(veier|veide|spiste|sover|føler|gråt)\M|\m(ned|opp) i vekt\M';
begin
  if not (p_app = any(apper)) or p_user is null or jsonb_typeof(p) is distinct from 'object' then raise exception 'ugyldig kall'; end if;
  foreach a in array apper loop perform pg_advisory_xact_lock(hashtextextended('elisabeth_husk:' || p_user || ':' || a, 0)); end loop;  -- alltid i samme rekkefølge

  if p->'glem_alt' = 'true'::jsonb then
    select array_agg(lower(h.linje)) into ut from public.elisabeth_husk h where h.user_id = p_user and h.app = p_app;
  elsif jsonb_typeof(p->'glem') = 'array' then
    select array_agg(lower(h.linje)) into ut from public.elisabeth_husk h where h.user_id = p_user and h.app = p_app
      and h.nr::text in (select jsonb_array_elements_text(p->'glem'));
  end if;
  if ut is not null then
    delete from public.elisabeth_husk h where h.user_id = p_user and lower(h.linje) = any(ut);
    get diagnostics glemt = row_count;
  end if;

  if jsonb_typeof(p->'bygget') = 'array' then
    update public.elisabeth_husk h set bygget = true where h.user_id = p_user and h.app = p_app and not h.bygget
      and h.nr::text in (select jsonb_array_elements_text(p->'bygget'));
  end if;

  for e in select x from jsonb_array_elements(case when jsonb_typeof(p->'legg_til') = 'array' then p->'legg_til' else '[]' end) with ordinality q(x, i) order by i limit 5 loop
    l := btrim(regexp_replace(regexp_replace(coalesce(e->>'tekst', ''), '[[:cntrl:]<>]+', ' ', 'g'), '\s+', ' ', 'g'));
    if char_length(l) < 3 or char_length(l) > 160 then avvist := avvist + 1; continue; end if;
    if l ~* privat_ then privat := privat + 1; continue; end if;
    select coalesce(array_agg(distinct x), array[p_app]) into mal from jsonb_array_elements_text(case when jsonb_typeof(e->'apper') = 'array' then e->'apper' else '[]' end) x where x = any(apper);
    ut := null;
    if jsonb_typeof(e->'erstatter') = 'array' then
      select array_agg(lower(h.linje)) into ut from public.elisabeth_husk h where h.user_id = p_user and h.app = p_app
        and h.nr::text in (select jsonb_array_elements_text(e->'erstatter'));
    end if;
    foreach a in array mal loop
      begin
        delete from public.elisabeth_husk h where h.user_id = p_user and h.app = a and (lower(h.linje) = lower(l) or lower(h.linje) = any(coalesce(ut, '{}')));
        -- Fullt: det eldste som er bygget inn i appen, går ut først. Er ingenting bygget, står lista som den var (Claude må slå sammen).
        loop
          select count(*) into n from public.elisabeth_husk h where h.user_id = p_user and h.app = a
            having count(*) >= 25 or coalesce(sum(char_length(h.linje)), 0) + char_length(l) > 2000;
          exit when not found;
          delete from public.elisabeth_husk h where h.nr = (select x.nr from public.elisabeth_husk x where x.user_id = p_user and x.app = a and x.bygget order by x.dato, x.nr limit 1);
          if not found then raise exception using errcode = 'P0H01', message = 'huskelista er full'; end if;
        end loop;
        insert into public.elisabeth_husk (user_id, app, linje) values (p_user, a, l);
        lagt := lagt + 1;
      exception when sqlstate 'P0H01' then full_ := full_ + 1;  -- slettingene i denne blokka rulles tilbake
      end;
    end loop;
  end loop;
  return jsonb_build_object('lagt', lagt, 'glemt', glemt, 'avvist', avvist, 'privat', privat, 'full', full_);
end $$;
revoke all on function public.elisabeth_husk_endre(uuid, text, jsonb), public.elisabeth_husk_tak() from public, anon, authenticated;
grant execute on function public.elisabeth_husk_endre(uuid, text, jsonb) to service_role;

-- 4) Sletter hun dataene i en app (raden, eller «Slett alle dataene mine», som setter slettetAlt), slettes lista for appen også.
-- Sletter hun kontoen, tar fremmednøkkelen den.
create or replace function public.elisabeth_husk_folg_data() returns trigger language plpgsql security definer set search_path to '' as $$
declare v_app text;
begin
  v_app := case when tg_table_name = 'vaner_data' then 'vaner' else to_jsonb(case when tg_op = 'DELETE' then old else new end)->>'app' end;
  if tg_op = 'DELETE' then
    delete from public.elisabeth_husk where user_id = old.user_id and app = v_app;
  elsif coalesce(new.data->>'slettetAlt', '0') <> coalesce(case when tg_op = 'UPDATE' then old.data->>'slettetAlt' end, '0') then
    delete from public.elisabeth_husk where user_id = new.user_id and app = v_app;
  end if;
  return null;
end $$;
revoke all on function public.elisabeth_husk_folg_data() from public, anon, authenticated;
create or replace trigger elisabeth_husk_slettet after insert or delete or update of data on public.vaner_data for each row execute function public.elisabeth_husk_folg_data();
create or replace trigger elisabeth_husk_slettet after insert or delete or update of data on public.trening_data for each row execute function public.elisabeth_husk_folg_data();
