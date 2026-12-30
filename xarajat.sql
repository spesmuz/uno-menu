-- UNO Airways — XARAJATCHI bo'limi (sun'iy intellekt bilan)
-- Xarajatchi telefonida «xarajat.html» ochiladi: u ovoz bilan aytadi, yozadi yoki chek rasmini yuboradi,
-- sun'iy intellekt (Gemini) mahsulot nomi, miqdori (kg / litr / dona), narxi va jami summani o'zi ajratib yozadi.
-- Har bir yozuvni OSHPAZ (Abror) o'z telefonida tasdiqlaydi yoki qaytaradi. Tasdiqlangan mahsulotlar va o'sha kunning
-- umumiy summasi KASSIRLARGA boradi (Kassa → «Xarajat»). Admin panelda: xarajatchilar (ism + PIN), tasdiqlovchi oshpaz, hisobot.
-- (3-versiya: oshpaz «kassaga yuborish», kassada PDF hisobot va bugalterga Telegram orqali)
-- Kerak: ai.sql (Gemini kaliti), kassa_staff.sql (uno_cashier_hash, uno_cashier_ok), waiter.sql (xodim sessiyalari). pg_net.
-- Supabase → SQL Editor → shu faylni to'liq joylab Run. Qayta ishga tushirish xavfsiz.

create extension if not exists pg_net;

create table if not exists public.uno_buyers (
  id         uuid primary key default gen_random_uuid(),
  name       text not null check (char_length(name) between 1 and 60),
  pin_hash   text not null,
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  last_seen  timestamptz
);
create table if not exists public.uno_buyer_fails (at timestamptz not null default now());
create table if not exists public.uno_expenses (
  id         bigserial primary key,
  day        date not null default ((now() at time zone 'Asia/Tashkent')::date),
  at         timestamptz not null default now(),
  buyer_id   uuid,
  buyer      text,
  name       text not null check (char_length(name) between 1 and 120),
  cat        text not null default 'Boshqa',
  qty        numeric not null default 1 check (qty > 0),
  unit       text not null default 'dona',
  price      numeric not null default 0 check (price >= 0),   -- 1 birlik narxi
  total      numeric not null default 0 check (total >= 0),
  supplier   text,
  note       text,
  src        text not null default 'qo''lda',                -- ovoz / matn / chek / qo'lda
  deleted    boolean not null default false
);
alter table public.uno_expenses add column if not exists status text not null default 'new';   -- new / ok / rejected
alter table public.uno_expenses add column if not exists checked_by text;
alter table public.uno_expenses add column if not exists checked_at timestamptz;
alter table public.uno_expenses add column if not exists check_note text;
create index if not exists uno_expenses_day on public.uno_expenses (day) where not deleted;
create index if not exists uno_expenses_name on public.uno_expenses (lower(name)) where not deleted;
-- oshpaz «hammasini tasdiqlash va kassaga yuborish» bosganda — kunlik hisobot (kassir PDF qiladi, bugalterga yuboradi)
create table if not exists public.uno_xr_reports (
  day        date primary key,
  sent_at    timestamptz not null default now(),
  sent_by    text,
  total      numeric not null default 0,
  n          int not null default 0,
  seen_at    timestamptz,             -- kassir ochdi
  paid_at    timestamptz, paid_by text,   -- kassa xarajatchiga pulni berdi
  acc_at     timestamptz, acc_by text      -- bugalterga yuborildi
);
alter table public.uno_xr_reports enable row level security;
revoke all on public.uno_xr_reports from anon, authenticated;
create table if not exists public.uno_buyer_ai_log (
  req      bigint primary key,
  buyer_id uuid,
  at       timestamptz not null default now()
);
alter table public.uno_buyers enable row level security;
alter table public.uno_buyer_fails enable row level security;
alter table public.uno_expenses enable row level security;
alter table public.uno_buyer_ai_log enable row level security;
revoke all on public.uno_buyers, public.uno_buyer_fails, public.uno_expenses, public.uno_buyer_ai_log from anon, authenticated;

create or replace function public.uno_xr_today() returns date language sql stable as $$
  select (now() at time zone 'Asia/Tashkent')::date $$;

-- PIN kimniki → uno_buyers qatori (yoki xato)
create or replace function public.uno_buyer_ok(p_pin text) returns public.uno_buyers
language plpgsql security definer set search_path = public as $$
declare b public.uno_buyers;
begin
  if not exists (select 1 from public.uno_buyers where active) then raise exception 'no_buyer'; end if;
  if (select count(*) from public.uno_buyer_fails where at > now() - interval '10 minutes') >= 8 then raise exception 'locked'; end if;
  select * into b from public.uno_buyers
   where active and public.uno_cashier_hash(split_part(pin_hash, ':', 1), coalesce(p_pin, '')) = split_part(pin_hash, ':', 2) limit 1;
  if b.id is null then insert into public.uno_buyer_fails default values; raise exception 'bad_pin'; end if;
  delete from public.uno_buyer_fails where at < now() - interval '1 day';
  return b;
