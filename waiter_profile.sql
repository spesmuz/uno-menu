-- UNO Airways — xodim anketasi: shaxsiy ma'lumotlar, pasport surati, ichki tartib majburiyatnomasi va elektron imzo
-- Ofitsiant o'z telefonida (ofitsiant.html → Profil) to'ldiradi va imzolaydi; admin panelda (Ofitsiant chati → Anketa) ko'riladi,
-- tasdiqlanadi va A4 PDF qilib chiqariladi.
-- MAXFIYLIK: pasport suratlari ochiq omborga emas, shu jadvalga yoziladi; ularni faqat admin ko'radi (RLS, funksiyalar orqali).
-- waiter.sql va waiter_chat.sql dan keyin ishga tushiring. Supabase → SQL Editor → to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create table if not exists public.uno_staff_profiles (
  staff_id       uuid primary key references public.uno_staff(id) on delete cascade,
  full_name      text not null default '',
  birth_date     date,
  phone          text not null default '',
  position       text not null default '',
  passport_no    text not null default '',
  address        text not null default '',
  passport_front text not null default '',     -- JPEG (data URL), faqat admin ko'radi
  passport_back  text not null default '',
  signature      text not null default '',     -- PNG (data URL), barmoq bilan chizilgan imzo
  terms_version  int not null default 0,
  terms_text     text not null default '',     -- imzolangan paytdagi matn (keyin o'zgarsa ham saqlanib qoladi)
  agreed_at      timestamptz,
  device         text not null default '',
  status         text not null default 'draft' check (status in ('draft', 'submitted', 'approved', 'returned')),
  admin_note     text not null default '',
  approved_at    timestamptz,
  updated_at     timestamptz not null default now()
);
alter table public.uno_staff_profiles enable row level security;   -- to'g'ridan-to'g'ri o'qib bo'lmaydi

-- majburiyatnoma matni (admin keyinchalik uno_private 'wprof_terms' kaliti orqali o'zgartirishi mumkin; versiya ham shu yerda)
create or replace function public.uno_wprof_terms() returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'version', coalesce(nullif(public.uno_priv('wprof_terms_version'), '')::int, 1),
    'title', 'UNO Airways Restaurante — ichki tartib, maxfiylik va xavfsizlik bo''yicha majburiyatnoma',
    'text', coalesce(nullif(public.uno_priv('wprof_terms'), ''),
'Men, quyida imzo qo''ygan xodim, "UNO Airways Restaurante" (Farg''ona sh., S. Temur ko''chasi, 30) da ishlash davomida quyidagi shartlarni o''qib chiqdim, tushundim va ularga amal qilishga roziman:

1. ICHKI TARTIB QOIDALARI. Restoranning ichki mehnat tartibi qoidalariga, ish vaqti, kiyinish (forma) va mehmonlarga xizmat ko''rsatish standartlariga to''liq amal qilaman.

2. MAXFIYLIK. Restoranning ichki ma''lumotlarini — retseptlar, narx va xarajatlar, mehmonlar haqidagi ma''lumotlar, ichki hujjatlar, tizim parollari va boshqa tijorat sirlarini — ishlash davomida ham, ishdan ketganimdan keyin ham hech kimga oshkor qilmayman, ijtimoiy tarmoqlarga joylamayman va shaxsiy maqsadlarda foydalanmayman.

3. BO''YSUNISH. Restoran rahbariyati va mendan yuqori lavozimdagi xodimlarning ish bilan bog''liq qonuniy ko''rsatmalari va buyruqlarini o''z vaqtida va to''g''ri bajaraman.

4. XAVFSIZLIK. Yong''in xavfsizligi, sanitariya-gigiyena, oziq-ovqat xavfsizligi, elektr jihozlari va oshxona asboblari bilan ishlash qoidalariga amal qilaman; xavfli holatni sezsam, darhol rahbariyatga xabar beraman.

5. JAVOBGARLIK. Ushbu qoidalarni buzganim, ehtiyotsizligim yoki o''z aybim bilan yuzaga kelgan noxush vaziyatlar (shikastlanish, mol-mulkka zarar, mehmonlar bilan nizo va h.k.) uchun restoran va uning rahbariyatini aybdor qilmayman va bunday holatlar uchun javobgarlikni o''zim zimmamga olaman. Restoran mol-mulkiga o''z aybim bilan yetkazgan zararni qonunchilikda belgilangan tartibda qoplashga roziman.

6. INTIZOM. Qoidalar buzilgan taqdirda restoran ichki tartibida belgilangan intizomiy choralar (jumladan, jarima) qo''llanilishidan xabardorman.

7. SHAXSIY MA''LUMOTLAR. Ushbu anketada ko''rsatgan shaxsiy ma''lumotlarim (pasport ma''lumotlari va surati, telefon raqamim) restoran tomonidan mehnat munosabatlari maqsadida saqlanishi va ishlatilishiga roziman. Ma''lumotlarim to''g''ri ekanini tasdiqlayman.

8. ELEKTRON IMZO. Ushbu majburiyatnomani elektron shaklda o''qib, barmoq bilan qo''ygan imzom qo''lda qo''yilgan imzo bilan teng ekanini, ushbu hujjat men va restoran o''rtasidagi kelishuvning yozma tasdig''i va qonuniy asos sifatida qabul qilinishini tan olaman.')
  );
$$;
grant execute on function public.uno_wprof_terms() to anon, authenticated;

-- ===== OFITSIANT TELEFONI =====
create or replace function public.uno_wprof_get(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; st public.uno_staff; p public.uno_staff_profiles;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select * into st from public.uno_staff where id = sid;
  select * into p from public.uno_staff_profiles where staff_id = sid;
  return jsonb_build_object('ok', true, 'terms', public.uno_wprof_terms(),
    'staff', jsonb_build_object('name', st.name, 'role', st.role, 'phone', coalesce(st.phone, '')),
    'profile', case when p.staff_id is null then null else jsonb_build_object(
      'full_name', p.full_name, 'birth_date', p.birth_date, 'phone', p.phone, 'position', p.position, 'passport_no', p.passport_no, 'address', p.address,
      'has_front', p.passport_front <> '', 'has_back', p.passport_back <> '', 'signed', p.signature <> '', 'terms_version', p.terms_version,
      'agreed_at', p.agreed_at, 'status', p.status, 'admin_note', p.admin_note) end);
end $$;
revoke all on function public.uno_wprof_get(text) from public;
grant execute on function public.uno_wprof_get(text) to anon, authenticated;

-- anketani yuborish (hamma majburiy maydonlar + rozilik + imzo). Suratlar bo'sh kelsa, avvalgisi qoladi.
create or replace function public.uno_wprof_save(p_token text, p_full_name text, p_birth_date date, p_phone text, p_passport_no text, p_address text,
  p_front text, p_back text, p_signature text, p_agree boolean, p_terms_version int, p_device text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
declare sid uuid; st public.uno_staff; old public.uno_staff_profiles; t jsonb := public.uno_wprof_terms(); f text; b text;
begin
  sid := public.uno_wmsg_me(p_token);
  if sid is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  select * into st from public.uno_staff where id = sid;
  select * into old from public.uno_staff_profiles where staff_id = sid;
  if old.status = 'approved' and old.signature <> '' and coalesce(p_signature, '') = '' then
    return jsonb_build_object('ok', false, 'err', 'Anketa tasdiqlangan. O''zgartirish uchun qaytadan imzo qo''ying.');
  end if;
  if length(trim(coalesce(p_full_name, ''))) < 5 then return jsonb_build_object('ok', false, 'err', 'Ism, familiya va otasining ismini to''liq yozing'); end if;
  if length(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g')) < 9 then return jsonb_build_object('ok', false, 'err', 'Telefon raqamini to''g''ri kiriting'); end if;
  if length(trim(coalesce(p_passport_no, ''))) < 6 then return jsonb_build_object('ok', false, 'err', 'Pasport seriyasi va raqamini kiriting'); end if;
  f := coalesce(nullif(p_front, ''), old.passport_front, ''); b := coalesce(nullif(p_back, ''), old.passport_back, '');
  if f = '' then return jsonb_build_object('ok', false, 'err', 'Pasport suratini yuklang'); end if;
  if coalesce(p_agree, false) is not true then return jsonb_build_object('ok', false, 'err', 'Shartlarga rozilik belgisini qo''ying'); end if;
  if coalesce(p_signature, '') = '' or length(p_signature) < 500 then return jsonb_build_object('ok', false, 'err', 'Imzo qo''ying'); end if;
  if length(f) > 1600000 or length(b) > 1600000 or length(p_signature) > 400000 then return jsonb_build_object('ok', false, 'err', 'Surat juda katta'); end if;
  if f !~ '^data:image/(jpeg|png|webp);base64,' or (b <> '' and b !~ '^data:image/(jpeg|png|webp);base64,') or p_signature !~ '^data:image/png;base64,' then
    return jsonb_build_object('ok', false, 'err', 'Surat formati noto''g''ri');
  end if;
  insert into public.uno_staff_profiles as sp (staff_id, full_name, birth_date, phone, position, passport_no, address, passport_front, passport_back, signature,
      terms_version, terms_text, agreed_at, device, status, admin_note, approved_at, updated_at)
  values (sid, left(trim(p_full_name), 120), p_birth_date, left(regexp_replace(p_phone, '[^0-9+]', '', 'g'), 20), coalesce(st.role, ''),
      upper(left(regexp_replace(trim(p_passport_no), '\s+', '', 'g'), 20)), left(trim(coalesce(p_address, '')), 250), f, b, p_signature,
      (t->>'version')::int, t->>'title' || E'\n\n' || (t->>'text'), now(), left(coalesce(p_device, ''), 200), 'submitted', '', null, now())
  on conflict (staff_id) do update set full_name = excluded.full_name, birth_date = excluded.birth_date, phone = excluded.phone, position = excluded.position,
      passport_no = excluded.passport_no, address = excluded.address, passport_front = excluded.passport_front, passport_back = excluded.passport_back,
      signature = excluded.signature, terms_version = excluded.terms_version, terms_text = excluded.terms_text, agreed_at = excluded.agreed_at,
      device = excluded.device, status = 'submitted', admin_note = '', approved_at = null, updated_at = now();
  -- telefon raqami xodim kartochkasiga ham (qo'ng'iroq uchun), agar admin hali kiritmagan bo'lsa
  update public.uno_staff set phone = left(regexp_replace(p_phone, '[^0-9+]', '', 'g'), 20) where id = sid and coalesce(phone, '') = '';
  begin perform public.uno_att_tg('🪪 ' || coalesce(st.name, 'Xodim') || ' anketasini to''ldirdi va majburiyatnomani imzoladi. Admin panel → Ofitsiant chati → Anketa.'); exception when others then null; end;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wprof_save(text, text, date, text, text, text, text, text, text, boolean, int, text) from public;
grant execute on function public.uno_wprof_save(text, text, date, text, text, text, text, text, text, boolean, int, text) to anon, authenticated;

-- ===== ADMIN =====
-- har bir xodim anketasining holati (ro'yxat uchun, suratlarsiz)
create or replace function public.uno_wprof_list() returns jsonb
language plpgsql security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select coalesce(jsonb_object_agg(staff_id::text, jsonb_build_object('status', status, 'at', agreed_at, 'name', full_name)), '{}'::jsonb) into out from public.uno_staff_profiles;
  return out;
end $$;
revoke all on function public.uno_wprof_list() from public, anon;
grant execute on function public.uno_wprof_list() to authenticated;

-- to'liq anketa (suratlar va imzo bilan)
create or replace function public.uno_wprof_admin(p_staff uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare p public.uno_staff_profiles; st public.uno_staff;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select * into st from public.uno_staff where id = p_staff;
  select * into p from public.uno_staff_profiles where staff_id = p_staff;
  if p.staff_id is null then return jsonb_build_object('ok', true, 'profile', null, 'staff', jsonb_build_object('name', st.name, 'role', st.role)); end if;
  return jsonb_build_object('ok', true, 'staff', jsonb_build_object('name', st.name, 'role', st.role), 'profile', jsonb_build_object(
    'full_name', p.full_name, 'birth_date', p.birth_date, 'phone', p.phone, 'position', p.position, 'passport_no', p.passport_no, 'address', p.address,
    'passport_front', p.passport_front, 'passport_back', p.passport_back, 'signature', p.signature, 'terms_version', p.terms_version, 'terms_text', p.terms_text,
    'agreed_at', p.agreed_at, 'device', p.device, 'status', p.status, 'admin_note', p.admin_note, 'approved_at', p.approved_at));
end $$;
revoke all on function public.uno_wprof_admin(uuid) from public, anon;
grant execute on function public.uno_wprof_admin(uuid) to authenticated;

-- tasdiqlash yoki izoh bilan qaytarish (qaytarilsa ofitsiantga chat xabari va push boradi)
create or replace function public.uno_wprof_decide(p_staff uuid, p_approve boolean, p_note text default '') returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  update public.uno_staff_profiles set status = case when p_approve then 'approved' else 'returned' end,
    admin_note = left(coalesce(p_note, ''), 500), approved_at = case when p_approve then now() else null end, updated_at = now()
  where staff_id = p_staff;
  if not found then return jsonb_build_object('ok', false, 'err', 'anketa topilmadi'); end if;
  insert into public.uno_wmsg(staff_id, kind, text) values (p_staff, 'chat',
    case when p_approve then '✅ Anketangiz tasdiqlandi.' else '↩️ Anketangiz qaytarildi: ' || coalesce(nullif(p_note, ''), 'ma''lumotlarni tekshirib, qayta yuboring') || '. Profil bo''limida to''g''rilang.' end);
  perform public.uno_wmsg_push(p_staff, case when p_approve then '✅ Anketa tasdiqlandi' else '↩️ Anketa qaytarildi' end, coalesce(nullif(p_note, ''), 'Profil bo''limini oching'));
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.uno_wprof_decide(uuid, boolean, text) from public, anon;
grant execute on function public.uno_wprof_decide(uuid, boolean, text) to authenticated;

notify pgrst, 'reload schema';
