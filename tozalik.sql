-- UNO — Tozalik xodimalari telefoni.
-- Admin har bir xodima uchun kunlik ishlarni soatma-soat belgilaydi (Admin panel → Xodimlar → Davomat → Tozalik).
-- Xodimaning telefoni admin panelda unga bog'lanadi (Stollar va QR → «Tozalik xodimasi telefoni»):
-- telefonda faqat o'z bugungi ishlari chiqadi, vaqti kelganda telefon jiringlaydi, xodima ishni bajarib surat yuboradi.
-- Vaqtidan 30 daqiqa o'tib ham bajarilmagan ish haqida davomat Telegram guruhiga xabar boradi.
-- Bu faylni bir marta ishga tushiring (qayta ishga tushirish xavfsiz). waiter.sql va attendance.sql avval ishlagan bo'lishi kerak.

create table if not exists public.uno_clean_task (
  id         bigserial primary key,
  staff_id   uuid not null references public.uno_staff(id) on delete cascade,
  at         time not null,
  title      text not null check (length(title) between 1 and 300),
  days       int[],                       -- 1=dushanba … 7=yakshanba; bo'sh = har kuni
  photo      boolean not null default true,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);
create index if not exists uno_clean_task_staff on public.uno_clean_task(staff_id, at);

create table if not exists public.uno_clean_done (
  id       bigserial primary key,
  task_id  bigint not null references public.uno_clean_task(id) on delete cascade,
  staff_id uuid not null references public.uno_staff(id) on delete cascade,
  day      date not null,
  done_at  timestamptz not null default now(),
  photo    text,                          -- kichraytirilgan JPEG (data:image/jpeg;base64,…)
  thumb    text,
  unique (task_id, day)
);
create index if not exists uno_clean_done_day on public.uno_clean_done(day);

create table if not exists public.uno_clean_late (task_id bigint not null, day date not null, primary key (task_id, day));

alter table public.uno_clean_task enable row level security;
alter table public.uno_clean_done enable row level security;
alter table public.uno_clean_late enable row level security;
revoke all on public.uno_clean_task, public.uno_clean_done, public.uno_clean_late from anon, authenticated;

-- token → xodima (ofitsiant telefoni bilan bir xil seans jadvali)
create or replace function public.uno_clean_me(p_token text) returns public.uno_staff
language sql stable security definer set search_path = public as $$
  select st.* from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id
   where ws.token = p_token and st.active limit 1;
$$;
revoke all on function public.uno_clean_me(text) from public, anon, authenticated;

-- admin: telefonni xodimaga bog'lash
create or replace function public.uno_clean_bind(p_staff uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.uno_staff; tok text;
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  select * into s from public.uno_staff where id = p_staff and active;
  if s.id is null then raise exception 'no_staff'; end if;
  tok := replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', '');
  insert into public.uno_waiter_sessions(token, staff_id) values (tok, s.id);
  return jsonb_build_object('ok', true, 'token', tok, 'name', s.name);
end $$;
revoke all on function public.uno_clean_bind(uuid) from public, anon;
grant execute on function public.uno_clean_bind(uuid) to authenticated;

-- xodima telefoni: bugungi ishlar
create or replace function public.uno_clean_today(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.uno_staff; dday date := public.uno_rot_today(); dow int;
begin
  s := public.uno_clean_me(p_token);
  if s.id is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  update public.uno_waiter_sessions set last_seen = now() where token = p_token and last_seen < now() - interval '1 minute';
  dow := extract(isodow from dday)::int;
  return jsonb_build_object('ok', true, 'name', s.name, 'day', dday,
    'now', to_char(now() at time zone public.uno_tz(), 'HH24:MI'),
    'tasks', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'at', to_char(t.at, 'HH24:MI'), 'title', t.title, 'photo', t.photo,
        'done', d.id is not null, 'done_at', d.done_at, 'thumb', d.thumb) order by t.at, t.id)
      from public.uno_clean_task t
      left join public.uno_clean_done d on d.task_id = t.id and d.day = dday
     where t.staff_id = s.id and t.active and (t.days is null or cardinality(t.days) = 0 or dow = any(t.days))), '[]'::jsonb));
end $$;
revoke all on function public.uno_clean_today(text) from public;
grant execute on function public.uno_clean_today(text) to anon, authenticated;

-- xodima telefoni: ish bajarildi (surat bilan)
create or replace function public.uno_clean_finish(p_token text, p_task bigint, p_photo text, p_thumb text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.uno_staff; t public.uno_clean_task; dday date := public.uno_rot_today();
begin
  s := public.uno_clean_me(p_token);
  if s.id is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select * into t from public.uno_clean_task where id = p_task and staff_id = s.id and active;
  if t.id is null then return jsonb_build_object('ok', false, 'err', 'no_task'); end if;
  if t.photo and coalesce(p_photo, '') = '' then return jsonb_build_object('ok', false, 'err', 'need_photo'); end if;
  if length(coalesce(p_photo, '')) > 900000 or length(coalesce(p_thumb, '')) > 120000 then return jsonb_build_object('ok', false, 'err', 'too_big'); end if;
  insert into public.uno_clean_done(task_id, staff_id, day, photo, thumb) values (t.id, s.id, dday, nullif(p_photo, ''), nullif(p_thumb, ''))
  on conflict (task_id, day) do update set done_at = now(), photo = excluded.photo, thumb = excluded.thumb;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_clean_finish(text, bigint, text, text) from public;
grant execute on function public.uno_clean_finish(text, bigint, text, text) to anon, authenticated;

-- admin: ishlar ro'yxati
create or replace function public.uno_clean_tasks() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', t.id, 'staff_id', t.staff_id, 'at', to_char(t.at, 'HH24:MI'), 'title', t.title,
            'days', t.days, 'photo', t.photo, 'active', t.active) order by t.at, t.id) from public.uno_clean_task t), '[]'::jsonb);
