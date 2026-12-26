-- «Send senere» fra begge enhetene: hver handling tar raden i én setning. Alt er oppdiktet.
create function pg_temp.krev(ok boolean, hva text) returns void language plpgsql as $$
begin if ok is not true then raise exception 'FEIL: %', hva; end if; end $$;
create function pg_temp.ny(p_id uuid, p_om interval, p_pakke text default '{"emne":"Hei"}') returns void language sql as $$
  insert into public.brev_planlagt (id, send_at, fra, mottakere, raw, emne, pakke) values (p_id, now() + p_om, 'meg@eksempel.test', '{kari@eksempel.test}', 'RAW', 'Hei', p_pakke) $$;

-- 1. Rediger på Mac, så kommer tidspunktet: serveren sender den ikke
select pg_temp.ny('00000000-0000-0000-0000-000000000001', '-1 minute');
select pg_temp.krev((public.brev_planlagt_ta('00000000-0000-0000-0000-000000000001', 'mac'))->>'pakke' = '{"emne":"Hei"}', 'Rediger får e-posten med vedlegg tilbake');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 0, 'serveren sender ikke en e-post som er tatt for å rettes');
-- Svaret forsvant: samme enhet spør igjen og får det samme. Den andre enheten får nei.
select pg_temp.krev((public.brev_planlagt_ta('00000000-0000-0000-0000-000000000001', 'mac'))->>'tatt' = 'true', 'samme enhet får pakken en gang til');
select pg_temp.krev(public.brev_planlagt_ta('00000000-0000-0000-0000-000000000001', 'iphone') = '{"tatt": false, "status": "tatt"}', 'den andre enheten får ikke ta den også');
select pg_temp.krev(public.brev_planlagt_avbryt('00000000-0000-0000-0000-000000000001') = false, 'telefonens «Send nå» (avbryt) får nei når Mac har tatt den');
select pg_temp.krev(public.brev_planlagt_send_na('00000000-0000-0000-0000-000000000001') = 'tatt', '«Send nå» sier at den er tatt');
select pg_temp.krev((select raw is null and status = 'tatt' from public.brev_planlagt where id = '00000000-0000-0000-0000-000000000001'), 'raden står igjen som tatt, uten noe serveren kan sende');

-- 2. Serveren har tatt den til sending: ingen får stoppe, rette eller sende den en gang til
select pg_temp.ny('00000000-0000-0000-0000-000000000002', '-1 minute');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 1, 'serveren tar den som er klar');
select pg_temp.krev(public.brev_planlagt_ta('00000000-0000-0000-0000-000000000002', 'mac') = '{"tatt": false, "status": "sender"}', 'Rediger får vite at den sendes');
select pg_temp.krev(public.brev_planlagt_stopp('00000000-0000-0000-0000-000000000002', 'mac') = 'sender', 'Slett får vite at den sendes');
select pg_temp.krev(public.brev_planlagt_send_na('00000000-0000-0000-0000-000000000002') = 'sender', '«Send nå» får vite at den sendes');

-- 3. Slett på Mac, Angre, og så sender serveren som planlagt
select pg_temp.ny('00000000-0000-0000-0000-000000000003', '-1 minute');
select pg_temp.krev(public.brev_planlagt_stopp('00000000-0000-0000-0000-000000000003', 'mac') = 'ok', 'stoppet');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 0, 'en stoppet e-post sendes ikke');
select pg_temp.krev(public.brev_planlagt_stopp_angre('00000000-0000-0000-0000-000000000003', 'iphone') = 'stoppet', 'bare enheten som stoppet, kan angre');
select pg_temp.krev(public.brev_planlagt_stopp_angre('00000000-0000-0000-0000-000000000003', 'mac') = 'ok', 'angret');
select pg_temp.krev(public.brev_planlagt_stopp_angre('00000000-0000-0000-0000-000000000003', 'mac') = 'ok', 'angre en gang til (svaret forsvant) er fortsatt ok');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 1, 'etter Angre sendes den som planlagt');

-- 4. En e-post serveren ga opp (feil), stoppes og angres: den blir ikke sendt av seg selv
select pg_temp.ny('00000000-0000-0000-0000-000000000004', '-1 minute');
update public.brev_planlagt set status = 'feil', feil = 'Uvisst om den ble sendt' where id = '00000000-0000-0000-0000-000000000004';
select pg_temp.krev(public.brev_planlagt_send_na('00000000-0000-0000-0000-000000000004') = 'feil', '«Send nå» fra den andre enheten sender ikke en som kan være sendt');
select pg_temp.krev(public.brev_planlagt_stopp('00000000-0000-0000-0000-000000000004', 'mac') = 'ok', 'kan stoppes');
select pg_temp.krev(public.brev_planlagt_stopp_angre('00000000-0000-0000-0000-000000000004', 'mac') = 'ok', 'og angres');
select pg_temp.krev((select status = 'feil' from public.brev_planlagt where id = '00000000-0000-0000-0000-000000000004'), 'Angre setter den tilbake til feil, ikke til sending');

-- 5. «Send nå» fra den andre enheten: serveren sender, én gang
select pg_temp.ny('00000000-0000-0000-0000-000000000005', '3 days');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 0, 'ikke før tiden');
select pg_temp.krev(public.brev_planlagt_send_na('00000000-0000-0000-0000-000000000005') = 'ok', 'send nå');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 1, 'serveren sender den nå');
select pg_temp.krev((select count(*) from public.brev_planlagt_hent('n')) = 0, 'og bare én gang');

-- 6. Telefonen som planla den, sendte den selv («Send nå» der sletter raden): Mac får vite at den er borte
select pg_temp.ny('00000000-0000-0000-0000-000000000006', '3 days');
select pg_temp.krev(public.brev_planlagt_avbryt('00000000-0000-0000-0000-000000000006'), 'telefonen tok den');
select pg_temp.krev(public.brev_planlagt_ta('00000000-0000-0000-0000-000000000006', 'mac') = '{"tatt": false, "status": "borte"}', 'Mac kan ikke ta den også');
select pg_temp.krev(public.brev_planlagt_send_na('00000000-0000-0000-0000-000000000006') = 'borte', 'og ikke sende den');

-- 7. Planlagt med en eldre versjon (uten pakke): kan ikke rettes fra den andre enheten, og røres ikke
select pg_temp.ny('00000000-0000-0000-0000-000000000007', '3 days', null);
select pg_temp.krev(public.brev_planlagt_ta('00000000-0000-0000-0000-000000000007', 'mac') = '{"tatt": false, "status": "uten_pakke"}', 'uten pakke: ikke tatt');
select pg_temp.krev((select status = 'venter' and raw is not null from public.brev_planlagt where id = '00000000-0000-0000-0000-000000000007'), 'og serveren sender den som planlagt');

-- 8. Rydding: innholdet etter ett døgn, raden etter 14 dager
update public.brev_planlagt set tatt = now() - interval '2 days' where id = '00000000-0000-0000-0000-000000000001';
select public.brev_planlagt_rydd();
select pg_temp.krev((select pakke is null from public.brev_planlagt where id = '00000000-0000-0000-0000-000000000001'), 'pakken ryddes etter ett døgn, raden står');
update public.brev_planlagt set tatt = now() - interval '15 days' where id = '00000000-0000-0000-0000-000000000001';
select public.brev_planlagt_rydd();
select pg_temp.krev(not exists (select 1 from public.brev_planlagt where id = '00000000-0000-0000-0000-000000000001'), 'raden ryddes etter 14 dager');
