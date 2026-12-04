-- UNO Airways — ofitsiantni rotatsiyada topish tuzatmasi
-- Muammo: rotatsiyada qisqa ism ("Asadbek"), xodimlar ro'yxatida to'liq ism ("Asadbek Karimov") — avtomatik bog'lanmasdi,
-- shuning uchun ofitsiant sahifasida "Siz bugungi rotatsiyada topilmadingiz" chiqardi.
-- Endi: to'liq ism → ism (birinchi so'z) → familiya/istalgan so'z bo'yicha yagona mos xodim topiladi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- rotatsiyadagi ism → xodim id (admin qo'lda tanlagani ustun; topilmasa ism bo'yicha)
create or replace function public.uno_rot_sid(p_name text) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare n text := public.uno_rot_norm(p_name); mp text; sid uuid; cnt int;
begin
  if n = '' then return null; end if;
  select cfg->'map'->>p_name into mp from public.uno_rot where id = 1;
  if mp is not null then
    begin
      select id into sid from public.uno_staff where id = mp::uuid and active;
      if sid is not null then return sid; end if;
    exception when others then null; end;
  end if;
  -- 1) to'liq ism bir xil
  select count(*), min(id::text)::uuid into cnt, sid from public.uno_staff where active and public.uno_rot_norm(name) = n;
  if cnt = 1 then return sid; end if;
  -- 2) birinchi so'z (ism) bir xil
  select count(*), min(id::text)::uuid into cnt, sid from public.uno_staff
   where active and public.uno_rot_norm(split_part(trim(name), ' ', 1)) = n;
  if cnt = 1 then return sid; end if;
  if cnt > 1 then  -- bir xil ismlilar ko'p bo'lsa — faqat ofitsiantlar orasidan
    select count(*), min(id::text)::uuid into cnt, sid from public.uno_staff
     where active and public.uno_rot_norm(split_part(trim(name), ' ', 1)) = n
       and (role ilike '%ofits%' or role ilike '%afits%' or role ilike '%waiter%' or team ilike '%guruh%');
    if cnt = 1 then return sid; end if;
    return null;
  end if;
  -- 3) istalgan so'z ("Karimov Asadbek")
  select count(*), min(st.id::text)::uuid into cnt, sid from public.uno_staff st
   where st.active and exists (select 1 from regexp_split_to_table(trim(st.name), '\s+') w where public.uno_rot_norm(w) = n);
  if cnt = 1 then return sid; end if;
  return null;
end $$;
revoke all on function public.uno_rot_sid(text) from public, anon, authenticated;

-- bog'lanishlarni saqlab qo'yadi (o'chirilgan/nofaol xodimga bog'langanlarini ham yangilaydi)
create or replace function public.uno_rot_automap() returns void language plpgsql security definer set search_path = public as $$
declare c jsonb; g jsonb; m text; sid uuid; mp jsonb;
begin
  select cfg into c from public.uno_rot where id = 1; if c is null then return; end if;
  mp := coalesce(c->'map', '{}'::jsonb);
  for g in select * from jsonb_array_elements(c->'groups') loop
    for m in select * from jsonb_array_elements_text(g->'members') loop
      sid := public.uno_rot_sid(m);
      if sid is not null then mp := mp || jsonb_build_object(m, sid::text);
      elsif mp ? m then mp := mp - m; end if;
    end loop;
  end loop;
  if mp is distinct from coalesce(c->'map', '{}'::jsonb) then
    update public.uno_rot set cfg = jsonb_set(cfg, '{map}', mp) where id = 1;
  end if;
end $$;
revoke all on function public.uno_rot_automap() from public, anon, authenticated;

-- 18:00 dagi yakuniy taqsimotdan oldin ham bog'laydi (davomat to'g'ri hisoblansin)
create or replace function public.uno_rot_run() returns void language plpgsql security definer set search_path = public as $$
declare dday date := public.uno_rot_today(); loc timestamp := now() at time zone public.uno_tz(); p jsonb;
begin
  if not exists (select 1 from public.uno_rot) then return; end if;
  if loc < dday + time '18:00' then return; end if;
  if exists (select 1 from public.uno_rot_day where day = dday) then return; end if;
  begin perform public.uno_rot_automap(); exception when others then null; end;
  p := public.uno_rot_plan(dday, true);
  insert into public.uno_rot_day(day, plan, sent) values (dday, p, true) on conflict (day) do nothing;
  begin perform public.uno_att_tg(public.uno_rot_text(p)); exception when others then null; end;
end $$;
revoke all on function public.uno_rot_run() from public, anon, authenticated;

-- ofitsiant ilovasi: saqlangan rejada id bo'lmasa ham ism bo'yicha topadi
create or replace function public.uno_waiter_assign() returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare dday date := public.uno_rot_today(); p jsonb; g jsonb; r jsonb; out jsonb := '[]'::jsonb;
begin
  select plan into p from public.uno_rot_day where day = dday;
  if p is null then p := public.uno_rot_plan(dday, false); end if;
  if p is null then return out; end if;
  for g in select * from jsonb_array_elements(p->'groups') loop
    for r in select * from jsonb_array_elements(g->'rows') loop
      out := out || jsonb_build_object('staff_id', coalesce(nullif(r->>'staff_id', ''), public.uno_rot_sid(r->>'name')::text),
        'name', r->>'name', 'zone', g->>'zone', 'group', g->>'group',
        'present', coalesce((r->>'present')::boolean, true),
        'tables', case when coalesce((r->>'present')::boolean, true) then coalesce(r->>'tables', r->>'base') end,
        'final', coalesce((p->>'final')::boolean, false));
    end loop;
  end loop;
  return out;
end $$;
revoke all on function public.uno_waiter_assign() from public, anon, authenticated;

-- eshikdagi terminal: shu xodimning bugungi stollari
create or replace function public.uno_rot_for(p_staff uuid) returns text language plpgsql stable security definer set search_path = public as $$
declare a jsonb;
begin
  select x into a from jsonb_array_elements(public.uno_waiter_assign()) x where x->>'staff_id' = p_staff::text limit 1;
  if a is null then return null; end if;
  return (a->>'zone') || ' · stollar: ' || coalesce(a->>'tables', '—');
end $$;
revoke all on function public.uno_rot_for(uuid) from public, anon, authenticated;

-- bugungi saqlangan rejaga ham id larni yozib qo'yamiz
select public.uno_rot_automap();
update public.uno_rot_day d set plan = jsonb_set(d.plan, '{groups}', (
  select coalesce(jsonb_agg(jsonb_set(g, '{rows}', (
    select coalesce(jsonb_agg(case when coalesce(r->>'staff_id', '') = '' and public.uno_rot_sid(r->>'name') is not null
      then r || jsonb_build_object('staff_id', public.uno_rot_sid(r->>'name')::text, 'unmapped', false) else r end), '[]'::jsonb)
    from jsonb_array_elements(g->'rows') r))), '[]'::jsonb)
  from jsonb_array_elements(d.plan->'groups') g))
where d.day >= public.uno_rot_today() - 1;

-- tekshiruv: hali ham bog'lanmagan ismlar (bo'sh chiqsa — hammasi joyida)
select m as boglanmagan_ism
from public.uno_rot r, jsonb_array_elements(r.cfg->'groups') g, jsonb_array_elements_text(g->'members') m
where public.uno_rot_sid(m) is null;
