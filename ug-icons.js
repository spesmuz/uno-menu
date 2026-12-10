/* UNO — 3-variant (html.ug): emoji «ikonka»lar o'rniga zamonaviy chiziqli SVG ikonkalar.
   Sahifa matnlariga tegmaydi: faqat ko'rsatishda emoji belgisi SVG bilan almashtiriladi (admin panel, kassa, UNO AI,
   xodim telefonlari). Eski ko'rinishda (html.ug yo'q) hech narsa qilmaydi. */
(function () {
  var H = document.documentElement;
  var A = "M", P = {
    users: '<circle cx="9" cy="8.5" r="3.3"/><path d="M3 19c.8-3.2 3.2-5 6-5s5.2 1.8 6 5"/><circle cx="17" cy="9" r="2.6"/><path d="M16.5 14c2.3.2 4 1.8 4.5 4.5"/>',
    user: '<circle cx="12" cy="8.5" r="3.8"/><path d="M4.5 20c1.2-3.6 4-5.5 7.5-5.5s6.3 1.9 7.5 5.5"/>',
    mega: '<path d="M3 10.5v3a1 1 0 0 0 1 1h2l5 4V5.5l-5 4H4a1 1 0 0 0-1 1z"/><path d="M15 8.5a5 5 0 0 1 0 7M18 6a8.5 8.5 0 0 1 0 12"/>',
    refresh: '<path d="M20 12a8 8 0 0 1-14 5.3M4 12a8 8 0 0 1 14-5.3"/><path d="M18 3v4h-4M6 21v-4h4"/>',
    phone: '<rect x="7" y="2.5" width="10" height="19" rx="2.5"/><path d="M11 18.5h2"/>',
    call: '<path d="M5 4.5h3l1.5 4-2 1.3a10 10 0 0 0 6.7 6.7l1.3-2 4 1.5v3a1.5 1.5 0 0 1-1.6 1.5A16.5 16.5 0 0 1 3.5 6.1 1.5 1.5 0 0 1 5 4.5z"/>',
    broom: '<path d="M14 3l-3.5 8"/><path d="M6.5 11.5h8l2 9H4.5z"/><path d="M8.5 16v4.5M12 16v4.5"/>',
    chef: '<path d="M7 14.5a4 4 0 0 1-.6-7.9 5.5 5.5 0 0 1 11.2 0A4 4 0 0 1 17 14.5"/><path d="M7 14.5V20h10v-5.5M7 17h10"/>',
    receipt: '<path d="M6 3h12v18l-3-2-3 2-3-2-3 2z"/><path d="M9 8h6M9 12h6M9 16h3"/>',
    cam: '<path d="M4 8.5A2.5 2.5 0 0 1 6.5 6H8l1.5-2h5L16 6h1.5A2.5 2.5 0 0 1 20 8.5v8a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 16.5z"/><circle cx="12" cy="12.5" r="3.5"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="M16 16l4 4"/>',
    cash: '<rect x="3" y="6.5" width="18" height="11" rx="2.5"/><circle cx="12" cy="12" r="2.6"/><path d="M6.5 9.5v5M17.5 9.5v5"/>',
    wallet: '<path d="M4 7.5A2.5 2.5 0 0 1 6.5 5H18v3"/><rect x="4" y="8" width="16" height="11" rx="2.5"/><circle cx="16" cy="13.5" r="1.2"/>',
    mic: '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5.5 11a6.5 6.5 0 0 0 13 0M12 17.5V21"/>',
    lock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5"/><path d="M8 10.5V8a4 4 0 0 1 8 0v2.5"/>',
    unlock: '<rect x="5" y="10.5" width="14" height="10" rx="2.5"/><path d="M8 10.5V8a4 4 0 0 1 7.7-1.5"/>',
    cal: '<rect x="4" y="5" width="16" height="15" rx="3"/><path d="M8 3v4M16 3v4M4 10h16"/>',
    globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.5 2.6 3.5 5.4 3.5 8.5s-1 5.9-3.5 8.5c-2.5-2.6-3.5-5.4-3.5-8.5s1-5.9 3.5-8.5z"/>',
    chat: '<path d="M20 14.5a2.5 2.5 0 0 1-2.5 2.5H9l-4.5 3.5V6.5A2.5 2.5 0 0 1 7 4h10.5A2.5 2.5 0 0 1 20 6.5z"/>',
    clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    image: '<rect x="3.5" y="4.5" width="17" height="15" rx="3"/><circle cx="9" cy="10" r="1.8"/><path d="M20.5 16l-5-5-8.5 8.5"/>',
    card: '<rect x="3" y="5.5" width="18" height="13" rx="3"/><path d="M3 10h18M7 15h4"/>',
    clip: '<rect x="5.5" y="4.5" width="13" height="16" rx="2.5"/><path d="M9 4.5V3.5h6v1M9 10h6M9 14h4"/>',
    spark: '<path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z"/><path d="M19 15.5l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    minus: '<path d="M5 12h14"/>',
    down: '<path d="M12 4v11M7 10.5l5 5 5-5M5 20h14"/>',
    share: '<path d="M12 15V4M7.5 8.5L12 4l4.5 4.5"/><path d="M5 13v5.5A1.5 1.5 0 0 0 6.5 20h11a1.5 1.5 0 0 0 1.5-1.5V13"/>',
    x: '<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>',
    bell: '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20.5a2 2 0 0 0 4 0"/>',
    check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    okc: '<circle cx="12" cy="12" r="8.5"/><path d="M8 12.3l2.8 2.8L16.2 9.6"/>',
    nok: '<circle cx="12" cy="12" r="8.5"/><path d="M9 9l6 6M15 9l-6 6"/>',
    warn: '<path d="M12 4l9 15.5H3z"/><path d="M12 10v4M12 17v.01"/>',
    gift: '<rect x="4" y="9" width="16" height="11" rx="2"/><path d="M3 9h18M12 9v11M12 9c-1.5-4-6-4-5-1.5S12 9 12 9zM12 9c1.5-4 6-4 5-1.5S12 9 12 9z"/>',
    wait: '<path d="M7 3.5h10M7 20.5h10M8 3.5c0 4 8 4.5 8 8.5s-8 4.5-8 8.5M16 3.5c0 4-8 4.5-8 8.5s8 4.5 8 8.5"/>',
    id: '<rect x="3" y="5.5" width="18" height="13" rx="2.5"/><circle cx="8.5" cy="11" r="2"/><path d="M5.5 16c.6-1.6 1.7-2.4 3-2.4s2.4.8 3 2.4M14 10h4M14 13.5h3"/>',
    plane: '<path d="M17.8 19.2L16 11l3.5-3.5C21 6 21.5 4 21 3c-1-.5-3 0-4.5 1.5L13 8 4.8 6.2c-.5-.1-.9.1-1.1.5l-.3.5c-.2.5-.1 1 .3 1.3L9 12l-2 3H4l-1 1 3 2 2 3 1-1v-3l3-2 3.5 5.3c.3.4.8.5 1.3.3l.5-.2c.4-.3.6-.7.5-1.2z"/>',
    beach: '<path d="M12 21V11M4 11a8 8 0 0 1 16 0z"/><path d="M3 21h18"/>',
    ring: '<circle cx="12" cy="15" r="5.5"/><path d="M9.5 4.5h5L16 7l-4 2.5L8 7z"/>',
    party: '<path d="M4 20l4-11 7 7z"/><path d="M14 4.5v2M19.5 10h-2M17.5 6.5l-1.5 1.5M12.5 8.5c1-1.5 1-3 0-4M15.5 11.5c1.5-1 3-1 4 0"/>',
    cake: '<path d="M4 20.5h16M5 20.5v-7a1.5 1.5 0 0 1 1.5-1.5h11a1.5 1.5 0 0 1 1.5 1.5v7"/><path d="M5 15.5c1.2 1 2.3 1 3.5 0s2.3-1 3.5 0 2.3 1 3.5 0 2.3-1 3.5 0M12 12V8.5M12 6.2v.01"/>',
    dish: '<path d="M3 17h18M5 17a7 7 0 0 1 14 0M12 8V6M10 6h4"/>',
    star: '<path d="M12 4l2.4 5 5.4.7-4 3.7 1 5.4-4.8-2.6-4.8 2.6 1-5.4-4-3.7 5.4-.7z"/>',
    link: '<path d="M10 14a4 4 0 0 0 5.7 0l3-3a4 4 0 0 0-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 0 0-5.7 0l-3 3a4 4 0 0 0 5.7 5.7l1-1"/>',
    chart: '<path d="M4 20h16M7 16.5V11M12 16.5V6M17 16.5v-4"/>',
    eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="2.8"/>',
    book: '<path d="M12 6.5C10.3 5 7.8 4.5 4 4.5v13c3.8 0 6.3.5 8 2 1.7-1.5 4.2-2 8-2v-13c-3.8 0-6.3.5-8 2z"/><path d="M12 6.5v13"/>',
    bot: '<rect x="4.5" y="8" width="15" height="11" rx="3"/><path d="M12 4.5V8M9 13v1M15 13v1M2.5 12.5v2M21.5 12.5v2"/>',
    pin: '<path d="M12 21s6.5-5.8 6.5-11a6.5 6.5 0 0 0-13 0c0 5.2 6.5 11 6.5 11z"/><circle cx="12" cy="10" r="2.4"/>',
    brief: '<rect x="3.5" y="7.5" width="17" height="12" rx="2.5"/><path d="M9 7.5V6a1.5 1.5 0 0 1 1.5-1.5h3A1.5 1.5 0 0 1 15 6v1.5M3.5 12.5h17"/>',
    video: '<rect x="3" y="6" width="13" height="12" rx="3"/><path d="M16 10l5-3v10l-5-3"/>',
    file: '<path d="M6.5 3.5h7l4 4V20a.5.5 0 0 1-.5.5h-10.5a.5.5 0 0 1-.5-.5V4a.5.5 0 0 1 .5-.5z"/><path d="M13.5 3.5v4h4M9 12.5h6M9 16h6"/>',
    compass: '<circle cx="12" cy="12" r="8.5"/><path d="M15.5 8.5l-2 5-5 2 2-5z"/>',
    qr: '<rect x="4" y="4" width="6" height="6" rx="1"/><rect x="14" y="4" width="6" height="6" rx="1"/><rect x="4" y="14" width="6" height="6" rx="1"/><path d="M14 14h2v2M20 14v6h-4M14 18v2"/>',
    ban: '<circle cx="12" cy="12" r="8.5"/><path d="M6 6l12 12"/>',
    flag: '<path d="M5 21V4M5 4.5h11l-2 4 2 4H5"/>',
    hand: '<path d="M3 12l4-4 4 2 3-2 4 2 3 3-6 6-3-2-2 1-4-3z"/>',
    wine: '<path d="M8 3h8l-.5 5a3.5 3.5 0 0 1-7 0zM12 11.5V20M8.5 20h7"/>',
    music: '<path d="M9 18V5.5l11-2V16"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/>',
    bank: '<path d="M3 9.5L12 4l9 5.5M5 10v8M9.5 10v8M14.5 10v8M19 10v8M3 20.5h18"/>',
    snow: '<path d="M12 3v18M4.2 7.5l15.6 9M4.2 16.5l15.6-9M9.5 4.5L12 6.5l2.5-2M9.5 19.5L12 17.5l2.5 2"/>',
    brain: '<path d="M9 4.5a3 3 0 0 0-3 3 3 3 0 0 0-2 5 3 3 0 0 0 2 5 3 3 0 0 0 6 1V6.5a2 2 0 0 0-3-2zM15 4.5a3 3 0 0 1 3 3 3 3 0 0 1 2 5 3 3 0 0 1-2 5 3 3 0 0 1-6 1"/>',
    edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/><path d="M13.5 6.5l4 4"/>',
    send: '<path d="M21 3L10 14M21 3l-7 18-4-7-7-4z"/>',
    back: '<path d="M9 14L4 9l5-5"/><path d="M4 9h10.5A5.5 5.5 0 0 1 20 14.5v0A5.5 5.5 0 0 1 14.5 20H11"/>',
    swap: '<path d="M4 9h15l-3.5-3.5M20 15H5l3.5 3.5"/>',
    pray: '<path d="M12 4v8M8.5 8.5L12 12l3.5-3.5M6 20l2-6 4-2 4 2 2 6"/>',
    dot: null
  };
  var MAP = {
    "👥": "users", "👤": "user", "🧑": "user", "📢": "mega", "🔄": "refresh", "↻": "refresh", "📱": "phone", "📲": "phone", "📞": "call",
    "🧹": "broom", "👨‍🍳": "chef", "🍳": "chef", "👨": "user", "🧾": "receipt", "📸": "cam", "📷": "cam", "🔍": "search", "💵": "cash", "💰": "wallet",
    "🎤": "mic", "🔒": "lock", "🔓": "unlock", "📅": "cal", "🌐": "globe", "💬": "chat", "🕒": "clock", "🖼": "image", "💳": "card", "📋": "clip",
    "✨": "spark", "✦": "spark", "✧": "spark", "➕": "plus", "➖": "minus", "⬇": "down", "📤": "share", "❌": "nok", "🔔": "bell", "✅": "okc",
    "✔": "check", "✓": "check", "✕": "x", "⚠": "warn", "🎁": "gift", "⏳": "wait", "🪪": "id", "✈": "plane", "🏖": "beach", "💍": "ring", "🎉": "party", "🎂": "cake",
    "🍽": "dish", "⭐": "star", "🔗": "link", "📊": "chart", "👁": "eye", "📖": "book", "🤖": "bot", "📍": "pin", "💼": "brief", "🎬": "video",
    "📄": "file", "🧭": "compass", "🔳": "qr", "⛔": "ban", "⚑": "flag", "🤝": "hand", "🥂": "wine", "🎶": "music", "🏛": "bank", "❄": "snow",
    "🧠": "brain", "✎": "edit", "➤": "send", "↩": "back", "↔": "swap", "🙏": "pray", "🟢": "dot:#4FD08A", "🔴": "dot:#FF5A4A", "📣": "mega", "🚫": "ban"
  };
  var keys = Object.keys(MAP).sort(function (a, b) { return b.length - a.length; })
    .map(function (k) { return k.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"); });
  var RX = new RegExp("(" + keys.join("|") + ")\\uFE0F?", "g"), RX1 = new RegExp(keys.join("|"));
  var STAFF = !document.getElementById("adminView");   /* ofitsiant.html / tozalik.html: the whole page; index.html: only staff screens */
  var SCOPE = "#adminView, .kassa, #agPanel, #editorHost, .adm-more, .modal, .toast";
  function svg(name) {
    if (name.indexOf("dot:") === 0) { var d = document.createElement("i"); d.className = "ug-ic ug-dot"; d.style.background = name.slice(4); return d; }
    var s = document.createElementNS("http://www.w3.org/2000/svg", "svg");
    s.setAttribute("viewBox", "0 0 24 24"); s.setAttribute("class", "ug-ic"); s.setAttribute("aria-hidden", "true");
    s.innerHTML = P[name] || ""; return s;
  }
  function inScope(n) {
    if (STAFF) return true;
    var e = n.nodeType === 1 ? n : n.parentNode;
    return !!(e && e.closest && e.closest(SCOPE)) && !(e.closest && e.closest("#menuView"));
  }
  function fixText(t) {
    var p = t.parentNode; if (!p || !t.nodeValue || !RX1.test(t.nodeValue)) return;
    var tag = p.nodeName; if (tag === "SCRIPT" || tag === "STYLE" || tag === "TEXTAREA" || tag === "OPTION" || tag === "TITLE" || p.isContentEditable) return;
    if (p.closest && p.closest(".ug-noicon, .bub, .ann, .fine, .ag-m.me, textarea, [contenteditable]")) return;   /* people's own messages keep their emoji */
    RX.lastIndex = 0; var s = t.nodeValue, frag = document.createDocumentFragment(), last = 0, m;
    while ((m = RX.exec(s))) {
      if (m.index > last) frag.appendChild(document.createTextNode(s.slice(last, m.index)));
      frag.appendChild(svg(MAP[m[1]]));
      last = m.index + m[0].length;
    }
    if (last < s.length) frag.appendChild(document.createTextNode(s.slice(last)));
    p.replaceChild(frag, t);
  }
  function walk(root) {
    if (!root || !inScope(root)) return;
    if (root.nodeType === 3) { fixText(root); return; }
    var w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null), list = [], n;
    while ((n = w.nextNode())) if (RX1.test(n.nodeValue)) list.push(n);
    list.forEach(fixText);
  }
  var queue = [], sched = false;
  function flush() { sched = false; var q = queue; queue = []; if (!H.classList.contains("ug")) return; q.forEach(function (n) { if (n.isConnected) walk(n); }); }
  function start() {
    if (!H.classList.contains("ug")) return;
    walk(document.body);
    new MutationObserver(function (ms) {
      ms.forEach(function (m) {
        if (m.type === "characterData") queue.push(m.target);
        else m.addedNodes.forEach(function (n) { if (n.nodeType === 1 || n.nodeType === 3) queue.push(n); });
      });
      if (!sched && queue.length) { sched = true; requestAnimationFrame(flush); }
    }).observe(document.body, { childList: true, subtree: true, characterData: true });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", start); else start();
})();
