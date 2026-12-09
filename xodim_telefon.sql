-- Admin chati bo'limlarga bo'linadi: Ofitsiantlar, Oshpazlar, Tozalik xodimalari.
-- E'lonni hammaga yoki bitta bo'limga yuborish mumkin (o'sha bo'lim xodimlarigagina boradi).
-- tozalik.sql dan keyin bir marta ishga tushiring (qayta ishga tushirish xavfsiz).

alter table public.uno_wmsg add column if not exists grp text;   -- e'lon kimga: null = hammaga, waiter / chef / cleaner

-- xodimning bo'limi lavozimi va jamoasi bo'yicha
create or replace function public.uno_staff_grp(p_staff uuid) returns text
language sql stable security definer set search_path = public as $$
  select case
    when concat_ws(' ', role, team) ~* '(tozal|farrosh|уборщ|clean|xizmatch)' then 'cleaner'
    when concat_ws(' ', role, team) ~* '(oshpaz|ошпаз|повар|chef|cook|oshxona|kitchen)' then 'chef'
    when concat_ws(' ', role, team) ~* '(ofits|afits|офиц|waiter|guruh)' then 'waiter'
    else 'other' end
  from public.uno_staff where id = p_staff;
$$;
revoke all on function public.uno_staff_grp(uuid) from public, anon, authenticated;

create or replace function public.uno_wmsg_row(m public.uno_wmsg) returns jsonb language sql stable as $$
  select jsonb_build_object('id', m.id, 'kind', m.kind, 'mine', m.from_staff, 'all', m.staff_id is null, 'text', m.text, 'photo', m.photo,
    'amount', m.amount, 'at', m.created_at, 'read', m.read_at is not null, 'grp', m.grp);
$$;

create or replace function public.uno_wmsg_threads() returns jsonb
language plpgsql security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select coalesce(jsonb_agg(x order by (x->>'unread')::int desc, x->>'last_at' desc nulls last, x->>'name'), '[]'::jsonb) into out from (
    select jsonb_build_object('id', st.id, 'name', st.name, 'role', st.role, 'phone', st.phone, 'grp', public.uno_staff_grp(st.id),
      'online', exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id and ws.last_seen > now() - interval '10 minutes'),
      'app', exists (select 1 from public.uno_push_tokens pt where pt.staff_id = st.id),
      'unread', (select count(*) from public.uno_wmsg m where m.staff_id = st.id and m.from_staff and m.read_at is null),
      'last', (select left(m.text, 80) from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'last_at', (select m.created_at from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'debt', public.uno_att_debt(st.id)) x
    from public.uno_staff st
    where st.active and (concat_ws(' ', st.role, st.team) ~* '(ofits|afits|офиц|waiter|guruh|tozal|farrosh|уборщ|clean|oshpaz|ошпаз|повар|chef|cook|oshxona)'
                         or exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id))) q;
  return out;
end $$;
revoke all on function public.uno_wmsg_threads() from public, anon;
grant execute on function public.uno_wmsg_threads() to authenticated;

create or replace function public.uno_wmsg_feed(p_token text, p_after bigint default 0) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; items jsonb; seen bigint; unread int; debt int; fines jsonb;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select coalesce(jsonb_agg(public.uno_wmsg_row(m) order by m.id), '[]'::jsonb) into items from (
    select * from public.uno_wmsg where (staff_id = sid or (staff_id is null and kind = 'announce' and (grp is null or grp = public.uno_staff_grp(sid)))) and id > coalesce(p_after, 0)
    order by id desc limit 100) m;
  select coalesce(last_id, 0) into seen from public.uno_wmsg_seen where staff_id = sid;
  select count(*) into unread from public.uno_wmsg
   where not from_staff and ((staff_id = sid and read_at is null) or (staff_id is null and kind = 'announce' and (grp is null or grp = public.uno_staff_grp(sid)) and id > coalesce(seen, 0)));
  debt := public.uno_att_debt(sid);
  select coalesce(jsonb_agg(jsonb_build_object('id', f.id, 'amount', f.amount, 'reason', f.reason, 'photo', f.photo, 'table', f.table_no,
           'at', f.created_at, 'paid', f.paid_at is not null) order by f.created_at desc), '[]'::jsonb)
    into fines from (select * from public.uno_service_fines where staff_id = sid and status <> 'excused' order by created_at desc limit 30) f;
  return jsonb_build_object('ok', true, 'me', sid, 'admin_phone', coalesce(public.uno_priv('admin_call_phone'), ''), 'items', items, 'unread', unread, 'debt', debt, 'fines', fines);
