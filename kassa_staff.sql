-- UNO Airways: istalgancha kassir (har birining o'z PIN-kodi) + kassada bugungi rotatsiya va davomat.
-- Supabase → SQL Editor → shu faylni joylab → Run. Qayta ishga tushirish xavfsiz.
-- Avval growth.sql, attendance.sql, rotation.sql va kassa_fines.sql ishlagan bo'lishi kerak.
--
-- * Admin panel → Bonus → «Kassirlar»: ism + PIN-kod bilan kassir qo'shiladi, o'chiriladi, PIN almashtiriladi.
-- * Eski umumiy kassa PIN-kodi ham ishlayveradi (kassada «Kassa» deb ko'rinadi).
-- * Kassada: «Rotatsiya» (bugun kim qaysi stollarda) va «Davomat» (kim keldi, kechikdi, kelmadi) — faqat ko'rish.

create table if not exists public.uno_cashiers (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(name) between 1 and 60),
  pin_hash   text not null,                       -- salt:sha256(salt||pin)
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  last_seen  timestamptz
);
alter table public.uno_cashiers enable row level security;
revoke all on public.uno_cashiers from anon, authenticated;

create or replace function public.uno_cashier_hash(p_salt text, p_pin text) returns text
language sql immutable as $$ select encode(sha256(convert_to(coalesce(p_salt,'') || coalesce(p_pin,''), 'UTF8')), 'hex') $$;

-- PIN kimniki: {"id":…, "name":…} yoki null. Eski umumiy PIN → {"id":null, "name":"Kassa"}
create or replace function public.uno_cashier_match(p_pin text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare v text := public.uno_priv('cashier_pin'); c record;
begin
  if coalesce(p_pin, '') = '' then return null; end if;
  for c in select id, name, pin_hash from public.uno_cashiers where active loop
    if public.uno_cashier_hash(split_part(c.pin_hash, ':', 1), p_pin) = split_part(c.pin_hash, ':', 2) then
      return jsonb_build_object('id', c.id, 'name', c.name);
    end if;
  end loop;
  if coalesce(v, '') <> '' and public.uno_cashier_hash(split_part(v, ':', 1), p_pin) = split_part(v, ':', 2) then
    return jsonb_build_object('id', null, 'name', 'Kassa');
  end if;
  return null;
end $$;
revoke all on function public.uno_cashier_match(text) from public, anon, authenticated;

-- PIN tekshiruvi (bonus, sertifikat, jarimalar, rotatsiya — hammasi shundan o'tadi)
create or replace function public.uno_cashier_ok(p_pin text) returns void
language plpgsql security definer set search_path = public as $$
declare m jsonb;
begin
  if coalesce(public.uno_priv('cashier_pin'), '') = '' and not exists (select 1 from public.uno_cashiers where active) then
    raise exception 'no_pin';
  end if;
  if (select count(*) from public.uno_cashier_fails where at > now() - interval '10 minutes') >= 8 then raise exception 'locked'; end if;
  m := public.uno_cashier_match(p_pin);
  if m is null then
    insert into public.uno_cashier_fails default values;
    raise exception 'bad_pin';
  end if;
  perform set_config('uno.cashier', m->>'name', true);
  perform set_config('uno.cashier_id', coalesce(m->>'id', ''), true);
end $$;
revoke all on function public.uno_cashier_ok(text) from public, anon, authenticated;

create or replace function public.uno_cashier_has_pin() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.uno_priv('cashier_pin'), '') <> '' or exists (select 1 from public.uno_cashiers where active)
$$;
grant execute on function public.uno_cashier_has_pin() to anon, authenticated;

-- kassa: kirishda kassir ismini ham qaytaradi
create or replace function public.uno_kassa(p_pin text, p_action text, p_phone text default null, p_sum int default null, p_code text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare cid text;
begin
  perform public.uno_cashier_ok(p_pin);
  delete from public.uno_cashier_fails where at < now() - interval '1 day';
  if p_action = 'login' then
    cid := current_setting('uno.cashier_id', true);
    if coalesce(cid, '') <> '' then update public.uno_cashiers set last_seen = now() where id = cid::uuid; end if;
    return jsonb_build_object('ok', true, 'name', current_setting('uno.cashier', true));
  end if;
  if p_action = 'info'    then return public.uno_bonus_info(p_phone); end if;
  if p_action = 'earn'    then return public.uno_bonus_earn_core(p_phone, p_sum, null, 'kassa'); end if;
  if p_action = 'spend'   then return public.uno_bonus_spend_core(p_phone, p_sum, null, 'kassa'); end if;
  if p_action = 'gift'    then return public.uno_gift_check(p_code); end if;
  if p_action = 'redeem'  then return public.uno_gift_redeem_core(p_code, p_sum, 'kassa'); end if;
  raise exception 'bad_action';
end $$;
revoke all on function public.uno_kassa(text,text,text,int,text) from public;
grant execute on function public.uno_kassa(text,text,text,int,text) to anon, authenticated;

-- ---------- admin: kassirlar ro'yxati ----------
create or replace function public.uno_cashier_list() returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'forbidden'; end if;
  return coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'active', active, 'created_at', created_at, 'last_seen', last_seen) order by created_at)
                     from public.uno_cashiers), '[]'::jsonb);
