-- UNO Airways — ROTATSIYA: ishdan bo'shaganlarning ismi Telegram xabarida ham ko'rinmasin (15-dekabr)
-- Ularning stollari avvalgidek kelgan ofitsiantlarga teng bo'linadi; navbat va guruhlar o'zgarmaydi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create or replace function public.uno_rot_text(p jsonb) returns text language plpgsql immutable as $$
declare g jsonb; r jsonb; txt text;
begin
  txt := '🔄 <b>Rotatsiya — ' || to_char((p->>'day')::date, 'DD.MM.YYYY') || '</b>' || case when (p->>'final')::boolean then ' (davomat bo''yicha)' else ' (asosiy reja)' end;
  for g in select * from jsonb_array_elements(p->'groups') loop
    txt := txt || E'\n\n<b>' || uno_esc2(g->>'group') || ' · ' || (g->>'zone') || ' · ' || (g->>'kun') || '-kun</b>';
    for r in select * from jsonb_array_elements(g->'rows') loop
      if (r->>'present')::boolean then
        txt := txt || E'\n' || uno_esc2(r->>'name') || ' — ' || case when coalesce((r->>'changed')::boolean,false)
          then '<b>' || uno_esc2(r->>'tables') || '</b> <i>(asosiy: ' || uno_esc2(r->>'base') || ')</i>' else uno_esc2(coalesce(r->>'tables', r->>'base')) end;
      elsif coalesce((r->>'gone')::boolean, false) then
        null;  -- ishdan bo'shagan xodim ro'yxatda ko'rinmaydi (stollari kelganlarga bo'lingan)
      else
        txt := txt || E'\n❌ <s>' || uno_esc2(r->>'name') || '</s> — kelmadi (' || uno_esc2(r->>'base') || ')';
      end if;
    end loop;
    if coalesce(g->>'left','') <> '' then txt := txt || E'\n⚠️ Taqsimlanmadi: ' || uno_esc2(g->>'left'); end if;
  end loop;
  return txt;
end $$;


-- tekshirish: bugungi xabar matni (hech narsa yuborilmaydi)
select public.uno_rot_text(public.uno_rot_plan(public.uno_rot_today(), true)) as telegram_matni;
