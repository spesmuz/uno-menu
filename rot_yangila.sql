-- UNO Airways — bugungi rotatsiyani hamma ofitsiantlar uchun yangilash
-- Ismlarni xodimlarga qayta bog'laydi, bugungi taqsimotni qaytadan tuzadi, saqlaydi va Telegram guruhga yuboradi.
-- 18:00 dan keyin: davomat bo'yicha (kelmaganlarning stollari kelganlarga bo'linadi); 18:00 gacha: asosiy reja.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Kerak bo'lganda istalgancha qayta ishga tushirish mumkin.

do $$
declare dday date := public.uno_rot_today(); fin boolean; p jsonb;
begin
  if to_regproc('public.uno_rot_sid') is null then
    raise exception 'Avval waiter_rot_fix.sql faylini ishga tushiring';
  end if;
  perform public.uno_rot_automap();
  fin := (now() at time zone public.uno_tz()) >= dday + time '18:00';
  p := public.uno_rot_plan(dday, fin);
  insert into public.uno_rot_day(day, plan, sent) values (dday, p, true)
    on conflict (day) do update set plan = excluded.plan, made_at = now(), sent = true;
  begin perform public.uno_att_tg(public.uno_rot_text(p)); exception when others then null; end;
end $$;

-- natija: har bir ofitsiant va bugungi stollari
select g->>'group' as guruh, g->>'zone' as hudud, r->>'name' as ofitsiant,
       case when (r->>'present')::boolean then coalesce(r->>'tables', r->>'base') else 'kelmadi (' || (r->>'base') || ')' end as stollar,
       case when coalesce(r->>'staff_id', '') = '' then 'BOG''LANMAGAN' else 'ok' end as holat
from public.uno_rot_day d, jsonb_array_elements(d.plan->'groups') g, jsonb_array_elements(g->'rows') r
where d.day = public.uno_rot_today();
