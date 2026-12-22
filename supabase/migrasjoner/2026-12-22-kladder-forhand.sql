-- Tor 22.12.2026 kl. 09:55: kladder på forhånd (Haiku), men de dukker aldri opp før han ber om dem. Reglene: config «kladder-forhand».
-- Bygger på brev-si forhånd (tabellen brev_si, forhand = true). Mottakeren er alltid avsenderen av e-posten, aldri noe Haiku skrev.
create or replace function innsamling.ferdig_utkast_epost(p_mid text)
returns jsonb language sql stable security definer set search_path to '' as $f$
  with b as (
    select b.id, b.svar, b.laget, lower(trim(both '<> ' from p_mid)) mid
      from public.brev_si b
     where b.forhand and lower(b.message_id) = lower(trim(both '<> ' from p_mid)) and b.laget > now() - interval '14 days'
     order by b.laget desc limit 1),
  e as (
    select e.* from innsamling.epost e, b where lower(trim(both '<> ' from e.message_id)) = b.mid and e.rolle <> 'sendt'
     order by (e.rolle = 'innboks') desc limit 1),
  v as (
    select v.value x, 1 niva, v.ordinality n from b, jsonb_array_elements(coalesce(b.svar->'valg', '[]'::jsonb)) with ordinality v
    union all
    select n.value, 2, v.ordinality * 10 + n.ordinality from b, jsonb_array_elements(coalesce(b.svar->'valg', '[]'::jsonb)) with ordinality v,
      jsonb_array_elements(case when jsonb_typeof(v.value #> '{neste,valg}') = 'array' then v.value #> '{neste,valg}' else '[]'::jsonb end) with ordinality n)
  select jsonb_build_object('til', e.fra, 'konto', e.konto, 'emne', regexp_replace(coalesce(e.emne, ''), '^\s*((re|sv|vs|fw|fwd)\s*:\s*)*', 'Sv: ', 'i'),
           'tekst', v.x->>'tekst', 'laget', b.laget, 'message_id', e.message_id)
    from b, e, v
   where v.x->>'type' = 'utkast' and coalesce(v.x->>'tekst', '') <> '' and coalesce(e.fra, '') <> ''
     and not exists (select 1 from innsamling.epost n, innsamling.epost d
                      where lower(trim(both '<> ' from d.message_id)) = b.mid and d.trad is not null and n.trad = d.trad and n.dato > b.laget)
   order by v.niva, v.n limit 1
$f$;
create or replace function innsamling.ferdig_utkast(p_task text)
returns jsonb language sql stable security definer set search_path to '' as $f$
  select u.x from (
    select e.dato, innsamling.ferdig_utkast_epost(te.message_id) x
      from public.tasks_epost te join innsamling.epost e on e.message_id = te.message_id and e.rolle <> 'sendt'
     where te.task_id = p_task and te.message_id is not null) u
   where u.x is not null order by u.dato desc limit 1
$f$;

create or replace function innsamling.rydd_forhand()
returns integer language plpgsql security definer set search_path to '' as $f$
declare n int;
begin
  with ute as (
    select b.id from public.brev_si b
     where b.forhand and b.valgt is null and b.hint is null
       and (b.laget < now() - interval '14 days'
         -- Tor har svart i tråden
         or exists (select 1 from innsamling.epost d join innsamling.epost s on s.trad = d.trad and s.rolle = 'sendt' and s.dato > d.dato
                     where d.trad is not null and lower(trim(both '<> ' from d.message_id)) = lower(b.message_id))
         -- gjøremålet er ferdig eller strøket, og ingen andre åpne gjøremål hører til e-posten
         or (exists (select 1 from public.tasks_epost te where lower(trim(both '<> ' from te.message_id)) = lower(b.message_id))
             and not exists (select 1 from public.tasks_epost te join public.tasks t on t.id = te.task_id
                              where lower(trim(both '<> ' from te.message_id)) = lower(b.message_id)
                                and not coalesce(t.done, false) and not coalesce(t.dropped, false)))))
  delete from public.brev_si b using ute where b.id = ute.id;
  get diagnostics n = row_count;
  return n;
end $f$;
revoke all on function innsamling.ferdig_utkast_epost(text), innsamling.ferdig_utkast(text), innsamling.rydd_forhand() from public, anon, authenticated, kjoring;
grant execute on function innsamling.ferdig_utkast_epost(text), innsamling.ferdig_utkast(text), innsamling.rydd_forhand() to service_role;
select cron.schedule('rydd-forhand', '37 2 * * *', 'select innsamling.rydd_forhand()');