end $$;
revoke all on function public.uno_buyer_ok(text) from public, anon, authenticated;

-- bir kunning ro'yxati va jami
create or replace function public.uno_xr_day(p_day date) returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object('day', p_day,
    'total', coalesce((select sum(total) from public.uno_expenses where day = p_day and not deleted), 0),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'at', at, 'buyer', buyer, 'name', name, 'cat', cat, 'qty', qty, 'unit', unit,
                         'price', price, 'total', total, 'supplier', supplier, 'note', note, 'src', src, 'status', status,
                         'checked_by', checked_by, 'checked_at', checked_at, 'check_note', check_note) order by at desc)
                       from public.uno_expenses where day = p_day and not deleted), '[]'::jsonb),
    'ok_total', coalesce((select sum(total) from public.uno_expenses where day = p_day and not deleted and status = 'ok'), 0),
    'wait', (select count(*) from public.uno_expenses where day = p_day and not deleted and status = 'new'))
$$;
revoke all on function public.uno_xr_day(date) from public, anon, authenticated;

-- sun'iy intellekt uchun ma'lumot: mahsulotlar (oxirgi narx), 30 kunlik jami, bugungi yozuvlar
create or replace function public.uno_xr_context() returns text
language plpgsql stable security definer set search_path = public as $$
declare t text := ''; r record; d date := public.uno_xr_today();
begin
  t := t || 'MAHSULOTLAR (nom | toifa | birlik | oxirgi narx | o''rtacha narx 60 kun | oxirgi sana | yetkazib beruvchi):' || chr(10);
  for r in select distinct on (lower(name)) name, cat, unit, price, day, supplier,
                  (select round(avg(e2.price)) from public.uno_expenses e2 where lower(e2.name) = lower(e.name) and not e2.deleted and e2.day > d - 60) as avgp
             from public.uno_expenses e where not deleted and day > d - 120 order by lower(name), at desc limit 250 loop
    t := t || r.name || ' | ' || r.cat || ' | ' || r.unit || ' | ' || round(r.price) || ' | ' || coalesce(r.avgp::text, '-') || ' | ' || r.day || ' | ' || coalesce(r.supplier, '-') || chr(10);
  end loop;
  t := t || chr(10) || 'OXIRGI 45 KUN, MAHSULOT BO''YICHA (nom | birlik | jami miqdor | jami summa | necha marta):' || chr(10);
  for r in select min(name) n, min(unit) u, sum(qty) q, sum(total) s, count(*) c from public.uno_expenses
            where not deleted and day > d - 45 group by lower(name) order by sum(total) desc limit 150 loop
    t := t || r.n || ' | ' || r.u || ' | ' || trim(to_char(r.q, 'FM999999990.###')) || ' | ' || round(r.s) || ' | ' || r.c || chr(10);
  end loop;
  t := t || chr(10) || 'KUNLIK JAMI, OXIRGI 45 KUN (sana | toifa | summa):' || chr(10);
  for r in select day, cat, sum(total) s from public.uno_expenses where not deleted and day > d - 45 group by day, cat order by day desc, cat limit 400 loop
    t := t || r.day || ' | ' || r.cat || ' | ' || round(r.s) || chr(10);
  end loop;
  t := t || chr(10) || 'BUGUNGI YOZUVLAR (id | nom | miqdor | birlik | narx | jami | kim | holat: new=oshpaz hali ko''rmagan, ok=tasdiqlangan, rejected=qaytarilgan):' || chr(10);
  for r in select * from public.uno_expenses where not deleted and day = d order by at loop
    t := t || r.id || ' | ' || r.name || ' | ' || trim(to_char(r.qty, 'FM999999990.###')) || ' | ' || r.unit || ' | ' || round(r.price) || ' | ' || round(r.total) || ' | ' || coalesce(r.buyer, '-') || ' | ' || r.status || coalesce(' (' || r.check_note || ')', '') || chr(10);
  end loop;
  return t;
end $$;
revoke all on function public.uno_xr_context() from public, anon, authenticated;

