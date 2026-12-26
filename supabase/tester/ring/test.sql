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
  ('pakke',       'Hent pakken på butikken', '', '[{"k":"egen oppgave"}]'),
  ('pakke-uten',  'Hent pakke hos Kari', '', null),
  ('pakke-melding','Pakken er kommet, hent den', '', '[{"k":"melding","who":"Kari Test"}]'),
  ('pakke-epost', 'Hent pakken på hentestedet', '', '[{"k":"e-post","who":"Pakkebud Test","q":"Pakken din venter","t":"Pakken din venter","mid":"<p1@eksempel.test>"}]'),
  ('pakke-to',    'Hent pakken i dag', 'Husk kvittering', '[{"k":"e-post","who":"Pakkebud Test"},{"k":"melding","who":"Ukjent"}]');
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
-- Tor 26.12.2026: en e-post slår aldri på ringing av seg selv, heller ikke om å hente pakke
select pg_temp.krev((select ring is null from tasks where id = 'pakke-epost'), 'hent pakke fra en e-post skal ikke ringe av seg selv');
select pg_temp.krev((select ring is null from tasks where id = 'pakke-to'), 'er en av kildene e-post, ringer det ikke av seg selv');
select pg_temp.krev((select ring from tasks where id = 'pakke-uten'), 'hent pakke uten kilde (Tor skrev den) ringer som før');
select pg_temp.krev((select ring from tasks where id = 'pakke-melding'), 'hent pakke fra en melding ringer som før');
-- Ringing Tor slår på selv, virker også på et gjøremål fra e-post
insert into tasks (id, t, w, src, ring) values ('epost-valgt', 'Svar Kari', '', '[{"k":"e-post"}]', true);
update tasks set ring = true where id = 'pakke-epost';
select pg_temp.krev((select bool_and(ring) from tasks where id in ('epost-valgt','pakke-epost')), 'ringing Tor slår på selv, står');
