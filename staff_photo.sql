-- UNO Airways — xodimning shaxsiy surati (portret)
-- Ofitsiant o'z telefonida (ofitsiant.html → Profil) suratini qo'yadi yoki almashtiradi; surat admin panelda
-- (Ofitsiant chati ro'yxati va 🪪 Anketa) ko'rinadi. Surat imzolangan majburiyatnomaning bir qismi emas,
-- shuning uchun uni almashtirish anketani qayta imzolashni talab qilmaydi.
-- MAXFIYLIK: surat ochiq omborga emas, shu jadvalga yoziladi; uni faqat xodimning o'zi va admin ko'radi.
-- waiter_profile.sql dan keyin ishga tushiring. Supabase → SQL Editor → to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create table if not exists public.uno_staff_photos (
  staff_id   uuid primary key references public.uno_staff(id) on delete cascade,
  photo      text not null,               -- JPEG (data URL), 3:4 portret, ~360×480
  thumb      text not null,               -- JPEG (data URL), ro'yxatlar uchun kichik nusxa
  updated_at timestamptz not null default now()
);
alter table public.uno_staff_photos enable row level security;   -- to'g'ridan-to'g'ri o'qib bo'lmaydi, faqat funksiyalar orqali
revoke all on public.uno_staff_photos from anon, authenticated;

-- ===== OFITSIANT TELEFONI =====
-- o'z suratini olish
create or replace function public.uno_wprof_photo_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; ph text;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select photo into ph from public.uno_staff_photos where staff_id = sid;
  return jsonb_build_object('ok', true, 'photo', coalesce(ph, ''));
end $$;
revoke all on function public.uno_wprof_photo_get(text) from public;
grant execute on function public.uno_wprof_photo_get(text) to anon, authenticated;

-- suratni qo'yish yoki almashtirish (bo'sh p_photo = o'chirish)
create or replace function public.uno_wprof_photo(p_token text, p_photo text, p_thumb text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  if coalesce(p_photo, '') = '' then
    delete from public.uno_staff_photos where staff_id = sid;
    return jsonb_build_object('ok', true);
  end if;
  if p_photo !~ '^data:image/jpeg;base64,' or coalesce(p_thumb, '') !~ '^data:image/jpeg;base64,' then
    return jsonb_build_object('ok', false, 'err', 'Surat formati noto''g''ri');
  end if;
  if length(p_photo) > 300000 or length(p_thumb) > 40000 then return jsonb_build_object('ok', false, 'err', 'Surat juda katta'); end if;
  insert into public.uno_staff_photos as sp (staff_id, photo, thumb, updated_at) values (sid, p_photo, p_thumb, now())
  on conflict (staff_id) do update set photo = excluded.photo, thumb = excluded.thumb, updated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wprof_photo(text, text, text) from public;
grant execute on function public.uno_wprof_photo(text, text, text) to anon, authenticated;

-- ===== ADMIN =====
-- ro'yxatlar uchun kichik suratlar: { staff_id: thumb }
create or replace function public.uno_staff_thumbs() returns jsonb
language plpgsql security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select coalesce(jsonb_object_agg(staff_id::text, thumb), '{}'::jsonb) into out from public.uno_staff_photos;
  return out;
end $$;
revoke all on function public.uno_staff_thumbs() from public, anon;
grant execute on function public.uno_staff_thumbs() to authenticated;

-- bitta xodimning to'liq surati (anketa uchun)
create or replace function public.uno_staff_photo_admin(p_staff uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare ph text;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select photo into ph from public.uno_staff_photos where staff_id = p_staff;
  return jsonb_build_object('ok', true, 'photo', coalesce(ph, ''));
end $$;
revoke all on function public.uno_staff_photo_admin(uuid) from public, anon;
grant execute on function public.uno_staff_photo_admin(uuid) to authenticated;

notify pgrst, 'reload schema';
