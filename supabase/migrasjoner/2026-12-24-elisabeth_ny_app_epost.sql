-- Tor 24.12.2026: bestiller Elisabeth en ny app og en tom app ligger klar, får hun lenken på e-post med en gang (fra tor@, i brev_planlagt; brev-push sender).
-- Unntak fra «send aldri e-post»: bare Elisabeth, bare denne e-posten. Angre: drop trigger elisabeth_ny_app_epost on public.elisabeth_apper; drop function public.elisabeth_ny_app_epost();
set local lock_timeout = '3s';
create or replace function public.elisabeth_ny_app_epost() returns trigger language plpgsql security definer set search_path to '' as $f$
declare til text; k record; tekst text; raw text; dom text := 'sparhell.no';
begin
  if new.lenke is null or new.eier is null or not public.vaner_kan_onske(new.eier) then return new; end if;
  begin
    select u.email into strict til from auth.users u where u.id = new.eier;
    select konto_id, epost, smtp_host, smtp_port into strict k from public.brev_push_kontoer where epost = 'tor' || chr(64) || dom;
    tekst := 'Hei!' || E'\n\n' || 'Her er «' || new.navn || '»:' || E'\n' || new.lenke || E'\n\n'
      || 'Åpne lenken på telefonen, bli med som tester og installer appen derfra. Appen er tom til å begynne med og lages nå.' || E'\n\n' || 'Hilsen Tor';
    raw := 'From: Tor Sparhell <' || k.epost || '>' || E'\r\n'
      || 'To: <' || til || '>' || E'\r\n'
      || 'Subject: =?UTF-8?B?' || replace(encode(convert_to('Den nye appen din', 'UTF8'), 'base64'), E'\n', '') || '?=' || E'\r\n'
      || 'Date: ' || to_char(now() at time zone 'UTC', 'Dy, DD Mon YYYY HH24:MI:SS') || ' +0000' || E'\r\n'
      || 'Message-ID: <' || gen_random_uuid() || chr(64) || dom || '>' || E'\r\n'
      || 'MIME-Version: 1.0' || E'\r\n' || 'Content-Type: text/plain; charset=utf-8' || E'\r\n'
      || 'Content-Transfer-Encoding: base64' || E'\r\n\r\n'
      || encode(convert_to(tekst, 'UTF8'), 'base64');
    insert into public.brev_planlagt (konto_id, send_at, smtp_host, smtp_port, fra, mottakere, raw, emne, lagre_sendt)
      values (k.konto_id, now(), k.smtp_host, coalesce(k.smtp_port, 465), k.epost, array[til], raw, 'Den nye appen din', true);
  exception when others then
    -- Bestillingen skal aldri stoppes av e-posten. Tor får beskjed.
    begin
      perform public.planlagt_push('E-posten til Elisabeth med lenke til den nye appen ble ikke lagt i kø. Be Claude sende den.', 'Elisabeths apper');
    exception when others then raise warning 'elisabeth_ny_app_epost: %', sqlstate;
    end;
  end;
  return new;
end $f$;
revoke all on function public.elisabeth_ny_app_epost() from public, anon, authenticated;
drop trigger if exists elisabeth_ny_app_epost on public.elisabeth_apper;
create trigger elisabeth_ny_app_epost after insert on public.elisabeth_apper for each row execute function public.elisabeth_ny_app_epost();