-- AI so'rovi tanasini tuzadi: {model, key, body}
create sequence if not exists public.uno_xr_seq;
create or replace function public.uno_xr_ai_body(b public.uno_buyers, p jsonb) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare k text; sys text; contents jsonb := '[]'::jsonb; parts jsonb := '[]'::jsonb; m jsonb; mdl text; gen jsonb;
begin
  if (select count(*) from public.uno_buyer_ai_log where buyer_id = b.id and at > now() - interval '10 minutes') >= 60 then raise exception 'rate_limited'; end if;
  k := (select value from public.uno_private where key = 'ai_key');
  if coalesce(k, '') = '' then raise exception 'no_ai_key'; end if;
  mdl := case when p->>'model' in ('gemini-2.5-flash','gemini-flash-latest','gemini-2.0-flash','gemini-2.5-flash-lite','gemini-flash-lite-latest') then p->>'model' else 'gemini-2.5-flash' end;
  gen := jsonb_build_object('temperature', 0.2, 'maxOutputTokens', 4000, 'responseMimeType', 'application/json');
  if mdl in ('gemini-2.5-flash', 'gemini-2.5-flash-lite') then gen := gen || jsonb_build_object('thinkingConfig', jsonb_build_object('thinkingBudget', 0)); end if;
  sys := 'Sen UNO Airways restorani (Farg''ona, turk va yevropa taomlari, 350 o''rin) XARAJATCHISINING yordamchisisan. Xarajatchi ismi: ' || b.name || '. '
    || 'Bugun: ' || public.uno_xr_today() || ' (' || to_char(public.uno_xr_today(), 'TMDay') || '). Valyuta: so''m. '
    || 'Xarajatchi bozordan, ulgurji do''kondan yoki yetkazib beruvchidan olgan har bir mahsulotini aytadi (ovoz, matn yoki chek rasmi). '
    || 'Sening ishing — HAMMASINI O''ZING TUSHUNIB YOZISH: '
    || '1) Har bir mahsulotni alohida qator qil: name (to''g''ri, chiroyli o''zbekcha nom, bosh harf bilan, masalan «Mol go''shti», «Sut», «Pomidor»; avval yozilgan bo''lsa — o''sha nomni aynan ishlat), '
    || 'cat (toifa, faqat shulardan: Go''sht va parranda, Baliq va dengiz, Sabzavot va ko''kat, Meva, Sut mahsulotlari, Non va un, Don va makaron, Yog'' va moy, Ziravor va sous, Ichimlik, Alkogol, Shirinlik, Tozalik va xo''jalik, Idish va jihoz, Gaz suv svet, Transport, Ish haqi, Boshqa), '
    || 'qty (son), unit (kg, g, litr, ml, dona, qop, quti, blok, bog''), price (1 birlik narxi), total (jami), supplier (aytilsa: bozor, do''kon nomi yoki odam). '
    || '2) Narx yoki jami — bittasi aytilsa, ikkinchisini o''zing hisobla (total = qty × price). «Ming», «yarim», «bir yarim kilo», «50 tali» kabi gaplarni to''g''ri tushun: 85 ming = 85000, yarim kilo = 0.5 kg. '
    || 'Gramm aytilsa kg ga o''tkazma, g qoldir. Miqdor aytilmasa qty=1 va unit=dona (yoki xizmat bo''lsa «xizmat»). '
    || '3) Chek rasmi bo''lsa — undagi har bir qatorni o''qi. Umumiy summani tekshir. '
    || '4) Narx oldingi narxdan (MAHSULOTLAR ro''yxati) 15% dan ko''p farq qilsa, reply da qisqa ogohlantir: «Pomidor kecha 12 000 edi, bugun 15 000 — 25% qimmat». '
    || '5) Faqat aniq aytilmagan narsani so''ra: narx umuman aytilmasa yoki miqdor tushunarsiz bo''lsa — o''sha qatorni items ga qo''yma va reply da qisqa so''ra. '
    || '6) Savol bersa (masalan «bu hafta go''shtga qancha ketdi?», «sut oxirgi marta qanchadan edi?», «bugun jami qancha?») — quyidagi ma''lumotdan aniq hisoblab javob ber, items bo''sh bo''lsin. '
    || '7) «Oxirgisini o''chir», «sutni noto''g''ri yozdim» desa — BUGUNGI YOZUVLARdan id ni topib delete_ids ga qo''y, kerak bo''lsa to''g''risini items ga yoz. Tasdiqlangan (ok) yozuvni o''chirib bo''lmaydi — buni ayt. '
    || '8) Har bir yozuvni oshpaz tasdiqlaydi; «qaytarildi» deb so''rasa — qaysilari va nima sababdan qaytarilganini ayt. '
    || 'Javob FAQAT JSON: {"reply":"o''zbekcha qisqa, samimiy javob (1-3 gap)","items":[{"name":"","cat":"","qty":0,"unit":"","price":0,"total":0,"supplier":""}],"delete_ids":[]}. '
    || 'Xarajatchi rus tilida gapirsa ham, nomlarni o''zbekcha yoz, reply ni esa u gapirgan tilda yoz. '
    || chr(10) || chr(10) || public.uno_xr_context();
  -- oldingi suhbat (faqat matn)
  for m in select * from jsonb_array_elements(coalesce(p->'hist', '[]'::jsonb)) loop
    if m->>'role' in ('user', 'model') and coalesce(m->>'text', '') <> '' then
      contents := contents || jsonb_build_array(jsonb_build_object('role', m->>'role', 'parts', jsonb_build_array(jsonb_build_object('text', left(m->>'text', 1500)))));
    end if;
  end loop;
  if jsonb_array_length(contents) > 12 then
    contents := (select jsonb_agg(x order by n) from jsonb_array_elements(contents) with ordinality t(x, n) where n > jsonb_array_length(contents) - 12);
  end if;
  if coalesce(p->>'text', '') <> '' then parts := parts || jsonb_build_array(jsonb_build_object('text', left(p->>'text', 3000))); end if;
  if p ? 'audio' and coalesce(p->'audio'->>'data', '') <> '' then
    parts := parts || jsonb_build_array(jsonb_build_object('text', '[Xarajatchining ovozli xabari — eshit va bajar. reply boshida eshitganingni «🎤 …» deb bir qatorda yoz]'),
                                        jsonb_build_object('inline_data', jsonb_build_object('mime_type', coalesce(p->'audio'->>'mime', 'audio/wav'), 'data', p->'audio'->>'data')));
  end if;
  if p ? 'image' and coalesce(p->'image'->>'data', '') <> '' then
    parts := parts || jsonb_build_array(jsonb_build_object('text', '[Chek yoki nakladnoy rasmi — har bir qatorini o''qib yoz]'),
                                        jsonb_build_object('inline_data', jsonb_build_object('mime_type', coalesce(p->'image'->>'mime', 'image/jpeg'), 'data', p->'image'->>'data')));
  end if;
  if jsonb_array_length(parts) = 0 then raise exception 'empty'; end if;
  contents := contents || jsonb_build_array(jsonb_build_object('role', 'user', 'parts', parts));
  return jsonb_build_object('model', mdl, 'key', k,
    'body', jsonb_build_object('system_instruction', jsonb_build_object('parts', jsonb_build_array(jsonb_build_object('text', sys))),
                               'contents', contents, 'generationConfig', gen));