end $$;
revoke all on function public.uno_wmsg_feed(text, bigint) from public;
grant execute on function public.uno_wmsg_feed(text, bigint) to anon, authenticated;

create or replace function public.uno_wmsg_read(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; mx bigint;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  update public.uno_wmsg set read_at = now() where staff_id = sid and not from_staff and read_at is null;
  select coalesce(max(id), 0) into mx from public.uno_wmsg where staff_id is null and kind = 'announce' and (grp is null or grp = public.uno_staff_grp(sid));
  insert into public.uno_wmsg_seen(staff_id, last_id) values (sid, mx) on conflict (staff_id) do update set last_id = greatest(public.uno_wmsg_seen.last_id, excluded.last_id);
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wmsg_read(text) from public;
grant execute on function public.uno_wmsg_read(text) to anon, authenticated;

drop function if exists public.uno_wmsg_post(uuid, text, text, text, int, text);
create or replace function public.uno_wmsg_post(p_staff uuid, p_kind text, p_text text, p_photo text default '', p_amount int default 0, p_table text default '', p_grp text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare g text := case when p_kind = 'announce' and p_grp in ('waiter', 'chef', 'cleaner') then p_grp end; r record; k text := coalesce(nullif(p_kind, ''), 'chat'); t text := left(trim(coalesce(p_text, '')), 2000); m public.uno_wmsg; fid bigint; nm text; title text; body text;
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
  insert into public.uno_wmsg(staff_id, from_staff, kind, text, photo, amount, fine_id, grp)
  values (p_staff, false, k, t, coalesce(p_photo, ''), case when k = 'fine' then p_amount else 0 end, fid, g) returning * into m;
  if k = 'fine' then
    title := '⚠️ Jarima: ' || public.uno_money(p_amount);
    body := t || case when coalesce(p_table, '') <> '' then ' (' || p_table || '-stol)' else '' end;
  elsif k = 'announce' then title := '📢 E''lon'; body := coalesce(nullif(t, ''), 'Surat');
  else title := '💬 Admin'; body := coalesce(nullif(t, ''), '📷 Surat');
  end if;
  if g is null then perform public.uno_wmsg_push(p_staff, title, body);
  else   -- bo'lim e'loni: faqat shu bo'lim xodimlariga push
    for r in select id from public.uno_staff where active and public.uno_staff_grp(id) = g loop perform public.uno_wmsg_push(r.id, title, body); end loop;
  end if;
  return jsonb_build_object('ok', true, 'item', public.uno_wmsg_row(m), 'fine_id', fid);
end $$;
revoke all on function public.uno_wmsg_post(uuid, text, text, text, int, text, text) from public, anon;
grant execute on function public.uno_wmsg_post(uuid, text, text, text, int, text, text) to authenticated;

drop function if exists public.uno_wmsg_thread(uuid);
create or replace function public.uno_wmsg_thread(p_staff uuid default null, p_grp text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare items jsonb; fines jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  if p_staff is null then
    select coalesce(jsonb_agg(public.uno_wmsg_row(m) order by m.id), '[]'::jsonb) into items
      from (select * from public.uno_wmsg where staff_id is null and (p_grp is null or grp is null or grp = p_grp) order by id desc limit 100) m;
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
revoke all on function public.uno_wmsg_thread(uuid, text) from public, anon;
grant execute on function public.uno_wmsg_thread(uuid, text) to authenticated;

notify pgrst, 'reload schema';
