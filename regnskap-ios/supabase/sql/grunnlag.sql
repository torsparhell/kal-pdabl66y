-- Grunnlag i fakturautkastet (Tor 15.12.2026, skissene «Grunnlag» og «Prisen underveis» godkjent).
-- For utkast som videreselger varer (profilproduktene 2026): hvor mange foreningen bestilte (skjemasvaret),
-- hva varen kostet (leverandørfakturaene ÷ antall kjøpt), og prisene som ble oppgitt underveis.
-- Fylles av Claude fra skjemaet, e-postene og Fiken. Appen viser det i FakturaEditor og på linjesiden GrunnlagLinjeSide.

create table if not exists public.regnskap_grunnlag_vare (
  id text primary key,                 -- «profil-2026:krus»
  gruppe text not null,                -- «Profilprodukter 2026»
  linjetekst text not null,            -- teksten på fakturalinja i utkastet («NLF Krus»)
  navn text not null,                  -- kort navn i appen («Krus»)
  antall_kjopt numeric not null,       -- antallet fakturaene gjelder
  antall_skjema numeric,               -- summen av alle svarene i skjemaet (også Oslos klubber)
  kjop jsonb not null default '[]',    -- [{id: purchase_id, linje: «Krus»}] – linje = bare den linja i kjøpet, ellers hele kjøpet
  avtale jsonb,                        -- {tekst, dato, trad} – hvor antallet ble avtalt (Gmail-tråd)
  oppgitt jsonb not null default '[]', -- [{kilde, dato, pris, trad}] – prisene foreningene fikk oppgitt, eldste først
  merknad text,                        -- vises under prisene
  merknad_varsel boolean not null default false, -- oransje: noe er ikke bevist
  laget timestamptz not null default now()
);
create table if not exists public.regnskap_grunnlag_bestilt (
  vare_id text not null references public.regnskap_grunnlag_vare(id) on delete cascade,
  kunde_id bigint not null,            -- Fiken-kontakten
  antall numeric not null,
  kilde text not null default 'Skjemasvar',
  dato date,
  navn text,                           -- hvem som svarte
  ark_id text,                         -- Google-arket med svarene
  primary key (vare_id, kunde_id)
);
alter table public.regnskap_grunnlag_vare enable row level security;
alter table public.regnskap_grunnlag_bestilt enable row level security;
drop policy if exists owner_all on public.regnskap_grunnlag_vare;
create policy owner_all on public.regnskap_grunnlag_vare for all using (public.is_owner()) with check (public.is_owner());
drop policy if exists owner_all on public.regnskap_grunnlag_bestilt;
create policy owner_all on public.regnskap_grunnlag_bestilt for all using (public.is_owner()) with check (public.is_owner());

-- Grunnlaget for én kunde: varene kunden har bestilt, med kjøpene slått opp i fiken.kjop og pris per stk regnet ut.
create or replace function public.regnskap_grunnlag(p_kunde_id bigint)
returns jsonb language plpgsql stable security definer set search_path to '' as $$
declare
  ut jsonb := '[]';
  v record; k jsonb; kj jsonb; rad record; l jsonb; v_belop numeric; sum_kjop numeric;
begin
  if not public.is_owner() then raise exception 'Ikke tilgang'; end if;
  for v in
    select x.*, y.antall as b_antall, y.kilde as b_kilde, y.dato as b_dato, y.navn as b_navn, y.ark_id as b_ark
      from public.regnskap_grunnlag_vare x
      join public.regnskap_grunnlag_bestilt y on y.vare_id = x.id and y.kunde_id = p_kunde_id
     order by x.id
  loop
    kj := '[]'; sum_kjop := 0;
    for k in select * from jsonb_array_elements(v.kjop) loop
      select t.purchase_id, t.nummer, t.dato, t.leverandor, t.belop as total, t.data into rad from fiken.kjop t where t.purchase_id = (k->>'id')::bigint;
      if rad.purchase_id is null then continue; end if;
      v_belop := rad.total; l := null;
      if k->>'linje' is not null then
        select x into l from jsonb_array_elements(rad.data->'lines') x where lower(x->>'description') = lower(k->>'linje') limit 1;
        if l is not null then v_belop := (l->>'netPrice')::numeric / 100 + coalesce((l->>'vat')::numeric, 0) / 100; end if;
      end if;
      sum_kjop := sum_kjop + v_belop;
      kj := kj || jsonb_build_object(
        'id', rad.purchase_id, 'nummer', rad.nummer, 'dato', rad.dato, 'leverandor', rad.leverandor,
        'belop', round(v_belop, 2), 'total', round(rad.total, 2), 'linje', k->>'linje',
        'fil', rad.data->'purchaseAttachments'->0->>'downloadUrlWithFikenNormalUserCredentials',
        'filnavn', rad.data->'purchaseAttachments'->0->>'filename');
    end loop;
    ut := ut || jsonb_build_object(
      'id', v.id, 'gruppe', v.gruppe, 'linjetekst', v.linjetekst, 'navn', v.navn,
      'antall_kjopt', v.antall_kjopt, 'antall_skjema', v.antall_skjema,
      'kjop', kj, 'sum_kjop', round(sum_kjop, 2),
      'per_stk', case when jsonb_array_length(kj) > 0 and v.antall_kjopt > 0 then round(sum_kjop / v.antall_kjopt, 2) end,
      'avtale', v.avtale, 'oppgitt', v.oppgitt, 'merknad', v.merknad, 'merknad_varsel', v.merknad_varsel,
      'bestilt', jsonb_build_object('antall', v.b_antall, 'kilde', v.b_kilde, 'dato', v.b_dato, 'navn', v.b_navn, 'ark_id', v.b_ark));
  end loop;
  return ut;
end $$;
grant execute on function public.regnskap_grunnlag(bigint) to authenticated;
