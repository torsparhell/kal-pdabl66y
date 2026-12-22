-- Varselet kl. 10:05 22.12.2026 («6 ting å se på …») gjaldt feil fra dagen før som alt var løst, og et anslag som regnet
-- engangsgjennomgangen 21.12 med i dagssnittet. Fra nå:
--   · Tor varsles bare når han må gjøre noe: kreditten avvises, eller anslaget går over kreditten. Én gang per sak.
--   · En feil er løst når samme jobb eller funksjon har gått fint etterpå. Løste feil står i «lost», ikke i «problemer».
--   · Resten går til feiljakt_funn (nokkel kreditt-vakt:…), og lukkes igjen når den er løst.
--   · Engangsjobber (gjennomgang og retting) teller i brukt, ikke i snittet framover.
create or replace function public.kreditt_lost(p_type text, p_jobb text, p_ts timestamptz)
returns boolean language sql stable security definer set search_path to 'public', 'pg_temp' as $f$
  select case
    when p_ts is null then false
    when p_type in ('api-feil', 'kreditt-avvist') then
      case when p_jobb = 'claude-proxy'   -- vellykkede kall gjennom proxyen logges bare som kjøring
        then exists (select 1 from kreditt_kjoring k where k.status = 'ok' and k.kost_usd > 0 and coalesce(k.ferdig, k.startet) > p_ts)
        else exists (select 1 from ki_kall k where k.funksjon = p_jobb and k.status < 400 and k.tid > p_ts) end
    -- Nektet tilgang: løst når neste kjøring gikk uten. Engangsjobber har ingen neste kjøring
    when p_type in ('nektet', 'forbudt-sql', 'nettkall-stoppet') then p_jobb in ('gjennomgang', 'retting')
      or exists (select 1 from kreditt_kjoring k where split_part(k.jobb, ':', 1) = p_jobb and k.status = 'ok' and k.startet > p_ts)
    when p_type like 'kjoring-%' then exists (select 1 from kjoringer k where k.type = p_jobb and k.status in ('ok', 'tom') and k.startet > p_ts)
    when p_type in ('skippet', 'feilet', 'hengt') then exists (select 1 from kreditt_kjoring k where k.jobb = p_jobb and k.status in ('ok', 'tom') and k.startet > p_ts)
    else false end
$f$;
revoke all on function public.kreditt_lost(text, text, timestamptz) from public, anon, authenticated, kjoring;
grant execute on function public.kreditt_lost(text, text, timestamptz) to service_role;

alter table public.kreditt_vakt_logg add column if not exists tor text[] not null default '{}';
comment on column public.kreditt_vakt_logg.tor is 'Det Tor fikk varsel om: avvist, anslag';

