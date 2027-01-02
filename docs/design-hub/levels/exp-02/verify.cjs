// 启动设计中枢后运行 node verify.cjs [--full]。仅操作页面控件，不修改预演状态或写文件。
const { chromium } = require('playwright');
const assert = require('node:assert/strict');
const full = process.argv.includes('--full');
const origin = process.env.HUB_URL || 'http://127.0.0.1:8765';

async function verify(browser) {
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  page.setDefaultTimeout(15000);
  page.setDefaultNavigationTimeout(30000);
  const errors = [], baseline = [], samples = [], rooms = {};
  page.on('pageerror', e => errors.push(e.stack || String(e)));
  page.on('console', m => {
    const url = m.location().url || '';
    if (m.type() !== 'error') return;
    const log = url + ' ' + m.text();
    // 中枢首页无自定义 favicon。仅将其默认图标 404 单列。
    (/\/favicon\.ico$/.test(url) && /404/.test(m.text()) ? baseline : errors).push(log);
  });
  page.on('response', r => {
    if (r.status() >= 400 && !(r.status() === 404 && r.url().endsWith('/favicon.ico')))
      errors.push(r.status() + ' ' + r.url());
  });
  const click = selector => page.locator(selector).click();
  const status = () => page.evaluate(() => window.ward17.status());
  const pause = async () => { if ((await status()).playing) await click('#play'); };
  async function seek(fraction) {
    await page.locator('#time').fill(String(Math.round(10000 * fraction)));
    await page.waitForFunction(f => {
      const s = window.ward17.status();
      return !s.playing && Math.abs(s.time / s.duration - f) < .002;
    }, fraction);
    return status();
  }
  const one = async () => {
    await pause();
    if ((await status()).scope !== 'one') await click('#scope');
    assert.equal((await status()).scope, 'one');
  };
  try {
    await page.goto(new URL('/index.html', origin).href);
    await click('a[href="/world-hologram/index.html"]');
    await click('[data-stage="EXP-02"]');
    await page.locator('#panel .sub').filter({hasText: 'EXP-02'}).waitFor();
    await click('#panel .hospitalLink');
    await page.waitForFunction(() => window.ward17?.ready, null, { timeout: 30000 });
    assert.equal(new URL(page.url()).pathname, '/levels/exp-02/index.html');
    const chapters = await page.evaluate(() => window.ward17.chapters.map(
      ({floor, name, duration, switch: swap}, i) => ({i, floor, name, duration, swap})));
    assert.deepEqual([...new Set(chapters.map(c => c.floor))], [3, 2, 1, 0]);
    await one();
    for (const view of ['top', 'front', 'section', 'iso', 'follow']) {
      await click('[data-view="' + view + '"]');
      assert.equal((await status()).view, view);
    }
    const box = await page.locator('#stage').boundingBox();
    const x = box.x + box.width / 2, y = box.y + box.height / 2;
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x + 75, y - 40, {steps: 4});
    await page.mouse.up();
    assert.notEqual((await status()).view, 'follow');
    await page.keyboard.press('f');
    assert.equal((await status()).view, 'follow');
    await page.mouse.wheel(0, -100);
    await page.waitForFunction(() => window.ward17.status().view !== 'follow');
    await click('#compare');
    assert((await status()).old);
    await click('#compare');
    assert(!(await status()).old);

    await click('#network');
    assert.equal((await status()).view,'top');
    assert(await page.locator('#mapbox').isHidden(),'overview exit occluded');
    await click('#network');
    await click('#switch');
    await one();
    assert.equal((await status()).index, chapters.find(c => c.swap).i);
    const duration = (await status()).duration, gates = [];
    for (let t = 0; t < duration; t += .25) {
      const {gates: [a, b]} = await seek(t / duration);
      gates.push([a, b]);
      assert(Math.max(a, b) > .99, '两闸未接续 ' + t + 's');
      if (a < .01 && b > .99) break;
    }
    assert(gates[0][0] > .99 && gates[0][1] < .01);
    assert(gates.some(([a, b]) => a > .99 && b > .99), '未观察到双开');
    assert(gates.at(-1)[0] < .01 && gates.at(-1)[1] > .99);
    const repeat = await seek(.6);
    await click('#restart');
    await pause();
    assert((await status()).time < repeat.time);
    assert.deepEqual((await seek(.6)).player, repeat.player);

    for (const floor of [3, 2, 1, 0]) {
      await click('[data-floor="' + floor + '"]');
      await pause();
      assert.equal((await status()).floor, floor);
      if (floor) {
        await click('#rooms');
        const list = page.locator('#list button[data-key]');
        rooms[floor] = await list.count();
        assert(rooms[floor] > 0);
        await list.last().click();
        await click('#chapters');
      }
      for (const c of chapters.filter(item => item.floor === floor)) {
        await click('#list button[data-index="' + c.i + '"]');
        await one();
        const s = await seek(.5);
        assert.equal(s.index, c.i, c.name);
        assert.equal(s.floor, floor);
        assert(s.draws > 0 && s.player.length === 3 && s.player.every(Number.isFinite), c.name);
        if (!floor) assert(Number.isFinite(s.hp) && await page.locator('#bossbar').isVisible());
        samples.push({i: c.i, name: c.name, draws: s.draws, hp: !floor ? s.hp : undefined});
      }
    }
    const audit = await page.evaluate(() => window.ward17.audit());
    assert(audit.boss.ok && !audit.boss.unsafeGates && audit.boss.samples > 2000);
    for (const g of audit.hospital.graphs.slice(1))
      assert(g.rooms === g.reachable && g.deadEnds.length === 0, g.state);
    const branches = await page.evaluate(() => window.ward17.branches.map(
      c => ({index:c.index,floor:c.floor,start:c.path[0],end:c.path.at(-1)})));
    assert.equal(branches.length,6);
    for(const c of branches){
      await click('[data-floor="'+c.floor+'"]');
      await click('#list button[data-index="'+c.index+'"]');
      const a=await seek(0), mid=await seek(.5), b=await seek(1);
      assert.deepEqual([a.player[0],a.player[2]], c.start);
      assert(mid.draws>0 && mid.index===c.index);
      assert(Math.hypot(b.player[0]-c.end[0],b.player[2]-c.end[1])<.001);
      assert.deepEqual((await seek(.5)).player,mid.player);
    }
    await page.selectOption('#speed', '8');
    await click('#all');
    await page.waitForFunction(() => {
      const s = window.ward17.status();
      return s.playing && s.scope === 'all' && s.index === 0 && s.time > 0;
    });
    const played = [0];
    if (full) {
      const timeout = 60000 + chapters.reduce((ms, c) => ms + c.duration * 1000, 0);
      const end = Date.now() + timeout;
      while (Date.now() < end) {
        const s = await status();
        if (played.at(-1) !== s.index) played.push(s.index);
        if (!s.playing) break;
        await page.waitForTimeout(70);
      }
      const s = await status();
      assert(!s.playing && s.time >= s.duration - .05, '全程未抵达终点');
      assert.deepEqual(played, chapters.map(c => c.i));
    } else {
      await pause();
    }
    if(full){
      await click('#links a');
      await page.waitForURL('**/world-hologram/index.html#OUT-02');
      await page.locator('#panel .sub').filter({hasText:'OUT-02'}).waitFor();
      await click('[data-stage="EXP-02"]');
      await click('#panel .hospitalLink');
      await page.waitForFunction(()=>window.ward17?.ready);
    }
    await click('a.world');
    await page.waitForURL('**/world-hologram/index.html#EXP-02');
    await page.locator('#panel .sub').filter({hasText: 'EXP-02'}).waitFor();
    await page.locator('#panel .hospitalLink').waitFor();
    assert.deepEqual(errors, []);
    console.log(JSON.stringify({full, rooms, samples, played, gateSamples: gates.length, branches:branches.length, boss:audit.boss, baseline, errors}, null, 2));
  } catch (error) {
    console.error({url: page.url(), state: await status().catch(() => null), baseline, errors, samples});
    throw error;
  }
}

(async () => {
  const browser = await chromium.launch({channel: 'chrome', headless: true, args: ['--enable-unsafe-swiftshader']});
  let timer;
  const deadline = new Promise((_, reject) => {
    timer = setTimeout(() => reject(new Error('验收超时')), full ? 480000 : 180000);
  });
  try { await Promise.race([verify(browser), deadline]); }
  finally { clearTimeout(timer); await browser.close(); }
})().catch(e => { console.error(e); process.exitCode = 1; });
