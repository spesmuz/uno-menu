-- UNO Airways — ROTATSIYA ofitsiantlarga faqat 18:00 dan keyin ko'rinsin (24-dekabr)
-- 18:00 gacha ofitsiant ekranida (sayt va ilova) stollari va boshqalarning ismi ko'rinmaydi.
-- Chaqiruvlar avvalgidek ishlaydi. Admin panel, kassa va 18:00 dagi Telegram xabari o'zgarmaydi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create or replace function public.uno_waiter_calls(p_token text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.uno_staff; asg jsonb; me jsonb; c record; a jsonb; owners text[]; mine boolean; calls jsonb := '[]'::jsonb;
        hide boolean;
begin
  select st.* into s from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id
   where ws.token = p_token and st.active;
  if s.id is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  update public.uno_waiter_sessions set last_seen = now() where token = p_token and last_seen < now() - interval '1 minute';
  -- rotatsiya kuni 18:00 gacha yashirin
  hide := (now() at time zone public.uno_tz()) < public.uno_rot_today() + time '18:00';
  asg := public.uno_waiter_assign();
  select x into me from jsonb_array_elements(asg) x where x->>'staff_id' = s.id::text limit 1;
  for c in select * from public.uno_calls where created_at > now() - interval '12 hours' order by created_at desc limit 100 loop
    owners := '{}'; mine := false;
    for a in select * from jsonb_array_elements(asg) loop
      if public.uno_tbl_match(c.table_no, a->>'zone', a->>'tables') then
        owners := owners || (a->>'name');
        if a->>'staff_id' = s.id::text then mine := true; end if;
      end if;
    end loop;
    calls := calls || jsonb_build_object('id', c.id, 'table_no', c.table_no, 'kind', c.kind, 'total', c.total, 'items', c.items,
      'status', c.status, 'accepted_by', c.accepted_by, 'created_at', c.created_at, 'accepted_at', c.accepted_at,
      'mine', mine, 'common', coalesce(array_length(owners, 1), 0) = 0,
      'owners', case when hide then '[]'::jsonb else to_jsonb(owners) end);
  end loop;
  if hide and me is not null then
    me := jsonb_build_object('hidden', true, 'show_at', '18:00', 'staff_id', me->'staff_id', 'name', me->'name');
  end if;
  return jsonb_build_object('ok', true, 'name', s.name, 'day', public.uno_rot_today(), 'now', now(),
    'me', coalesce(me, jsonb_build_object('unmapped', true)), 'calls', calls);
end $$;
revoke all on function public.uno_waiter_calls(text) from public;
grant execute on function public.uno_waiter_calls(text) to anon, authenticated;

-- rotatsiya push xabari (telefonga «Bugungi stollaringiz») ham faqat 18:00 dan keyin
create or replace function public.uno_push_rot() returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'UPDATE' and new.plan is not distinct from old.plan then return new; end if;
  if new.day = public.uno_rot_today() and (now() at time zone public.uno_tz()) < new.day + time '18:00' then return new; end if;
  insert into public.uno_push(kind, audience, title, title_ru, ref)
  values ('rot', 'waiter', '🔄 Bugungi stollaringiz', '🔄 Ваши столы на сегодня', new.day::text);
  return new;
exception when others then return new;
end $$;

-- tekshirish: hozir yashirinmi? (true = 18:00 gacha, ofitsiantlar ko'rmaydi)
select (now() at time zone public.uno_tz()) < public.uno_rot_today() + time '18:00' as hozir_yashirin;
