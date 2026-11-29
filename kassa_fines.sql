-- UNO Airways: kassir telefoni — xodimlarning jarimalarini ko'rish va oyligidan ushlab qolish.
-- Supabase → SQL Editor → shu faylni joylab → Run. Avval growth.sql (kassa PIN-kodi) va attendance_fines.sql ishlagan bo'lishi kerak.
-- Qayta ishga tushirish xavfsiz.
--
-- Kassir admin panelga kirmaydi: kassa PIN-kodi bilan (Admin panel → Bonus'da o'rnatiladi) faqat
--   * to'lanmagan jarimalarni ko'radi (xodim bo'yicha, kun va summasi bilan),
--   * jarimani "oylikdan ushlab qolindi" deb belgilaydi (bittasini yoki xodimning hammasini),
--   * oxirgi 45 kunda ushlab qolinganlar ro'yxatini ko'radi.
-- "Sababli" (excused) jarimalar ko'rinmaydi. Har ushlab qolish davomat Telegram guruhiga yoziladi.

alter table public.uno_att_fines add column if not exists paid_by text;   -- 'salary' = oylikdan ushlab qolindi, null = admin "To'landi"

create or replace function public.uno_kassa_fines(p_pin text, p_action text, p_staff uuid default null, p_id bigint default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare f public.uno_att_fines; s public.uno_staff; total int; n int;
begin
  perform public.uno_cashier_ok(p_pin);

  if p_action = 'list' then
    return coalesce((
      select jsonb_agg(x order by x->>'name') from (
        select jsonb_build_object(
                 'id', st.id, 'name', st.name, 'role', st.role, 'debt', sum(fi.amount)::int,
                 'items', jsonb_agg(jsonb_build_object('id', fi.id, 'day', fi.day, 'kind', fi.kind, 'minutes', fi.minutes,
                                                       'amount', fi.amount, 'status', fi.status) order by fi.day)) as x
          from public.uno_att_fines fi join public.uno_staff st on st.id = fi.staff_id
         where fi.status <> 'excused' and fi.paid_at is null
         group by st.id, st.name, st.role) q), '[]'::jsonb);
  end if;

  if p_action = 'history' then
    return coalesce((
      select jsonb_agg(x) from (
        select jsonb_build_object('name', st.name, 'day', fi.day, 'kind', fi.kind, 'amount', fi.amount,
                                  'paid_at', fi.paid_at, 'by', coalesce(fi.paid_by, 'cash')) as x
          from public.uno_att_fines fi join public.uno_staff st on st.id = fi.staff_id
         where fi.paid_at > now() - interval '45 days'
         order by fi.paid_at desc limit 200) q), '[]'::jsonb);
  end if;

  if p_action = 'deduct' then
    update public.uno_att_fines
       set paid_at = now(), paid_by = 'salary', status = case when status = 'pending' then 'confirmed' else status end
     where id = p_id and paid_at is null and status <> 'excused'
     returning * into f;
    if f.id is null then raise exception 'not_found'; end if;
    select * into s from public.uno_staff where id = f.staff_id;
    begin
      perform public.uno_att_tg('🧾 Kassa: <b>' || public.uno_esc2(s.name) || '</b> oyligidan ushlab qolindi — <b>' || public.uno_money(f.amount)
        || '</b> (' || to_char(f.day, 'DD.MM') || ', ' || case when f.kind = 'absent' then 'kelmagan' else 'kechikkan' end || ').');
    exception when others then null; end;
    return jsonb_build_object('ok', true, 'amount', f.amount, 'debt', public.uno_att_debt(f.staff_id));
  end if;

  if p_action = 'deduct_all' then
    select * into s from public.uno_staff where id = p_staff;
    if s.id is null then raise exception 'not_found'; end if;
    total := public.uno_att_debt(p_staff);
    update public.uno_att_fines
       set paid_at = now(), paid_by = 'salary', status = case when status = 'pending' then 'confirmed' else status end
     where staff_id = p_staff and status <> 'excused' and paid_at is null;
    get diagnostics n = row_count;
    if n > 0 then
      begin
        perform public.uno_att_tg('🧾 Kassa: <b>' || public.uno_esc2(s.name) || '</b> oyligidan ushlab qolindi — <b>' || public.uno_money(total) || '</b> (' || n || ' ta jarima).');
      exception when others then null; end;
    end if;
    return jsonb_build_object('ok', true, 'amount', total, 'count', n);
  end if;

  raise exception 'bad_action';
end $$;
revoke all on function public.uno_kassa_fines(text,text,uuid,bigint) from public;
grant execute on function public.uno_kassa_fines(text,text,uuid,bigint) to anon, authenticated;
