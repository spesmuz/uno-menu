// UNO Airways — xarajatchi sun'iy intellekti (tez yo'l).
// Xarajatchi sahifasi {pin, p} yuboradi. Baza (uno_xr_prep) PIN-kodni tekshiradi va Gemini so'rovini tuzadi,
// shu funksiya uni darhol Gemini'ga yuboradi va javobni qaytaradi — navbat va kutish yo'q.
// Gemini kaliti bazada (uno_private) turadi, brauzerga chiqmaydi.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const CORS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (o: unknown, status = 200) => new Response(JSON.stringify(o), { status, headers: { ...CORS, "Content-Type": "application/json" } });
const MODELS = ["gemini-2.5-flash", "gemini-flash-latest", "gemini-2.0-flash"];

// kassa: tayyor PDF hisobotni bugalterga Telegram orqali yuboradi
async function sendPdf(b: { pin?: string; day?: string; name?: string; pdf?: string; caption?: string }) {
  const { data, error } = await sb.rpc("uno_xr_acc_target", { p_pin: String(b.pin || "") });
  if (error) return json({ error: "db", detail: error.message }, 400);
  const t = data as { token?: string; chat?: string };
  if (!t.chat) return json({ error: "no_chat" }, 400);
  if (!t.token) return json({ error: "no_tg" }, 400);
  const raw = Uint8Array.from(atob(String(b.pdf || "").replace(/^data:[^,]*,/, "")), (c) => c.charCodeAt(0));
  if (raw.length < 100 || raw.length > 15_000_000) return json({ error: "bad_pdf" }, 400);
  const fd = new FormData();
  fd.append("chat_id", t.chat);
  fd.append("caption", String(b.caption || "").slice(0, 1000));
  fd.append("document", new Blob([raw], { type: "application/pdf" }), String(b.name || "xarajat.pdf").replace(/[^\w.\-]/g, "_"));
  const r = await fetch(`https://api.telegram.org/bot${t.token}/sendDocument`, { method: "POST", body: fd });
  const j = await r.json().catch(() => ({}));
  if (!r.ok || !j.ok) return json({ error: "tg", status: r.status, detail: String(j.description || "").slice(0, 200) }, 502);
  if (b.day) await sb.rpc("uno_kassa_xr_mark", { p_pin: String(b.pin || ""), p_day: b.day, p_what: "acc" });
  return json({ ok: true });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const body = await req.json();
    if (body.action === "pdf") return await sendPdf(body);
    const { pin, p } = body;
    let last: Record<string, unknown> = { error: "none" };
    for (const model of MODELS) {
      const { data, error } = await sb.rpc("uno_xr_prep", { p_pin: String(pin || ""), p: { ...(p || {}), model } });
      if (error) return json({ error: "db", detail: error.message }, 400);
      const x = data as { model: string; key: string; body: unknown };
      const ctl = new AbortController(); const t = setTimeout(() => ctl.abort(), 45000);
      try {
        const r = await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${x.model}:generateContent`, {
          method: "POST", headers: { "Content-Type": "application/json", "x-goog-api-key": x.key }, body: JSON.stringify(x.body), signal: ctl.signal,
        });
        const raw = await r.text();
        if (!r.ok) { last = { error: "http", status: r.status, model, detail: raw.slice(0, 300) }; if (r.status === 400) break; continue; }
        const j = JSON.parse(raw);
        const txt = (j?.candidates?.[0]?.content?.parts || []).map((q: { text?: string }) => q.text || "").join("");
        if (txt) return json({ ok: true, text: txt, model });
        last = { error: "empty", model, detail: j?.candidates?.[0]?.finishReason || j?.promptFeedback?.blockReason || raw.slice(0, 200) };
      } catch (e) {
        last = { error: ctl.signal.aborted ? "timeout" : "network", model, detail: String(e).slice(0, 200) };
      } finally { clearTimeout(t); }
    }
    return json(last, 502);
  } catch (e) {
    return json({ error: "server", detail: String(e).slice(0, 200) }, 500);
  }
});
