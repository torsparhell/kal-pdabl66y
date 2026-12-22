-- Tor 22.12.2026 kl. 10:10: «Nei, jeg har jo en regel som sier at Arkivering = oppgave utført for det stemmer fr 99% av epostene bare ikke denne»
-- Arkivert e-post = gjøremålet er gjort. Eneste unntak er gjøremålet norgespris-2027 (kan først bestilles fra 5.1.2027).
-- Triggeren epost_arkivert var endret 22.12 kl. 09:53–10:15 etter en feil tolkning (arkivering alene krysset ikke av); den er tilbake.
-- Kjørt i databasen som arkivert_er_gjort_tilbake_norgespris_unntak. Unntaket kan fjernes når Norgespris er bestilt.
do $do$
declare f record; d text; ny text;
begin
  for f in select * from (values
    ('innsamling.epost_arkivert()', '    where not coalesce(t.done,false) and not coalesce(t.dropped,false)', E'    where not coalesce(t.done,false) and not coalesce(t.dropped,false)\n      and t.id <> ''norgespris-2027'''),
    ('public.brev_oppgaver_for_epost(text,text[])', '''gjentar'', t.e is not null,', '''gjentar'', (t.e is not null or t.id = ''norgespris-2027''),'),
    ('public.brev_oppgaver_for_traad(text,text[])', '''gjentar'', t.e is not null,', '''gjentar'', (t.e is not null or t.id = ''norgespris-2027''),')) v(fn, fra, til) loop
    d := pg_get_functiondef(f.fn::regprocedure);
    if position('norgespris-2027' in d) > 0 then continue; end if;
    ny := replace(d, f.fra, f.til);
    if ny = d then raise exception 'fant ikke stedet i %', f.fn; end if;
    execute ny;
  end loop;
end $do$;
