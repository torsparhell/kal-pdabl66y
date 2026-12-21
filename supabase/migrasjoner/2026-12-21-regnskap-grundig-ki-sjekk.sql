-- Grundig KI-sjekk når noe trenger den (Tor 21.12.2026, skissen med ett statuskort: «Alt sjekket» / «N bilag til grundig
-- KI-sjekk» / «Leser N nye bilag»). Før: én fast kjøring fredag, og «Kjør nå» som bare laget kontoforslag.
-- Nå: det live ikke klarte (ingen sikker kobling, feil) står som «venter»; den grundige sjekken (planlagt jobb ki-sjekk,
-- Sonnet) starter av seg selv 30 min etter, høyst 4 ganger i døgnet, eller når Tor trykker «Sjekk nå».

alter table public.regnskap_ki_sjekk_kjoring add column if not exists detaljer jsonb;

-- Ferdigmelding med det sjekken så på: [{"navn": "...", "utfall": "Koblet til ..."|"Trenger deg: ..."}]
drop function if exists public.regnskap_ki_sjekk_ferdig(bigint, text, integer);
create or replace function public.regnskap_ki_sjekk_ferdig(p_id bigint, p_oppsummering text, p_funn integer default 0, p_detaljer jsonb default null)
returns void language sql security definer set search_path to 'public' as $$
  update regnskap_ki_sjekk_kjoring set ferdig = now(), oppsummering = left(p_oppsummering, 120), funn = coalesce(p_funn, 0),
         detaljer = case when jsonb_typeof(p_detaljer) = 'array' then p_detaljer end
  where id = p_id;
$$;
revoke all on function public.regnskap_ki_sjekk_ferdig(bigint, text, integer, jsonb) from public, anon;

-- Det som venter på grundig sjekk: live-saker etter siste ferdige grundige sjekk som ikke ble koblet og fortsatt er åpne
create or replace function public.regnskap_grundig_venter()
returns table (kilde text, kilde_id text, ferdig timestamptz, navn text, hvorfor text)
language sql stable security definer set search_path to 'public', 'fiken', 'innsamling' as $$
  with g as (select coalesce(max(startet), '-infinity'::timestamptz) t from regnskap_ki_sjekk_kjoring where ferdig is not null)
  select l.kilde, l.kilde_id, l.ferdig,
         case l.kilde
           when 'innboks' then coalesce((select n.navn from regnskap_vedlegg_navn n where n.nokkel = 'innboks:' || l.kilde_id),
                                        (select i.navn from fiken.innboks i where i.document_id::text = l.kilde_id), 'Bilag i Fiken-innboksen')
           when 'epost' then coalesce((select n.navn from regnskap_vedlegg_navn n where n.nokkel = 'epost:' || l.kilde_id),
                                      (select v.filnavn from innsamling.vedlegg v where v.id::text = l.kilde_id), 'E-postvedlegg')
           else coalesce((select concat_ws(' · ', to_char(b.dato, 'FMDD.FMMM'), coalesce(b.tittel, b.mottaker), to_char(abs(b.belop), 'FM999G999D00') || ' kr')
                            from regnskap_banklinjer b where b.linje_id::text = l.kilde_id), 'Banklinje') end,
         case when l.feil is not null then 'Live-sjekken feilet' else 'Live fant ingen sikker kobling' end
    from regnskap_live_ko l, g
   where l.ferdig is not null and l.ferdig > g.t and coalesce(l.resultat, '') <> 'koblet'
     and not exists (select 1 from regnskap_kobling k where (k.kilde = l.kilde and k.kilde_id::text = l.kilde_id)
                                                         or (l.kilde = 'banklinje' and k.mal = 'banklinje' and k.mal_id::text = l.kilde_id))
     and case l.kilde
           when 'innboks' then exists (select 1 from fiken.innboks_ubrukt u where u.document_id::text = l.kilde_id)
                           and not exists (select 1 from regnskap_innboks_forklaring f where f.document_id::text = l.kilde_id
                                            and (f.fest_kjop_id is not null or f.fest_bilag_id is not null))
           when 'epost' then exists (select 1 from regnskap_vedlegg_vurdering r where r.vedlegg_id::text = l.kilde_id and r.hjemme and r.fort_postering is null)
           else exists (select 1 from regnskap_banklinjer_status b where b.linje_id::text = l.kilde_id
                         and not coalesce(b.ignorert, false) and b.fort_id is null)
         end
   order by l.ferdig;
$$;

create or replace function public.regnskap_grundig_kjorer() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from kreditt_kjoring where jobb = 'ki-sjekk' and ferdig is null and startet > now() - interval '40 minutes')
      or exists (select 1 from regnskap_ki_sjekk_kjoring where ferdig is null and startet > now() - interval '30 minutes')
      or exists (select 1 from regnskap_ki_manuell where sist > now() - interval '3 minutes');
