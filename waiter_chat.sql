-- UNO Airways — ofitsiantlar bilan aloqa: e'lonlar, admin ↔ ofitsiant chat, xizmat jarimalari (sabab + surat)
-- Ofitsiant telefonidagi sahifa (ofitsiant.html) va admin panel (Ekipaj → Ofitsiant chati) shu funksiyalardan foydalanadi.
-- Har bir xabar / e'lon / jarima ofitsiant telefoniga push bo'lib ham boradi (push.sql va push_fcm.sql ishga tushirilgan bo'lsa).
-- waiter.sql, attendance_fines.sql, push.sql, push_fcm.sql dan keyin ishga tushiring.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- xabarlar: staff_id bo'sh = hamma ofitsiantlarga e'lon
create table if not exists public.uno_wmsg (
  id         bigserial primary key,
  staff_id   uuid references public.uno_staff(id) on delete cascade,
  from_staff boolean not null default false,          -- true: ofitsiant yozgan, false: admin
  kind       text not null default 'chat' check (kind in ('chat', 'announce', 'fine')),
  text       text not null default '',
  photo      text not null default '',                -- uno-media dagi fayl nomi yoki to'liq URL
  amount     int not null default 0,                  -- jarima summasi
  fine_id    bigint,
  created_at timestamptz not null default now(),
  read_at    timestamptz                              -- qabul qiluvchi o'qigan vaqt
);
create index if not exists uno_wmsg_staff on public.uno_wmsg(staff_id, id desc);
alter table public.uno_wmsg enable row level security;   -- faqat funksiyalar orqali

-- telefon raqamlari (oddiy qo'ng'iroq uchun): ofitsiantniki uno_staff.phone da, adminniki uno_private 'admin_call_phone' da
alter table public.uno_staff add column if not exists phone text not null default '';

-- e'lonlarni kim qayergacha o'qigani
create table if not exists public.uno_wmsg_seen (staff_id uuid primary key references public.uno_staff(id) on delete cascade, last_id bigint not null default 0);
alter table public.uno_wmsg_seen enable row level security;

-- xizmat ko'rsatishdagi kamchilik uchun jarimalar (kechikish/kelmaslik jarimalaridan alohida)
create table if not exists public.uno_service_fines (
  id         bigserial primary key,
  staff_id   uuid not null references public.uno_staff(id) on delete cascade,
  amount     int not null check (amount > 0),
  reason     text not null default '',
  photo      text not null default '',
  table_no   text not null default '',
  status     text not null default 'confirmed' check (status in ('confirmed', 'excused')),
  created_at timestamptz not null default now(),
  paid_at    timestamptz
);
create index if not exists uno_service_fines_staff on public.uno_service_fines(staff_id, created_at desc);
alter table public.uno_service_fines enable row level security;
drop policy if exists uno_service_fines_admin on public.uno_service_fines;
create policy uno_service_fines_admin on public.uno_service_fines for all to authenticated using (public.uno_is_admin()) with check (public.uno_is_admin());
grant select, update, delete on public.uno_service_fines to authenticated;

-- xodim qarzi: kechikish/kelmaslik + xizmat jarimalari
create or replace function public.uno_att_debt(p_staff uuid) returns int language sql stable security definer set search_path = public as $$
  select (coalesce((select sum(amount) from public.uno_att_fines where staff_id = p_staff and status <> 'excused' and paid_at is null), 0)
        + coalesce((select sum(amount) from public.uno_service_fines where staff_id = p_staff and status <> 'excused' and paid_at is null), 0))::int;
$$;
revoke all on function public.uno_att_debt(uuid) from public, anon;

-- push navbatiga: aniq ofitsiantga (staff_id) yoki hamma ofitsiantlarga
alter table public.uno_push add column if not exists staff_id uuid;

create or replace function public.uno_wmsg_push(p_staff uuid, p_title text, p_body text) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.uno_push(kind, audience, title, body, title_ru, body_ru, ref, staff_id)
  values ('wmsg', 'waiter', left(p_title, 120), left(coalesce(p_body, ''), 300), left(p_title, 120), left(coalesce(p_body, ''), 300), 'wmsg', p_staff);
exception when others then null;   -- push bo'lmasa ham xabar saqlanadi
end $$;
revoke all on function public.uno_wmsg_push(uuid, text, text) from public, anon, authenticated;

-- token → ofitsiant
create or replace function public.uno_wmsg_me(p_token text) returns uuid language sql stable security definer set search_path = public as $$
  select st.id from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id where ws.token = p_token and st.active;
$$;
revoke all on function public.uno_wmsg_me(text) from public, anon, authenticated;

create or replace function public.uno_wmsg_row(m public.uno_wmsg) returns jsonb language sql stable as $$
  select jsonb_build_object('id', m.id, 'kind', m.kind, 'mine', m.from_staff, 'all', m.staff_id is null, 'text', m.text, 'photo', m.photo,
    'amount', m.amount, 'at', m.created_at, 'read', m.read_at is not null);
$$;

-- ===== OFITSIANT TELEFONI =====
-- xabarlar: o'zining chati + hamma uchun e'lonlar. p_after = oxirgi ko'rilgan id (0 = oxirgi 100 ta)
create or replace function public.uno_wmsg_feed(p_token text, p_after bigint default 0) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; items jsonb; seen bigint; unread int; debt int; fines jsonb;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select coalesce(jsonb_agg(public.uno_wmsg_row(m) order by m.id), '[]'::jsonb) into items from (
    select * from public.uno_wmsg where (staff_id = sid or (staff_id is null and kind = 'announce')) and id > coalesce(p_after, 0)
    order by id desc limit 100) m;
  select coalesce(last_id, 0) into seen from public.uno_wmsg_seen where staff_id = sid;
  select count(*) into unread from public.uno_wmsg
   where not from_staff and ((staff_id = sid and read_at is null) or (staff_id is null and kind = 'announce' and id > coalesce(seen, 0)));
  debt := public.uno_att_debt(sid);
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'amount', f.amount, 'reason', f.reason, 'photo', f.photo, 'table', f.table_no,
           'at', f.created_at, 'paid', f.paid_at is not null) order by f.created_at desc), '[]'::jsonb)
    into fines from (select * from public.uno_service_fines where staff_id = sid and status <> 'excused' order by created_at desc limit 30) f;
  return jsonb_build_object('ok', true, 'me', sid, 'admin_phone', coalesce(public.uno_priv('admin_call_phone'), ''), 'items', items, 'unread', unread, 'debt', debt, 'fines', fines);
