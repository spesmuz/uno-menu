-- Dam olish kunlari (rotatsiya): admin panelda «Dam olish kuni» tugmasi bilan belgilanadi.
-- O'sha kuni stollar taqsimlanmaydi, 18:00 dagi xabar o'rniga «dam olish kuni» xabari boradi,
-- keyingi ish kuni guruhlar va navbat to'xtagan joyidan davom etadi.
-- Bu fayl 9-dekabrni ham dam olish kuni deb belgilaydi. Ikki marta ishga tushirsa ham xavfsiz.

-- 0) avvalgi rot_damolish.sql (hisob boshini 1 kunga surgan) ishga tushirilgan bo'lsa — surishni qaytaramiz,
--    endi dam olish kuni ro'yxat orqali hisoblanadi
update public.uno_rot
   set cfg = jsonb_set(cfg, '{anchor}', to_jsonb(((cfg->>'anchor')::date - 1)::text)) || '{"off_v2": true}'::jsonb
 where id = 1 and coalesce(cfg->'off', '[]'::jsonb) ? '2026-12-09' and not coalesce((cfg->>'off_v2')::boolean, false);
update public.uno_rot set cfg = cfg || '{"off_v2": true}'::jsonb where id = 1 and not coalesce((cfg->>'off_v2')::boolean, false);

-- 1) reja: dam olish kunlarini hisobga oladi
create or replace function public.uno_rot_plan(p_day date, p_final boolean default true) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c jsonb; tz text := public.uno_tz(); g jsonb; gi int := 0; d int; n int; k int; zone text; slots jsonb; mem jsonb;
        out_groups jsonb := '[]'::jsonb; rows jsonb; i int; j int; r int; who int; nm text; sid text; tok text; t int; x int;
        pres boolean[]; unm boolean[]; bslot text[]; ownr int[];          -- ownr[slot] = a'zo
        nums int[]; nums_m int[];                                          -- barcha raqamli stollar va asosiy egasi
        pw int[]; pcnt int[]; pext int[];                                  -- kelgan "raqamli" ofitsiantlar (stol tartibida), soni, qo'shimcha
        xcnt int[];                                                        -- har a'zoning qo'shimchalari soni (Balkon/Family uchun ham)
        fin text[]; xtra text[]; lbl_absent text[]; amin int; acnt int; pos int; cand int[]; got boolean; mn int; mc int; idx int; tail text;
        st0 timestamptz; st1 timestamptz;
