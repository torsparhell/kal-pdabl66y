-- Prøver av flettingen av notater i Møter (Tor 26.12.2026). Kjøres i en transaksjon som rulles tilbake; bare oppdiktet tekst.
-- Hver rad: navn, basis, enhet 1, enhet 2 (det som står på serveren), ventet. Gir én rad per prøve som IKKE går.
-- Før rettingen lagret appene enhet 1 rett over serveren («siste vinner») – kolonnen «for» viser at det ga feil svar.
with p(navn, o, a, b, ventet) as (values
  ('ny tekst på begge: begge blir med',            E'Åpning\nØkonomi', E'Åpning\nØkonomi\nBlåbær må følges opp', E'Åpning\nØkonomi\nSpør om æren', E'Åpning\nØkonomi\nBlåbær må følges opp\nSpør om æren'),
  ('slettet på den andre, urørt her: borte',       E'Én\nTo\nTre', E'Én\nTo\nTre\nFire', E'Én\nTre', E'Én\nTre\nFire'),
  ('slettet her, urørt på den andre: borte',       E'Én\nTo\nTre', E'Én\nTre', E'Én\nTo\nTre\nFire', E'Én\nTre\nFire'),
  ('endret på den andre, urørt her: endringen gjelder', E'Møtet er kl. 10\nHusk kaffe', E'Møtet er kl. 10\nHusk kaffe\nOg kake', E'Møtet er kl. 12\nHusk kaffe', E'Møtet er kl. 12\nHusk kaffe\nOg kake'),
  ('samme linje endret ulikt: begge beholdes',     E'Forslag: ja', E'Forslag: nei', E'Forslag: kanskje', E'Forslag: kanskje\nForslag: nei'),
  ('slettet her, endret der: det som er skrevet beholdes', E'A\nGammel\nC', E'A\nC', E'A\nGammel og ny\nC', E'A\nGammel og ny\nC'),
  ('samme tillegg på begge blir ikke dobbelt',     E'A', E'A\nNy linje', E'A\nNy linje', E'A\nNy linje'),
  ('nytt forsøk: sendt to ganger endrer ingenting', E'A', E'A\nMin', E'A\nDin\nMin', E'A\nDin\nMin'),
  ('punktliste og tomme linjer',                   E'Saker:\n\n- første\n- andre\n', E'Saker:\n\n- første\n- andre\n- tredje\n', E'Saker:\n\n- nullte\n- første\n- andre\n', E'Saker:\n\n- nullte\n- første\n- andre\n- tredje\n'),
  ('avsnitt med luft: begge legger til et avsnitt', E'Første avsnitt\n\nAndre avsnitt', E'Første avsnitt\n\nAndre avsnitt\n\nTredje fra Mac', E'Første avsnitt\n\nAndre avsnitt\n\nFjerde fra iPhone', E'Første avsnitt\n\nAndre avsnitt\n\nFjerde fra iPhone\n\nTredje fra Mac'),
  ('formatering (fet, kursiv, understrek)',        E'**Viktig**\n*kursiv*', E'**Viktig**\n*kursiv*\n<u>under</u>', E'**Veldig viktig**\n*kursiv*', E'**Veldig viktig**\n*kursiv*\n<u>under</u>'),
  ('tomt felt, begge skriver',                     '', 'Ære være', 'Øl og åte', E'Ære være\nØl og åte'),
  ('alt slettet her, nytt lagt til der',           E'A\nB', '', E'A\nB\nC', 'C'),
  ('ingen endring her: serverens tekst',           E'A\nB', E'A\nB', E'X\nB', E'X\nB'),
  ('ingen endring der: min tekst',                 E'A\nB', E'A', E'A\nB', E'A')
)
select navn, public.tekst_flett3(o, a, b) as fikk, ventet,
       case when a is distinct from ventet then 'siste vinner ga feil' else 'likt før' end as for
from p where public.tekst_flett3(o, a, b) is distinct from ventet
union all
select navn || ' – motsatt rekkefølge', public.tekst_flett3(o, b, a), ventet, '' from p where public.tekst_flett3(o, b, a) is distinct from ventet
union all
select navn || ' – nytt forsøk', public.tekst_flett3(o, a, public.tekst_flett3(o, a, b)), ventet, '' from p
 where public.tekst_flett3(o, a, public.tekst_flett3(o, a, b)) is distinct from ventet;

-- Kjørt 26.12.2026: 15 prøver × 3 (rett fram, motsatt rekkefølge, nytt forsøk), ingen feil. Med «siste vinner» (enhet 1
-- rett over serveren, slik appene lagret før) ga 13 av de 15 feil svar.

