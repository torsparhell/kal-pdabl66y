-- Helhetstesten 31.12.2026: oppryddingen lot byggejobbens linje om prøveappen stå i notatet p-elisabeth-trening. Resten av funksjonen er uendret.
create or replace function public.elisabeth_prove_rydd() returns jsonb language plpgsql security definer set search_path to '' as $$
declare u uuid; brukt_ text[];
begin
  u := public.elisabeth_prove_id();
  if u is null then return '{"ryddet": false}'; end if;
  perform pg_advisory_xact_lock(hashtext('elisabeth_ny_app'));
  select coalesce(array_agg(a.nokkel), '{}') into brukt_ from public.elisabeth_apper a where a.eier = u;
  update public.vaner_oppsett o set verdi = (o.verdi::jsonb - u::text)::text where o.nokkel = 'onske_brukere';
  delete from public.elisabeth_onsker o where o.user_id = u;
  delete from public.elisabeth_ikoner i where i.user_id = u;
  delete from public.elisabeth_husk h where h.user_id = u;
  delete from public.trening_meldinger m where m.user_id = u;
  delete from public.vaner_meldinger m where m.user_id = u;
  delete from public.trening_data d where d.user_id = u;
  delete from public.elisabeth_apper a where a.eier = u;
  delete from net._http_response h using public.vaner_oppsett o where o.nokkel = 'prove:innlogging' and h.id = o.verdi::bigint;
  delete from public.vaner_oppsett o where o.nokkel = 'prove:innlogging' or split_part(o.nokkel, ':', 1) = any(brukt_) or o.nokkel like 'svarer:' || u || ':%';
  delete from public.elisabeth_reserver r where r.nokkel = any(brukt_) and r.pakke like 'no.sparhell.prove%';
  update public.elisabeth_reserver r set brukt = null, brukt_av = null, klar = null, kode_paa_main = null, i_testing = null, opprettet = now() where r.nokkel = any(brukt_);
  -- Linjene byggejobben skrev om prøveappen i notatet den leser hver gang. Ellers trodde neste bygg i samme skall at den gamle appen var der.
  if cardinality(brukt_) > 0 then
    update public.ctx c set tekst = regexp_replace(c.tekst, '(^|\n)[^\n]*\m(' || array_to_string(brukt_, '|') || ')\M[^\n]*', '', 'g') where c.id = 'p-elisabeth-trening';
  end if;
  delete from auth.users x where x.id = u;
  return jsonb_build_object('ryddet', true, 'skall_som_ma_tommes', (select coalesce(jsonb_agg(r.nokkel), '[]') from public.elisabeth_reserver r where r.nokkel = any(brukt_)));
end $$;
