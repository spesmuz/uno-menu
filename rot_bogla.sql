-- UNO Airways — rotatsiyadagi ismni xodimga qo'lda bog'lash: "Xasanboy" (rotatsiya) = "Xasanbek" (xodimlar ro'yxati), ofitsiant.
-- Keyin bugungi rotatsiyani hamma ofitsiantlar uchun qayta tuzadi (rot_yangila.sql bilan bir xil).
-- Avval waiter_rot_fix.sql ishga tushirilgan bo'lishi kerak. Supabase → SQL Editor → Run.

do $$
declare sid uuid; dday date := public.uno_rot_today(); fin boolean; p jsonb;
begin
  select id into sid from public.uno_staff where active and public.uno_rot_norm(name) = public.uno_rot_norm('Xasanbek') limit 1;
  if sid is null then raise exception 'Xodimlar ro''yxatida "Xasanbek" topilmadi'; end if;
  update public.uno_staff set role = 'Ofitsiant' where id = sid and coalesce(role, '') = '';
  update public.uno_rot set cfg = jsonb_set(cfg, '{map}', coalesce(cfg->'map', '{}'::jsonb) || jsonb_build_object('Xasanboy', sid::text)) where id = 1;

  perform public.uno_rot_automap();
  fin := (now() at time zone public.uno_tz()) >= dday + time '18:00';
  p := public.uno_rot_plan(dday, fin);
  insert into public.uno_rot_day(day, plan, sent) values (dday, p, true)
    on conflict (day) do update set plan = excluded.plan, made_at = now(), sent = true;
  begin perform public.uno_att_tg(public.uno_rot_text(p)); exception when others then null; end;
end $$;

-- natija: har bir ofitsiant, bugungi stollari va bog'langanmi
select g->>'group' as guruh, g->>'zone' as hudud, r->>'name' as ofitsiant,
       case when (r->>'present')::boolean then coalesce(r->>'tables', r->>'base') else 'kelmadi (' || (r->>'base') || ')' end as stollar,
       case when coalesce(r->>'staff_id', '') = '' then 'BOG''LANMAGAN' else 'ok' end as holat
from public.uno_rot_day d, jsonb_array_elements(d.plan->'groups') g, jsonb_array_elements(g->'rows') r
where d.day = public.uno_rot_today()
order by (coalesce(r->>'staff_id', '') = '') desc, 1, 3;
