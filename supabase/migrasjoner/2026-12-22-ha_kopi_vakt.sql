-- Tor 22.12.2026: sikkerhetskopien av Raspberry Pi-en (Home Assistant) skal ligge på PC-en Visning og hos Nabu Casa.
-- Vakta spør Home Assistant én gang i døgnet hvilke kopier som finnes, og melder i feiljakt_funn (aldri til en telefon)
-- når et av stedene ikke har fått en ny, brukbar kopi på 8 dager. Brukbar = kryptert, med Home Assistant og deCONZ,
-- uten tillegg som feilet. Får stedet en ny kopi, settes funnet til rettet. Svarer ikke Home Assistant, teller dagene
-- videre fra siste kjente kopi. Bare lesing (WS backup/info – den inneholder ikke krypteringsnøkkelen;
-- bruk aldri backup/config/info, den gjør det).

insert into public.hjem_innstillinger (id, data)
values ('ha-kopi-vakt', '{"steg":[{"ws":{"type":"backup/info"},"maks":1000000}]}'::jsonb)
on conflict (id) do update set data = excluded.data;

insert into public.feiljakt_status (id, verdi, oppdatert)
values ('ha-kopi', jsonb_build_object('startet', now()), now())
on conflict (id) do nothing;

create or replace function public.ha_kopi_vurder(p_svar jsonb)
returns jsonb language plpgsql set search_path to 'public' as $$
declare
  v jsonb; info jsonb; lest boolean := false; r record; ny timestamptz; v_sist timestamptz; feil text;
begin
  select verdi into v from feiljakt_status where id = 'ha-kopi' for update;
  begin
    info := (p_svar->'resultat'->0->>'svar')::jsonb;
    lest := jsonb_typeof(info->'backups') = 'array';
  exception when others then lest := false;
  end;
  lest := coalesce(lest, false);
  if lest then
    v := v || jsonb_build_object('sist_lest', now(), 'lesefeil', null, 'neste', info->'next_automatic_backup');
  else
    feil := left(coalesce(p_svar->>'feil', p_svar->'resultat'->0->>'feil', 'status ' || coalesce(p_svar->>'status', 'ukjent')), 200);
    v := v || jsonb_build_object('lesefeil', feil);
  end if;

  for r in select * from (values ('visning', 'PC-en Visning'), ('nabu', 'Nabu Casa')) x(sted, navn) loop
    if lest then
      select max((b->>'date')::timestamptz) into ny
        from jsonb_array_elements(info->'backups') b, jsonb_each(b->'agents') a
       where case r.sted when 'nabu' then a.key = 'cloud.cloud' else a.key like 'hassio.%' and a.key <> 'hassio.local' end
         and (a.value->>'protected')::boolean
         and (b->>'homeassistant_included')::boolean
         and b->'addons' @> '[{"slug":"core_deconz"}]'
         and jsonb_array_length(coalesce(b->'failed_addons', '[]')) = 0;
      if ny is not null then v := v || jsonb_build_object(r.sted, ny); end if;
    end if;
    v_sist := (v->>r.sted)::timestamptz;
    if coalesce(v_sist, (v->>'startet')::timestamptz) < now() - interval '8 days' then
      perform feiljakt_meld('ha-kopi-' || r.sted, 'hoy',
        format('Home Assistant: ingen ny brukbar sikkerhetskopi på %s på over 8 dager (siste: %s).%s Se visning/ha-kopi/README.md.', r.navn,
          coalesce(to_char(v_sist at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI'), 'aldri'),
          case when lest then '' else ' Home Assistant svarte heller ikke på sjekken: ' || (v->>'lesefeil') || '.' end));
      update feiljakt_funn set app = 'oppsett', kategori = 'backup' where nokkel = 'ha-kopi-' || r.sted;
    elsif v_sist is not null then
      update feiljakt_funn set status = 'rettet', retting = 'Ny kopi ' || to_char(v_sist at time zone 'Europe/Oslo', 'DD.MM.YYYY HH24:MI')
       where nokkel = 'ha-kopi-' || r.sted and status in ('ny', 'sett');
    end if;
  end loop;
  update feiljakt_status set verdi = v, oppdatert = now() where id = 'ha-kopi';
  return v;
end $$;

-- Koden må være lagret (commit) før Edge-funksjonen «hjem» leser den, derfor en prosedyre.
create or replace procedure public.ha_kopi_vakt() language plpgsql as $$
declare k text; s jsonb;
begin
  k := public.claude_ha_kode();
  commit;
  s := public.claude_ha_svar(k, 'kjor', '{"oppskrift":"ha-kopi-vakt"}'::jsonb);
  perform public.ha_kopi_vurder(s);
end $$;

revoke all on function public.ha_kopi_vurder(jsonb) from public, anon, authenticated;
revoke all on procedure public.ha_kopi_vakt() from public, anon, authenticated;

select cron.schedule('ha-kopi-vakt', '40 3 * * *', 'call public.ha_kopi_vakt()');
