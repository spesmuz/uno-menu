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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const { pin, p } = await req.json();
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