do $do$
declare d text := pg_get_functiondef('public.kreditt_helse(integer)'::regprocedure); r record; ny text;
begin
  if position('kreditt_lost(' in d) > 0 then return; end if;
  for r in select * from (values
    ('  snitt7 numeric; a record;', E'  snitt7 numeric; a record; apne jsonb := ''[]''::jsonb; lost jsonb := ''[]''::jsonb; siste_ok timestamptz; engangs numeric;'),
    ('p := p || jsonb_build_object(''type'', ''skippet'', ''jobb'', j.jobb, ''tid''', 'p := p || jsonb_build_object(''type'', ''skippet'', ''ts'', s, ''jobb'', j.jobb, ''tid'''),
    ('p := p || jsonb_build_object(''type'', ''skippet'', ''jobb'', ''avkryss'', ''tid''', 'p := p || jsonb_build_object(''type'', ''skippet'', ''ts'', (s + interval ''7 hours'') at time zone ''Europe/Oslo'', ''jobb'', ''avkryss'', ''tid'''),
    ('p := p || jsonb_build_object(''type'', coalesce(nullif(j.status, ''''), ''hengt''), ''jobb'', j.jobb,', 'p := p || jsonb_build_object(''type'', coalesce(nullif(j.status, ''''), ''hengt''), ''ts'', j.startet, ''jobb'', j.jobb,'),
    ('p := p || jsonb_build_object(''type'', ''kjoring-'' || j.status, ''jobb'', j.type,', 'p := p || jsonb_build_object(''type'', ''kjoring-'' || j.status, ''ts'', j.startet, ''jobb'', j.type,'),
    ('p := p || jsonb_build_object(''type'', ''kreditt-avvist'', ''jobb'', j.funksjon,', 'p := p || jsonb_build_object(''type'', ''kreditt-avvist'', ''ts'', j.siste, ''stans'', not coalesce(siste_ok > j.siste, false), ''jobb'', j.funksjon,'),
    ('select funksjon, count(*) n, count(*) filter (where status = 429) n429,', 'select funksjon, max(tid) siste, count(*) n, count(*) filter (where status = 429) n429,'),
    ('p := p || jsonb_build_object(''type'', ''api-feil'', ''jobb'', j.funksjon,', 'p := p || jsonb_build_object(''type'', ''api-feil'', ''ts'', j.siste, ''jobb'', j.funksjon,'),
    ('select jobb, kode, count(*) n, left(max(melding), 120) melding from kjoring_nektet', 'select jobb, kode, max(tid) siste, count(*) n, left(max(melding), 120) melding from kjoring_nektet'),
    ('      ''jobb'', j.jobb, ''hva'', j.n || '' ganger: '' || j.melding);', '      ''ts'', j.siste, ''jobb'', j.jobb, ''hva'', j.n || '' ganger: '' || j.melding);'),
    ('  select coalesce(sum(kost_usd), 0) / 7 into snitt7 from kreditt_forbruk where tid > now() - interval ''7 days'';',
     E'  -- Snittet framover: faste kjøringer og live hver for seg, delt på dagene de har gått (høyst sju). Engangsjobber er ikke med.\n'
     '  select coalesce(sum(x.kost / x.dager), 0) into snitt7 from (\n'
     '    select sum(kost_usd) kost, greatest(1, extract(epoch from now() - min(tid)) / 86400) dager from kreditt_forbruk\n'
     '     where tid > now() - interval ''7 days'' and kilde !~ ''^kjoring:(gjennomgang|retting)(:|$)'' group by kilde like ''kjoring:%'') x;\n'
     '  select coalesce(sum(kost_usd), 0) into engangs from kreditt_forbruk where tid >= periode_start and kilde ~ ''^kjoring:(gjennomgang|retting)(:|$)'';'),
    ('jsonb_build_object(''type'', ''kreditt'', ''hva''', 'jsonb_build_object(''type'', case when anslag > o.mnd_kreditt_usd then ''kreditt'' else ''kreditt-naer'' end, ''hva'''),
    ('           where k.startet > fra and k.kost_usd > greatest(1, 2.5 * x.snitt) loop', '           where k.startet > fra and k.kost_usd > greatest(1, 2.5 * x.snitt) and k.jobb !~ ''^(gjennomgang|retting)(:|$)'' loop'),
    ('  for j in select funksjon, count(*) n, max(tid) siste, left(max(feil), 160)', E'  select greatest((select max(tid) from ki_kall where status < 400),\n    (select max(coalesce(ferdig, startet)) from kreditt_kjoring where status = ''ok'' and kost_usd > 0)) into siste_ok;\n  for j in select funksjon, count(*) n, max(tid) siste, left(max(feil), 160)'),
    (E'  return jsonb_build_object(\n    ''problemer'', p,', E'  select coalesce(jsonb_agg(x - ''ts'') filter (where not q.er_lost), ''[]''::jsonb), coalesce(jsonb_agg(x - ''ts'' - ''stans'') filter (where q.er_lost), ''[]''::jsonb) into apne, lost\n    from (select x, kreditt_lost(x->>''type'', x->>''jobb'', (x->>''ts'')::timestamptz) er_lost from jsonb_array_elements(p) x) q;\n  return jsonb_build_object(\n    ''problemer'', apne,\n    ''lost'', lost,'),
    ('      ''snitt_per_dogn_usd'', round(snitt7, 2),', E'      ''engangsjobber_usd'', round(engangs, 2),\n      ''snitt_per_dogn_usd'', round(snitt7, 2),')) v(fra, til) loop
    ny := replace(d, r.fra, r.til);
    if ny = d then raise exception 'kreditt_helse: fant ikke «%»', r.fra; end if;
    d := ny;
  end loop;
  execute d;
end $do$;

