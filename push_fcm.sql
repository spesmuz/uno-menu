-- UNO Airways — push 2-bosqich: Firebase orqali bir zumda (push.sql dan keyin ishga tushiring)
-- Telefonlar o'z push-tokenini yozadi; uno_push ga yangi xabar tushganda server funksiyasi (uno-push) uni darhol yuboradi.
-- Supabase → SQL Editor → to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create extension if not exists pg_net;

create table if not exists public.uno_push_tokens (
  token text primary key,
  platform text not null default 'android',     -- android | ios
  device text not null default '',
  mode text not null default 'guest',            -- guest | waiter | kiosk | att | kassa | admin
  staff_id uuid references public.uno_staff(id) on delete set null,
  lang text not null default 'uz',
  updated_at timestamptz not null default now()
);
alter table public.uno_push_tokens enable row level security;   -- faqat funksiyalar orqali

-- telefon: tokenim va rejimim (ofitsiant telefoni o'z sessiyasini beradi — shunda rotatsiya faqat unga boradi)
create or replace function public.uno_push_register(p_token text, p_platform text default 'android', p_device text default '',
  p_mode text default 'guest', p_waiter text default '', p_lang text default 'uz') returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  if coalesce(length(p_token), 0) < 20 or length(p_token) > 4096 then return jsonb_build_object('ok', false); end if;
  if p_mode = 'waiter' and coalesce(p_waiter, '') <> '' then
    select st.id into sid from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id where ws.token = p_waiter and st.active;
  end if;
  -- shu qurilmaning eski tokenlari (ilova qayta o'rnatilgan bo'lsa) o'chadi
  if coalesce(p_device, '') <> '' then delete from public.uno_push_tokens where device = p_device and token <> p_token; end if;
  insert into public.uno_push_tokens(token, platform, device, mode, staff_id, lang, updated_at)
  values (p_token, left(coalesce(p_platform, 'android'), 10), left(coalesce(p_device, ''), 64), left(coalesce(nullif(p_mode, ''), 'guest'), 12), sid,
          case when p_lang = 'ru' then 'ru' else 'uz' end, now())
  on conflict (token) do update set platform = excluded.platform, device = excluded.device, mode = excluded.mode,
    staff_id = excluded.staff_id, lang = excluded.lang, updated_at = now();
  return jsonb_build_object('ok', true, 'waiter', sid is not null);
end $$;
revoke all on function public.uno_push_register(text, text, text, text, text, text) from public;
grant execute on function public.uno_push_register(text, text, text, text, text, text) to anon, authenticated;

-- server funksiyasi uchun: shu xabar kimlarga va qanday matn bilan (ofitsiantga o'z stollari)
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
  -- rotatsiya: faqat bugungi va shu kunning eng oxirgisi
  if r.kind = 'rot' and (r.ref <> public.uno_rot_today()::text or exists (select 1 from public.uno_push where kind = 'rot' and ref = r.ref and id > r.id)) then
    return out;
  end if;
  asg := public.uno_waiter_assign();
  for t in select * from public.uno_push_tokens where mode = 'waiter' and staff_id is not null loop
    select x into me from jsonb_array_elements(asg) x where x->>'staff_id' = t.staff_id::text limit 1;
    if me is null then continue; end if;   -- bugun rotatsiyada yo'q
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

create or replace function public.uno_push_drop(p_tokens text[]) returns void language sql security definer set search_path = public as $$
  delete from public.uno_push_tokens where token = any(p_tokens);
$$;
revoke all on function public.uno_push_drop(text[]) from public, anon, authenticated;
grant execute on function public.uno_push_drop(text[]) to service_role;

-- funksiyani chaqirish uchun maxfiy kalit (bir marta yaratiladi, hech qayerda ko'rinmaydi)
insert into public.uno_private(key, value) values ('push_secret', replace(gen_random_uuid()::text, '-', '') || replace(gen_random_uuid()::text, '-', ''))
on conflict (key) do nothing;

create or replace function public.uno_push_check(p_secret text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(p_secret, '') <> '' and p_secret = public.uno_priv('push_secret');
$$;
revoke all on function public.uno_push_check(text) from public, anon, authenticated;
grant execute on function public.uno_push_check(text) to service_role;

-- yangi xabar → darhol server funksiyasiga
create or replace function public.uno_push_fire() returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform net.http_post(url := 'https://eaxavnixuqgwashplnhz.supabase.co/functions/v1/uno-push',
    body := jsonb_build_object('id', new.id, 'secret', public.uno_priv('push_secret')),
    headers := '{"Content-Type": "application/json"}'::jsonb, timeout_milliseconds := 20000);
  return new;
exception when others then return new;   -- yuborib bo'lmasa ham 15 daqiqalik tekshiruv baribir yetkazadi
end $$;
drop trigger if exists uno_push_fire on public.uno_push;
create trigger uno_push_fire after insert on public.uno_push for each row execute function public.uno_push_fire();
