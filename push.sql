-- UNO Airways — telefonlarga push xabarlar (1-bosqich, Firebase'siz)
-- Yangi taom qo'shilsa yoki yangilik chiqsa → ilovani o'rnatgan hamma telefonga.
-- Rotatsiya tuzilsa/yangilansa → faqat ofitsiant telefonlariga, har biriga o'z stollari bilan.
-- Android ilova bu navbatni ~15 daqiqada bir tekshiradi. (2-bosqichda Firebase bilan bir zumda bo'ladi.)
-- waiter.sql va rotation.sql dan keyin ishga tushiring. Supabase → SQL Editor → to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create table if not exists public.uno_push (
  id bigserial primary key,
  at timestamptz not null default now(),
  kind text not null,                       -- dish | news | rot
  audience text not null default 'all',     -- all | waiter
  title text not null default '', body text not null default '',
  title_ru text not null default '', body_ru text not null default '',
  ref text
);
create index if not exists uno_push_at on public.uno_push(at);
alter table public.uno_push enable row level security;   -- to'g'ridan-to'g'ri o'qib bo'lmaydi, faqat uno_push_feed orqali

-- yangi taom / yangilik → navbatga
create or replace function public.uno_push_docs() returns trigger language plpgsql security definer set search_path = public as $$
declare d jsonb := new.data; nm text; ds text;
begin
  if new.path like 'dishes/%' and tg_op = 'INSERT' then
    if coalesce((d->>'hidden')::boolean, false) or coalesce((d->>'stop')::boolean, false) then return new; end if;
    nm := nullif(trim(coalesce(d->>'name', '')), ''); if nm is null then return new; end if;
    ds := left(regexp_replace(coalesce(d->>'desc', ''), '\s+', ' ', 'g'), 160);
    insert into public.uno_push(kind, title, body, title_ru, body_ru, ref)
    values ('dish', '🍽 Yangi taom: ' || nm, coalesce(nullif(ds, ''), 'Menyuda yangi taom paydo bo''ldi. Tatib ko''ring!'),
            '🍽 Новое блюдо: ' || coalesce(nullif(trim(d->>'name_ru'), ''), nm),
            coalesce(nullif(left(regexp_replace(coalesce(d->>'desc_ru', ''), '\s+', ' ', 'g'), 160), ''), 'В меню появилось новое блюдо. Попробуйте!'),
            new.path);
  elsif new.path like 'news/%' then
    if coalesce((d->>'hidden')::boolean, false) then return new; end if;
    if exists (select 1 from public.uno_push where ref = new.path) then return new; end if;   -- har yangilik bir marta
    if coalesce(d->>'title', '') = '' and coalesce(d->>'text', '') = '' then return new; end if;
    insert into public.uno_push(kind, title, body, title_ru, body_ru, ref)
    values ('news', coalesce(nullif(d->>'title', ''), 'UNO Airways'), left(coalesce(d->>'text', ''), 300),
            coalesce(nullif(d->>'title_ru', ''), nullif(d->>'title', ''), 'UNO Airways'), left(coalesce(nullif(d->>'text_ru', ''), d->>'text', ''), 300),
            new.path);
  end if;
  return new;
exception when others then return new;   -- push xatosi menyuni saqlashga xalaqit bermasin
end $$;
drop trigger if exists uno_push_docs on public.uno_docs;
create trigger uno_push_docs after insert or update of data on public.uno_docs for each row execute function public.uno_push_docs();

-- rotatsiya tuzildi / qayta taqsimlandi → ofitsiantlarga
create or replace function public.uno_push_rot() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.plan is not distinct from old.plan then return new; end if;
  insert into public.uno_push(kind, audience, title, title_ru, ref)
  values ('rot', 'waiter', '🔄 Bugungi stollaringiz', '🔄 Ваши столы на сегодня', new.day::text);
  return new;
exception when others then return new;
end $$;
drop trigger if exists uno_push_rot on public.uno_rot_day;
create trigger uno_push_rot after insert or update of plan on public.uno_rot_day for each row execute function public.uno_push_rot();

-- ilova so'raydi: p_after dan keyingi xabarlar. Ofitsiant telefoni p_token beradi — unga rotatsiya ham, o'z stollari bilan.
create or replace function public.uno_push_feed(p_after bigint default -1, p_token text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare lastid bigint; sid uuid; me jsonb; items jsonb := '[]'::jsonb; r record; rot_done boolean := false; b text; b_ru text;
begin
  select coalesce(max(id), 0) into lastid from public.uno_push;
  if p_after is null or p_after < 0 then return jsonb_build_object('last', lastid, 'items', items); end if;  -- birinchi marta: eski xabarlar yog'ilmasin
  if coalesce(p_token, '') <> '' then
    select st.id into sid from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id where ws.token = p_token and st.active;
  end if;
  for r in select * from public.uno_push where id > p_after and at > now() - interval '2 days'
             and (audience = 'all' or (audience = 'waiter' and sid is not null)) order by id desc limit 20 loop
    b := r.body; b_ru := r.body_ru;
    if r.kind = 'rot' then
      if rot_done or r.ref <> public.uno_rot_today()::text then continue; end if;   -- faqat bugungi oxirgisi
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

-- eski yozuvlarni tozalash (30 kundan eski)
delete from public.uno_push where at < now() - interval '30 days';
