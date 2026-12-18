-- Tegngrense på regelradene chatter leser ved oppstart (Tor 18.12.2026). Kjørt med apply_migration «config_tak».
-- Slankingene 1.12 og 12.12 vokste tilbake på under en uke fordi ingenting stoppet veksten. Øk ikke tallene uten Tors ja.
-- Samme kveld: sekretær-reglene flyttet uendret fra config chat til chat-sekretar, og den avslåtte ønskeliste-seksjonen
-- fra chat-apper til chat-apper-onskeliste. Gamle rader: backup.config_arkiv «chat-for-startpakke-20261218» og
-- «chat-apper-for-startpakke-20261218».
create or replace function public.config_tak() returns trigger language plpgsql set search_path = public as $f$
declare
  tak int := case new.id when 'chat' then 10500 when 'chat-apper' then 14500 when 'chat-sekretar' then 10000 else null end;
begin
  if tak is null then return new; end if;
  if length(new.tekst) > tak and (tg_op = 'INSERT' or length(new.tekst) > length(coalesce(old.tekst, ''))) then
    raise exception 'config % er % tegn, taket er % (Tor 18.12.2026). Regelen din er IKKE lagret. Gjør plass uten at noe forsvinner: flytt en sjelden brukt regel ORDRETT til en egen config-rad (som chat-apper-onskeliste) og legg igjen én linje om når den skal leses, eller slå regelen sammen med den den utvider og behold Tors dato. Aldri kutt eller skriv om Tors regler for å få plass, og øk ikke taket uten Tors ja.', new.id, length(new.tekst), tak;
  end if;
  return new;
end $f$;
drop trigger if exists config_tak on public.config;
create trigger config_tak before insert or update of tekst on public.config for each row execute function public.config_tak();
