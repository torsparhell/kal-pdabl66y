-- Falske «gjenopprettet» i kalender_logg (kontroll 22.12.2026): 412 rader på seks dager for én bursdag.
-- Årsak: «Tor Sparhell Kasserer» hentes via to Google-kontoer. Bursdager følger bare med for eieren, så kallet fra den
-- andre kontoen tok den for slettet («Forsvant uten å komme som cancelled»), og neste kall fra eieren «gjenopprettet» den.
-- Nå: kommer en hendelse tilbake med samme «oppdatert» hos Google, var den aldri slettet. Den merkes delvis_synlig,
-- logges ikke, og meldes siden bare slettet når Google selv sier «cancelled».
alter table public.kalender_kjente add column if not exists delvis_synlig boolean not null default false;

create or replace function public.kalender_logg_synk(p_kalender text, p_navn text, p_fra timestamp with time zone, p_til timestamp with time zone, p_hendelser jsonb)
 returns integer
 language plpgsql
as $function$
declare
  h jsonb; k record; antall int := 0; egen text; kjent_maaned boolean;
  v_id text; v_tittel text; v_start text; v_slutt text; v_oppd timestamptz; v_av text;
  dekket date[]; v_ider text[];
begin
  select coalesce(array_agg(maaned), '{}') into dekket from kalender_dekket where kalender_id = p_kalender;
  select coalesce(array_agg(e->>'id'), '{}') into v_ider from jsonb_array_elements(coalesce(p_hendelser, '[]'::jsonb)) e;

  -- Bare hendelsene som er nye, endret, slettet eller kommet tilbake. Uendrede hoppes over her.
  for h in
    select e from jsonb_array_elements(coalesce(p_hendelser, '[]'::jsonb)) e
    left join kalender_kjente kk on kk.kalender_id = p_kalender and kk.hendelse_id = e->>'id'
    where kk.hendelse_id is null
       or case when e->>'status' = 'cancelled' then kk.slettet is null
          else kk.slettet is not null
            or (kk.kalender_navn, kk.tittel, kk.start_tekst, kk.slutt_tekst, kk.start_tid, kk.laget_av, kk.google_oppdatert)
               is distinct from (p_navn, e->>'tittel', e->>'start', e->>'slutt', kalender_tid(e->>'start'),
                                 coalesce(e->>'laget_av', kk.laget_av), nullif(e->>'oppdatert','')::timestamptz)
          end
  loop
    v_id := h->>'id'; v_tittel := h->>'tittel'; v_start := h->>'start'; v_slutt := h->>'slutt';
    v_oppd := nullif(h->>'oppdatert','')::timestamptz; v_av := h->>'laget_av';
    kjent_maaned := date_trunc('month', kalender_tid(v_start) at time zone 'Europe/Oslo')::date = any(dekket);
    select * into k from kalender_kjente where kalender_id = p_kalender and hendelse_id = v_id;

    if h->>'status' = 'cancelled' then
      if k.hendelse_id is null or k.slettet is null then
        egen := kalender_egen_kilde(p_kalender, v_id, 'slettet', coalesce(v_oppd, now()) - interval '2 days');
        if egen is null then
          insert into kalender_logg (kalender_id, kalender_navn, hendelse_id, handling, kilde, tittel, start_tekst, slutt_tekst, google_tid, laget_av)
          values (p_kalender, p_navn, v_id, 'slettet', 'utenfor appene',
                  coalesce(k.tittel, v_tittel), coalesce(k.start_tekst, v_start), coalesce(k.slutt_tekst, v_slutt), v_oppd, coalesce(k.laget_av, v_av));
          antall := antall + 1;
        end if;
        insert into kalender_kjente as kk (kalender_id, hendelse_id, kalender_navn, tittel, start_tekst, slutt_tekst, start_tid, laget_av, google_oppdatert, slettet)
        values (p_kalender, v_id, p_navn, v_tittel, v_start, v_slutt, kalender_tid(v_start), v_av, v_oppd, coalesce(v_oppd, now()))
        on conflict (kalender_id, hendelse_id) do update set slettet = coalesce(kk.slettet, excluded.slettet), sist_sett = now();
      end if;
      continue;
    end if;

    if k.hendelse_id is null then
      if kjent_maaned then
        egen := kalender_egen_kilde(p_kalender, v_id, 'ny', now() - interval '30 days');
        if egen is null then
          insert into kalender_logg (kalender_id, kalender_navn, hendelse_id, handling, kilde, tittel, start_tekst, slutt_tekst, google_tid, laget_av)
          values (p_kalender, p_navn, v_id, 'ny', 'utenfor appene', v_tittel, v_start, v_slutt, v_oppd, v_av);
          antall := antall + 1;
        end if;
      end if;
      insert into kalender_kjente (kalender_id, hendelse_id, kalender_navn, tittel, start_tekst, slutt_tekst, start_tid, laget_av, google_oppdatert)
      values (p_kalender, v_id, p_navn, v_tittel, v_start, v_slutt, kalender_tid(v_start), v_av, v_oppd)
      on conflict do nothing;
    else
      if k.slettet is not null and k.google_oppdatert = v_oppd then
        -- Uendret hos Google siden før den «forsvant»: den har aldri vært slettet. Det skjer når samme kalender hentes
        -- via to Google-kontoer og bare den ene får se hendelsen (bursdager vises bare for eieren).
        update kalender_kjente set delvis_synlig = true where kalender_id = p_kalender and hendelse_id = v_id;
      elsif k.slettet is not null then
        insert into kalender_logg (kalender_id, kalender_navn, hendelse_id, handling, kilde, tittel, start_tekst, slutt_tekst, google_tid, laget_av)
        values (p_kalender, p_navn, v_id, 'gjenopprettet', 'utenfor appene', v_tittel, v_start, v_slutt, v_oppd, v_av);
        antall := antall + 1;
      elsif (k.tittel is distinct from v_tittel or k.start_tekst is distinct from v_start or k.slutt_tekst is distinct from v_slutt) then
        egen := kalender_egen_kilde(p_kalender, v_id, 'endret', coalesce(v_oppd, now()) - interval '10 minutes');
        if egen is null then
          insert into kalender_logg (kalender_id, kalender_navn, hendelse_id, handling, kilde, tittel, start_tekst, slutt_tekst, google_tid, laget_av, gammelt, nytt)
          values (p_kalender, p_navn, v_id, 'endret', 'utenfor appene', v_tittel, v_start, v_slutt, v_oppd, v_av,
                  jsonb_build_object('tittel', k.tittel, 'start', k.start_tekst, 'slutt', k.slutt_tekst),
                  jsonb_build_object('tittel', v_tittel, 'start', v_start, 'slutt', v_slutt));
          antall := antall + 1;
        end if;
      end if;
      update kalender_kjente set kalender_navn = p_navn, tittel = v_tittel, start_tekst = v_start, slutt_tekst = v_slutt,
        start_tid = kalender_tid(v_start), laget_av = coalesce(v_av, laget_av), google_oppdatert = v_oppd,
        slettet = null, sist_sett = now()
      where kalender_id = p_kalender and hendelse_id = v_id
        and (kalender_navn, tittel, start_tekst, slutt_tekst, start_tid, laget_av, google_oppdatert, slettet)
            is distinct from (p_navn, v_tittel, v_start, v_slutt, kalender_tid(v_start), coalesce(v_av, laget_av), v_oppd, null::timestamptz);
    end if;
  end loop;

  -- Forsvant uten å komme som «cancelled»: slettet en gang siden sist.
  for k in select * from kalender_kjente kk
    where kk.kalender_id = p_kalender and kk.slettet is null
      and not kk.delvis_synlig   -- mangler for den ene kontoen; en ekte sletting kommer som «cancelled» over
      and kk.start_tid >= p_fra and kk.start_tid < p_til
      and date_trunc('month', kk.start_tid at time zone 'Europe/Oslo')::date = any(dekket)
      and not (kk.hendelse_id = any(v_ider))
  loop
    egen := kalender_egen_kilde(p_kalender, k.hendelse_id, 'slettet', now() - interval '2 days');
    if egen is null then
      insert into kalender_logg (kalender_id, kalender_navn, hendelse_id, handling, kilde, tittel, start_tekst, slutt_tekst, laget_av)
      values (p_kalender, p_navn, k.hendelse_id, 'slettet', 'utenfor appene', k.tittel, k.start_tekst, k.slutt_tekst, k.laget_av);
      antall := antall + 1;
    end if;
    update kalender_kjente set slettet = now() where kalender_id = p_kalender and hendelse_id = k.hendelse_id;
  end loop;

  insert into kalender_dekket (kalender_id, maaned)
  select p_kalender, g::date from generate_series(date_trunc('month', p_fra at time zone 'Europe/Oslo'),
                                                   (p_til at time zone 'Europe/Oslo') - interval '1 day', interval '1 month') g
  where not (g::date = any(dekket))
  on conflict do nothing;
  return antall;
end $function$;

-- Hendelsene loggen alt har vist dette for (gjenopprettet med uendret «oppdatert»)
update public.kalender_kjente k set delvis_synlig = true
where not delvis_synlig and exists (
  select 1 from public.kalender_logg l where l.kalender_id = k.kalender_id and l.hendelse_id = k.hendelse_id
    and l.handling = 'gjenopprettet' and l.google_tid = k.google_oppdatert);
