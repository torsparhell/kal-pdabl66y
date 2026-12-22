-- Arkivert e-post = oppgaven er gjort (Tor bekreftet 22.12.2026; eneste unntak er gjøremålet norgespris-2027). gjoremal-1.
-- Et gjøremål som ble krysset av fordi e-posten ble arkivert, lages ikke på nytt fra samme e-post eller tråd. En ny e-post i tråden gir
-- fortsatt et gjøremål. Stoppede står i gjoremal_samme_sak og hentes fram med gjoremal_angre(<id>). Bygger på 2026-12-22-gjoremal_samme_sak.sql.

-- Message-ID-ene i src: feltet mid, ellers Gmail-lenken (rfc822msgid)
create or replace function public._gjm_mid(p jsonb) returns text language sql immutable set search_path to '' as $f$
  select '<' || btrim(m, '<> ') || '>' from (select coalesce(nullif(p->>'mid', ''), replace(replace(replace(replace(replace(replace(replace(
    substring(p->>'url' from 'rfc822msgid:(.+)$'), '%3C', '<'), '%3E', '>'), '%40', chr(64)), '%2B', '+'), '%3D', '='), '%2F', '/'), '%24', '$')) m) x where btrim(coalesce(m, ''), '<> ') <> '' $f$;

-- Gjøremålet som ble krysset av ved arkivering av e-posten(e) i p_src. Tomt svar når noe i p_src er nytt:
-- en annen kilde, en e-post fra etter arkiveringen, eller en som ennå ligger i innboksen.
create or replace function public._gjm_arkivert(p_src jsonb) returns table(id text, t text, nar date, hvorfor text)
language sql stable security definer set search_path to '' as $f$
  with s as (select x.n, x.v, public._gjm_mid(x.v) mid from jsonb_array_elements(case when jsonb_typeof(p_src) = 'array' then p_src else '[]' end) with ordinality x(v, n)),
  a as (select g.id, g.t, g.done_at, case when jsonb_typeof(g.src) = 'array' then g.src else '[]' end src from public.tasks g
    where g.done and not coalesce(g.dropped, false) and g.done_at > now() - interval '60 days' and (g.gjort_av = 'arkivert' or g.note ~ 'du arkiverte e-posten')),
  treff as (
    select s.n, a.id, a.t, a.done_at, case when lik.samme then 'samme e-post' else 'samme tråd' end hvorfor
    from s cross join a cross join lateral (select
      exists (select 1 from public.tasks_epost te where te.task_id = a.id and te.message_id = s.mid)
        or exists (select 1 from jsonb_array_elements(a.src) y where public._gjm_mid(y) = s.mid
             -- uten Message-ID: samme tidspunkt og samme emne
             or (s.mid is null and s.v->>'k' = 'e-post' and y->>'k' = 'e-post' and nullif(s.v->>'at', '') = y->>'at' and coalesce(y->>'t', '') <> ''
                 and (position(lower(y->>'t') in lower(coalesce(s.v->>'t', ''))) > 0 or (coalesce(s.v->>'t', '') <> '' and position(lower(s.v->>'t') in lower(y->>'t')) > 0)))) samme) lik
    where lik.samme
      or (s.mid is not null
          and exists (select 1 from innsamling.epost e join public.tasks_epost te on te.trad = e.trad where e.message_id = s.mid and te.task_id = a.id and e.dato <= a.done_at)
          and not exists (select 1 from innsamling.epost e where e.message_id = s.mid and coalesce(e.i_innboks, false))))
  select t.id, t.t, (t.done_at at time zone 'Europe/Oslo')::date, t.hvorfor from treff t
  where (select count(distinct n) from treff) = (select count(*) from s) order by t.hvorfor, t.done_at desc limit 1 $f$;

create or replace function public.gjoremal_ny(p jsonb) returns jsonb language plpgsql security definer set search_path to '' as $f$
declare
  ark record;
  idag date := (now() at time zone 'Europe/Oslo')::date; r public.tasks; tr record; likevel text := nullif(btrim(p->>'likevel'), ''); etter text := nullif(p->>'steg_etter', ''); lign jsonb; kj text;
