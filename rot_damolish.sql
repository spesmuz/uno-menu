-- 9-dekabr 2026 — restoran dam olish kuni: rotatsiya bugun to'xtaydi va ertaga (10-dekabr) shu joyidan davom etadi.
-- Ikki marta ishga tushirilsa ham faqat bir marta suradi.

-- 1) Hisob boshini 1 kunga suramiz: 10-dekabr = 9-dekabr bo'lishi kerak bo'lgan kun
--    (1-guruh Comfort, 2-guruh Biznes; har guruhda navbat ham bir kun oldinga o'tmaydi)
update public.uno_rot
   set cfg = jsonb_set(jsonb_set(cfg, '{anchor}', to_jsonb(((cfg->>'anchor')::date + 1)::text)),
                       '{off}', coalesce(cfg->'off', '[]'::jsonb) || '["2026-12-09"]'::jsonb)
 where id = 1 and not (coalesce(cfg->'off', '[]'::jsonb) ? '2026-12-09');

-- 2) Bugungi kun uchun bo'sh reja: soat 18:00 dagi avtomatik taqsimot bugun Telegramga yubormaydi,
--    ofitsiant ilovasida bugun stol chiqmaydi
insert into public.uno_rot_day(day, plan, sent)
values ('2026-12-09', jsonb_build_object('final', true, 'off', true, 'groups', '[]'::jsonb), true)
on conflict (day) do update set plan = excluded.plan, sent = true;

-- 3) Tekshiruv: ertangi reja (1-guruh Comfort, 2-guruh Biznes bo'lishi kerak)
select cfg->>'anchor' as yangi_boshlanish, cfg->'off' as dam_olish_kunlari from public.uno_rot where id = 1;
select g->>'group' as guruh, g->>'zone' as hudud, g->>'kun' as kun
  from jsonb_array_elements(public.uno_rot_plan('2026-12-10', false)->'groups') g;
