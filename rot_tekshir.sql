-- UNO Airways — rotatsiya tekshiruvi: qaysi ism qaysi xodimga bog'langan, kim bog'lanmagan.
-- Supabase → SQL Editor → Run. Hech narsani o'zgartirmaydi.

-- 1) tuzatma o'rnatilganmi?
select case when to_regproc('public.uno_rot_sid') is null
  then 'YOQ — avval waiter_rot_fix.sql ni ishga tushiring' else 'bor' end as tuzatma;

-- 2) rotatsiyadagi har bir ism → xodimlar ro'yxatidagi kim
select g->>'name' as guruh, m as rotatsiyadagi_ism,
       coalesce(st.name || coalesce(' (' || nullif(st.role, '') || ')', ''), '— BOG''LANMAGAN —') as xodim,
       (select string_agg(s2.name, ', ') from public.uno_staff s2
         where s2.active and s2.name ilike '%' || left(m, 4) || '%') as oxshash_ismlar
from public.uno_rot r, jsonb_array_elements(r.cfg->'groups') g, jsonb_array_elements_text(g->'members') m
left join public.uno_staff st on st.id = (case when to_regproc('public.uno_rot_sid') is not null then public.uno_rot_sid(m) end)
order by 1, 2;

-- 3) ofitsiant telefonlarida kim kirgan
select st.name as kirgan_xodim, st.role, max(ws.last_seen) as oxirgi_marta
from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id
group by 1, 2 order by 3 desc;
