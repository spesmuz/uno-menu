-- UNO Airways — rotatsiya tekshiruvi: qaysi ism qaysi xodimga bog'langan, kim bog'lanmagan.
-- Supabase → SQL Editor → Run. Hech narsani o'zgartirmaydi. Natija bitta jadval bo'lib chiqadi.
-- "BOG'LANMAGAN" qatorlarida "oxshash_ismlar" ustuni xodimlar ro'yxatidagi yaqin ismlarni ko'rsatadi.

select g->>'name' as guruh, m as rotatsiyadagi_ism,
       case when to_regproc('public.uno_rot_sid') is null then 'waiter_rot_fix.sql ishga tushirilmagan!'
            else coalesce(st.name || coalesce(' (' || nullif(st.role, '') || ')', ''), '— BOG''LANMAGAN —') end as xodim,
       exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id) as telefonda_kirgan,
       (select string_agg(s2.name || coalesce(' (' || nullif(s2.role, '') || ')', ''), ', ') from public.uno_staff s2
         where s2.active and (public.uno_rot_norm(s2.name) like '%' || left(public.uno_rot_norm(m), 4) || '%')) as oxshash_ismlar
from public.uno_rot r
cross join lateral jsonb_array_elements(r.cfg->'groups') g
cross join lateral jsonb_array_elements_text(g->'members') m
left join public.uno_staff st on to_regproc('public.uno_rot_sid') is not null and st.id = public.uno_rot_sid(m)
order by (st.id is null) desc, 1, 2;
