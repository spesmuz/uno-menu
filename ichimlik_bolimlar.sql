-- Ichimliklar: ikki marta chiqayotgan bo'limni bitta qilish va uni bo'limlarga ajratish
--   * "ichimlik" kategoriyasidagi yagona Coca-Cola 0,25 l -> "ichimliklar" ga o'tadi, bo'sh "ichimlik" kategoriyasi o'chadi
--   * "ichimliklar" ichida bo'limlar: So'klar, Shirin suvlar, Energetiklar, Mineral suvlar
-- Qayta ishga tushirsa ham zarari yo'q (natija o'sha-o'sha bo'ladi).

begin;

-- 1) Coca-Cola 0,25 l ikkinchi "Ichimliklar"dan asosiysiga
update public.uno_docs set data = jsonb_set(data, '{cat}', '"ichimliklar"'), updated_at = now()
 where path = 'dishes/mxnlmz8rc42tg';

-- 2) har bir ichimlik o'z bo'limiga
update public.uno_docs set data = data || '{"sub":"soklar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxnlr3mt6o54n');                                   -- Viko Premium Rezavor Aralashmasi
update public.uno_docs set data = data || '{"sub":"shirin-suvlar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxnlmz8rc42tg', 'dishes/mxnlnnfaxukd3',            -- Coca-Cola 0,25 / 1,0
                'dishes/mxnlobzkcz4gg', 'dishes/mxnlowgn4pjzo',            -- Fanta 0,25 / 1,0
                'dishes/mxnlpltprcrga');                                   -- Sprite 1,0
update public.uno_docs set data = data || '{"sub":"energetiklar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxnlqc7ssvfw9');                                   -- Red Bull
update public.uno_docs set data = data || '{"sub":"mineral-suvlar"}'::jsonb, updated_at = now()
 where path in ('dishes/mxnllwrkf779u', 'dishes/mxnli8chp8e9q',            -- 1371, Blanc Bleu negazlangan
                'dishes/mxnlh52nj5c0l', 'dishes/mxnll4k5hj8hn');           -- Blanc Bleu, Borjomi

-- 3) kategoriyalar: bo'sh "ichimlik" o'chadi, "ichimliklar"ga bo'limlar qo'shiladi (boshqa kategoriyalarga tegilmaydi)
update public.uno_docs s set data = jsonb_set(s.data, '{cats}', (
    select coalesce(jsonb_agg(
             case when c->>'id' = 'ichimliklar' then c || jsonb_build_object('subs', '[
               {"id":"soklar","label":"So''klar","label_ru":"Соки","label_en":"Juices"},
               {"id":"shirin-suvlar","label":"Shirin suvlar","label_ru":"Газировка","label_en":"Soft drinks"},
               {"id":"energetiklar","label":"Energetiklar","label_ru":"Энергетики","label_en":"Energy drinks"},
               {"id":"mineral-suvlar","label":"Mineral suvlar","label_ru":"Минеральная вода","label_en":"Mineral water"}
             ]'::jsonb) else c end
             order by o), '[]'::jsonb)
      from jsonb_array_elements(s.data->'cats') with ordinality as t(c, o)
     where c->>'id' <> 'ichimlik'
       -- faqat bo'sh bo'lsa o'chiriladi
       or exists (select 1 from public.uno_docs d where d.path like 'dishes/%' and d.data->>'cat' = 'ichimlik')
  )), updated_at = now()
 where s.path = 'settings/main';

commit;

-- tekshiruv: ichimliklar va ularning bo'limlari
select d.data->>'name' as ichimlik, d.data->>'sub' as bolim, d.data->>'price' as narx
  from public.uno_docs d where d.path like 'dishes/%' and d.data->>'cat' in ('ichimlik', 'ichimliklar')
 order by d.data->>'sub', d.data->>'name';
