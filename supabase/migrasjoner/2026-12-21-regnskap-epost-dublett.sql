-- Tor 21.12.2026: «Jeg trenger ikke duplikater i livet mitt» – Stortorvets-kvitteringen sto både som e-postvedlegg og i
-- Fiken-innboksen i den grundige KI-sjekken. Nå: innsamling.vedlegg.sha256 (satt av innboks-skann modus epost, også bare
-- hashing når teksten finnes), regnskap_epost_dublett(id) = samme fil ligger i Fiken-innboksen eller på et kjøp.
-- Brukt i regnskap_grundig_venter, regnskap_ki_sjekk_grunnlag, regnskap_live_kandidater og regnskap_koble_beregn
-- (lagt inn med replace på funksjonsteksten; se pg_get_functiondef). Cron innboks-skann-epost tar også hashing.
alter table innsamling.vedlegg add column if not exists sha256 text;
create index if not exists vedlegg_sha256 on innsamling.vedlegg (sha256) where sha256 is not null;
create or replace function public.regnskap_epost_dublett(p_vedlegg text) returns boolean
language sql stable security definer set search_path to '' as $$
  select exists (select 1 from innsamling.vedlegg v
     where v.id::text = p_vedlegg and v.sha256 is not null
       and (exists (select 1 from fiken.innboks_skann s join fiken.innboks i on i.document_id = s.document_id
                     where s.sha256 = v.sha256 and i.borte_siden is null)
            or exists (select 1 from fiken.kjop_vedlegg_hash k where k.sha256 = v.sha256)))
$$;
revoke all on function public.regnskap_epost_dublett(text) from public, anon;
grant execute on function public.regnskap_epost_dublett(text) to authenticated, kjoring;