$$;

-- Starter grundig sjekk. p_tor = Tor trykket «Sjekk nå» (ingen ventetid); ellers bare når noe har ventet i 30 min.
-- Høyst 4 automatiske starter per døgn (Oslo-tid); Tors trykk teller ikke mot taket.
create or replace function public.regnskap_grundig_start(p_tor boolean default false) returns text
language plpgsql security definer set search_path to 'public' as $$
declare eldste timestamptz; idag int;
begin
  if p_tor and not is_owner() then raise exception 'Ikke tilgang'; end if;
  if regnskap_grundig_kjorer() then return 'går'; end if;
  if not p_tor then
    select min(ferdig) into eldste from regnskap_grundig_venter();
    if eldste is null or eldste > now() - interval '30 minutes' then return 'venter ikke'; end if;
    select count(*) into idag from kreditt_kjoring
     where jobb = 'ki-sjekk' and (startet at time zone 'Europe/Oslo')::date = (now() at time zone 'Europe/Oslo')::date;
    if idag >= 4 then return 'tak'; end if;
  end if;
  insert into regnskap_ki_manuell (id, sist) values (1, now()) on conflict (id) do update set sist = now();
  perform planlagt_start('ki-sjekk');
  return 'startet';
end $$;
revoke all on function public.regnskap_grundig_start(boolean) from public, anon;
grant execute on function public.regnskap_grundig_start(boolean) to authenticated;

-- Hvert 10. minutt: start når noe har ventet i 30 min (koster ingenting når ingenting venter)
select cron.schedule('regnskap-grundig', '*/10 * * * *', $c$select public.regnskap_grundig_start(false)$c$);

-- Status til kortet: de gamle feltene står (eldre app), nye felter for kortet
create or replace function public.regnskap_ki_status()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with k as (select max(coalesce(ferdig, startet)) t from regnskap_ki_kjoring where feil is null and ferdig is not null),
       b as (select ferdig t, oppsummering from regnskap_ki_sjekk_kjoring where ferdig is not null order by ferdig desc limit 1),
       d as (select ferdig t, oppsummering, detaljer from regnskap_ki_sjekk_kjoring where ferdig is not null and noe_nytt order by ferdig desc limit 1),
       v as (select * from regnskap_grundig_venter())
  select jsonb_build_object(
    'sist', extract(epoch from greatest((select t from k), (select t from b)))::bigint,
    'billig', extract(epoch from (select t from b))::bigint,
    'dyr', extract(epoch from (select t from d))::bigint,
    'oppsummering', (select oppsummering from b),
    'dyr_oppsummering', (select oppsummering from d),
    'jobber', exists(select 1 from regnskap_ki_kjoring where ferdig is null and startet > now() - interval '5 minutes')
              or exists(select 1 from regnskap_ki_sjekk_kjoring where ferdig is null and startet > now() - interval '30 minutes'),
    'feil', (select feil from regnskap_ki_kjoring where ferdig is not null order by id desc limit 1),
    'live_sist', extract(epoch from (select max(ferdig) from regnskap_live_ko))::bigint,
    'live_venter', (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)),
    -- Kortet (21.12.2026)
    'grundig_sist', extract(epoch from (select t from d))::bigint,
    'grundig_oppsummering', (select oppsummering from d),
    'grundig_detaljer', coalesce((select detaljer from d), '[]'::jsonb),
    'grundig_jobber', regnskap_grundig_kjorer(),
    'grundig_auto', extract(epoch from (select min(ferdig) + interval '30 minutes' from v))::bigint,
    'venter', coalesce((select jsonb_agg(jsonb_build_object('navn', navn, 'hvorfor', hvorfor)) from v), '[]'::jsonb),
    'leser', (select count(*) from fiken.innboks i where i.borte_siden is null and i.ubrukt
                and not exists (select 1 from fiken.innboks_skann s where s.document_id = i.document_id))
           + (select count(*) from innsamling.vedlegg x join regnskap_vedlegg_vurdering r on r.vedlegg_id = x.id and r.hjemme
               where x.mime ~* 'pdf|image' and x.ki_lest is null
                 and length(regexp_replace(coalesce(x.tekst, ''), '<!--.*?-->', '', 'g')) < 40)
           + (select count(*) from regnskap_live_ko where ferdig is null and (resultat is distinct from 'feil' or forsok < 3)))
  where public.is_owner();
$$;

grant execute on function public.regnskap_ki_sjekk_ferdig(bigint, text, integer, jsonb) to kjoring, authenticated;
revoke all on function public.regnskap_grundig_venter() from public, anon;
grant execute on function public.regnskap_grundig_venter() to kjoring;
revoke all on function public.regnskap_grundig_kjorer() from public, anon;
grant execute on function public.regnskap_grundig_kjorer() to authenticated, kjoring;