end $$;
revoke all on function public.uno_cashier_list() from public;
grant execute on function public.uno_cashier_list() to authenticated;

create or replace function public.uno_cashier_add(p_name text, p_pin text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare salt text := md5(random()::text || clock_timestamp()::text); nid uuid;
begin
  if not public.uno_is_admin() then raise exception 'forbidden'; end if;
  if coalesce(btrim(p_name), '') = '' then raise exception 'bad_name'; end if;
  if p_pin is null or p_pin !~ '^[0-9]{4,8}$' then raise exception 'bad_pin_format'; end if;
  if public.uno_cashier_match(p_pin) is not null then raise exception 'pin_taken'; end if;
  insert into public.uno_cashiers(name, pin_hash) values (left(btrim(p_name), 60), salt || ':' || public.uno_cashier_hash(salt, p_pin)) returning id into nid;
  return jsonb_build_object('id', nid);
end $$;
revoke all on function public.uno_cashier_add(text,text) from public;
grant execute on function public.uno_cashier_add(text,text) to authenticated;

create or replace function public.uno_cashier_pin(p_id uuid, p_pin text) returns void
language plpgsql security definer set search_path = public as $$
declare salt text := md5(random()::text || clock_timestamp()::text); m jsonb;
begin
  if not public.uno_is_admin() then raise exception 'forbidden'; end if;
  if p_pin is null or p_pin !~ '^[0-9]{4,8}$' then raise exception 'bad_pin_format'; end if;
  m := public.uno_cashier_match(p_pin);
  if m is not null and coalesce(m->>'id', '') <> p_id::text then raise exception 'pin_taken'; end if;
  update public.uno_cashiers set pin_hash = salt || ':' || public.uno_cashier_hash(salt, p_pin) where id = p_id;
end $$;
revoke all on function public.uno_cashier_pin(uuid,text) from public;
grant execute on function public.uno_cashier_pin(uuid,text) to authenticated;

create or replace function public.uno_cashier_del(p_id uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'forbidden'; end if;
  delete from public.uno_cashiers where id = p_id;
end $$;
revoke all on function public.uno_cashier_del(uuid) from public;
grant execute on function public.uno_cashier_del(uuid) to authenticated;

-- ---------- kassa: bugungi rotatsiya va davomat (faqat ko'rish) ----------
create or replace function public.uno_kassa_view(p_pin text, p_what text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare dday date; tz text; st0 timestamptz; st1 timestamptz; dow int; p jsonb; loc timestamp;
begin
  perform public.uno_cashier_ok(p_pin);
  dday := public.uno_rot_today(); tz := public.uno_tz();
  st0 := (dday + time '06:00') at time zone tz; st1 := st0 + interval '1 day';
  dow := extract(isodow from dday)::int; loc := now() at time zone tz;

  if p_what = 'rot' then
    if not exists (select 1 from public.uno_rot) then return jsonb_build_object('none', true, 'day', dday); end if;
    select plan into p from public.uno_rot_day where day = dday;
    if p is not null then return p || jsonb_build_object('saved', true); end if;
    p := public.uno_rot_plan(dday, true);
    return coalesce(p, '{}'::jsonb) || jsonb_build_object('saved', false, 'day', dday);
  end if;

  if p_what = 'att' then
    return jsonb_build_object('day', dday, 'grace', public.uno_att_cfg('grace', '10')::int, 'staff', coalesce((
      select jsonb_agg(x order by x->>'start', x->>'name') from (
        select jsonb_build_object(
                 'name', s.name, 'role', s.role, 'team', s.team,
                 'start', to_char(s.shift_start, 'HH24:MI'), 'end', to_char(s.shift_end, 'HH24:MI'),
                 'in',   (select min(a.at) from public.uno_att a where a.staff_id = s.id and a.kind = 'in'  and a.at >= st0 and a.at < st1),
                 'late', (select a.late_min from public.uno_att a where a.staff_id = s.id and a.kind = 'in' and a.at >= st0 and a.at < st1 order by a.at limit 1),
                 'out',  (select max(a.at) from public.uno_att a where a.staff_id = s.id and a.kind = 'out' and a.at >= st0 and a.at < st1),
                 'planned', (s.days is null or dow = any(s.days)),
                 'started', loc >= (dday + s.shift_start)) as x
          from public.uno_staff s
         where s.active and ((s.days is null or dow = any(s.days))
               or exists (select 1 from public.uno_att a where a.staff_id = s.id and a.at >= st0 and a.at < st1))) q), '[]'::jsonb));
  end if;

  raise exception 'bad_action';
end $$;
revoke all on function public.uno_kassa_view(text,text) from public;
grant execute on function public.uno_kassa_view(text,text) to anon, authenticated;
