-- UNO Airways — stol chaqiruvi iPhone ofitsiant telefoniga push bo'lib boradi (ekran qulflangan bo'lsa ham, ovoz va vibratsiya bilan)
-- Mehmon stoldagi QR orqali ofitsiant yoki hisob chaqirsa: shu stol bugun kimga biriktirilgan bo'lsa o'shanga,
-- hech kimga biriktirilmagan bo'lsa hamma ofitsiantlarga. Faqat iPhone'larga: Android ilova chaqiruvni o'zi jiringlatadi.
-- Bu xabarlar 15 daqiqalik Android tekshiruviga kirmaydi (audience = 'call').
-- push_fcm.sql va waiter_chat.sql dan keyin ishga tushiring. Supabase → SQL Editor → to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create or replace function public.uno_push_targets(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.uno_push; out jsonb := '[]'::jsonb; t record; asg jsonb; me jsonb; b text; b_ru text;
begin
  select * into r from public.uno_push where id = p_id;
  if r.id is null then return out; end if;
  -- stol chaqiruvi: faqat iPhone'larga (Android ilova o'zi jiringlaydi), shu stol egasiga yoki (staff_id bo'sh) hamma ofitsiantga
  if r.audience = 'call' then
    select coalesce(jsonb_agg(jsonb_build_object('token', token, 'platform', platform, 'title', r.title, 'body', r.body)), '[]'::jsonb)
      into out from public.uno_push_tokens
     where mode = 'waiter' and platform = 'ios' and staff_id is not null and (r.staff_id is null or staff_id = r.staff_id);
    return out;
  end if;
  if r.audience = 'all' then
    select coalesce(jsonb_agg(jsonb_build_object('token', token, 'platform', platform,
             'title', case when lang = 'ru' and r.title_ru <> '' then r.title_ru else r.title end,
             'body', case when lang = 'ru' and r.body_ru <> '' then r.body_ru else r.body end)), '[]'::jsonb)
      into out from public.uno_push_tokens where mode in ('guest', 'waiter', 'admin') and updated_at > now() - interval '120 days';
    return out;
  end if;
  -- e'lon / chat / jarima: aniq ofitsiantga yoki (staff_id bo'sh) hamma ofitsiant telefonlariga
  if r.kind <> 'rot' then
    select coalesce(jsonb_agg(jsonb_build_object('token', token, 'platform', platform, 'title', r.title, 'body', r.body)), '[]'::jsonb)
      into out from public.uno_push_tokens where mode = 'waiter' and staff_id is not null and (r.staff_id is null or staff_id = r.staff_id);
    return out;
  end if;
  -- rotatsiya: faqat bugungi va shu kunning eng oxirgisi
  if r.ref <> public.uno_rot_today()::text or exists (select 1 from public.uno_push where kind = 'rot' and ref = r.ref and id > r.id) then
    return out;
  end if;
  asg := public.uno_waiter_assign();
  for t in select * from public.uno_push_tokens where mode = 'waiter' and staff_id is not null loop
    select x into me from jsonb_array_elements(asg) x where x->>'staff_id' = t.staff_id::text limit 1;
    if me is null then continue; end if;
    if (me->>'present')::boolean is false then
      b := 'Davomatda kelganingiz belgilanmagan, stollaringiz boshqalarga berildi. Eshikdagi telefonda PIN bilan belgilang.';
      b_ru := 'Вы не отмечены в посещаемости, ваши столы переданы другим. Отметьтесь PIN-кодом у входа.';
    else
      b := (me->>'zone') || ' · stollar: ' || coalesce(me->>'tables', '—'); b_ru := (me->>'zone') || ' · столы: ' || coalesce(me->>'tables', '—');
    end if;
    out := out || jsonb_build_object('token', t.token, 'platform', t.platform,
      'title', case when t.lang = 'ru' then r.title_ru else r.title end, 'body', case when t.lang = 'ru' then b_ru else b end);
  end loop;
  return out;
end $$;
revoke all on function public.uno_push_targets(bigint) from public, anon, authenticated;
grant execute on function public.uno_push_targets(bigint) to service_role;

create or replace function public.uno_push_call() returns trigger language plpgsql security definer set search_path = public as $$
declare a jsonb; n int := 0; tl text; bd text; tbl text := coalesce(new.table_no, '?');
begin
  if coalesce(new.status, 'new') <> 'new' then return new; end if;
  tl := case when new.kind = 'bill' then '💳 ' || tbl || '-stol hisob so''rayapti' else '🛎 ' || tbl || '-stol ofitsiant chaqiryapti' end;
  bd := case when new.kind = 'bill' and coalesce(new.total, 0) > 0 then 'Jami: ' || to_char(new.total, 'FM999G999G999') || ' so''m. Qabul qilish uchun oching.'
             else 'Qabul qilish uchun oching.' end;
  for a in select x from jsonb_array_elements(public.uno_waiter_assign()) x loop
    if public.uno_tbl_match(tbl, a->>'zone', a->>'tables') and (a->>'present')::boolean is not false then
      insert into public.uno_push(kind, audience, title, body, title_ru, body_ru, ref, staff_id)
      values ('call', 'call', tl, bd, tl, bd, 'call:' || new.id, nullif(a->>'staff_id', '')::uuid);
      n := n + 1;
    end if;
  end loop;
  if n = 0 then   -- egasi yo'q stol: hammaga
    insert into public.uno_push(kind, audience, title, body, title_ru, body_ru, ref, staff_id) values ('call', 'call', tl, bd, tl, bd, 'call:' || new.id, null);
  end if;
  return new;
exception when others then return new;   -- push ishlamasa ham chaqiruv yoziladi
end $$;
drop trigger if exists uno_push_call on public.uno_calls;
create trigger uno_push_call after insert on public.uno_calls for each row execute function public.uno_push_call();

notify pgrst, 'reload schema';