begin
  select cfg into c from public.uno_rot where id = 1; if c is null then return null; end if;
  -- dam olish kunlari: o'sha kuni reja yo'q, keyingi ish kuni navbat to'xtagan joyidan davom etadi
  if coalesce(c->'off', '[]'::jsonb) ? p_day::text then
    return jsonb_build_object('day', p_day, 'final', p_final, 'off', true, 'groups', '[]'::jsonb);
  end if;
  d := p_day - (c->>'anchor')::date
       - (select count(*)::int from jsonb_array_elements_text(coalesce(c->'off', '[]'::jsonb)) o
           where o::date >= (c->>'anchor')::date and o::date < p_day);
  st0 := (p_day + time '06:00') at time zone tz; st1 := (p_day + 1 + time '06:00') at time zone tz;
  for g in select * from jsonb_array_elements(c->'groups') loop
    mem := g->'members'; n := jsonb_array_length(mem);
    zone := case when ((d % 2 + 2) % 2 = 0) = (gi = coalesce((c->>'biznes_first')::int,0)) then 'Biznes' else 'Comfort' end;
    slots := g->'zones'->zone; k := ((d % n) + n) % n;
    pres := '{}'; unm := '{}'; bslot := array_fill(''::text, array[n]); fin := array_fill(''::text, array[n]); xtra := array_fill(''::text, array[n]); xcnt := array_fill(0, array[n]);
    for j in 0..n-1 loop
      sid := c->'map'->>(mem->>j);
      unm := unm || (sid is null);
      pres := pres || (not p_final or sid is null or exists (select 1 from public.uno_att a where a.staff_id = sid::uuid and a.kind = 'in' and a.at >= st0 and a.at < st1));
    end loop;
    -- asosiy taqsimot: i-slot → (i-k) mod n-a'zo
    nums := '{}'; nums_m := '{}'; lbl_absent := '{}';
    for i in 0..n-1 loop
      who := ((i - k) % n + n) % n; bslot[who+1] := slots->>i;
      if (slots->>i) ~ '[[:alpha:]]' then
        if pres[who+1] then fin[who+1] := slots->>i; else lbl_absent := lbl_absent || (slots->>i); end if;
      else
        foreach tok in array string_to_array(slots->>i, ',') loop
          t := nullif(trim(tok),'')::int; if t is null then continue; end if; nums := nums || t; nums_m := nums_m || who;
        end loop;
      end if;
    end loop;
    -- kelgan raqamli ofitsiantlar stol tartibida
    select coalesce(array_agg(zm order by zmn), '{}') into pw from (
      select nums_m[q] zm, min(nums[q]) zmn from generate_subscripts(nums, 1) q where pres[nums_m[q]+1] group by nums_m[q]) z;
    pcnt := '{}'; pext := '{}';
    foreach who in array pw loop
      pcnt := pcnt || (select count(*)::int from generate_subscripts(nums,1) q where nums_m[q] = who); pext := pext || 0;
    end loop;
    -- kimdir kelmagan bo'lsa: guruhdagi BARCHA raqamli stollar kelganlarga TENG va ketma-ket qayta bo'linadi
    -- (masalan 24 stol / 7 kishi → 4,4,4,3,3,3,3; ortiqcha stollar ro'yxat boshidagilarga)
    if coalesce(array_length(pw,1),0) > 0 then
      if exists (select 1 from generate_subscripts(nums,1) q where not pres[nums_m[q]+1]) then
        mc := array_length(nums,1) / array_length(pw,1); mn := array_length(nums,1) % array_length(pw,1);
        for idx in 1..array_length(pw,1) loop pext[idx] := mc + case when idx <= mn then 1 else 0 end - pcnt[idx]; end loop;
      end if;
      -- yangi ketma-ket bo'linish: har kim (asosiy soni + qo'shimcha) tadan, stol tartibida
      x := 1;
      for idx in 1..array_length(pw,1) loop
        tail := '';
        for r in 1..(pcnt[idx] + pext[idx]) loop
          t := (select v from unnest(nums) v order by v offset x - 1 limit 1); x := x + 1;
          if t is null then exit; end if;
          tail := tail || case when tail = '' then '' else ',' end || t;
          if not exists (select 1 from generate_subscripts(nums,1) q where nums_m[q] = pw[idx] and nums[q] = t) then
            xtra[pw[idx]+1] := xtra[pw[idx]+1] || case when xtra[pw[idx]+1] = '' then '' else ',' end || t; end if;
        end loop;
        fin[pw[idx]+1] := tail; xcnt[pw[idx]+1] := greatest(pext[idx], 0);
      end loop;
    end if;
    -- Balkon / Family / Konferensiya-VIP: eng kam qo'shimcha olgan kelgan ofitsiantga
    foreach tok in array lbl_absent loop
      mn := null; mc := null;
      for j in 0..n-1 loop
        if pres[j+1] and (mc is null or xcnt[j+1] < mc) then mc := xcnt[j+1]; mn := j; end if;
      end loop;
      if mn is not null then xcnt[mn+1] := xcnt[mn+1] + 1;
        fin[mn+1] := fin[mn+1] || case when fin[mn+1] = '' then '' else ', ' end || tok;
        xtra[mn+1] := xtra[mn+1] || case when xtra[mn+1] = '' then '' else ', ' end || tok; end if;
    end loop;
    rows := '[]'::jsonb;
    for i in 0..n-1 loop
      who := ((i - k) % n + n) % n; nm := mem->>who;
      rows := rows || jsonb_build_object('name', nm, 'staff_id', c->'map'->>nm, 'base', bslot[who+1], 'present', pres[who+1], 'unmapped', unm[who+1],
        'tables', case when pres[who+1] then fin[who+1] end, 'extra', nullif(xtra[who+1], ''),
        'changed', pres[who+1] and replace(fin[who+1],' ','') <> replace(bslot[who+1],' ',''));
    end loop;
    out_groups := out_groups || jsonb_build_object('group', g->>'name', 'zone', zone, 'kun', k + 1, 'days', n, 'rows', rows,
      'left', case when coalesce(array_length(pw,1),0) = 0 and exists (select 1 from unnest(pres) p where not p) then 'hech kim kelmadi' else '' end);
    gi := gi + 1;
  end loop;
  return jsonb_build_object('day', p_day, 'final', p_final, 'groups', out_groups);
