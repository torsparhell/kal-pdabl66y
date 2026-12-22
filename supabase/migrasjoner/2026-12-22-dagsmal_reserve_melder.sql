-- Tor 22.12.2026 kl. 09:51: «Og ja med mindre du nå bestemmer deg for nye nytt så slå på nytt dagsmål». Bryteren i config
-- dagsmal-knotter er satt til "modell": "ny" og gjelder fra neste nattkjøring. Migreringen heter dagsmal_reserve_melder.
-- Reserven: feiler den nye modellen, eller gir den en plan uten mål, brukes den gamle planen – og nå meldes det i
-- feilregisteret (feiljakt_funn, nøkkel dagsmal-ny-modell-feilet), så det ikke går ubemerket.
-- Slå av den nye: update config set tekst = jsonb_set(tekst::jsonb, '{modell}', '"gammel"')::text where id = 'dagsmal-knotter';
do $m$
declare d text; r record;
begin
  select pg_get_functiondef('public.dagsmal_beregn(date,boolean)'::regprocedure) into d;
  if position('dagsmal-ny-modell-feilet' in d) > 0 then return; end if;
  for r in select * from (values
    ($a$then res := res || public.dagsmal_skygge(p_dag, res);$a$,
     $a$then
      ny := public.dagsmal_skygge(p_dag, res);
      if ny is null or (ny->>'min')::int is null or (ny->>'maks')::int is null or (ny->>'ned')::int is null or (ny->>'lose')::int is null then
        raise exception 'planen mangler mål: %', ny;
      end if;
      res := res || ny;$a$),
    ($a$  exception when others then raise warning 'dagsmal_skygge: %', sqlerrm; end;$a$,
     $a$  exception when others then
    raise warning 'dagsmal_skygge: %', sqlerrm;
    begin perform public.feiljakt_meld('dagsmal-ny-modell-feilet', 'hoy', format('Den nye dagsmålsmodellen feilet for %s, så den gamle planen brukes: %s', p_dag, sqlerrm));
    exception when others then null; end;
  end;$a$),
    ($a$  kap14 numeric; inn14 numeric; ajour_fart numeric;$a$, $a$  kap14 numeric; inn14 numeric; ajour_fart numeric; ny jsonb;$a$)) v(fra, til) loop
    if (length(d) - length(replace(d, r.fra, ''))) / length(r.fra) <> 1 then raise exception 'dagsmal_beregn er ikke som ventet: %', r.fra; end if;
    d := replace(d, r.fra, r.til);
  end loop;
  execute d;
end $m$;
