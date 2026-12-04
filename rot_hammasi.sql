-- UNO Airways — ROTATSIYA: hammasi bitta faylda (bir marta Run qilish kifoya)
-- 1) ismlarni xodimlarga bog'lash tuzatmasi (oshpazlar chetda, -xon/-jon va qo'sh harf farqi hisobga olinadi)
-- 2) "Xasanboy" = "Xasanbek" (ofitsiant) qo'lda bog'lanadi
-- 3) bugungi rotatsiya hamma ofitsiantlar uchun qayta tuziladi, saqlanadi, Telegram guruhga va ofitsiant telefonlariga yuboriladi
-- 4) pastda natija jadvali: har bir ofitsiant, stollari, holati. BOG'LANMAGAN qatorlar eng tepada.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- UNO Airways — ofitsiantni rotatsiyada topish tuzatmasi
-- Muammo: rotatsiyada qisqa ism ("Asadbek"), xodimlar ro'yxatida to'liq ism ("Asadbek Karimov") — avtomatik bog'lanmasdi,
-- shuning uchun ofitsiant sahifasida "Siz bugungi rotatsiyada topilmadingiz" chiqardi.
-- Endi: to'liq ism → ism (birinchi so'z) → familiya/istalgan so'z bo'yicha yagona mos xodim topiladi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- xodim oshxonadanmi / ofitsiantmi (lavozim, bo'lim yoki ismdagi belgi bo'yicha)
create or replace function public.uno_staff_kitchen(p_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select concat_ws(' ', role, team, name) ~* '(oshpaz|ошпаз|povar|повар|oshxona|ошхона|kuxn|кухн|kitchen|cook|shef|шеф|chef)'
    from public.uno_staff where id = p_id), false);
$$;
create or replace function public.uno_staff_waiter(p_id uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select concat_ws(' ', role, team, name) ~* '(ofits|afits|офиц|официант|waiter|guruh|гурух)'
    from public.uno_staff where id = p_id), false);
$$;
revoke all on function public.uno_staff_kitchen(uuid) from public, anon, authenticated;
revoke all on function public.uno_staff_waiter(uuid) from public, anon, authenticated;

-- ism kaliti: qo'sh harflar bitta (Asliddin → aslidin)
create or replace function public.uno_rot_key(s text) returns text language sql immutable as $$
  select regexp_replace(public.uno_rot_norm(s), '(.)\1+', '\1', 'g');
$$;

-- rotatsiyadagi ism → xodim id (admin qo'lda tanlagani ustun; topilmasa ism bo'yicha).
-- Oshxona xodimlari (oshpaz/povar) hech qachon tanlanmaydi; bir xil ismlilar ko'p bo'lsa ofitsiant ustun.
create or replace function public.uno_rot_sid(p_name text) returns uuid
language plpgsql stable security definer set search_path = public as $$
declare n text := public.uno_rot_norm(p_name); mp text; sid uuid; cnt int; step int; w int;
begin
  if n = '' then return null; end if;
  select cfg->'map'->>p_name into mp from public.uno_rot where id = 1;
  if mp is not null then
    begin
      select id into sid from public.uno_staff where id = mp::uuid and active and not public.uno_staff_kitchen(id);
      if sid is not null then return sid; end if;
    exception when others then null; end;
  end if;
  -- 1) to'liq ism, 2) birinchi so'z (ism), 3) istalgan so'z ("Karimov Asadbek"),
  -- 4) qo'sh harflarsiz bir xil ("Asliddin" = "Aslidin"), 5) qo'shimcha bilan ("Farjona" = "Farjonaxon", "Durdona" = "Durdonaxon")
  for step in 1..5 loop
    for w in 0..1 loop   -- avval faqat ofitsiantlar, keyin oshxonadan boshqa hamma
      select count(*), min(st.id::text)::uuid into cnt, sid from public.uno_staff st
       where st.active and not public.uno_staff_kitchen(st.id)
         and (w = 1 or public.uno_staff_waiter(st.id))
         and case step
           when 1 then public.uno_rot_norm(st.name) = n and st.name !~ '[0-9]'   -- "Asadbek 2" ≠ "Asadbek"
           when 2 then public.uno_rot_norm(split_part(trim(st.name), ' ', 1)) = n
           when 3 then exists (select 1 from regexp_split_to_table(trim(st.name), '\s+') x where public.uno_rot_norm(x) = n)
           when 4 then public.uno_rot_key(split_part(trim(st.name), ' ', 1)) = public.uno_rot_key(p_name)
           else length(n) >= 4 and (public.uno_rot_key(split_part(trim(st.name), ' ', 1)) like public.uno_rot_key(p_name) || '%'
                                 or public.uno_rot_key(p_name) like public.uno_rot_key(split_part(trim(st.name), ' ', 1)) || '%') end;
      if cnt = 1 then return sid; end if;
      if cnt > 1 then exit; end if;   -- bir nechta mos — taxmin qilmaymiz
    end loop;
    if cnt > 1 then return null; end if;
  end loop;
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