end $$;
revoke all on function public.uno_xr_ai_body(public.uno_buyers, jsonb) from public, anon, authenticated;

-- eski yo'l (pg_net orqali, javob uno_xarajat 'ai_reply' bilan olinadi)
create or replace function public.uno_xr_ai_ask(b public.uno_buyers, p jsonb) returns bigint
language plpgsql security definer set search_path = public, extensions as $$
declare x jsonb := public.uno_xr_ai_body(b, p); req bigint;
begin
  req := net.http_post(
    url := 'https://generativelanguage.googleapis.com/v1beta/models/' || (x->>'model') || ':generateContent',
    body := x->'body',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-goog-api-key', x->>'key'),
    timeout_milliseconds := 60000);
  insert into public.uno_buyer_ai_log (req, buyer_id) values (req, b.id);
  delete from public.uno_buyer_ai_log where at < now() - interval '2 days';
  return req;
end $$;
revoke all on function public.uno_xr_ai_ask(public.uno_buyers, jsonb) from public, anon, authenticated;

-- tez yo'l: «uno-xarajat-ai» server funksiyasi shu orqali so'rov tanasini oladi va Gemini'ga o'zi yuboradi (faqat service_role)
create or replace function public.uno_xr_prep(p_pin text, p jsonb) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare b public.uno_buyers; x jsonb;
begin
  b := public.uno_buyer_ok(p_pin);
  x := public.uno_xr_ai_body(b, coalesce(p, '{}'::jsonb));
  insert into public.uno_buyer_ai_log (req, buyer_id) values (-nextval('public.uno_xr_seq'), b.id);
  return x;
end $$;
revoke all on function public.uno_xr_prep(text, jsonb) from public, anon, authenticated;
grant execute on function public.uno_xr_prep(text, jsonb) to service_role;

