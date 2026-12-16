// Promo stills of the live guest menu (phone size, 3x) in one language, «Alco» hidden. node promo_web.js <ru|uz>
const { chromium } = require('playwright');
const L = process.argv[2] || 'ru';
const TX = { ru: { energy: 'Энергет', soft: 'Газиров', add: 'В корзину', ask: 'Что посоветуете на ужин для двоих?' },
             uz: { energy: 'Energetik', soft: 'Shirin', add: 'Savatchaga', ask: 'Ikki kishilik kechki ovqatga nima tavsiya qilasiz?' } }[L];
(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, locale: L === 'ru' ? 'ru-RU' : 'uz-UZ' });
  await ctx.addInitScript(() => { const st = document.createElement('style'); st.textContent = '#alcoBtn{display:none!important}'; document.addEventListener('DOMContentLoaded', () => document.head.appendChild(st)); });
  const pg = await ctx.newPage(); let n = 0;
  const shot = async (name) => { n++; await pg.screenshot({ path: `promo/${L}_${String(n).padStart(2,'0')}_${name}.jpg`, type: 'jpeg', quality: 93 }); console.log('shot', L, name); };
  const w = (ms) => pg.waitForTimeout(ms);
  const clickText = async (sel, txt) => { const el = pg.locator(sel, { hasText: txt }).first(); if (await el.count()) { await el.click({ timeout: 5000 }).catch(() => console.log('click fail', txt)); } else console.log('not found', txt); };
  const fresh = async () => { await pg.goto('https://spesmuz.github.io/uno-menu/?r=' + Date.now(), { waitUntil: 'networkidle' }); await w(5000); await pg.click(`#langs [data-lang="${L}"]`).catch(() => console.log('no lang')); await w(2500); };
  await fresh();
  await shot('menu');
  for (let i = 1; i <= 3; i++) { await pg.keyboard.press('ArrowRight'); await w(1600); await shot('menu_' + i); }
  await pg.mouse.click(195, 380); await w(3500); await shot('detail');
  await fresh();
  await pg.click('#drinkBtn'); await w(2500); await shot('drinks');
  await clickText('#tabs .tab', TX.soft); await w(2000); await shot('drinks_soft');
  await clickText('#tabs .tab', TX.energy); await w(2000); await shot('drinks_energy');
  await fresh();
  await pg.click('#gaiFab').catch(() => console.log('no ai')); await w(3000); await shot('ai');
  for (const [i, nm] of [[1, 'book'], [3, 'profile'], [2, 'about']]) {
    await fresh();
    await pg.click(`#wtabs [data-t="${i}"]`).catch(() => console.log('no tab', nm)); await w(3500); await shot(nm);
    for (let k = 1; k <= 2; k++) { await pg.evaluate(() => { const p = document.querySelector('.wpage.on'); if (p) p.scrollBy(0, 600); }); await w(1500); await shot(nm + '_' + k); }
  }
  await b.close();
})();