create or replace function public.kreditt_vakt()
returns jsonb language plpgsql security definer set search_path to 'public', 'pg_temp' as $f$
declare h jsonb; t jsonb; x jsonb; v_tor text[] := '{}'; nokler text[] := '{}'; v_n text; siste_ok timestamptz; periode_start date; slutt date; v_fra timestamptz;
begin
  if to_char(now() at time zone 'Europe/Oslo', 'HH24') not in ('10', '20') then return null; end if;
  h := kreditt_helse(1); t := h->'tall';
  select case when extract(day from dag) >= fornyes_dag then date_trunc('month', dag)::date else (date_trunc('month', dag) - interval '1 month')::date end + (fornyes_dag - 1)
    into periode_start from (select (now() at time zone 'Europe/Oslo')::date dag, fornyes_dag from kreditt_oppsett where id = 1) o;
  slutt := (periode_start + interval '1 month')::date;

  -- 1. Tor: bare når han må gjøre noe, og én gang per sak
  if exists (select 1 from jsonb_array_elements(h->'problemer') p where p->>'type' = 'kreditt-avvist' and (p->>'stans')::boolean) then
    select greatest((select max(tid) from ki_kall where status < 400), (select max(coalesce(ferdig, startet)) from kreditt_kjoring where status = 'ok' and kost_usd > 0)) into siste_ok;
    if not exists (select 1 from kreditt_vakt_logg where 'avvist' = any(tor) and tid > coalesce(siste_ok, '-infinity')) then
      select min(tid) into v_fra from ki_kall where status >= 400 and tid > coalesce(siste_ok, '-infinity')
        and (feil ilike '%credit%' or feil ilike '%billing%' or feil ilike '%balance%' or feiltype ilike '%billing%');
      perform planlagt_push('Anthropic har sagt nei til alle kall siden ' || to_char(coalesce(v_fra, now()) at time zone 'Europe/Oslo', 'DD.MM "kl." HH24:MI')
          || '. Gjennomgangen av e-post og kalender står stille. Åpne console.anthropic.com, trykk Billing, og se om kreditten er brukt opp eller kortet er avvist.',
        'Kreditten til Claude er stoppet', 'kreditt_vakt', jsonb_build_object('problemer', h->'problemer', 'tall', t));
      v_tor := v_tor || 'avvist'::text;
    end if;
  end if;
  if exists (select 1 from jsonb_array_elements(h->'problemer') p where p->>'type' = 'kreditt')
     and not exists (select 1 from kreditt_vakt_logg where 'anslag' = any(tor) and (tid at time zone 'Europe/Oslo')::date >= periode_start) then
    perform planlagt_push(format('%s av %s dollar er brukt. Fortsetter det slik, blir det %s dollar før kreditten fylles på %s. Skriv «kutt i kjøringene» til Claude, eller kjøp mer på console.anthropic.com under Billing.',
        round((t->>'brukt_usd')::numeric), t->>'kreditt_usd', t->>'anslag_periode_usd', to_char(slutt, 'DD.MM')),
      'Kreditten til Claude rekker ikke', 'kreditt_vakt', jsonb_build_object('problemer', h->'problemer', 'tall', t));
    v_tor := v_tor || 'anslag'::text;
  end if;

  -- 2. Resten til feilregisteret, så Claude tar det
  for x in select * from jsonb_array_elements(h->'problemer') loop
    continue when x->>'type' = 'kreditt' or (x->>'type' = 'kreditt-avvist' and (x->>'stans')::boolean);
    -- tallene i «hva» skifter fra gang til gang, så de er ikke med i nøkkelen
    v_n := 'kreditt-vakt:' || (x->>'type') || ':' || coalesce(x->>'jobb', left(regexp_replace(x->>'hva', '[0-9.,]+\s*', '', 'g'), 60), '');
    nokler := nokler || v_n;
    insert into feiljakt_funn (nokkel, kilde, alvor, tekst, status, notat, app, kategori)
      values (v_n, 'vakt', case when x->>'type' in ('kreditt-avvist', 'kreditt-feil') then 'hoy' else 'middels' end,
        left(concat_ws(' ', 'Faste kjøringer:', x->>'type', x->>'jobb', x->>'tid', x->>'hva'), 400), 'ny', left(x->>'feil', 400), 'oppsett', 'drift')
      on conflict (nokkel) do update set sist = now(), tekst = excluded.tekst, notat = case when feiljakt_funn.status = 'rettet' then excluded.notat else feiljakt_funn.notat end,
        status = case when feiljakt_funn.status = 'rettet' then 'ny' else feiljakt_funn.status end;
  end loop;
  update feiljakt_funn set status = 'rettet', sist = now(), notat = concat_ws(' – ', notat, 'løst: gikk fint etterpå (' || to_char(now() at time zone 'Europe/Oslo', 'DD.MM HH24:MI') || ')')
    where nokkel like 'kreditt-vakt:%' and status in ('ny', 'sett') and not nokkel = any(nokler);

  insert into kreditt_vakt_logg (problemer, tall, varslet, tor) values (h->'problemer', t, cardinality(v_tor) > 0, v_tor);
  delete from kreditt_vakt_logg where tid < now() - interval '60 days';
  return h || jsonb_build_object('varslet_tor', to_jsonb(v_tor));
end $f$;
revoke all on function public.kreditt_vakt() from public, anon, authenticated, kjoring;
grant execute on function public.kreditt_vakt() to service_role;

-- Drive-dokumenter: vinduet «endret siste 26 timer» gjorde at dokumenter hentet senere, eller med nye kommentarer, aldri ble lest.
update public.config set version = version + 1, oppdatert = now(), tekst = replace(replace(tekst,
  'arbeidsdokumentene og alt Tor har endret siste døgn ligger i innsamling.drive', 'arbeidsdokumentene og alt som er endret, ligger i innsamling.drive til det er gått gjennom'),
  'left(tekst, 20000) tekst, kommentarer from innsamling.drive where endret > now() - interval ''26 hours'' and behandlet_at is null order by endret desc;',
  'left(tekst, case when endret > now() - interval ''26 hours'' then 20000 else 4000 end) tekst, kommentarer from innsamling.drive where behandlet_at is null and not fast and tekst is not null order by endret desc limit 20; (høyst 20 om gangen; resten kommer neste dag. Gamle dokumenter: bare det som fortsatt gjelder.) Filer uten tekst kan ikke leses her: update innsamling.drive set behandlet_at = now(), behandlet_notat = ''ingen tekst å lese'' where behandlet_at is null and not fast and tekst is null;')
  where id = 'instruks-kalender' and tekst like '%interval ''26 hours'' and behandlet_at is null%';
