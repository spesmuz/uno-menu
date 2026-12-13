-- UNO Airways — ROTATSIYA: navbat har hududda alohida (13-dekabr tuzatishi)
-- Muammo: guruh har kuni Biznes ↔ Comfort almashadi, navbat esa har kuni bir qadam surilardi.
--   Masalan Jasur bugun Biznesda 7,8,9 → ertaga Comfort → indinga Biznesga qaytganda 10,11,12 o'rniga 13,14,15 tushardi.
-- Endi: ofitsiant hududga qaytganda o'sha hududdagi oldingi joyidan faqat BIR qadam suriladi.
-- Bugungi (13.12) taqsimot o'zgarmaydi; 14.12 Comfort 12.12 dagi Comfortdan, 15.12 Biznes bugungi Biznesdan davom etadi.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

-- 1) yangi tartib qaysi kundan boshlanadi (o'tgan kunlar eski hisobda qoladi)
update public.uno_rot set cfg = cfg || '{"pace_from": "2026-12-13"}'::jsonb
 where id = 1 and cfg->>'pace_from' is null;

-- 2) reja: navbat har hududda alohida surilsin
create or replace function public.uno_rot_plan(p_day date, p_final boolean default true) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c jsonb; tz text := public.uno_tz(); g jsonb; gi int := 0; d int; n int; k int; zone text; slots jsonb; mem jsonb;
        out_groups jsonb := '[]'::jsonb; rows jsonb; i int; j int; r int; who int; nm text; sid text; tok text; t int; x int;
        pres boolean[]; unm boolean[]; bslot text[]; ownr int[];          -- ownr[slot] = a'zo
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

-- 3) tekshirish: bugun, ertaga va indinga kim qayerda (faqat ko'rsatadi, hech narsa yubormaydi)
select x.day, g->>'group' guruh, g->>'zone' hudud, g->>'kun' kun,
       (select string_agg((r->>'name') || ': ' || coalesce(r->>'base',''), '  |  ') from jsonb_array_elements(g->'rows') r) taqsimot
  from (select d::date as day, public.uno_rot_plan(d::date, false) p
          from generate_series((now() at time zone public.uno_tz())::date, (now() at time zone public.uno_tz())::date + 2, interval '1 day') d) x,
       jsonb_array_elements(x.p->'groups') g
 order by x.day, guruh;