begin
  if coalesce(btrim(p->>'t'), '') = '' then raise exception 'mangler tittel (t)'; end if;
  -- imp er Tors valg og settes aldri her
  r := jsonb_populate_record(null::public.tasks, jsonb_build_object('id', 'g-' || btrim(left(regexp_replace(translate(lower(p->>'t'), 'æøå', 'aoa'), '[^a-z0-9]+', '-', 'g'), 28), '-') || '-' || substr(md5(random()::text), 1, 5),
      'p', 'inn', 'm', 0, 'i', 1, 'd', coalesce(p->>'frist', idag::text), 'docs', '[]'::jsonb, 'src', '[]'::jsonb, 'log', '[]'::jsonb, 'weeks', '[]'::jsonb, 'forslag', '[]'::jsonb,
      'origin', 'claude', 'sorteres', true) || jsonb_strip_nulls(p - array['imp', 'done', 'dropped', 'done_at', 'kjede_id', 'steg', 'steg_av'])
      || jsonb_build_object('done', false, 'dropped', false, 'needs_triage', false, 'created_at', now(), 'updated_at', now()));
  if likevel is null then
    -- Ligger saken åpen, går det foran (under). Ellers: arkivert e-post = oppgaven er gjort (Tor 22.12.2026)
    if not exists (select 1 from public.gjoremal_sjekk(r.t, r.w, r.src, r.id) s where s.sikker and s.status = 'åpen') then
      select * into ark from public._gjm_arkivert(r.src);
      if ark.id is not null and r.id <> 'norgespris-2027' then
        return jsonb_build_object('resultat', 'finnes_lukket', 'id', ark.id, 't', ark.t, 'status', 'gjort', 'nar', ark.nar, 'hvorfor', ark.hvorfor,
          'hjelp', 'Ikke laget: Tor har arkivert e-posten, og da er oppgaven gjort. Er det noe nytt i en nyere e-post: legg den i src.');
      end if;
    end if;
    for tr in select * from public.gjoremal_sjekk(r.t, r.w, r.src, r.id) s where s.sikker loop
      if tr.status = 'åpen' then
        perform public._gjm_legg_til(tr.id, r, 'lagt_til', tr.hvorfor);
        return jsonb_build_object('resultat', 'lagt_til', 'id', tr.id, 't', tr.t, 'hvorfor', tr.hvorfor);
      end if;
      return jsonb_build_object('resultat', 'finnes_lukket', 'id', tr.id, 't', tr.t, 'status', tr.status, 'nar', tr.nar, 'note', tr.note, 'hvorfor', tr.hvorfor,
        'hjelp', 'Ikke laget. Er det virkelig noe nytt som må gjøres: kall igjen med "likevel": "<hvorfor>".');
    end loop;
  end if;
  select jsonb_agg(jsonb_build_object('id', s.id, 't', s.t, 'status', s.status, 'hvorfor', s.hvorfor)) into lign from public.gjoremal_sjekk(r.t, r.w, r.src, r.id) s where s.status = 'åpen';
  if likevel is not null then r.note := concat_ws(' – ', r.note, 'Laget likevel: ' || likevel); end if;
  perform set_config('gjoremal.sjekket', 'ja', true);
  insert into public.tasks select r.*;
  perform set_config('gjoremal.sjekket', '', true);
  if not exists (select 1 from public.tasks where id = r.id) then return jsonb_build_object('resultat', 'finnes', 't', r.t, 'hjelp', 'Et åpent gjøremål har nøyaktig samme tittel.'); end if;
  if etter is not null then
    kj := public.gjoremal_kjede(array[etter, r.id], coalesce(nullif(p->>'sak', ''), (select t from public.tasks where id = etter)), 'Samme sak (gjoremal_ny)', coalesce((p->>'fast')::boolean, false));
    return jsonb_build_object('resultat', 'steg', 'id', r.id, 'kjede_id', kj);
  end if;
  return jsonb_strip_nulls(jsonb_build_object('resultat', 'ny', 'id', r.id, 'ligner', lign,
    'hjelp', case when lign is not null then 'Er noe i «ligner» samme sak: select gjoremal_kjede(array[''<først>'',''<så>''], ''<sak>'').' end));
end $f$;

create or replace function public.skip_duplicate_task() returns trigger language plpgsql security definer set search_path to '' as $f$
declare tr record; ark record;
begin
  if coalesce(new.done, false) or coalesce(new.dropped, false) then return new; end if;
  if exists (select 1 from public.tasks t where lower(btrim(t.t)) = lower(btrim(new.t))
      and coalesce(t.done, false) = false and coalesce(t.dropped, false) = false and t.id <> new.id) then
    return null;
  end if;
  if coalesce(current_setting('gjoremal.sjekket', true), '') = 'ja' or coalesce(new.origin, '') not in ('claude', 'chat', 'e-post')
     or new.kjede_id is not null or new.e is not null or new.id ~ '^(tody|kjede|betal|loft-okt)-' or exists (select 1 from public.tasks t where t.id = new.id) then
    return new;
  end if;
  begin
    for tr in select * from public.gjoremal_sjekk(new.t, new.w, new.src, new.id) s where s.sikker loop
      if tr.status = 'åpen' then
        perform public._gjm_legg_til(tr.id, new, 'sperret', tr.hvorfor);
        return null;
      end if;
      -- Lukket: bare når det er samme e-post eller samme fakturanummer. Lik tittel er ikke nok: «Godkjenn fire fakturaer i DNB»
      -- kommer igjen med nye fakturaer. Krysset av ved arkivering: _gjm_arkivert under avgjør (skiller en ny e-post fra den gamle).
      if new.id like 'e-%' and tr.status = 'gjort' and tr.nar > current_date - 14 and tr.hvorfor like 'samme %' and coalesce(tr.note, '') !~ 'du arkiverte e-posten' then
        insert into public.gjoremal_samme_sak (hva, task_id, tittel, hvorfor, ider, ny_rad) values ('sperret', tr.id, tr.t, 'alt gjort ' || tr.nar || ' (' || tr.hvorfor || ')', array[tr.id], to_jsonb(new));
        return null;
      end if;
    end loop;
    select * into ark from public._gjm_arkivert(new.src);
    if ark.id is not null and new.id <> 'norgespris-2027' then
      insert into public.gjoremal_samme_sak (hva, task_id, tittel, hvorfor, ider, ny_rad) values ('sperret', ark.id, ark.t, 'arkivert ' || ark.nar || ' (' || ark.hvorfor || ')', array[ark.id], to_jsonb(new));
      return null;
    end if;
  exception when others then raise warning 'gjoremal_sjekk: %', sqlerrm; -- sjekken skal aldri hindre et gjøremål
  end;
  return new;
end $f$;

revoke all on function public._gjm_mid(jsonb), public._gjm_arkivert(jsonb) from public, anon, authenticated;
