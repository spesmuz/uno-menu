// Read-only: opens the live menu, presses Ichimliklar and Alco, prints the tabs and saves screenshots
const { chromium } = require('playwright');
(async () => {
  const b = await chromium.launch(); const pg = await (await b.newContext({ viewport: { width: 430, height: 932 }, deviceScaleFactor: 2 })).newPage();
  const errs = []; pg.on('pageerror', e => errs.push(String(e)));
  await pg.goto('https://spesmuz.github.io/uno-menu/?t=' + Date.now(), { waitUntil: 'networkidle' }); await pg.waitForTimeout(6000);
  const tabs = () => pg.evaluate(() => [...document.querySelectorAll('#tabs .tab')].map(x => x.textContent).join(' | '));
  console.log('APP_V', await pg.evaluate(() => typeof APP_V !== 'undefined' ? APP_V : '?'));
  console.log('FOOD :', await tabs());
  await pg.click('#drinkBtn'); await pg.waitForTimeout(1500); console.log('DRINK:', await tabs()); await pg.screenshot({ path: 'drink.png' });
  await pg.click('#alcoBtn'); await pg.waitForTimeout(1500); console.log('ALCO :', await tabs()); await pg.screenshot({ path: 'alco.png' });
  console.log('errors', errs.slice(0, 3)); await b.close();
})();
