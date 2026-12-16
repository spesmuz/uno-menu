-- Spirtli ichimliklar: bo'limi belgilanmagan 7 ta ichimlikni o'z bo'limiga qo'yish (16-dekabr)
-- Qayta ishga tushirsa ham zarari yo'q.
begin;
update public.uno_docs set data = data || '{"sub":"konyaklar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxlnc1hqqls2m', 'dishes/mxlne0xhwiv9a');           -- Bagizagan Tanbour 7 va 10 yil
update public.uno_docs set data = data || '{"sub":"viskilar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxln8rfxg0swe', 'dishes/mxlnibpg2hfuo');           -- Ballantine's, Jack Daniel's
update public.uno_docs set data = data || '{"sub":"pivalar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxlmw8wt3ud2r');                                   -- Budweiser Budvar
update public.uno_docs set data = data || '{"sub":"aroqlar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxlvtmuuvqq4z');                                   -- Steklo Crystal Clear
update public.uno_docs set data = data || '{"sub":"kokteyllar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxlvqwtoxulv3');                                   -- Olmeca Tequila Silver 0.5L (ikkinchi Olmeca bilan birga)
commit;

select d.data->>'sub' as bolim, d.data->>'name' as ichimlik
  from public.uno_docs d where d.path like 'dishes/%' and d.data->>'cat' = 'spirtli-ichimliklar'
 order by 1 nulls first, 2;
