-- Regnskap: hvilke dager hver kurskostnad gjelder, lest fra bilagene (Tor 12.12.2026: «Datoene må jo matche eller være
-- tydelige at de ikke er det!»). Fylles av edge regnskap-epostindeks {kursdatoer:true} hver time (cron regnskap-kursdatoer).
create table if not exists public.regnskap_kurs_gjelder (
  purchase_id bigint primary key,
  fra date,
  til date,
  kilde text,
  lest timestamptz not null default now()
);
alter table public.regnskap_kurs_gjelder enable row level security;
drop policy if exists owner_all on public.regnskap_kurs_gjelder;
create policy owner_all on public.regnskap_kurs_gjelder for all using (public.is_owner()) with check (public.is_owner());

-- Lest for hånd fra PDF-ene Tor sendte 12.12.2026
insert into public.regnskap_kurs_gjelder (purchase_id, fra, til, kilde) values
  (15114965593, '2026-10-06', '2026-10-08', '«Invoice.pdf»: Listekurs 7-8 oktober 2026 på hotellfakturaen'),
  (15039785404, '2026-10-13', '2026-10-15', '«Invoice.pdf»: Listekurs 14-15 oktober 2026 på hotellfakturaen')
on conflict (purchase_id) do update set fra = excluded.fra, til = excluded.til, kilde = excluded.kilde;

create or replace function public.regnskap_kurs()
 returns jsonb language plpgsql security definer set search_path to '' as $function$
declare v jsonb;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  select jsonb_build_object(
    'kostnader', coalesce((select jsonb_agg(jsonb_build_object(
        'handel', k.purchase_id, 'dato', k.dato, 'leverandor', k.leverandor,
        'tekst', l->>'description', 'konto', l->>'account',
        'belop', (coalesce((l->>'netPrice')::numeric,0) + coalesce((l->>'vat')::numeric,0)) / 100,
        'uten_bilag', jsonb_array_length(coalesce(k.data->'purchaseAttachments','[]'::jsonb)) = 0,
        'betalt', k.data->'payments'->0->>'date', 'forfall', k.forfall,
        'gjelder_fra', g.fra, 'gjelder_til', g.til, 'gjelder_kilde', case when g.fra is not null then g.kilde end) order by k.dato)
      from fiken.kjop k cross join lateral jsonb_array_elements(k.data->'lines') l
      left join public.regnskap_kurs_gjelder g on g.purchase_id = k.purchase_id
      where k.dato > current_date - 550
        and (l->>'account' = '6864' or (l->>'account' like '68%' and l->>'description' ilike '%kurs%'))), '[]'),
    'epost', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'dato', e.dato, 'fra', e.fra_navn, 'emne', e.emne,
        'tekst', left(e.tekst, 1500)) order by e.dato desc)
      from innsamling.epost e
      where e.konto = 'kasserer' || chr(64) || 'oslo.lokmann.no' and e.dato > now() - interval '550 days'
        and (e.emne ilike '%kurs%' or ((e.fra_navn ilike '%odin%' or e.fra_navn ilike '%grenne%' or e.fra_navn ilike '%studieutvalg%')
             and e.tekst ilike '%kurs%'))), '[]'),
    'oslo', coalesce((select jsonb_agg(jsonb_build_object('handel', o.handel, 'tekst', o.tekst, 'belop', o.belop))
      from public.regnskap_kurs_oslo o), '[]')
  ) into v;
  return v;
end $function$;

-- Til kontrollen på Send faktura
create or replace function public.regnskap_kurs_gjelder_for(p_kjop bigint[])
 returns jsonb language sql stable security definer set search_path to '' as $$
  select coalesce(jsonb_agg(jsonb_build_object('kjop', g.purchase_id, 'fra', g.fra, 'til', g.til, 'kilde', g.kilde)), '[]'::jsonb)
    from public.regnskap_kurs_gjelder g
   where public.is_owner() and g.purchase_id = any(p_kjop) and g.fra is not null
$$;

-- Hver time, etter Fiken-hentingen (xx:23)
select cron.unschedule('regnskap-kursdatoer') where exists (select 1 from cron.job where jobname = 'regnskap-kursdatoer');
select cron.schedule('regnskap-kursdatoer', '31 * * * *', $$select public.regnskap_epostindeks_kjor('{"kursdatoer": true}'::jsonb)$$);
