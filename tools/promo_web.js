// Promo stills of the live guest menu in Russian (phone size, 3x). Read-only except one AI question.
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 3, isMobile: true, hasTouch: true, locale: 'ru-RU' });
  const pg = await ctx.newPage(); let n = 0;
  const shot = async (name) => { n++; await pg.screenshot({ path: `promo/${String(n).padStart(2,'0')}_${name}.jpg`, type: 'jpeg', quality: 93 }); console.log('shot', name); };
  const w = (ms) => pg.waitForTimeout(ms);
  const clickText = async (sel, txt) => { const el = pg.locator(sel, { hasText: txt }).first(); if (await el.count()) { await el.click({ timeout: 5000 }).catch(e => console.log('click fail', txt)); } else console.log('not found', txt); };
  await pg.goto('https://spesmuz.github.io/uno-menu/', { waitUntil: 'networkidle' }); await w(5000);
  await pg.click('#langs [data-lang="ru"]').catch(() => console.log('no lang')); await w(3000);
  await shot('menu');
  for (let i = 1; i <= 3; i++) { await pg.keyboard.press('ArrowRight'); await w(1600); await shot('menu_' + i); }
  await pg.click('#drinkBtn'); await w(2500); await shot('drinks');
  await clickText('#tabs .tab', 'Энергет'); await w(2000); await shot('drinks_energy');
  await pg.click('#drinkBtn'); await w(1500);
  await pg.click('#alcoBtn'); await w(2500); await shot('alco');
  await clickText('#tabs .tab', 'Вин'); await w(2000); await shot('alco_wine');
  await clickText('#tabs .tab', 'Виск'); await w(2000); await shot('alco_whisky');
  await pg.click('#alcoBtn'); await w(1500);
  await pg.mouse.click(195, 380); await w(3500); await shot('detail');
  await pg.mouse.wheel(0, 500); await w(1500); await shot('detail_2');
  await pg.keyboard.press('Escape'); await w(1500); await pg.goBack().catch(()=>{}); await w(1500);
  await clickText('button', 'корзин'); await w(1200); await pg.keyboard.press('ArrowRight'); await w(1500); await clickText('button', 'корзин'); await w(1200);
  await pg.click('#cartBtn').catch(() => console.log('no cart')); await w(2500); await shot('cart');
  await pg.keyboard.press('Escape'); await w(1500);
  await pg.click('#gaiFab').catch(() => console.log('no ai')); await w(3000); await shot('ai');
  await pg.fill('#gaiIn', 'Что посоветуете на ужин для двоих?').catch(() => {}); await pg.click('#gaiSend').catch(() => {}); await w(20000); await shot('ai_answer');
  await pg.keyboard.press('Escape'); await clickText('[data-gai]', '') ; await w(1500);
  for (const [i, nm] of [[1, 'book'], [2, 'about'], [3, 'profile']]) {
    await pg.click(`#wtabs [data-t="${i}"]`).catch(() => console.log('no tab', nm)); await w(3500); await shot(nm);
    for (let k = 1; k <= 2; k++) { await pg.evaluate(() => { const p = document.querySelector('.wpage.on'); if (p) p.scrollBy(0, 650); }); await w(1500); await shot(nm + '_' + k); }
  }
  await b.close();
})();