end $$;
revoke all on function public.uno_rot_plan(date, boolean) from public, anon, authenticated;

-- 2) qayta taqsimlash: dam olish kunida taqsimlamaydi
create or replace function public.uno_rot_redo(p_send boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare dday date := public.uno_rot_today(); p jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  p := public.uno_rot_plan(dday, true);
  insert into public.uno_rot_day(day, plan, sent) values (dday, p, p_send) on conflict (day) do update set plan = excluded.plan, made_at = now(), sent = excluded.sent or public.uno_rot_day.sent;
  if p_send and not coalesce((p->>'off')::boolean, false) then begin perform public.uno_att_tg(public.uno_rot_text(p)); exception when others then null; end; end if;
  return p || jsonb_build_object('saved', true);
end $$;
revoke all on function public.uno_rot_redo(boolean) from public, anon;
grant execute on function public.uno_rot_redo(boolean) to authenticated;

-- 3) admin: kunni dam olish kuni qilish yoki bekor qilish (bugun yoki keyingi kunlar)
create or replace function public.uno_rot_off(p_day date, p_on boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare k text := p_day::text; c jsonb;
begin
  if not public.uno_is_admin() then raise exception 'not_admin' using errcode = '42501'; end if;
  if p_day < public.uno_rot_today() then raise exception 'past_day'; end if;
  select cfg into c from public.uno_rot where id = 1; if c is null then raise exception 'no_rotation'; end if;
  if p_on then
    if not coalesce(c->'off', '[]'::jsonb) ? k then
      update public.uno_rot set cfg = jsonb_set(cfg, '{off}', coalesce(cfg->'off', '[]'::jsonb) || to_jsonb(k)), updated_at = now() where id = 1;
    end if;
    insert into public.uno_rot_day(day, plan, sent)
    values (p_day, jsonb_build_object('day', p_day, 'final', true, 'off', true, 'groups', '[]'::jsonb), true)
    on conflict (day) do update set plan = excluded.plan, made_at = now(), sent = true;
    begin perform public.uno_att_tg('🏖 <b>' || to_char(p_day, 'DD.MM.YYYY') || ' — dam olish kuni.</b> Rotatsiya keyingi ish kunida davom etadi.'); exception when others then null; end;
  else
    update public.uno_rot set cfg = jsonb_set(cfg, '{off}', coalesce((select jsonb_agg(o) from jsonb_array_elements(coalesce(cfg->'off', '[]'::jsonb)) o where o #>> '{}' <> k), '[]'::jsonb)), updated_at = now() where id = 1;
    delete from public.uno_rot_day where day = p_day and coalesce((plan->>'off')::boolean, false);
  end if;
  return jsonb_build_object('ok', true, 'off', (select cfg->'off' from public.uno_rot where id = 1));
end $$;
revoke all on function public.uno_rot_off(date, boolean) from public, anon;
grant execute on function public.uno_rot_off(date, boolean) to authenticated;

-- 4) 9-dekabr — dam olish kuni (18:00 dagi taqsimot o'rniga)
update public.uno_rot set cfg = jsonb_set(cfg, '{off}', coalesce(cfg->'off', '[]'::jsonb) || '["2026-12-09"]'::jsonb)
 where id = 1 and not coalesce(cfg->'off', '[]'::jsonb) ? '2026-12-09';
insert into public.uno_rot_day(day, plan, sent)
values ('2026-12-09', jsonb_build_object('day', '2026-12-09', 'final', true, 'off', true, 'groups', '[]'::jsonb), true)
on conflict (day) do update set plan = excluded.plan, sent = true;

-- 5) tekshiruv: ertangi reja (1-guruh Comfort, 2-guruh Biznes bo'lishi kerak)
select g->>'group' as guruh, g->>'zone' as hudud, g->>'kun' as kun
  from jsonb_array_elements(public.uno_rot_plan('2026-12-10', false)->'groups') g;
