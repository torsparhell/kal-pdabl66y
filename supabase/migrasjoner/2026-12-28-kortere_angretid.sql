-- Tor 28.12.2026: «kort ned angretiden litt så vi er sikker på at vi får plass».
-- Endringsloggen 7 -> 4 dager (ikke kortere: ta_oyeblikk ser 4 dager tilbake i den). Elisabeths rader er urørt: 7 dager.
-- Øyeblikksbildene 3 -> 2 dager, over 2 MB 2 -> 1 dag – men det nyeste bildet av en tabell følger de gamle grensene,
-- ellers sto en stor, uendret tabell uten bilde til neste natt. Angre dette: sett tallene tilbake.
do $m$
declare d text; ny text;
begin
  d := pg_get_functiondef('backup.ta_oyeblikk(text,text)'::regprocedure);
  ny := regexp_replace(d, '    -- Tor 4\.12\.2026: trenger lite.*?2 \* 1024 \* 1024;\n  end if;\n  return n;', $n$    -- Tor 28.12.2026: bildene 2 dager (over 2 MB: 1 dag), endringsloggen 4 dager (Elisabeths rader 7). Nyeste bilde av hver tabell: 3 og 2 dager
    delete from backup.oyeblikk o where o.tatt < now() - interval '1 day'
       and (o.tatt < now() - interval '3 days'
         or (o.tatt < now() - interval '2 days' and (exists (select 1 from backup.oyeblikk y where y.tabell = o.tabell and y.tatt > o.tatt)
                                                     or octet_length(o.rader::text) > 2 * 1024 * 1024))
         or (exists (select 1 from backup.oyeblikk y where y.tabell = o.tabell and y.tatt > o.tatt) and octet_length(o.rader::text) > 2 * 1024 * 1024));
    delete from public.endringslogg e where e.at < now() - interval '7 days'
        or (e.at < now() - interval '4 days' and not exists (select 1 from backup.endringslogg_elisabeth x where x.id = e.id));
  end if;
  return n;$n$);
  if ny = d or position('4 days'' and not exists' in ny) = 0 then raise exception 'ta_oyeblikk: fant ikke stedet'; end if;
  execute ny;

  d := pg_get_functiondef('public.feiljakt_vakt()'::regprocedure);
  ny := replace(replace(replace(d, 'slettes etter 3 dager og endringsloggen etter 7', 'slettes etter 2 dager og endringsloggen etter 4'),
    'slettes etter 3 dager og endringsloggen (%s) etter 7', 'slettes etter 2 dager og endringsloggen (%s) etter 4'),
    'bilder - 3 * coalesce', 'bilder - 2 * coalesce');
  if ny = d or position('(%s) etter 4' in ny) = 0 or position('bilder - 2 *' in ny) = 0 then raise exception 'feiljakt_vakt: fant ikke stedet'; end if;
  execute ny;
end $m$;
