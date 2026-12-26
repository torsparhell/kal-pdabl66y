-- Når «Ring meg» slår seg på av seg selv. Alt er oppdiktet.
create function pg_temp.krev(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;

insert into tasks (id, t, w, src) values
  ('epost-navn',  'Husk å fornye avtalen', '', '[{"k":"e-post","who":"Signal Forsikring","q":"Husk fornyelsen","t":"Husk fornyelsen","mid":"<a1@eksempel.test>"}]'),
  ('epost-emne',  'Husk møtet på torsdag', '', '[{"k":"e-post","who":"Kari Test","q":"Melding fra styret","t":"Melding fra styret","mid":"<a2@eksempel.test>"}]'),
  ('epost-mid',   'Husk å svare Ola', '', '[{"k":"e-post","who":"Ola Test","q":"Hei","t":"Hei","mid":"<sms-77@eksempel.test>"}]'),
  ('melding',     'Husk joggeskoene', '', '[{"k":"melding","who":"Kari Test","q":"Husk skoene"}]'),
  ('signal',      'Ta med boka', 'Husk den blå', '[{"k":"Signal","who":"Ola Test"}]'),
  ('melding-uten','Svar Kari om lørdag', '', '[{"k":"melding","who":"Kari Test","q":"Passer lørdag?"}]'),
  ('egen',        'Husk å vanne', '', '[{"k":"egen oppgave"}]'),
  ('uten-kilde',  'Husk å vanne mer', '', null),
  ('pakke',       'Hent pakken på butikken', '', '[{"k":"egen oppgave"}]');
insert into tasks (id, t, w, src, ring) values
  ('valgt-nei',   'Husk nøklene', '', '[{"k":"melding"}]', false);

select pg_temp.krev((select ring is null from tasks where id = 'epost-navn'), 'e-post der avsenderen heter noe med «signal» skal ikke ringe');
select pg_temp.krev((select ring is null from tasks where id = 'epost-emne'), 'e-post med «melding» i emnet skal ikke ringe');
select pg_temp.krev((select ring is null from tasks where id = 'epost-mid'), 'e-post med «sms» i Message-ID-en skal ikke ringe');
select pg_temp.krev((select ring from tasks where id = 'melding'), 'huskebeskjed i en melding ringer som før');
select pg_temp.krev((select ring from tasks where id = 'signal'), 'huskebeskjed fra Signal ringer som før');
select pg_temp.krev((select ring is null from tasks where id = 'melding-uten'), 'melding uten «husk» ringer ikke');
select pg_temp.krev((select ring is null from tasks where id = 'egen'), 'egen oppgave ringer ikke');
select pg_temp.krev((select ring is null from tasks where id = 'uten-kilde'), 'oppgave uten kilde ringer ikke');
select pg_temp.krev((select ring from tasks where id = 'pakke'), 'hent pakke ringer som før');
select pg_temp.krev((select ring = false from tasks where id = 'valgt-nei'), 'et valg som er tatt, røres ikke');
