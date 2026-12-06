// UNO Airways — push yuboruvchi (Firebase Cloud Messaging HTTP v1).
// Baza uno_push ga yangi xabar tushganda chaqiradi: {id, secret}. Kimlarga va qanday matn — uno_push_targets(id) aytadi.
// Kerakli maxfiy sozlama (Supabase → Edge Functions → Secrets): FCM_SA = Firebase service account JSON.
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

type SA = { client_email: string; private_key: string; project_id: string };
let cached: { token: string; exp: number } | null = null;

function b64url(data: ArrayBuffer | Uint8Array | string): string {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : new Uint8Array(data);
  let s = ""; for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

async function accessToken(sa: SA): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.exp > now + 60) return cached.token;
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claim = b64url(JSON.stringify({ iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600 }));
  const sig = b64url(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(head + "." + claim)));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: "grant_type=urn%3Aietf%3Aparams%3Aoauth%3Agrant-type%3Ajwt-bearer&assertion=" + head + "." + claim + "." + sig,
  });
  const j = await r.json();
  if (!j.access_token) throw new Error("oauth: " + JSON.stringify(j));
  cached = { token: j.access_token, exp: now + (j.expires_in || 3600) };
  return cached.token;
}

type Target = { token: string; platform: string; title: string; body: string };

Deno.serve(async (req) => {
  try {
    const { id, secret } = await req.json();
    const ok = await sb.rpc("uno_push_check", { p_secret: secret });
    if (ok.error || ok.data !== true) return new Response("forbidden", { status: 403 });
    const saRaw = Deno.env.get("FCM_SA");
    if (!saRaw) return new Response(JSON.stringify({ ok: false, err: "no FCM_SA" }), { status: 200 });
    const sa: SA = JSON.parse(saRaw);
    const msg = await sb.from("uno_push").select("id,kind").eq("id", id).maybeSingle();
    const kind = msg.data?.kind || "news";
    const t = await sb.rpc("uno_push_targets", { p_id: id });
    if (t.error) throw new Error(t.error.message);
    const list: Target[] = t.data || [];
    if (!list.length) return Response.json({ ok: true, sent: 0 });
    const at = await accessToken(sa);
    const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
    const dead: string[] = []; let sent = 0;
    const one = async (x: Target) => {
      const data = { id: String(id), kind, title: x.title || "UNO Airways", body: x.body || "" };
      const message = x.platform === "ios"
        ? { token: x.token, notification: { title: data.title, body: data.body }, data,
            apns: kind === "call"
              /* stol chaqiruvi: darhol (priority 10), qulflangan ekranda ham ovoz va vibratsiya bilan, 30 daqiqadan keyin eskiradi */
              ? { headers: { "apns-priority": "10", "apns-push-type": "alert", "apns-expiration": String(Math.floor(Date.now() / 1000) + 1800) },
                  payload: { aps: { sound: "default", "interruption-level": "time-sensitive", "thread-id": "uno-call" } } }
              : { payload: { aps: { sound: "default", ...(kind === "rot" ? { "interruption-level": "time-sensitive" } : {}) } } } }
        // Android: data-only, yuqori ustuvorlik — ilova o'zi ko'rsatadi (kanal: yangiliklar yoki rotatsiya)
        : { token: x.token, data, android: { priority: "high", ttl: kind === "rot" ? "21600s" : "172800s" } };
      const r = await fetch(url, { method: "POST", headers: { Authorization: "Bearer " + at, "Content-Type": "application/json" }, body: JSON.stringify({ message }) });
      if (r.ok) { sent++; return; }
      const e = await r.text();
      if (r.status === 404 || /UNREGISTERED|INVALID_ARGUMENT.*token|registration-token-not-registered/i.test(e)) dead.push(x.token);
    };
    for (let i = 0; i < list.length; i += 50) await Promise.all(list.slice(i, i + 50).map(one));
    if (dead.length) await sb.rpc("uno_push_drop", { p_tokens: dead });
    return Response.json({ ok: true, sent, dropped: dead.length, total: list.length });
  } catch (e) {
    return Response.json({ ok: false, err: String(e) }, { status: 500 });
  }
});