end $$;
revoke all on function public.uno_clean_tasks() from public, anon;
grant execute on function public.uno_clean_tasks() to authenticated;

-- admin: ish qo'shish / o'zgartirish (p_id bo'sh = yangi)
create or replace function public.uno_clean_task_save(p_id bigint, p_staff uuid, p_at text, p_title text, p_days int[] default null, p_photo boolean default true, p_active boolean default true)
returns jsonb language plpgsql security definer set search_path = public as $$
declare nid bigint;
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  if coalesce(trim(p_title), '') = '' then raise exception 'no_title'; end if;
  if p_id is null then
    insert into public.uno_clean_task(staff_id, at, title, days, photo, active) values (p_staff, p_at::time, trim(p_title), nullif(p_days, '{}'), p_photo, p_active) returning id into nid;
  else
    update public.uno_clean_task set staff_id = p_staff, at = p_at::time, title = trim(p_title), days = nullif(p_days, '{}'), photo = p_photo, active = p_active where id = p_id;
    nid := p_id;
  end if;
  return jsonb_build_object('ok', true, 'id', nid);
end $$;
revoke all on function public.uno_clean_task_save(bigint, uuid, text, text, int[], boolean, boolean) from public, anon;
grant execute on function public.uno_clean_task_save(bigint, uuid, text, text, int[], boolean, boolean) to authenticated;

create or replace function public.uno_clean_task_del(p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  delete from public.uno_clean_task where id = p_id;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_clean_task_del(bigint) from public, anon;
grant execute on function public.uno_clean_task_del(bigint) to authenticated;

-- admin: kunlik hisobot (har xodima: ishlar, bajarilganmi, kichik surat)
create or replace function public.uno_clean_report(p_day date default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare dday date := coalesce(p_day, public.uno_rot_today()); dow int;
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  dow := extract(isodow from dday)::int;
  return jsonb_build_object('day', dday, 'today', dday = public.uno_rot_today(),
    'now', to_char(now() at time zone public.uno_tz(), 'HH24:MI'),
    'staff', coalesce((select jsonb_agg(x order by x->>'name') from (
      select jsonb_build_object('id', s.id, 'name', s.name, 'tasks', jsonb_agg(jsonb_build_object(
               'id', t.id, 'at', to_char(t.at, 'HH24:MI'), 'title', t.title, 'photo', t.photo,
               'done', d.id is not null, 'done_id', d.id, 'done_at', d.done_at, 'thumb', d.thumb) order by t.at, t.id)) as x
        from public.uno_clean_task t
        join public.uno_staff s on s.id = t.staff_id
        left join public.uno_clean_done d on d.task_id = t.id and d.day = dday
       where t.active and (t.days is null or cardinality(t.days) = 0 or dow = any(t.days))
       group by s.id, s.name) q), '[]'::jsonb));
end $$;
revoke all on function public.uno_clean_report(date) from public, anon;
grant execute on function public.uno_clean_report(date) to authenticated;

-- admin: to'liq surat
create or replace function public.uno_clean_photo(p_done bigint) returns text
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  return (select coalesce(photo, thumb) from public.uno_clean_done where id = p_done);
end $$;
revoke all on function public.uno_clean_photo(bigint) from public, anon;
grant execute on function public.uno_clean_photo(bigint) to authenticated;

-- har 5 daqiqada: vaqtidan 30 daqiqa o'tib ham bajarilmagan ishlar — Telegramga bir marta; 45 kundan eski suratlar o'chadi
create or replace function public.uno_clean_check() returns void
language plpgsql security definer set search_path = public as $$
declare dday date := public.uno_rot_today(); loc timestamp := now() at time zone public.uno_tz(); dow int; r record; txt text := '';
begin
  dow := extract(isodow from dday)::int;
  for r in
    select t.id, t.at, t.title, s.name from public.uno_clean_task t join public.uno_staff s on s.id = t.staff_id and s.active
     where t.active and (t.days is null or cardinality(t.days) = 0 or dow = any(t.days))
       and (dday + t.at + case when t.at < time '06:00' then interval '1 day' else interval '0' end) + interval '30 minutes' <= loc
       and (dday + t.at) >= loc - interval '6 hours'
       and not exists (select 1 from public.uno_clean_done d where d.task_id = t.id and d.day = dday)
       and not exists (select 1 from public.uno_clean_late l where l.task_id = t.id and l.day = dday)
     order by t.at
  loop
    insert into public.uno_clean_late(task_id, day) values (r.id, dday) on conflict do nothing;
    txt := txt || E'\n• ' || public.uno_esc2(r.name) || ' — ' || to_char(r.at, 'HH24:MI') || ' · ' || public.uno_esc2(r.title);
  end loop;
  if txt <> '' then begin perform public.uno_att_tg('🧹 <b>Bajarilmagan tozalik ishlari</b> (30 daqiqa o''tdi):' || txt); exception when others then null; end; end if;
  delete from public.uno_clean_done where day < dday - 45;
  delete from public.uno_clean_late where day < dday - 3;
end $$;
revoke all on function public.uno_clean_check() from public, anon, authenticated;

do $$ begin
  perform cron.unschedule('uno-clean') where exists (select 1 from cron.job where jobname = 'uno-clean');
  perform cron.schedule('uno-clean', '*/5 * * * *', 'select public.uno_clean_check()');
exception when others then raise notice 'pg_cron: %', sqlerrm; end $$;

notify pgrst, 'reload schema';
