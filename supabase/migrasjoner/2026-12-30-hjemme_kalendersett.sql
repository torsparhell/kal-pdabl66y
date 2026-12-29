-- Veggen i Hjemme viser de samme kalenderne som det private settet i Almanakk (Tor 30.12.2026 kl. 00.07). Settet heter «Hverdag» i dag;
-- får det navnet «Privat», gjelder det. Endrer han settet i Almanakk, skrives lista her, og veggen får den i sanntid.
create or replace function public.hjemme_kalendersett() returns trigger
language plpgsql security definer set search_path to '' as $$
declare v jsonb;
begin
  begin
    select jsonb_agg(distinct regexp_replace(k, '^.*\|', '')) into v
      from (select s from jsonb_array_elements(new.data->'sett') s
             order by (s->>'navn' ilike 'privat') desc, (s->>'navn' ilike 'hverdag') desc, (s->>'ikon' = 'person') desc nulls last limit 1) x,
           jsonb_array_elements_text(x.s->'kalendere') k;
    if v is not null then
      insert into public.hjem_innstillinger as h (id, data, updated_at)
      values ('hjem.prove.rn.kalender.mine', jsonb_build_object('v', v), clock_timestamp())
      on conflict (id) do update set data = excluded.data, updated_at = excluded.updated_at where h.data is distinct from excluded.data;
    end if;
  exception when others then
    raise warning 'hjemme_kalendersett: %', sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.hjemme_kalendersett() from public, anon, authenticated;
drop trigger if exists almanakk_oppsett_hjemme on public.almanakk_oppsett;
create trigger almanakk_oppsett_hjemme after insert or update of data on public.almanakk_oppsett for each row execute function public.hjemme_kalendersett();
