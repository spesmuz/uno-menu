-- Admin panel chati: ofitsiantlar bilan birga tozalik xodimalari va oshpazlar ham ro'yxatda chiqadi
-- (telefoni bog'lanmagan bo'lsa ham, lavozimi bo'yicha). tozalik.sql dan keyin bir marta ishga tushiring.
create or replace function public.uno_wmsg_threads() returns jsonb
language plpgsql security definer set search_path = public as $$
declare out jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not admin'; end if;
  select coalesce(jsonb_agg(x order by (x->>'unread')::int desc, x->>'last_at' desc nulls last, x->>'name'), '[]'::jsonb) into out from (
    select jsonb_build_object('id', st.id, 'name', st.name, 'role', st.role, 'phone', st.phone,
      'online', exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id and ws.last_seen > now() - interval '10 minutes'),
      'app', exists (select 1 from public.uno_push_tokens pt where pt.staff_id = st.id),
      'unread', (select count(*) from public.uno_wmsg m where m.staff_id = st.id and m.from_staff and m.read_at is null),
      'last', (select left(m.text, 80) from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'last_at', (select m.created_at from public.uno_wmsg m where m.staff_id = st.id order by m.id desc limit 1),
      'debt', public.uno_att_debt(st.id)) x
    from public.uno_staff st
    where st.active and (concat_ws(' ', st.role, st.team) ~* '(ofits|afits|офиц|waiter|guruh|tozal|farrosh|уборщ|clean|oshpaz|ошпаз|повар|chef|cook|oshxona)'
                         or exists (select 1 from public.uno_waiter_sessions ws where ws.staff_id = st.id))) q;
  return out;
end $$;
revoke all on function public.uno_wmsg_threads() from public, anon;
grant execute on function public.uno_wmsg_threads() to authenticated;
notify pgrst, 'reload schema';