end $$;
revoke all on function public.uno_wmsg_feed(text, bigint) from public;
grant execute on function public.uno_wmsg_feed(text, bigint) to anon, authenticated;

-- ofitsiant chatni ochdi: hammasi o'qildi
create or replace function public.uno_wmsg_read(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; mx bigint;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  update public.uno_wmsg set read_at = now() where staff_id = sid and not from_staff and read_at is null;
  select coalesce(max(id), 0) into mx from public.uno_wmsg where staff_id is null and kind = 'announce';
  insert into public.uno_wmsg_seen(staff_id, last_id) values (sid, mx) on conflict (staff_id) do update set last_id = greatest(public.uno_wmsg_seen.last_id, excluded.last_id);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wmsg_read(text) from public;
grant execute on function public.uno_wmsg_read(text) to anon, authenticated;

-- ofitsiant adminga yozadi
create or replace function public.uno_wmsg_send(p_token text, p_text text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; t text := left(trim(coalesce(p_text, '')), 1000); m public.uno_wmsg; nm text;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  if t = '' then return jsonb_build_object('ok', false, 'err', 'empty'); end if;
  if (select count(*) from public.uno_wmsg where staff_id = sid and from_staff and created_at > now() - interval '1 minute') >= 10 then
    return jsonb_build_object('ok', false, 'err', 'too_fast');
  end if;
  insert into public.uno_wmsg(staff_id, from_staff, kind, text) values (sid, true, 'chat', t) returning * into m;
  -- adminga Telegram orqali ham xabar (guruh sozlangan bo'lsa)
  select name into nm from public.uno_staff where id = sid;
  begin perform public.uno_att_tg('💬 ' || coalesce(nm, 'Ofitsiant') || ': ' || left(t, 300)); exception when others then null; end;
  return jsonb_build_object('ok', true, 'item', public.uno_wmsg_row(m));
end $$;
revoke all on function public.uno_wmsg_send(text, text) from public;
grant execute on function public.uno_wmsg_send(text, text) to anon, authenticated;

-- ===== ADMIN PANEL =====
-- ofitsiantlar ro'yxati: oxirgi xabar va o'qilmaganlar soni
create or replace function public.uno_wmsg_threads() returns jsonb
language plpgsql security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select coalesce(jsonb_agg(x order by (x->>'unread')::int desc, x->>'last_at' desc nulls last, x->>'name'), '[]'::jsonb) into out from (
    select jsonb_build_object('id', st.id, 'name', st.name, 'role', st.role, 'phone', st.phone,
      'online', exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id and ws.last_seen > now() - interval '10 minutes'),
      'app', exists (select 1 from public.uno_push_tokens pt where pt.staff_id = st.id),
      'unread', (select count(*) from public.uno_wmsg m where m.staff_id = st.id and m.from_staff and m.read_at is null),
      'last', (select left(m.text, 80) from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'last_at', (select m.created_at from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'debt', public.uno_att_debt(st.id)) x
    from public.uno_staff st
    where st.active and (concat_ws(' ', st.role, st.team) ~* '(ofits|afits|офиц|waiter|guruh)'
                         or exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id))) q;
  return out;
end $$;
revoke all on function public.uno_wmsg_threads() from public, anon;
grant execute on function public.uno_wmsg_threads() to authenticated;

-- bitta ofitsiant bilan yozishma (p_staff bo'sh = e'lonlar tarixi); ochilganda ofitsiant xabarlari o'qilgan bo'ladi
create or replace function public.uno_wmsg_thread(p_staff uuid default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare items jsonb; fines jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if p_staff is null then
    select coalesce(jsonb_agg(public.uno_wmsg_row(m) order by m.id), '[]'::jsonb) into items
      from (select * from public.uno_wmsg where staff_id is null order by id desc limit 100) m;
    return jsonb_build_object('items', items);
  end if;
  update public.uno_wmsg set read_at = now() where staff_id = p_staff and from_staff and read_at is null;
  select coalesce(jsonb_agg(public.uno_wmsg_row(m) order by m.id), '[]'::jsonb) into items
    from (select * from public.uno_wmsg where staff_id = p_staff order by id desc limit 150) m;
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'amount', f.amount, 'reason', f.reason, 'photo', f.photo, 'table', f.table_no,
           'at', f.created_at, 'paid', f.paid_at is not null, 'status', f.status) order by f.created_at desc), '[]'::jsonb)
    into fines from (select * from public.uno_service_fines where staff_id = p_staff order by created_at desc limit 50) f;
  return jsonb_build_object('items', items, 'fines', fines, 'debt', public.uno_att_debt(p_staff));
end $$;
revoke all on function public.uno_wmsg_thread(uuid) from public, anon;
grant execute on function public.uno_wmsg_thread(uuid) to authenticated;

-- admin yuboradi: p_kind = chat (bitta ofitsiantga) | announce (p_staff bo'sh = hammaga) | fine (summa + sabab + surat)
create or replace function public.uno_wmsg_post(p_staff uuid, p_kind text, p_text text, p_photo text default '', p_amount int default 0, p_table text default '')
returns jsonb language plpgsql security definer set search_path = public as $$
declare k text := coalesce(nullif(p_kind, ''), 'chat'); t text := left(trim(coalesce(p_text, '')), 2000); m public.uno_wmsg; fid bigint; nm text; title text; body text;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if k not in ('chat', 'announce', 'fine') then raise exception 'bad kind'; end if;
  if k <> 'announce' and p_staff is null then raise exception 'ofitsiant tanlanmagan'; end if;
  if t = '' and coalesce(p_photo, '') = '' and k <> 'fine' then raise exception 'xabar bo''sh'; end if;
  if k = 'fine' then
    if coalesce(p_amount, 0) <= 0 then raise exception 'jarima summasi kiritilmagan'; end if;
    if t = '' then raise exception 'jarima sababi yozilmagan'; end if;
    insert into public.uno_service_fines(staff_id, amount, reason, photo, table_no) values (p_staff, p_amount, t, coalesce(p_photo, ''), left(coalesce(p_table, ''), 20)) returning id into fid;
  end if;
  insert into public.uno_wmsg(staff_id, from_staff, kind, text, photo, amount, fine_id)
  values (p_staff, false, k, t, coalesce(p_photo, ''), case when k = 'fine' then p_amount else 0 end, fid) returning * into m;
  if k = 'fine' then
    title := '⚠️ Jarima: ' || public.uno_money(p_amount);
    body := t || case when coalesce(p_table, '') <> '' then ' (' || p_table || '-stol)' else '' end;
  elsif k = 'announce' then title := '📢 E''lon'; body := coalesce(nullif(t, ''), 'Surat');
  else title := '💬 Admin'; body := coalesce(nullif(t, ''), '📷 Surat');
  end if;
  perform public.uno_wmsg_push(p_staff, title, body);
  return jsonb_build_object('ok', true, 'item', public.uno_wmsg_row(m), 'fine_id', fid);
end $$;
revoke all on function public.uno_wmsg_post(uuid, text, text, text, int, text) from public, anon;
grant execute on function public.uno_wmsg_post(uuid, text, text, text, int, text) to authenticated;

-- jarimani bekor qilish (sababli) yoki to'langan deb belgilash
create or replace function public.uno_service_fine_set(p_id bigint, p_action text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare f public.uno_service_fines;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if p_action = 'excuse' then update public.uno_service_fines set status = 'excused' where id = p_id returning * into f;
  elsif p_action = 'restore' then update public.uno_service_fines set status = 'confirmed' where id = p_id returning * into f;
  elsif p_action = 'paid' then update public.uno_service_fines set paid_at = now() where id = p_id returning * into f;
  elsif p_action = 'unpaid' then update public.uno_service_fines set paid_at = null where id = p_id returning * into f;
  else raise exception 'bad action'; end if;
  if f.id is not null and p_action = 'excuse' then
    insert into public.uno_wmsg(staff_id, kind, text) values (f.staff_id, 'chat', '✅ ' || public.uno_money(f.amount) || ' jarima bekor qilindi: ' || f.reason);
    perform public.uno_wmsg_push(f.staff_id, '✅ Jarima bekor qilindi', public.uno_money(f.amount) || ' · ' || f.reason);
  end if;
  return jsonb_build_object('ok', f.id is not null);
end $$;
revoke all on function public.uno_service_fine_set(bigint, text) from public, anon;
grant execute on function public.uno_service_fine_set(bigint, text) to authenticated;

-- ===== TELEFON RAQAMLARI =====
create or replace function public.uno_wcall_phones(p_staff uuid default null, p_phone text default null, p_admin_phone text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare ph text;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if p_staff is not null and p_phone is not null then
    ph := regexp_replace(p_phone, '[^0-9+]', '', 'g');
    update public.uno_staff set phone = left(ph, 20) where id = p_staff;
  end if;
  if p_admin_phone is not null then
    ph := left(regexp_replace(p_admin_phone, '[^0-9+]', '', 'g'), 20);
    insert into public.uno_private(key, value) values ('admin_call_phone', ph) on conflict (key) do update set value = excluded.value;
  end if;
  return jsonb_build_object('ok', true, 'admin_phone', coalesce(public.uno_priv('admin_call_phone'), ''));
end $$;
revoke all on function public.uno_wcall_phones(uuid, text, text) from public, anon;
grant execute on function public.uno_wcall_phones(uuid, text, text) to authenticated;

-- ===== QO'NG'IROQ (internet orqali, call.js) =====
-- admin ofitsiantga qo'ng'iroq qilganda: ilovasi yopiq bo'lsa ham telefoniga "qo'ng'iroq" xabari boradi (30 soniyada ko'pi bilan 1 marta)
create or replace function public.uno_wcall_ring(p_staff uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if exists (select 1 from public.uno_push where kind = 'wmsg' and staff_id = p_staff and title like '📞%' and at > now() - interval '30 seconds') then
    return jsonb_build_object('ok', true, 'skipped', true);
  end if;
  perform public.uno_wmsg_push(p_staff, '📞 Admin qo''ng''iroq qilyapti', 'Javob berish uchun ilovani oching');
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wcall_ring(uuid) from public, anon;
grant execute on function public.uno_wcall_ring(uuid) to authenticated;

-- ===== PUSH: aniq ofitsiantga yoki hamma ofitsiantlarga =====
create or replace function public.uno_push_targets(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r public.uno_push; out jsonb := '[]'::jsonb; t record; asg jsonb; me jsonb; b text; b_ru text;
begin
  select * into r from public.uno_push where id = p_id;
  if r.id is null then return out; end if;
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

-- Android ilovaning 15 daqiqalik tekshiruvi ham shu xabarlarni oladi (Firebase yetib bormasa)
create or replace function public.uno_push_feed(p_after bigint default -1, p_token text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare lastid bigint; sid uuid; me jsonb; items jsonb := '[]'::jsonb; r record; rot_done boolean := false; b text; b_ru text;
begin
  select coalesce(max(id), 0) into lastid from public.uno_push;
  if p_after is null or p_after < 0 then return jsonb_build_object('last', lastid, 'items', items); end if;
  if coalesce(p_token, '') <> '' then
    select st.id into sid from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id where ws.token = p_token and st.active;
  end if;
  for r in select * from public.uno_push where id > p_after and at > now() - interval '2 days'
             and (audience = 'all' or (audience = 'waiter' and sid is not null and (staff_id is null or staff_id = sid))) order by id desc limit 20 loop
    b := r.body; b_ru := r.body_ru;
    if r.kind = 'rot' then
      if rot_done or r.ref <> public.uno_rot_today()::text then continue; end if;
      rot_done := true;
      select x into me from jsonb_array_elements(public.uno_waiter_assign()) x where x->>'staff_id' = sid::text limit 1;
      if me is null then
        b := 'Siz bugungi rotatsiyada topilmadingiz. Admin bilan bog''laning.'; b_ru := 'Вас нет в сегодняшней ротации. Свяжитесь с администратором.';
      elsif (me->>'present')::boolean is false then
        b := 'Davomatda kelganingiz belgilanmagan, stollaringiz boshqalarga berildi. Eshikdagi telefonda PIN bilan belgilang.';
        b_ru := 'Вы не отмечены в посещаемости, ваши столы переданы другим. Отметьтесь PIN-кодом у входа.';
      else
        b := (me->>'zone') || ' · stollar: ' || coalesce(me->>'tables', '—'); b_ru := (me->>'zone') || ' · столы: ' || coalesce(me->>'tables', '—');
      end if;
    end if;
    items := items || jsonb_build_object('id', r.id, 'kind', r.kind, 'title', r.title, 'body', b, 'title_ru', r.title_ru, 'body_ru', b_ru);
  end loop;
  return jsonb_build_object('last', lastid, 'items', items);
end $$;
revoke all on function public.uno_push_feed(bigint, text) from public;
grant execute on function public.uno_push_feed(bigint, text) to anon, authenticated;

notify pgrst, 'reload schema';