-- Tilfeldig tekst, 3000 runder: samme svar uansett rekkefølge, nytt forsøk endrer ingenting, ingen ny linje forsvinner,
-- og en linje som er slettet på én enhet kommer aldri tilbake. Sier bare fra (exception) når noe er galt.
-- Første utgave av flettingen (tomme linjer som egne linjer) ga her 325 nye forsøk med annet svar og 5 slettede linjer
-- som kom tilbake; etter 2026-12-26-mote-flett-tekst-2.sql: 0 / 0 / 0 / 0.
do $$
declare k int; o text[]; a text[]; b text[]; so text; sa text; sb text; r text; n int; i int; x text; t int := 0;
  komm int := 0; idem int := 0; tap int := 0; tilbake int := 0; l text;
begin
  perform setseed(0.27);
  for k in 1 .. 3000 loop
    n := floor(random()*8)::int; o := '{}';
    for i in 1 .. n loop t := t + 1; o := o || case when random() < 0.25 then '' else 'linje ' || t end; end loop;
    a := '{}'; b := '{}';
    foreach x in array o loop
      t := t + 1;
      if random() < 0.75 then a := a || x; elsif random() < 0.5 then a := a || ('A' || t); end if;
      if random() < 0.3 then a := a || case when random() < 0.3 then '' else 'nyA ' || t end; end if;
      if random() < 0.75 then b := b || x; elsif random() < 0.5 then b := b || ('B' || t); end if;
      if random() < 0.3 then b := b || case when random() < 0.3 then '' else 'nyB ' || t end; end if;
    end loop;
    if random() < 0.5 then a := a || array['', 'slutt A' || t]; end if;
    if random() < 0.5 then b := b || array['', 'slutt B' || t]; end if;
    so := array_to_string(o, E'\n'); sa := array_to_string(a, E'\n'); sb := array_to_string(b, E'\n');
    r := public.tekst_flett3(so, sa, sb);
    if r is distinct from public.tekst_flett3(so, sb, sa) then komm := komm + 1; end if;
    if public.tekst_flett3(so, sa, r) is distinct from r or public.tekst_flett3(so, sb, r) is distinct from r then idem := idem + 1; end if;
    foreach l in array a || b loop
      if l <> '' and not (l = any(o)) and not (l = any(string_to_array(r, E'\n'))) then tap := tap + 1; end if;
    end loop;
    foreach l in array o loop
      if l <> '' and (not (l = any(a)) or not (l = any(b))) and l = any(string_to_array(r, E'\n')) then tilbake := tilbake + 1; end if;
      if l <> '' and l = any(a) and l = any(b) and not (l = any(string_to_array(r, E'\n'))) then tap := tap + 1; end if;
    end loop;
  end loop;
  if komm + idem + tap + tilbake > 0 then
    raise exception 'FLETTING FEIL ulik_rekkefolge=% nytt_forsok_endrer=% tapt=% slettet_tilbake=%', komm, idem, tap, tilbake;
  end if;
end $$;

-- Lagringen i tabellene, med oppdiktede rader som rulles tilbake (blokken ender alltid med exception):
-- to enheter lagrer etter hverandre med samme basis, og den ene prøver en gang til.
-- Ventet: RESULTAT r1=[Felles\nFra iPhone æøå] r2=[Felles\nFra Mac\nFra iPhone æøå] r3=[samme] rad=[samme] sak=[Første notat]
--         ingen_rad=[<NULL>] annet_felt=nektet: 22023
do $$
declare m uuid := gen_random_uuid(); s uuid := gen_random_uuid(); r1 text; r2 text; r3 text; r4 text; ingen text; nekt text := 'ikke nektet'; pt text;
begin
  insert into public.mote_moter (id, tittel, mine_notater) values (m, 'Oppdiktet prøvemøte flett', E'Felles');
  insert into public.mote_saker (id, mote_id, tittel) values (s, m, 'Oppdiktet sak');
  r1 := public.mote_flett_tekst('mote_moter', m::text, 'mine_notater', 'Felles', E'Felles\nFra iPhone æøå');
  r2 := public.mote_flett_tekst('mote_moter', m::text, 'mine_notater', 'Felles', E'Felles\nFra Mac');
  r3 := public.mote_flett_tekst('mote_moter', m::text, 'mine_notater', 'Felles', E'Felles\nFra Mac');
  r4 := public.mote_flett_tekst('mote_saker', s::text, 'mine_notater', null, 'Første notat');
  ingen := public.mote_flett_tekst('mote_saker', gen_random_uuid()::text, 'mine_notater', '', 'x');
  begin perform public.mote_flett_tekst('mote_moter', m::text, 'tittel', '', 'x'); exception when others then nekt := 'nektet: ' || sqlstate; end;
  select mine_notater into pt from public.mote_moter where id = m;
  raise exception 'RESULTAT r1=[%] r2=[%] r3=[%] rad=[%] sak=[%] ingen_rad=[%] annet_felt=%', replace(r1,E'\n','\n'), replace(r2,E'\n','\n'), replace(r3,E'\n','\n'), replace(pt,E'\n','\n'), r4, ingen, nekt;
end $$;
