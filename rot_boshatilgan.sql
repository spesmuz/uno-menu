-- UNO Airways — ROTATSIYA: ishdan bo'shatilgan xodimga stol berilmasin (13-dekabr tuzatishi)
-- Muammo: xodim «Faol emas» qilinganda uning rotatsiyadagi ismi xodimga bog'lanmay qolardi, bog'lanmagan ism esa
--   doim «keldi» deb hisoblanardi — shuning uchun bo'shatilgan Shoxruzga ham stol tushardi.
-- Endi: ism nofaol xodimga to'g'ri kelsa (va shu ismda faol xodim bo'lmasa) — u «ishdan bo'shatilgan»:
--   stol olmaydi, asosiy stollari kelgan ofitsiantlarga teng bo'linadi (kelmagan xodimdagi kabi), Telegramda 🚪 bilan ko'rinadi.
-- Xodimni qayta «Faol» qilsangiz, rotatsiyaga o'zi qaytadi. Navbat va guruhlar o'zgarmaydi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- 1) rotatsiyadagi ism ishdan bo'shatilgan xodimnikimi
create or replace function public.uno_rot_gone(p_name text, p_sid text) returns boolean
language plpgsql stable security definer set search_path = public as $$
declare n text := public.uno_rot_norm(p_name); k text := public.uno_rot_key(split_part(trim(coalesce(p_name,'')), ' ', 1));
begin
  if p_sid is not null then
    begin
      return exists (select 1 from public.uno_staff where id = p_sid::uuid and not active);
    exception when others then return false; end;
  end if;
  if n = '' then return false; end if;
  return exists (select 1 from public.uno_staff s where not s.active and not public.uno_staff_kitchen(s.id)
                   and (public.uno_rot_norm(s.name) = n or public.uno_rot_key(split_part(trim(s.name), ' ', 1)) = k))
     and not exists (select 1 from public.uno_staff s where s.active and not public.uno_staff_kitchen(s.id)
                   and (public.uno_rot_norm(s.name) = n or public.uno_rot_key(split_part(trim(s.name), ' ', 1)) = k));
end $$;
revoke all on function public.uno_rot_gone(text, text) from public, anon, authenticated;

