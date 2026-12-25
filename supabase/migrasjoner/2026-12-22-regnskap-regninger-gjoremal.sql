-- Feiljakt 2026-12-22-fl-regnskap-02: gjøremålet to dager før forfall sa alltid «Betal i Fiken i Brev», også for regninger
-- registrert i Regnskap (ingen e-post i Brev), hadde ingen kilde og en lang tittel. Nå: kort tittel, beløp og forfall i
-- notatet, og notatet sier hvor regningen faktisk ligger. Regninger fra en e-post får e-posten som kilde (src), så
-- gjøremålet åpner den. Krysses det av automatisk, står gjort_av = 'regnskap'. Gammel tekst: backup.config_arkiv.
create or replace function public.regnskap_regning_gjoremal(r public.regnskap_regninger)
returns table (t text, note text, src jsonb) language sql stable set search_path to '' as $$
  select 'Godkjenn betalingen til ' || coalesce(nullif(r.leverandor, ''), 'leverandøren'),
         to_char(r.belop, 'FM999G999G990D00') || ' kr · forfall ' || to_char(r.forfall, 'DD.MM') || E'\n' ||
         case when coalesce(r.message_id, '') <> '' then 'Åpne e-posten i Brev og trykk Betal i Fiken.'
              else 'Ligger i Regnskap under Regninger å betale.' end,
         case when coalesce(r.message_id, '') <> '' then jsonb_build_array(jsonb_build_object(
                'k', 'e-post', 'q', coalesce(r.emne, r.filnavn, 'Regning'), 't', coalesce(r.emne, r.filnavn, 'Regning'),
                'who', coalesce(r.leverandor, ''), 'at', to_char(r.laget at time zone 'Europe/Oslo', 'FMDD.FMMM "kl." HH24:MI'),
                'url', case when position(chr(64) in r.message_id) > 0 then
                  'https:/' || '/mail.google.com/mail/?authuser=kasserer%40oslo.lokmann.no#search/rfc822msgid:' ||
                  replace(replace(replace(case when r.message_id like '<%' then r.message_id else '<' || r.message_id || '>' end,
                    '<', '%3C'), '>', '%3E'), chr(64), '%40') end))
              else jsonb_build_array(jsonb_build_object('k', 'regnskap', 'q', 'Regninger å betale i Regnskap', 'who', 'Regnskap',
                'at', to_char(r.laget at time zone 'Europe/Oslo', 'FMDD.FMMM "kl." HH24:MI'))) end
$$;
revoke all on function public.regnskap_regning_gjoremal(public.regnskap_regninger) from public, anon, authenticated;

-- Rettet 25.12.2026: «g» var både variabel og tabellalias, så jobben stoppet. Den gjeldende funksjonen (som også kaller
-- regnskap_regning_slettet) står i 2026-12-22-kontroll-regnskap-3.sql – kjør den etterpå.
create or replace function public.regnskap_regninger_sjekk()
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare r public.regnskap_regninger; tid text; gj record;
begin
  update public.regnskap_regninger rg set status = 'betalt', oppdatert = now()
    from fiken.kjop k where k.purchase_id = rg.kjop_id and k.betalt and rg.status <> 'betalt';
  -- Betalt eller sendt til banken: gjøremålet er gjort
  update public.tasks t set done = true, done_at = now(), gjort_av = 'regnskap'
    from public.regnskap_regninger rg where rg.oppgave_id = t.id and rg.status in ('til_bank','betalt') and not t.done;
  for r in select * from public.regnskap_regninger
           where status = 'registrert' and oppgave_id is null and forfall is not null and forfall - 2 <= current_date loop
    tid := 'betal-' || left(r.id::text, 8);
    select * into gj from public.regnskap_regning_gjoremal(r);
    insert into public.tasks(id, t, note, src, p, c, m, d, origin)
      values (tid, gj.t, gj.note, gj.src, 'oko', 'Telefon', 5, current_date, 'claude')
      on conflict (id) do nothing;
    update public.regnskap_regninger set oppgave_id = tid, oppdatert = now() where id = r.id;
  end loop;
end $function$;
revoke all on function public.regnskap_regninger_sjekk() from public, anon, authenticated;

-- De åpne gjøremålene som alt er laget med den gamle teksten, rettes (bare de som fortsatt har den)
update public.tasks t set t = g.t, note = coalesce(nullif(t.note, ''), g.note), src = coalesce(t.src, g.src)
  from public.regnskap_regninger r, lateral public.regnskap_regning_gjoremal(r) g
 where r.oppgave_id = t.id and not t.done and not coalesce(t.dropped, false) and t.t like 'Godkjenn betalingen til % i Fiken – Betal i Fiken i Brev';