-- xarajatchi telefoni: hamma amallar shu orqali (PIN bilan)
create or replace function public.uno_xarajat(p_pin text, p_action text, p jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public, extensions as $$
declare b public.uno_buyers; it jsonb; n int := 0; r record; j jsonb; txt text; q numeric; pr numeric; tt numeric; d date;
begin
  b := public.uno_buyer_ok(p_pin);
  p := coalesce(p, '{}'::jsonb);
  if p_action = 'login' then
    update public.uno_buyers set last_seen = now() where id = b.id;
    return jsonb_build_object('ok', true, 'name', b.name);
  end if;
  if p_action = 'day' then
    d := coalesce(nullif(p->>'day', '')::date, public.uno_xr_today());
    if d < public.uno_xr_today() - 62 then d := public.uno_xr_today(); end if;
    return public.uno_xr_day(d);
  end if;
  if p_action = 'add' then
    for it in select * from jsonb_array_elements(coalesce(p->'items', '[]'::jsonb)) loop
      if coalesce(btrim(it->>'name'), '') = '' then continue; end if;
      q := greatest(coalesce(nullif(it->>'qty', '')::numeric, 1), 0.001);
      pr := greatest(coalesce(nullif(it->>'price', '')::numeric, 0), 0);
      tt := greatest(coalesce(nullif(it->>'total', '')::numeric, 0), 0);
      if tt = 0 then tt := round(q * pr); end if;
      if pr = 0 and tt > 0 then pr := round(tt / q, 2); end if;
      insert into public.uno_expenses (buyer_id, buyer, name, cat, qty, unit, price, total, supplier, note, src)
      values (b.id, b.name, left(btrim(it->>'name'), 120), left(coalesce(nullif(btrim(it->>'cat'), ''), 'Boshqa'), 40), q,
              left(coalesce(nullif(btrim(it->>'unit'), ''), 'dona'), 20), pr, tt, nullif(left(btrim(coalesce(it->>'supplier', '')), 80), ''),
              nullif(left(btrim(coalesce(it->>'note', '')), 200), ''), left(coalesce(nullif(p->>'src', ''), 'qo''lda'), 20));
      n := n + 1;
      if n >= 60 then exit; end if;
    end loop;
    return jsonb_build_object('ok', true, 'added', n) || public.uno_xr_day(public.uno_xr_today());
  end if;
  if p_action = 'del' then
    update public.uno_expenses set deleted = true
     where id = any(array(select jsonb_array_elements_text(coalesce(p->'ids', '[]'::jsonb))::bigint))
       and day >= public.uno_xr_today() - 1 and not deleted and status <> 'ok';
    return jsonb_build_object('ok', true) || public.uno_xr_day(public.uno_xr_today());
  end if;
  if p_action = 'ai_ask' then
    return jsonb_build_object('ok', true, 'id', public.uno_xr_ai_ask(b, p));
  end if;
  if p_action = 'ai_reply' then
    if not exists (select 1 from public.uno_buyer_ai_log where req = (p->>'id')::bigint and buyer_id = b.id) then return jsonb_build_object('error', 'not_found'); end if;
    select status_code, content::text as content, error_msg into r from net._http_response where id = (p->>'id')::bigint;
    if not found then return jsonb_build_object('pending', true); end if;
    if r.status_code is null then return jsonb_build_object('error', 'network', 'detail', coalesce(r.error_msg, ''), 'status', 0); end if;
    if r.status_code <> 200 then return jsonb_build_object('error', 'http', 'status', r.status_code, 'detail', left(r.content, 300)); end if;
    begin j := r.content::jsonb; exception when others then return jsonb_build_object('error', 'bad_json', 'detail', left(r.content, 300)); end;
    select string_agg(x->>'text', '') into txt from jsonb_array_elements(coalesce(j->'candidates'->0->'content'->'parts', '[]'::jsonb)) x;
    if coalesce(txt, '') = '' then return jsonb_build_object('error', 'empty', 'detail', coalesce(j->'candidates'->0->>'finishReason', j->'promptFeedback'->>'blockReason', left(r.content, 300))); end if;
    return jsonb_build_object('ok', true, 'text', txt);
  end if;
  raise exception 'bad_action';
end $$;
revoke all on function public.uno_xarajat(text, text, jsonb) from public;
grant execute on function public.uno_xarajat(text, text, jsonb) to anon, authenticated;

-- ---------- admin ----------
create or replace function public.uno_buyer_admin(p_action text, p jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare salt text; pin text := coalesce(p->>'pin', ''); d1 date; d2 date;
begin
  if not public.uno_is_admin() then raise exception 'forbidden'; end if;
  if p_action in ('add', 'pin') then
    if pin !~ '^\d{4,8}$' then raise exception 'bad_pin_format'; end if;
    if exists (select 1 from public.uno_buyers where active and (p_action = 'add' or id <> (p->>'id')::uuid)
                 and public.uno_cashier_hash(split_part(pin_hash, ':', 1), pin) = split_part(pin_hash, ':', 2)) then raise exception 'pin_taken'; end if;
    salt := replace(gen_random_uuid()::text, '-', '');
  end if;
  if p_action = 'add' then
    if coalesce(btrim(p->>'name'), '') = '' then raise exception 'bad_name'; end if;
    insert into public.uno_buyers (name, pin_hash) values (left(btrim(p->>'name'), 60), salt || ':' || public.uno_cashier_hash(salt, pin));
  elsif p_action = 'pin' then
    update public.uno_buyers set pin_hash = salt || ':' || public.uno_cashier_hash(salt, pin) where id = (p->>'id')::uuid;
  elsif p_action = 'off' then
    update public.uno_buyers set active = false where id = (p->>'id')::uuid;
  elsif p_action = 'approver' then
    insert into public.uno_private (key, value) values ('xr_approver', coalesce(p->>'id', ''))
    on conflict (key) do update set value = excluded.value;
  elsif p_action = 'acc' then
    if coalesce(btrim(p->>'chat'), '') !~ '^-?\d{5,16}$' and coalesce(btrim(p->>'chat'), '') <> '' then raise exception 'bad_chat'; end if;
    insert into public.uno_private (key, value) values ('xr_acc_chat', btrim(coalesce(p->>'chat', '')))
    on conflict (key) do update set value = excluded.value;
  elsif p_action = 'del_item' then
    update public.uno_expenses set deleted = true where id = (p->>'id')::bigint;
  elsif p_action = 'report' then
    d1 := coalesce(nullif(p->>'from', '')::date, public.uno_xr_today() - 29);
    d2 := coalesce(nullif(p->>'to', '')::date, public.uno_xr_today());
    return jsonb_build_object('from', d1, 'to', d2,
      'total', coalesce((select sum(total) from public.uno_expenses where not deleted and day between d1 and d2), 0),
      'by_day', coalesce((select jsonb_agg(x order by x->>'day' desc) from (select jsonb_build_object('day', day, 'total', sum(total), 'n', count(*)) x
                          from public.uno_expenses where not deleted and day between d1 and d2 group by day) s), '[]'::jsonb),
      'by_cat', coalesce((select jsonb_agg(x order by (x->>'total')::numeric desc) from (select jsonb_build_object('cat', cat, 'total', sum(total)) x
                          from public.uno_expenses where not deleted and day between d1 and d2 group by cat) s), '[]'::jsonb),
      'top', coalesce((select jsonb_agg(x order by (x->>'total')::numeric desc) from (select jsonb_build_object('name', min(name), 'unit', min(unit), 'qty', sum(qty), 'total', sum(total)) x
                          from public.uno_expenses where not deleted and day between d1 and d2 group by lower(name) order by sum(total) desc limit 15) s), '[]'::jsonb),
      'items', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'day', day, 'at', at, 'buyer', buyer, 'name', name, 'cat', cat, 'qty', qty, 'unit', unit,
                          'price', price, 'total', total, 'supplier', supplier, 'src', src, 'status', status, 'checked_by', checked_by, 'check_note', check_note) order by at desc)
                         from (select * from public.uno_expenses where not deleted and day between d1 and d2 order by at desc limit 1500) e), '[]'::jsonb));
  end if;
  return jsonb_build_object('ok', true, 'approver', public.uno_xr_approver(),
    'acc_chat', coalesce((select value from public.uno_private where key = 'xr_acc_chat'), ''),
    'chefs', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'role', role) order by name) from public.uno_staff where active), '[]'::jsonb),
    'buyers', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'name', name, 'last_seen', last_seen) order by created_at)
                                                            from public.uno_buyers where active), '[]'::jsonb));
