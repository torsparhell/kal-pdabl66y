-- Regnskap, alternativ e (Tor 21.12.2026: «Ja fiks e for meg», etter analysen av automatikken):
-- regler først (gratis), Haiku leser det som mangler tekst, live (Haiku + Sonnet ved tvil) foreslår koblingen.
-- Ingen Opus-agent per opplasting; KI-sjekken (fredag, ukentlig reserve) går på Sonnet (planlagt-claude.py).
-- Må kjøres før innboks-skann legges ut (koden bruker ki_lest/ki_feil).

-- 1) E-postvedlegg: når Haiku leste dem, og hva som feilet
alter table innsamling.vedlegg add column if not exists ki_lest timestamptz, add column if not exists ki_feil text;

-- 2) innboks-skann hver 2. min når noe venter (vilkåret er bare SQL og koster ingenting) + egen jobb for e-postvedlegg
select cron.alter_job(28, schedule := '*/2 * * * *');
select cron.schedule('innboks-skann-epost', '1-59/2 * * * *', $c$
select net.http_post(url := 'https:/'||'/oqdjxiokzjepznvhbvkn.supabase.co/functions/v1/innboks-skann',
  body := '{"modus":"epost","maks":15}'::jsonb,
  headers := jsonb_build_object('content-type','application/json','x-nokkel',(select decrypted_secret from vault.decrypted_secrets where name='innboks_rydd')),
  timeout_milliseconds := 150000)
where exists (select 1 from innsamling.vedlegg v left join public.regnskap_vedlegg_vurdering r on r.vedlegg_id = v.id
  where v.mime ~* 'pdf|image' and coalesce(v.storrelse, 0) <= 4500000 and v.sti is not null
    and length(regexp_replace(coalesce(v.tekst, ''), '<!--.*?-->', '', 'g')) < 40
    and (v.ki_lest is null or (v.ki_feil is not null and v.ki_lest <= now() - interval '1 hour' and v.laget >= now() - interval '3 days'))
    and (r.hjemme or (r.vedlegg_id is null and v.laget >= now() - interval '3 days' and coalesce(v.storrelse, 0) > 30000)))
$c$);

-- 3) Nye bilag fra appen: hent Fiken-innboksen nå og kjør reglene. Lesing (Haiku) og forslag (live) følger av seg selv
--    innen et par minutter. Før startet denne hele Opus-agenten (ca. 0,26 USD) for hver opplasting.
create or replace function public.regnskap_nye_bilag_sjekk()
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare n int;
begin
  if not is_owner() then raise exception 'Ikke tilgang'; end if;
  perform fiken.hent_innboks();
  n := regnskap_koble();
  return jsonb_build_object('koblet', n, 'ki', 'startet');
end $$;
revoke all on function public.regnskap_nye_bilag_sjekk() from public, anon;
grant execute on function public.regnskap_nye_bilag_sjekk() to authenticated;

-- 4) planlagt_jobb viser riktig modell for ki-sjekk
update public.planlagt_jobb set modell = 'claude-sonnet-5-5' where jobb = 'ki-sjekk';