-- 2) reja (rot_navbat.sql dagi bilan bir xil + bo'shatilganlar)
create or replace function public.uno_rot_plan(p_day date, p_final boolean default true) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c jsonb; tz text := public.uno_tz(); g jsonb; gi int := 0; d int; n int; k int; zone text; slots jsonb; mem jsonb;
        out_groups jsonb := '[]'::jsonb; rows jsonb; i int; j int; r int; who int; nm text; sid text; tok text; t int; x int;
        pres boolean[]; unm boolean[]; gone boolean[]; gn boolean; bslot text[]; ownr int[];          -- ownr[slot] = a'zo
        nums int[]; nums_m int[];                                          -- barcha raqamli stollar va asosiy egasi
        pw int[]; pcnt int[]; pext int[];                                  -- kelgan "raqamli" ofitsiantlar (stol tartibida), soni, qo'shimcha
        xcnt int[];                                                        -- har a'zoning qo'shimchalari soni (Balkon/Family uchun ham)
        fin text[]; xtra text[]; lbl_absent text[]; amin int; acnt int; pos int; cand int[]; got boolean; mn int; mc int; idx int; tail text;
        st0 timestamptz; st1 timestamptz; pv date; dp int; kz int;
begin
  select cfg into c from public.uno_rot where id = 1; if c is null then return null; end if;
  -- dam olish kunlari: o'sha kuni reja yo'q, keyingi ish kuni navbat to'xtagan joyidan davom etadi
  if coalesce(c->'off', '[]'::jsonb) ? p_day::text then
    return jsonb_build_object('day', p_day, 'final', p_final, 'off', true, 'groups', '[]'::jsonb);
  end if;
  d := p_day - (c->>'anchor')::date
       - (select count(*)::int from jsonb_array_elements_text(coalesce(c->'off', '[]'::jsonb)) o
           where o::date >= (c->>'anchor')::date and o::date < p_day);
  -- navbat har HUDUDda alohida: guruh Biznes ↔ Comfort har kuni almashadi, lekin ofitsiant hududga qaytganda
  -- o'sha hududdagi oldingi joyidan faqat BIR qadam suriladi (avval har kuni surilardi — qaytganda 2 qadam ketib qolardi).
  -- pace_from kunigacha eski hisob (o'tgan kunlar o'zgarmaydi); shu kundan boshlab qadam ikki kunda bitta.
  pv := greatest(coalesce((c->>'pace_from')::date, (c->>'anchor')::date), (c->>'anchor')::date);
  dp := pv - (c->>'anchor')::date
        - (select count(*)::int from jsonb_array_elements_text(coalesce(c->'off', '[]'::jsonb)) o
            where o::date >= (c->>'anchor')::date and o::date < pv);
  kz := case when d >= dp then dp + (d - dp) / 2 else d end;
  st0 := (p_day + time '06:00') at time zone tz; st1 := (p_day + 1 + time '06:00') at time zone tz;
  for g in select * from jsonb_array_elements(c->'groups') loop
    mem := g->'members'; n := jsonb_array_length(mem);
    zone := case when ((d % 2 + 2) % 2 = 0) = (gi = coalesce((c->>'biznes_first')::int,0)) then 'Biznes' else 'Comfort' end;
    slots := g->'zones'->zone; k := ((kz % n) + n) % n;
    pres := '{}'; unm := '{}'; gone := '{}'; bslot := array_fill(''::text, array[n]); fin := array_fill(''::text, array[n]); xtra := array_fill(''::text, array[n]); xcnt := array_fill(0, array[n]);
    for j in 0..n-1 loop
      sid := c->'map'->>(mem->>j);
      -- ishdan bo'shatilgan (nofaol) xodim hech qachon stol olmaydi: stollari kelganlarga bo'linadi
      gn := public.uno_rot_gone(mem->>j, sid);
      gone := gone || gn;
      unm := unm || (sid is null and not gn);
      pres := pres || (not gn and (not p_final or sid is null or exists (select 1 from public.uno_att a where a.staff_id = sid::uuid and a.kind = 'in' and a.at >= st0 and a.at < st1)));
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
      rows := rows || jsonb_build_object('name', nm, 'staff_id', c->'map'->>nm, 'base', bslot[who+1], 'present', pres[who+1], 'unmapped', unm[who+1], 'gone', gone[who+1],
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

-- 3) Telegram matni: bo'shatilgan xodim «kelmadi» emas, «ishdan bo'shatilgan» deb yoziladi
create or replace function public.uno_rot_text(p jsonb) returns text language plpgsql immutable as $$
declare g jsonb; r jsonb; txt text;
begin
  txt := '🔄 <b>Rotatsiya — ' || to_char((p->>'day')::date, 'DD.MM.YYYY') || '</b>' || case when (p->>'final')::boolean then ' (davomat bo''yicha)' else ' (asosiy reja)' end;
  for g in select * from jsonb_array_elements(p->'groups') loop
    txt := txt || E'\n\n<b>' || uno_esc2(g->>'group') || ' · ' || (g->>'zone') || ' · ' || (g->>'kun') || '-kun</b>';
    for r in select * from jsonb_array_elements(g->'rows') loop
      if (r->>'present')::boolean then
        txt := txt || E'\n' || uno_esc2(r->>'name') || ' — ' || case when coalesce((r->>'changed')::boolean,false)
          then '<b>' || uno_esc2(r->>'tables') || '</b> <i>(asosiy: ' || uno_esc2(r->>'base') || ')</i>' else uno_esc2(coalesce(r->>'tables', r->>'base')) end;
      elsif coalesce((r->>'gone')::boolean, false) then
        txt := txt || E'\n🚪 <s>' || uno_esc2(r->>'name') || '</s> — ishdan bo''shatilgan (' || uno_esc2(r->>'base') || ' bo''lib berildi)';
      else
        txt := txt || E'\n❌ <s>' || uno_esc2(r->>'name') || '</s> — kelmadi (' || uno_esc2(r->>'base') || ')';
      end if;
    end loop;
    if coalesce(g->>'left','') <> '' then txt := txt || E'\n⚠️ Taqsimlanmadi: ' || uno_esc2(g->>'left'); end if;
  end loop;
  return txt;
end $$;

-- 4) bugungi saqlangan taqsimot bo'lsa — qayta tuziladi (Telegramga qayta yuborilmaydi)
update public.uno_rot_day set plan = public.uno_rot_plan(day, true), made_at = now()
 where day = public.uno_rot_today() and not coalesce((plan->>'off')::boolean, false);

-- 5) tekshirish: bugun kim bo'shatilgan deb chiqdi va stollar qanday bo'lindi
select g->>'group' guruh, r->>'name' ism,
       case when (r->>'gone')::boolean then 'ishdan bo''shatilgan' when (r->>'present')::boolean then 'ishda' else 'kelmadi' end holat,
       r->>'base' asosiy, r->>'tables' bugun
  from jsonb_array_elements(public.uno_rot_plan(public.uno_rot_today(), true)->'groups') g, jsonb_array_elements(g->'rows') r
 order by guruh, holat desc, ism;