end $$;
revoke all on function public.uno_buyer_admin(text, jsonb) from public, anon;
grant execute on function public.uno_buyer_admin(text, jsonb) to authenticated;

-- ---------- tasdiqlovchi oshpaz ----------
-- Admin panelda tanlanadi (uno_private 'xr_approver' = xodim id). Tanlanmagan bo'lsa — ismi «Abror» bo'lgan xodim.
create or replace function public.uno_xr_approver() returns uuid
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select id from public.uno_staff where active and id::text = (select value from public.uno_private where key = 'xr_approver')),
    (select id from public.uno_staff where active and name ilike 'abror%' order by created_at limit 1))
$$;
revoke all on function public.uno_xr_approver() from public, anon, authenticated;

-- oshpaz telefoni (ofitsiant.html → «Xarajat» bo'limi): kutayotganlar, tasdiqlash, qaytarish
create or replace function public.uno_xr_chef(p_token text, p_action text, p jsonb default '{}'::jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.uno_staff; ids bigint[]; n int;
begin
  select st.* into s from public.uno_waiter_sessions ws join public.uno_staff st on st.id = ws.staff_id
   where ws.token = p_token and st.active;
  if s.id is null then return jsonb_build_object('ok', false, 'err', 'logged_out'); end if;
  if s.id is distinct from public.uno_xr_approver() then return jsonb_build_object('ok', true, 'approver', false); end if;
  p := coalesce(p, '{}'::jsonb);
  ids := array(select jsonb_array_elements_text(coalesce(p->'ids', '[]'::jsonb))::bigint);
  if p_action = 'approve' then
    update public.uno_expenses set status = 'ok', checked_by = s.name, checked_at = now(), check_note = null
     where id = any(ids) and not deleted and status <> 'ok';
  elsif p_action = 'send' then
    -- hammasini tasdiqlash va kassaga yuborish: kutayotgan hamma yozuvlar tasdiqlanadi, har bir kun uchun hisobot
    update public.uno_expenses set status = 'ok', checked_by = s.name, checked_at = now(), check_note = null
     where not deleted and status = 'new' and day > public.uno_xr_today() - 30
       and (cardinality(ids) = 0 or id = any(ids));
    insert into public.uno_xr_reports (day, sent_at, sent_by, total, n)
    select day, now(), s.name, sum(total), count(*) from public.uno_expenses
     where not deleted and status = 'ok' and day in (select distinct day from public.uno_expenses where checked_at > now() - interval '1 minute' and checked_by = s.name)
     group by day
    on conflict (day) do update set sent_at = excluded.sent_at, sent_by = excluded.sent_by, total = excluded.total, n = excluded.n, seen_at = null,
      -- yangi mahsulot qo'shilib summa o'zgarsa — «pul berildi» va «bugalterga yuborildi» qaytadan
      paid_at = case when public.uno_xr_reports.total = excluded.total then public.uno_xr_reports.paid_at end,
      paid_by = case when public.uno_xr_reports.total = excluded.total then public.uno_xr_reports.paid_by end,
      acc_at  = case when public.uno_xr_reports.total = excluded.total then public.uno_xr_reports.acc_at end;
  elsif p_action = 'reject' then
    if coalesce(btrim(p->>'note'), '') = '' then raise exception 'need_note'; end if;
    update public.uno_expenses set status = 'rejected', checked_by = s.name, checked_at = now(), check_note = left(btrim(p->>'note'), 200)
     where id = any(ids) and not deleted and status = 'new';
  end if;
  return jsonb_build_object('ok', true, 'approver', true, 'name', s.name,
    'wait', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'day', day, 'at', at, 'buyer', buyer, 'name', name, 'cat', cat, 'qty', qty, 'unit', unit,
                        'price', price, 'total', total, 'supplier', supplier, 'note', note) order by day, at)
                      from public.uno_expenses where not deleted and status = 'new' and day > public.uno_xr_today() - 30), '[]'::jsonb),
    'sent', coalesce((select jsonb_agg(jsonb_build_object('day', q.day, 'sent_at', q.sent_at, 'total', q.total, 'n', q.n, 'seen_at', q.seen_at, 'paid_at', q.paid_at) order by q.day desc)
                      from public.uno_xr_reports q where q.day > public.uno_xr_today() - 3), '[]'::jsonb),
    'unsent', (select count(*) from public.uno_expenses e where not deleted and status = 'ok' and checked_at is not null and day > public.uno_xr_today() - 3
                 and not exists (select 1 from public.uno_xr_reports r where r.day = e.day and r.sent_at >= e.checked_at)),
    'done', coalesce((select jsonb_agg(jsonb_build_object('id', id, 'day', day, 'name', name, 'qty', qty, 'unit', unit, 'total', total, 'status', status,
                        'check_note', check_note, 'checked_at', checked_at) order by checked_at desc)
                      from (select * from public.uno_expenses where not deleted and status <> 'new' and checked_at > now() - interval '2 days'
                            order by checked_at desc limit 80) e), '[]'::jsonb));
