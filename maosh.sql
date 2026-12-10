-- UNO Airways — Maosh tasdiq (kassa → «💵 Maosh»).
-- Kassir xodimga kunlik pul, oylik, avans yoki bonus beradi; xodim kassa telefonining old kamerasiga qaraydi va
-- «Tasdiqlayman, pulni oldim» tugmasini bosadi. Har bir to'lov summa, vaqt, bergan kassir va xodimning o'sha paytdagi
-- surati bilan saqlanadi. To'lovlar o'chirilmaydi — faqat sabab bilan «bekor qilingan» deb belgilanadi.
-- Oylik berilganda ochiq avanslar (va xohlansa to'lanmagan jarimalar) avtomatik ayiriladi.
-- Kvitansiya xodim telefonidagi «Chat»ga (surati bilan) va davomat Telegram guruhiga boradi.
-- Avval growth.sql / kassa_staff.sql (kassa PIN), attendance_fines.sql, kassa_fines.sql, waiter_chat.sql, staff_photo.sql ishlagan bo'lishi kerak.
-- Bir marta ishga tushiring (qayta ishga tushirish xavfsiz).

create table if not exists public.uno_pay_staff (
  staff_id   uuid primary key references public.uno_staff(id) on delete cascade,
  daily      int not null default 0 check (daily >= 0),       -- kunlik stavka, so'm
  monthly    int not null default 0 check (monthly >= 0),     -- oylik maosh, so'm
  face       text not null default '',                        -- ro'yxatdagi yuz surati (JPEG data URL)
  face_thumb text not null default '',
  updated_at timestamptz not null default now()
);

create table if not exists public.uno_pay (
  id          bigserial primary key,
  staff_id    uuid not null references public.uno_staff(id) on delete cascade,
  name        text not null,                                 -- tarix uchun ism nusxasi
  kind        text not null check (kind in ('kunlik', 'oylik', 'avans', 'bonus', 'boshqa')),
  amount      int not null check (amount > 0),               -- xodimga qo'liga berilgan summa
  gross       int not null default 0,                        -- oylik: hisoblangan maosh (ayirmalardan oldin)
  adv_off     int not null default 0,                        -- oylikdan ayirilgan avanslar
  fine_off    int not null default 0,                        -- oylikdan ushlab qolingan jarimalar
  note        text not null default '',
  given_by    text not null default '',
  selfie      text not null default '',                      -- xodim pul olayotgandagi surat (JPEG data URL)
  thumb       text not null default '',
  created_at  timestamptz not null default now(),
  void_at     timestamptz,
  void_reason text not null default '',
  void_by     text not null default ''
);
create index if not exists uno_pay_staff_at on public.uno_pay(staff_id, created_at desc);
create index if not exists uno_pay_at on public.uno_pay(created_at desc);

alter table public.uno_pay_staff enable row level security;
alter table public.uno_pay enable row level security;
revoke all on public.uno_pay_staff, public.uno_pay from anon, authenticated;

-- ochiq avanslar: oxirgi (bekor qilinmagan) oylikdan keyin berilgan avanslar
-- xizmat jarimalari (admin chatidan, sabab va surat bilan) ham oylikdan ushlab qolinganda belgilanadi
do $$ begin
  if to_regclass('public.uno_service_fines') is not null then
    alter table public.uno_service_fines add column if not exists paid_by text;
  end if;
end $$;

create or replace function public.uno_pay_adv(p_staff uuid) returns int
language sql stable security definer set search_path = public as $$
  select coalesce(sum(amount), 0)::int from public.uno_pay
   where staff_id = p_staff and kind = 'avans' and void_at is null
     and created_at > coalesce((select max(created_at) from public.uno_pay where staff_id = p_staff and kind = 'oylik' and void_at is null), '-infinity');
$$;
revoke all on function public.uno_pay_adv(uuid) from public, anon, authenticated;

create or replace function public.uno_pay_kind_label(k text) returns text language sql immutable as $$
  select case k when 'kunlik' then 'Kunlik pul' when 'oylik' then 'Oylik maosh' when 'avans' then 'Avans' when 'bonus' then 'Bonus' else 'Boshqa' end;
$$;

create or replace function public.uno_pay_row(p public.uno_pay) returns jsonb language sql stable as $$
  select jsonb_build_object('id', p.id, 'staff_id', p.staff_id, 'name', p.name, 'kind', p.kind, 'amount', p.amount, 'gross', p.gross,
    'adv_off', p.adv_off, 'fine_off', p.fine_off, 'note', p.note, 'given_by', p.given_by, 'thumb', p.thumb, 'at', p.created_at,
    'void_at', p.void_at, 'void_reason', p.void_reason, 'void_by', p.void_by);
$$;
revoke all on function public.uno_pay_row(public.uno_pay) from public, anon;

-- kassa: hamma amallar bitta funksiya orqali (kassa PIN-kodi bilan)
create or replace function public.uno_kassa_pay(p_pin text, p_action text, p jsonb default '{}'::jsonb)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  sid uuid := nullif(p->>'staff', '')::uuid; s public.uno_staff; ps public.uno_pay_staff; r public.uno_pay;
  k text; amt int; gross int := 0; adv int := 0; fines int := 0; fcnt int := 0; who text; t0 timestamptz; t1 timestamptz;
  tz text := public.uno_tz(); txt text; wid bigint; n int := 0; fl jsonb; fs jsonb;
begin
  perform public.uno_cashier_ok(p_pin);
  who := left(coalesce(nullif(trim(p->>'by'), ''), 'Kassa'), 80);

  if p_action = 'staff' then   -- xodimlar: stavka, ro'yxatdagi surat (kichik), ochiq avans, jarima qarzi, oxirgi to'lov
    return coalesce((select jsonb_agg(x order by x->>'name') from (
      select jsonb_build_object('id', st.id, 'name', st.name, 'role', st.role, 'team', st.team,
        'daily', coalesce(q.daily, 0), 'monthly', coalesce(q.monthly, 0),
        'thumb', coalesce(nullif(q.face_thumb, ''), ph.thumb, ''), 'face_own', coalesce(q.face, '') <> '',
        'adv', public.uno_pay_adv(st.id), 'debt', coalesce(public.uno_att_debt(st.id), 0),
        'last', (select max(created_at) from public.uno_pay where staff_id = st.id and void_at is null),
        'last_salary', (select max(created_at) from public.uno_pay where staff_id = st.id and kind = 'oylik' and void_at is null)) as x
        from public.uno_staff st
        left join public.uno_pay_staff q on q.staff_id = st.id
        left join public.uno_staff_photos ph on ph.staff_id = st.id
       where st.active) z), '[]'::jsonb);
  end if;

  if p_action = 'face' then    -- ro'yxatdagi to'liq surat
    return jsonb_build_object('face', coalesce((select nullif(face, '') from public.uno_pay_staff where staff_id = sid),
                                               (select photo from public.uno_staff_photos where staff_id = sid), ''));
  end if;

  if p_action = 'setup' then   -- stavka va/yoki ro'yxatdagi surat
    if not exists (select 1 from public.uno_staff where id = sid and active) then raise exception 'no_staff'; end if;
    if coalesce(p->>'face', '') <> '' and (p->>'face' !~ '^data:image/jpeg;base64,' or length(p->>'face') > 400000) then raise exception 'bad_photo'; end if;
    insert into public.uno_pay_staff(staff_id, daily, monthly, face, face_thumb)
    values (sid, greatest(0, coalesce((p->>'daily')::int, 0)), greatest(0, coalesce((p->>'monthly')::int, 0)), coalesce(p->>'face', ''), coalesce(p->>'face_thumb', ''))
    on conflict (staff_id) do update set
      daily = case when p ? 'daily' then excluded.daily else uno_pay_staff.daily end,
      monthly = case when p ? 'monthly' then excluded.monthly else uno_pay_staff.monthly end,
      face = case when coalesce(p->>'face', '') <> '' then excluded.face else uno_pay_staff.face end,
      face_thumb = case when coalesce(p->>'face', '') <> '' then excluded.face_thumb else uno_pay_staff.face_thumb end,
      updated_at = now();
    return jsonb_build_object('ok', true);
  end if;

  if p_action = 'pay' then
    select * into s from public.uno_staff where id = sid and active;
    if s.id is null then raise exception 'no_staff'; end if;
    k := p->>'kind'; amt := coalesce((p->>'amount')::int, 0);
    if k not in ('kunlik', 'oylik', 'avans', 'bonus', 'boshqa') then raise exception 'bad_kind'; end if;
    if coalesce(p->>'selfie', '') !~ '^data:image/jpeg;base64,' or length(p->>'selfie') > 600000 then raise exception 'need_selfie'; end if;
    if k = 'oylik' then
      gross := greatest(0, coalesce((p->>'gross')::int, amt));
      adv := public.uno_pay_adv(s.id);
      if coalesce((p->>'fines')::boolean, false) then fines := coalesce(public.uno_att_debt(s.id), 0); end if;
      amt := gross - adv - fines;
      if amt <= 0 then raise exception 'nothing_left'; end if;
    end if;
    if amt <= 0 or amt > 100000000 then raise exception 'bad_amount'; end if;
    insert into public.uno_pay(staff_id, name, kind, amount, gross, adv_off, fine_off, note, given_by, selfie, thumb)
    values (s.id, s.name, k, amt, gross, adv, fines, left(coalesce(p->>'note', ''), 300), who, p->>'selfie', coalesce(p->>'thumb', ''))
    returning * into r;
    if fines > 0 then
      update public.uno_att_fines set paid_at = now(), paid_by = 'salary', status = case when status = 'pending' then 'confirmed' else status end
       where staff_id = s.id and paid_at is null and status <> 'excused';
      get diagnostics fcnt = row_count;
      if to_regclass('public.uno_service_fines') is not null then
        execute 'update public.uno_service_fines set paid_at = now(), paid_by = ''salary'' where staff_id = $1 and paid_at is null and status <> ''excused''' using s.id;
        get diagnostics n = row_count; fcnt := fcnt + n;
      end if;
    end if;
    txt := '💵 ' || public.uno_pay_kind_label(k) || ': ' || public.uno_money(amt)
        || case when k = 'oylik' and (adv > 0 or fines > 0) then E'\n(maosh ' || public.uno_money(gross)
             || case when adv > 0 then ', avans −' || public.uno_money(adv) else '' end
             || case when fines > 0 then ', jarima −' || public.uno_money(fines) else '' end || ')' else '' end
        || E'\n' || to_char(now() at time zone tz, 'DD.MM.YYYY HH24:MI') || ' · bergan: ' || who
        || case when coalesce(p->>'note', '') <> '' then E'\nIzoh: ' || left(p->>'note', 300) else '' end;
    -- kvitansiya xodim telefonidagi «Chat»ga (surati bilan) — xodim ham ko'rib turadi
    begin
      insert into public.uno_wmsg(staff_id, from_staff, kind, text, photo) values (s.id, false, 'chat', E'🧾 Kvitansiya\n' || txt, coalesce(nullif(r.thumb, ''), ''))
        returning id into wid;
      perform public.uno_wmsg_push(s.id, '🧾 Kvitansiya', public.uno_pay_kind_label(k) || ': ' || public.uno_money(amt));
    exception when others then null; end;
    begin perform public.uno_att_tg('💵 <b>' || public.uno_esc2(s.name) || '</b> — ' || public.uno_esc2(txt)); exception when others then null; end;
    return jsonb_build_object('ok', true, 'id', r.id, 'msg', wid, 'amount', amt, 'gross', gross, 'adv', adv, 'fines', fines, 'fines_n', fcnt, 'at', r.created_at);
  end if;

  if p_action = 'fines' then   -- xodimning to'lanmagan jarimalari (davomat + xizmat), pul berish oynasida
    fl := coalesce((select jsonb_agg(x order by x->>'day') from (
      select jsonb_build_object('src', 'att', 'id', f.id, 'day', f.day, 'kind', f.kind, 'minutes', f.minutes, 'amount', f.amount, 'status', f.status, 'reason', '') as x
        from public.uno_att_fines f where f.staff_id = sid and f.paid_at is null and f.status <> 'excused') q), '[]'::jsonb);
    if to_regclass('public.uno_service_fines') is not null then
      execute 'select coalesce(jsonb_agg(jsonb_build_object(''src'', ''svc'', ''id'', f.id, ''day'', (f.created_at at time zone $2)::date, ''kind'', ''service'', ''minutes'', 0,
                 ''amount'', f.amount, ''status'', f.status, ''reason'', f.reason) order by f.created_at), ''[]''::jsonb)
                 from public.uno_service_fines f where f.staff_id = $1 and f.paid_at is null and f.status <> ''excused'''
        into fs using sid, tz;
      fl := fl || coalesce(fs, '[]'::jsonb);
    end if;
    return jsonb_build_object('items', fl, 'debt', coalesce(public.uno_att_debt(sid), 0));
  end if;

  if p_action = 'fine_set' then   -- kassir: jarima «sababli» (olib tashlanadi) yoki «qo'llanildi» (tasdiqlanadi)
    if coalesce(p->>'status', '') not in ('excused', 'confirmed') then raise exception 'bad_status'; end if;
    if p->>'src' = 'svc' then
      execute 'update public.uno_service_fines set status = $1 where id = $2 and paid_at is null returning staff_id' into sid using p->>'status', (p->>'id')::bigint;
    else
      update public.uno_att_fines set status = p->>'status', decided_at = now()
       where id = (p->>'id')::bigint and paid_at is null returning staff_id into sid;
    end if;
    if sid is null then raise exception 'not_found'; end if;
    select * into s from public.uno_staff where id = sid;
    begin perform public.uno_att_tg(case when p->>'status' = 'excused' then '✅ Kassa: <b>' || public.uno_esc2(s.name) || '</b> — jarima <b>sababli</b> deb olib tashlandi ('
        else '⚠️ Kassa: <b>' || public.uno_esc2(s.name) || '</b> — jarima <b>qo''llanildi</b> (' end || public.uno_esc2(who) || ').'); exception when others then null; end;
    return jsonb_build_object('ok', true, 'debt', coalesce(public.uno_att_debt(sid), 0));
  end if;

  if p_action = 'receipt' then  -- kvitansiya rasmi (surat, summa, tafsilot) xodim chatidagi xabarga qo'yiladi
    if coalesce(p->>'img', '') !~ '^data:image/jpeg;base64,' or length(p->>'img') > 500000 then raise exception 'bad_photo'; end if;
    update public.uno_wmsg w set photo = p->>'img'
     where w.id = (p->>'msg')::bigint and not w.from_staff
       and w.staff_id = (select staff_id from public.uno_pay where id = (p->>'id')::bigint);
    return jsonb_build_object('ok', found);
  end if;

  if p_action = 'list' then    -- davr bo'yicha (sana Toshkent vaqtida, kunlar kiritilgan)
    t0 := coalesce((p->>'from')::date, (now() at time zone tz)::date) at time zone tz;
    t1 := (coalesce((p->>'to')::date, (now() at time zone tz)::date) + 1) at time zone tz;
    return jsonb_build_object('items', coalesce((select jsonb_agg(public.uno_pay_row(x) order by x.created_at desc)
      from (select * from public.uno_pay where created_at >= t0 and created_at < t1 and (sid is null or staff_id = sid) order by created_at desc limit 1000) x), '[]'::jsonb));
  end if;

  if p_action = 'one' then     -- bitta to'lov: pul olayotgandagi surat + ro'yxatdagi surat
    select * into r from public.uno_pay where id = (p->>'id')::bigint;
    if r.id is null then raise exception 'not_found'; end if;
    return public.uno_pay_row(r) || jsonb_build_object('selfie', r.selfie,
      'face', coalesce((select nullif(face, '') from public.uno_pay_staff where staff_id = r.staff_id), (select photo from public.uno_staff_photos where staff_id = r.staff_id), ''));
  end if;

  if p_action = 'void' then    -- bekor qilish: yozuv qoladi, jamlarga qo'shilmaydi
    if length(trim(coalesce(p->>'reason', ''))) < 3 then raise exception 'need_reason'; end if;
    update public.uno_pay set void_at = now(), void_reason = left(trim(p->>'reason'), 300), void_by = who
     where id = (p->>'id')::bigint and void_at is null returning * into r;
    if r.id is null then raise exception 'not_found'; end if;
    begin perform public.uno_att_tg('↩️ Kassa: <b>' || public.uno_esc2(r.name) || '</b> — ' || public.uno_pay_kind_label(r.kind) || ' ' || public.uno_money(r.amount)
      || ' bekor qilindi (' || public.uno_esc2(who) || '). Sabab: ' || public.uno_esc2(r.void_reason)
      || case when r.fine_off > 0 then E'\nDiqqat: shu oylikda ushlab qolingan jarimalar (' || public.uno_money(r.fine_off) || ') yopilganicha qoldi.' else '' end); exception when others then null; end;
    -- xodimning chatiga ham: shu to'lov bekor qilindi
    begin
      insert into public.uno_wmsg(staff_id, from_staff, kind, text) values (r.staff_id, false, 'chat',
        '↩️ ' || public.uno_pay_kind_label(r.kind) || ' ' || public.uno_money(r.amount) || ' (' || to_char(r.created_at at time zone tz, 'DD.MM.YYYY HH24:MI')
        || E') kvitansiyasi bekor qilindi.\nSabab: ' || r.void_reason);
      perform public.uno_wmsg_push(r.staff_id, '↩️ Kvitansiya bekor qilindi', public.uno_pay_kind_label(r.kind) || ' ' || public.uno_money(r.amount));
    exception when others then null; end;
    return jsonb_build_object('ok', true);
  end if;

  raise exception 'bad_action';
end $$;
revoke all on function public.uno_kassa_pay(text, text, jsonb) from public;
grant execute on function public.uno_kassa_pay(text, text, jsonb) to anon, authenticated;

notify pgrst, 'reload schema';
