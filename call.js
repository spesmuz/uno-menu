/* UNO Airways — internet orqali ovozli qo'ng'iroq (admin ↔ ofitsiant), SIM-kartasiz.
   Ulanish WebRTC (to'g'ridan-to'g'ri ovoz), signal Supabase Realtime broadcast orqali.
   Har bir tomon o'z "qutisini" tinglaydi: ofitsiant — "uno-call-<staff_id>", admin — "uno-call-admin".
   Ishlatish:
     UnoCall.init(sb, { id: "admin" | staffId, name: "Admin" | "Farjona", onRing: fn(peerId) })
     UnoCall.call(peerId, peerName)            // qo'ng'iroq qilish
*/
(function () {
  "use strict";
  var ICE = [{ urls: ["stun:stun.l.google.com:19302", "stun:stun1.l.google.com:19302", "stun:stun.cloudflare.com:3478"] }];
  var sb = null, me = null, opt = {}, inbox = null, outs = {};
  var C = null;   // joriy qo'ng'iroq: {cid, peer, peerName, role:"caller"|"callee", pc, stream, state, timers}
  var ringCtx = null, ringTimer = null;
  var DEV = Math.random().toString(36).slice(2, 10);   // this page / device: several admin phones share the id "admin"

  function $(id) { return document.getElementById(id); }
  function esc(s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); }
  function uid() { return Date.now().toString(36) + Math.random().toString(36).slice(2, 8); }

  /* ---------- signal ---------- */
  function chan(id) {
    if (outs[id]) return outs[id];
    var ch = sb.channel("uno-call-" + id, { config: { broadcast: { self: false, ack: false } } });
    outs[id] = { ch: ch, ready: new Promise(function (res) { ch.subscribe(function (st) { if (st === "SUBSCRIBED") res(); }); setTimeout(res, 4000); }) };
    return outs[id];
  }
  async function send(to, msg) {
    msg.from = me.id; msg.fromName = me.name; msg.dev = DEV;
    if (msg.to === null) delete msg.to;
    else if (msg.to === undefined && C && C.peerDev && msg.t !== "ring") msg.to = C.peerDev;
    var o = chan(to); await o.ready;
    try { await o.ch.send({ type: "broadcast", event: "call", payload: msg }); } catch (_) {}
  }

  /* ---------- sound ---------- */
  function ringStart(incoming) {
    ringStop();
    try {
      ringCtx = new (window.AudioContext || window.webkitAudioContext)();
      var beat = function () {
        if (!ringCtx) return;
        [0, 0.45].forEach(function (d) {
          var o = ringCtx.createOscillator(), g = ringCtx.createGain();
          o.frequency.value = incoming ? 880 : 440; o.type = "sine";
          g.gain.setValueAtTime(0.0001, ringCtx.currentTime + d);
          g.gain.exponentialRampToValueAtTime(incoming ? 0.35 : 0.12, ringCtx.currentTime + d + 0.03);
          g.gain.exponentialRampToValueAtTime(0.0001, ringCtx.currentTime + d + 0.35);
          o.connect(g); g.connect(ringCtx.destination); o.start(ringCtx.currentTime + d); o.stop(ringCtx.currentTime + d + 0.4);
        });
        try { if (incoming && navigator.vibrate) navigator.vibrate([400, 200, 400]); } catch (_) {}
      };
      beat(); ringTimer = setInterval(beat, incoming ? 1600 : 3000);
    } catch (_) {}
  }
  function ringStop() {
    if (ringTimer) clearInterval(ringTimer); ringTimer = null;
    if (ringCtx) { try { ringCtx.close(); } catch (_) {} ringCtx = null; }
    try { if (navigator.vibrate) navigator.vibrate(0); } catch (_) {}
  }

  /* ---------- screen ---------- */
  function css() {
    if ($("ucStyle")) return;
    var s = document.createElement("style"); s.id = "ucStyle";
    s.textContent = ".uc{position:fixed;inset:0;z-index:2147483000;display:flex;flex-direction:column;align-items:center;justify-content:space-between;padding:calc(60px + env(safe-area-inset-top)) 24px calc(48px + env(safe-area-inset-bottom));background:radial-gradient(120% 80% at 50% 0%,#2a2112 0%,#0b0a08 60%);color:#f3e7c9;font-family:-apple-system,system-ui,Segoe UI,Roboto,sans-serif;text-align:center}" +
      ".uc .av{width:110px;height:110px;border-radius:50%;margin:0 auto 18px;display:flex;align-items:center;justify-content:center;font-size:44px;font-weight:800;color:#1a1306;background:linear-gradient(160deg,#f5d58a,#e8b04b);box-shadow:0 0 0 0 rgba(232,176,75,.5)}" +
      ".uc.ringing .av{animation:ucP 1.6s infinite}@keyframes ucP{0%{box-shadow:0 0 0 0 rgba(232,176,75,.55)}70%{box-shadow:0 0 0 28px rgba(232,176,75,0)}100%{box-shadow:0 0 0 0 rgba(232,176,75,0)}}" +
      ".uc h2{margin:0;font-size:28px;font-weight:800}.uc p{margin:8px 0 0;color:#b9ad92;font-size:16px}" +
      ".uc .row{display:flex;gap:28px;justify-content:center;align-items:flex-start}.uc .row div{display:flex;flex-direction:column;align-items:center;gap:8px;font-size:13px;color:#b9ad92}" +
      ".uc button{width:72px;height:72px;border-radius:50%;border:0;font-size:30px;color:#fff;display:flex;align-items:center;justify-content:center}" +
      ".uc .ok{background:#2fb36b}.uc .no{background:#e5483b}.uc .mu{background:rgba(255,255,255,.12)}.uc .mu.on{background:#f3e7c9;color:#1a1306}";
    document.head.appendChild(s);
  }
  function ui() {
    css();
    var el = $("ucBox");
    if (!C) { if (el) el.remove(); return; }
    if (!el) { el = document.createElement("div"); el.id = "ucBox"; el.className = "uc"; document.body.appendChild(el); el.addEventListener("click", click); }
    var st = C.state, txt = {
      calling: "Qo'ng'iroq qilinmoqda…", incoming: "Kiruvchi qo'ng'iroq", connecting: "Ulanmoqda…", live: timer(),
      ended: C.reason || "Qo'ng'iroq tugadi"
    }[st] || "";
    el.classList.toggle("ringing", st === "calling" || st === "incoming");
    var btns = st === "incoming"
      ? '<div><button class="no" data-uc="decline" aria-label="Rad etish">✕</button>Rad etish</div><div><button class="ok" data-uc="accept" aria-label="Javob berish">📞</button>Javob berish</div>'
      : st === "ended" ? ""
      : '<div><button class="mu' + (C.muted ? " on" : "") + '" data-uc="mute" aria-label="Mikrofon">' + (C.muted ? "🔇" : "🎙") + '</button>' + (C.muted ? "Ovoz o'chiq" : "Mikrofon") + '</div><div><button class="no" data-uc="hangup" aria-label="Tugatish">✕</button>Tugatish</div>';
    el.innerHTML = '<div><div class="av">' + esc(String(C.peerName || "?").slice(0, 1).toUpperCase()) + '</div><h2>' + esc(C.peerName || "") + '</h2><p id="ucSt">' + esc(txt) + '</p></div><div class="row">' + btns + '</div>';
  }
  function timer() { if (!C || !C.t0) return "Ulandi"; var s = Math.floor((Date.now() - C.t0) / 1000); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
  function click(e) {
    var b = e.target.closest("[data-uc]"); if (!b || !C) return;
    var a = b.dataset.uc;
    if (a === "accept") accept();
    else if (a === "decline") { send(C.peer, { t: "decline", cid: C.cid }); end("Rad etildi", true); }
    else if (a === "hangup") { send(C.peer, { t: C.state === "calling" ? "cancel" : "hangup", cid: C.cid }); end("Qo'ng'iroq tugadi", true); }
    else if (a === "mute") { C.muted = !C.muted; if (C.stream) C.stream.getAudioTracks().forEach(function (t) { t.enabled = !C.muted; }); ui(); }
  }

  /* ---------- WebRTC ---------- */
  function newPc() {
    var pc = new RTCPeerConnection({ iceServers: ICE });
    pc.onicecandidate = function (ev) { if (ev.candidate && C) send(C.peer, { t: "ice", cid: C.cid, c: ev.candidate.toJSON ? ev.candidate.toJSON() : ev.candidate }); };
    pc.ontrack = function (ev) {
      var a = $("ucAudio");
      if (!a) { a = document.createElement("audio"); a.id = "ucAudio"; a.autoplay = true; a.setAttribute("playsinline", ""); document.body.appendChild(a); }
      a.srcObject = ev.streams[0]; var p = a.play(); if (p && p.catch) p.catch(function () {});
    };
    pc.onconnectionstatechange = function () {
      if (!C || C.pc !== pc) return;
      var s = pc.connectionState;
      if (s === "connected" && C.state !== "live") { C.state = "live"; C.t0 = Date.now(); ringStop(); ui(); C.tick = setInterval(function () { var e = $("ucSt"); if (e && C && C.state === "live") e.textContent = timer(); }, 1000); }
      if (s === "failed") { send(C.peer, { t: "hangup", cid: C.cid }); end("Ulanib bo'lmadi. Ikkalangiz bir Wi-Fi'da ekaningizni tekshiring.", true); }
      if (s === "disconnected") setTimeout(function () { if (C && C.pc === pc && pc.connectionState === "disconnected") end("Aloqa uzildi", true); }, 6000);
    };
    return pc;
  }
  function micErr(e) {
    var n = (e && e.name) || "";
    if (n === "NotAllowedError" || n === "SecurityError") return "Mikrofonga ruxsat berilmagan. Telefon Sozlamalari → UNO Airways → Mikrofon'ni yoqing va qayta qo'ng'iroq qiling.";
    if (n === "NotFoundError") return "Telefonda mikrofon topilmadi.";
    return "Mikrofonni ochib bo'lmadi. Qayta urinib ko'ring.";
  }
  async function mic() {
    return navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true }, video: false });
  }
  function addIce(c) {
    if (!C || !C.pc) return;
    if (!C.pc.remoteDescription) { (C.pend = C.pend || []).push(c); return; }
    C.pc.addIceCandidate(c).catch(function () {});
  }
  function flushIce() { (C.pend || []).forEach(function (c) { C.pc.addIceCandidate(c).catch(function () {}); }); C.pend = []; }

  function end(reason, show) {
    if (!C) return;
    ringStop();
    clearInterval(C.ringT); clearTimeout(C.giveUp); clearInterval(C.tick); clearTimeout(C.lost);
    try { if (C.pc) C.pc.close(); } catch (_) {}
    try { if (C.stream) C.stream.getTracks().forEach(function (t) { t.stop(); }); } catch (_) {}
    var a = $("ucAudio"); if (a) { a.srcObject = null; a.remove(); }
    if (show) { C.state = "ended"; C.reason = reason; ui(); var cur = C; setTimeout(function () { if (C === cur) { C = null; ui(); } }, 1800); }
    else { C = null; ui(); }
  }

  /* caller */
  async function call(peer, peerName) {
    if (C) return;
    C = { cid: uid(), peer: String(peer), peerName: peerName || "", role: "caller", state: "calling" };
    ui(); ringStart(false);
    try { C.stream = await mic(); }
    catch (e) { end(micErr(e), true); return; }
    var ring = function () { if (C && C.state === "calling") send(C.peer, { t: "ring", cid: C.cid }); };
    ring(); C.ringT = setInterval(ring, 2500);
    C.giveUp = setTimeout(function () { if (C && C.state === "calling") { send(C.peer, { t: "cancel", cid: C.cid }); end("Javob bermadi", true); } }, 45000);
    if (opt.onRing) try { opt.onRing(C.peer); } catch (_) {}
  }
  async function onAccept(m) {
    if (!C || C.role !== "caller" || m.cid !== C.cid || C.state !== "calling") { if (m.cid) send(m.from, { t: "busy", cid: m.cid, to: m.dev }); return; }
    clearInterval(C.ringT); clearTimeout(C.giveUp); ringStop();
    C.peer = m.from; C.peerDev = m.dev; C.state = "connecting"; ui();
    send(C.peer, { t: "cancel", cid: C.cid, to: null, except: m.dev });   // other admin phones stop ringing
    C.pc = newPc(); C.stream.getTracks().forEach(function (t) { C.pc.addTrack(t, C.stream); });
    var off = await C.pc.createOffer(); await C.pc.setLocalDescription(off);
    send(C.peer, { t: "offer", cid: C.cid, sdp: C.pc.localDescription.sdp });
  }

  /* callee */
  function onRing(m) {
    if (C && C.cid === m.cid) { clearTimeout(C.lost); C.lost = setTimeout(function () { if (C && C.cid === m.cid && C.state === "incoming") end("", false); }, 7000); return; }
    if (C) { send(m.from, { t: "busy", cid: m.cid, to: m.dev }); return; }
    C = { cid: m.cid, peer: m.from, peerDev: m.dev, peerName: m.fromName || "", role: "callee", state: "incoming" };
    C.lost = setTimeout(function () { if (C && C.cid === m.cid && C.state === "incoming") end("", false); }, 7000);
    ui(); ringStart(true);
    if (opt.onIncoming) try { opt.onIncoming(m); } catch (_) {}
  }
  async function accept() {
    if (!C || C.state !== "incoming") return;
    clearTimeout(C.lost); ringStop(); C.state = "connecting"; ui();
    try { C.stream = await mic(); }
    catch (e) { send(C.peer, { t: "decline", cid: C.cid }); end(micErr(e), true); return; }
    send(C.peer, { t: "accept", cid: C.cid });
    C.lost = setTimeout(function () { if (C && C.state === "connecting") end("Ulanib bo'lmadi", true); }, 20000);
  }
  async function onOffer(m) {
    if (!C || C.role !== "callee" || m.cid !== C.cid) return;
    C.pc = newPc(); C.stream.getTracks().forEach(function (t) { C.pc.addTrack(t, C.stream); });
    await C.pc.setRemoteDescription({ type: "offer", sdp: m.sdp }); flushIce();
    var ans = await C.pc.createAnswer(); await C.pc.setLocalDescription(ans);
    send(C.peer, { t: "answer", cid: C.cid, sdp: C.pc.localDescription.sdp });
  }
  async function onAnswer(m) {
    if (!C || C.role !== "caller" || m.cid !== C.cid || !C.pc) return;
    await C.pc.setRemoteDescription({ type: "answer", sdp: m.sdp }); flushIce();
  }

  function onMsg(p) {
    var m = p && p.payload; if (!m || !m.t || m.dev === DEV) return;
    if (m.to && m.to !== DEV) return;            // meant for another phone with the same id
    if (m.except && m.except === DEV) return;
    if (m.t === "ring") onRing(m);
    else if (m.t === "accept") onAccept(m);
    else if (m.t === "offer") onOffer(m).catch(function () { end("Ulanib bo'lmadi", true); });
    else if (m.t === "answer") onAnswer(m).catch(function () { end("Ulanib bo'lmadi", true); });
    else if (m.t === "ice") { if (C && m.cid === C.cid) addIce(m.c); }
    else if (C && m.cid === C.cid) {
      if (m.t === "decline") end("Rad etildi", true);
      else if (m.t === "busy") { if (C.role === "callee") end("", false); else end("Band", true); }
      else if (m.t === "cancel") end(C.state === "incoming" ? "Qo'ng'iroq bekor qilindi" : "Qo'ng'iroq tugadi", C.state !== "incoming");
      else if (m.t === "hangup") end("Qo'ng'iroq tugadi", true);
    }
  }

  window.UnoCall = {
    init: function (client, who, options) {
      if (!client || !who || !who.id) return;
      if (me && me.id === String(who.id) && inbox) { me.name = who.name || me.name; return; }
      sb = client; me = { id: String(who.id), name: who.name || "" }; opt = options || {};
      if (inbox) try { sb.removeChannel(inbox); } catch (_) {}
      inbox = sb.channel("uno-call-" + me.id, { config: { broadcast: { self: false } } });
      inbox.on("broadcast", { event: "call" }, onMsg).subscribe();
    },
    call: call,
    busy: function () { return !!C; },
    ok: function () { return !!(window.RTCPeerConnection && navigator.mediaDevices && navigator.mediaDevices.getUserMedia); }
  };
})();