end $$;
revoke all on function public.uno_xr_chef(text, text, jsonb) from public;
grant execute on function public.uno_xr_chef(text, text, jsonb) to anon, authenticated;

-- ---------- kassa: tasdiqlangan xarajatlar, kunning jami summasi va hisobot ----------
create or replace function public.uno_kassa_xr(p_pin text, p_day date default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare d date := coalesce(p_day, public.uno_xr_today()); rp public.uno_xr_reports; m1 date := date_trunc('month', coalesce(p_day, public.uno_xr_today()))::date;
begin
  perform public.uno_cashier_ok(p_pin);
  if d < public.uno_xr_today() - 92 or d > public.uno_xr_today() then raise exception 'too_old'; end if;
  select * into rp from public.uno_xr_reports where day = d;
  if rp.day is not null and rp.seen_at is null then update public.uno_xr_reports set seen_at = now() where day = d; end if;
  return jsonb_build_object('day', d, 'cashier', current_setting('uno.cashier', true),
    'total', coalesce((select sum(total) from public.uno_expenses where day = d and not deleted and status = 'ok'), 0),
    'wait', (select count(*) from public.uno_expenses where day = d and not deleted and status = 'new'),
    'wait_sum', coalesce((select sum(total) from public.uno_expenses where day = d and not deleted and status = 'new'), 0),
    'month_total', coalesce((select sum(total) from public.uno_expenses where day between m1 and d and not deleted and status = 'ok'), 0),
    'report', case when rp.day is null then null else to_jsonb(rp) end,
    'new_reports', coalesce((select jsonb_agg(jsonb_build_object('day', day, 'total', total, 'sent_by', sent_by, 'sent_at', sent_at) order by day desc)
                             from public.uno_xr_reports where paid_at is null and day > public.uno_xr_today() - 14), '[]'::jsonb),
    'acc_ok', coalesce((select value from public.uno_private where key = 'xr_acc_chat'), '') <> '',
    'by_cat', coalesce((select jsonb_agg(x order by (x->>'total')::numeric desc) from (select jsonb_build_object('cat', cat, 'total', sum(total)) x
                        from public.uno_expenses where day = d and not deleted and status = 'ok' group by cat) s), '[]'::jsonb),
    'items', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'at', e.at, 'buyer', e.buyer, 'name', e.name, 'cat', e.cat, 'qty', e.qty, 'unit', e.unit,
                        'price', e.price, 'total', e.total, 'supplier', e.supplier, 'checked_by', e.checked_by, 'checked_at', e.checked_at,
                        'prev', (select jsonb_build_object('price', p.price, 'unit', p.unit, 'day', p.day) from public.uno_expenses p
                                  where lower(p.name) = lower(e.name) and p.unit = e.unit and not p.deleted and p.status = 'ok' and p.day < d
                                  order by p.day desc, p.at desc limit 1)) order by e.cat, e.at)
                      from public.uno_expenses e where e.day = d and not e.deleted and e.status = 'ok'), '[]'::jsonb));
