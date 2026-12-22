-- Brev 22.12.2026 (Tor kl. 14:56): Claude kan lage utkast på alle kontoene i Brev, ikke bare kasserer-kontoen.
-- Hele utkastet lagres i raden. Brev legger det i Kladd hos kontoen første gang appen åpnes, og da er det en vanlig
-- kladd som synkes til Gmail/IMAP. Rader uten tekst virker som før (kladden er alt laget av Gmail-koblingen).
-- Nytt utkast lages med: select public.brev_utkast_ny(jsonb_build_object('konto',…,'til',…,'emne',…,'tekst',…,'grunn',…));

alter table public.brev_claude_utkast
  add column if not exists tekst text,
  add column if not exists kopi text,
  add column if not exists blindkopi text,
  add column if not exists synk_tatt timestamptz,
  add column if not exists synket timestamptz;

-- Nye felter sist i lista: eldre Brev-versjoner overser dem.
drop function if exists public.brev_claude_utkast_liste(text);
create function public.brev_claude_utkast_liste(p_token text)
 returns table(id uuid, konto text, til text, emne text, grunn text, laget timestamp with time zone, task_id text, task_tittel text,
               tekst text, kopi text, blindkopi text, synket timestamp with time zone)
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  return query select u.id, u.konto, u.til, u.emne, u.grunn, u.laget, t.id, t.t,
      case when u.synket is null then u.tekst end, u.kopi, u.blindkopi, u.synket
    from public.brev_claude_utkast u
    left join public.tasks t on t.id = u.task_id and coalesce(t.done, false) = false
      and coalesce(t.dropped, false) = false and t.e is null
    where u.ferdig is null order by u.laget;
end; $function$;
revoke all on function public.brev_claude_utkast_liste(text) from public;
grant execute on function public.brev_claude_utkast_liste(text) to anon, authenticated, service_role;

-- Eldre Brev-versjoner merker en rad ferdig når de ikke finner kladden. Et utkast som ikke er lagt i Kladd ennå
-- (eller nettopp er lagt der), skal ikke forsvinne slik.
create or replace function public.brev_claude_utkast_ferdig(p_token text, p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  update public.brev_claude_utkast set ferdig = now()
    where id = p_id and ferdig is null and (tekst is null or synket < now() - interval '5 minutes');
end; $function$;

grant execute on function public.brev_claude_utkast_ferdig(text, uuid) to anon, authenticated, service_role;

-- Én enhet om gangen legger utkastet i Kladd. Svarer true til den som fikk det. Blir den avbrutt, kan en annen ta det etter to minutter.
create or replace function public.brev_claude_utkast_ta(p_token text, p_id uuid)
 returns boolean
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  update public.brev_claude_utkast set synk_tatt = now()
    where id = p_id and ferdig is null and synket is null and tekst is not null
      and (synk_tatt is null or synk_tatt < now() - interval '2 minutes');
  return found;
end; $function$;
revoke all on function public.brev_claude_utkast_ta(text, uuid) from public;
grant execute on function public.brev_claude_utkast_ta(text, uuid) to anon, authenticated, service_role;

create or replace function public.brev_claude_utkast_synket(p_token text, p_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to ''
as $function$
begin
  perform public._brev_sjekk_token(p_token);
  update public.brev_claude_utkast set synket = now() where id = p_id and synket is null;
end; $function$;
revoke all on function public.brev_claude_utkast_synket(text, uuid) from public;
grant execute on function public.brev_claude_utkast_synket(text, uuid) to anon, authenticated, service_role;

-- Bare for Claude (SQL direkte) og Edge-funksjonene. Stopper når kontoen ikke finnes i Brev, ellers ble utkastet aldri synlig.
create or replace function public.brev_utkast_ny(p jsonb)
 returns uuid
 language plpgsql
 security definer
 set search_path to ''
as $function$
declare v_konto text; v_id uuid;
begin
  select k.epost into v_konto from public.brev_push_kontoer k where lower(k.epost) = lower(btrim(p->>'konto')) limit 1;
  if v_konto is null then
    raise exception 'Kontoen finnes ikke i Brev. Velg en av: %', (select string_agg(epost, ', ' order by epost) from public.brev_push_kontoer);
  end if;
  if coalesce(btrim(p->>'til'), '') !~ '@' then raise exception 'mangler mottaker (til)'; end if;
  if coalesce(btrim(p->>'emne'), '') = '' then raise exception 'mangler emne'; end if;
  if coalesce(btrim(p->>'tekst'), '') = '' then raise exception 'mangler tekst'; end if;
  insert into public.brev_claude_utkast (konto, til, emne, tekst, kopi, blindkopi, grunn, task_id)
    values (v_konto, btrim(p->>'til'), btrim(p->>'emne'), p->>'tekst', nullif(btrim(p->>'kopi'), ''), nullif(btrim(p->>'blindkopi'), ''),
            nullif(btrim(p->>'grunn'), ''), nullif(btrim(p->>'task_id'), ''))
    returning id into v_id;
  return v_id;
end; $function$;
revoke all on function public.brev_utkast_ny(jsonb) from public, anon, authenticated;
grant execute on function public.brev_utkast_ny(jsonb) to service_role;
