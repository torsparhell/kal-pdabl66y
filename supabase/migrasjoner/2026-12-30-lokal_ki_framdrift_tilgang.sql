-- PC-en leverer framdriften med den offentlige nøkkelen (som lokal_ki_lever). Uten denne feilet hver levering uten beskjed (30.12.2026).
grant execute on function public.lokal_ki_framdrift(text, jsonb) to anon;