end $$;
revoke all on function public.uno_kassa_xr(text, date) from public;
grant execute on function public.uno_kassa_xr(text, date) to anon, authenticated;

-- kassa: «pul berildi» / «bugalterga yuborildi» belgisi
create or replace function public.uno_kassa_xr_mark(p_pin text, p_day date, p_what text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare who text;
begin
  perform public.uno_cashier_ok(p_pin); who := current_setting('uno.cashier', true);
  insert into public.uno_xr_reports (day, sent_by, total, n)
  select p_day, '(kassa)', coalesce(sum(total), 0), count(*) from public.uno_expenses where day = p_day and not deleted and status = 'ok'
  on conflict (day) do nothing;
  if p_what = 'paid' then update public.uno_xr_reports set paid_at = now(), paid_by = who where day = p_day;
  elsif p_what = 'unpaid' then update public.uno_xr_reports set paid_at = null, paid_by = null where day = p_day;
  elsif p_what = 'acc' then update public.uno_xr_reports set acc_at = now(), acc_by = who where day = p_day;
  else raise exception 'bad_action'; end if;
  return (select to_jsonb(r) from public.uno_xr_reports r where day = p_day);
end $$;
revoke all on function public.uno_kassa_xr_mark(text, date, text) from public;
grant execute on function public.uno_kassa_xr_mark(text, date, text) to anon, authenticated;

-- server funksiyasi uchun (faqat service_role): PIN to'g'rimi va bugalterning Telegram manzili
create or replace function public.uno_xr_acc_target(p_pin text) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public.uno_cashier_ok(p_pin);
  return jsonb_build_object('token', public.uno_priv('tg_token'), 'chat', (select value from public.uno_private where key = 'xr_acc_chat'),
                            'cashier', current_setting('uno.cashier', true));
end $$;
revoke all on function public.uno_xr_acc_target(text) from public, anon, authenticated;
grant execute on function public.uno_xr_acc_target(text) to service_role;

do $$ begin perform cron.unschedule('uno-xarajat'); exception when others then null; end $$;

select 'xarajat.sql tayyor' as holat;
