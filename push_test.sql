-- UNO Airways — push sinovi: ilovaning yangi versiyasi o'rnatilgan telefonlarga bitta sinov xabari yuboradi.
-- Avval push.sql va push_fcm.sql ishga tushirilgan bo'lishi kerak. Supabase → SQL Editor → Run.
insert into public.uno_push(kind, audience, title, body, title_ru, body_ru, ref)
values ('news', 'all', '✈️ UNO Airways', 'Sinov xabari: push ishlayapti!', '✈️ UNO Airways', 'Тестовое сообщение: push работает!', 'test-' || now()::text);

-- nechta telefon ro'yxatdan o'tgan (rejim bo'yicha)
select mode, platform, count(*) as telefonlar, count(staff_id) as ofitsiantga_boglangan
from public.uno_push_tokens group by 1, 2 order by 1;
