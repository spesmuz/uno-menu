-- Kassa: davomat va rotatsiyani istalgan kun uchun ko'rish (kechagi yoki undan oldingi kunlar, 92 kungacha).
-- Eski 2 argumentli funksiya o'rniga 3 argumentli (p_day ixtiyoriy — bo'sh bo'lsa bugungi smena kuni).
drop function if exists public.uno_kassa_view(text, text);

create or replace function public.uno_kassa_view(p_pin text, p_what text, p_day date default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare dday date; today date; tz text; st0 timestamptz; st1 timestamptz; dow int; p jsonb; loc timestamp;
begin
  perform public.uno_cashier_ok(p_pin);
  today := public.uno_rot_today(); dday := coalesce(p_day, today); tz := public.uno_tz();
  if dday > today then dday := today; end if;
  if dday < today - 92 then raise exception 'too_old'; end if;
  st0 := (dday + time '06:00') at time zone tz; st1 := st0 + interval '1 day';
  dow := extract(isodow from dday)::int; loc := now() at time zone tz;

  if p_what = 'rot' then
    if not exists (select 1 from public.uno_rot) then return jsonb_build_object('none', true, 'day', dday); end if;
    select plan into p from public.uno_rot_day where day = dday;
    if p is not null then return p || jsonb_build_object('saved', true, 'day', dday, 'today', dday = today); end if;
    p := public.uno_rot_plan(dday, true);
    return coalesce(p, '{}'::jsonb) || jsonb_build_object('saved', false, 'day', dday, 'today', dday = today);
  end if;

  if p_what = 'att' then
    return jsonb_build_object('day', dday, 'today', dday = today, 'grace', public.uno_att_cfg('grace', '10')::int, 'staff', coalesce((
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
revoke all on function public.uno_kassa_view(text, text, date) from public;
grant execute on function public.uno_kassa_view(text, text, date) to anon, authenticated;
notify pgrst, 'reload schema';
