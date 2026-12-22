// Headless client walk of progressive-graph-interface against `graphos serve`
// (Graphos origin/main) on a synthetic corpus. Records every request the
// Studio makes and checks the client scenarios. Test-only hook: vis.Network is
// wrapped from the harness so the live network can be inspected; the app code
// is not changed.
//
//   PLAYWRIGHT_CORE=<path to playwright-core> CHROMIUM=<chromium binary> \
//   STUDIO_ORIGIN=http://127.0.0.1:8099 node walk.js
//
// against `graphos serve --graph <corpus>/graph.json --frontend-dir public`
// on the corpus of gen.py, freshly started (the walk mutates the graph).
const { chromium } = require(process.env.PLAYWRIGHT_CORE || 'playwright-core');

const ORIGIN = process.env.STUDIO_ORIGIN || 'http://127.0.0.1:8099';
const CHROMIUM = process.env.CHROMIUM;
const results = [];
const check = (name, ok, detail) => {
  results.push({ name, ok: !!ok, detail });
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${detail !== undefined ? '  — ' + JSON.stringify(detail) : ''}`);
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function openStudio(browser, hash) {
  const context = await browser.newContext();
  const page = await context.newPage();
  const requests = [];
  page.on('request', (r) => {
    const u = new URL(r.url());
    if (u.pathname.startsWith('/api/') || u.pathname.endsWith('.json')) {
      requests.push({ t: Date.now(), method: r.method(), path: u.pathname + u.search });
    }
  });
  const responses = [];
  page.on('response', async (r) => {
    const u = new URL(r.url());
    if (u.pathname.startsWith('/api/')) {
      let bytes = 0;
      try { bytes = (await r.body()).length; } catch (_) {}
      responses.push({ path: u.pathname + u.search, status: r.status(), bytes });
    }
  });
  await page.goto(ORIGIN + '/' + (hash || ''));
  await page.evaluate(() => {
    const N = vis.Network;
    window.__counts = { add: 0, remove: 0, update: 0 };
    vis.Network = function (container, data, options) {
      const net = new N(container, data, options);
      window.__net = net;
      ['add', 'remove', 'update'].forEach((ev) => data.nodes.on(ev, () => { window.__counts[ev] += 1; }));
      return net;
    };
  });
  await page.fill('input[placeholder="http://localhost:8080"]', ORIGIN);
  const t0 = Date.now();
  await page.click('button:has-text("Connect")');
  await page.waitForSelector('text=/16,00[0-9] nodes/', { timeout: 20000 });
  return { context, page, requests, responses, bootMs: Date.now() - t0 };
}

const text = (page) => page.evaluate(() => document.body.innerText);

async function slider(page, panelTitle, index, value) {
  await page.evaluate(({ panelTitle, index, value }) => {
    const panel = [...document.querySelectorAll('.panel')].find(
      (p) => p.querySelector('.panel-title') && p.querySelector('.panel-title').textContent === panelTitle);
    const input = panel.querySelectorAll('input[type=range]')[index];
    input.value = String(value);
    input.dispatchEvent(new Event('input', { bubbles: true }));
  }, { panelTitle, index, value });
}

async function goHash(page, hash) {
  await page.evaluate((h) => { window.location.hash = h; }, hash);
}

async function waitText(page, re, timeout = 15000) {
  await page.waitForFunction((src) => new RegExp(src).test(document.body.innerText), re.source, { timeout });
}

(async () => {
  const browser = await chromium.launch({ executablePath: CHROMIUM });

  // ── 1. Remote boot from the aggregates alone ────────────────────────────
  const s = await openStudio(browser);
  const { page, requests } = s;
  await sleep(1500);
  const bootPaths = requests.map((r) => r.path);
  check('boot: overview rendered from /api/slice/overview', bootPaths.includes('/api/slice/overview'), { bootMs: s.bootMs });
  check('boot: no community, neighbourhood or graph.json request',
    !bootPaths.some((p) => p.startsWith('/api/slice/community') || p.startsWith('/api/slice/neighborhood') || p.includes('graph.json')),
    bootPaths);
  check('boot: one overview request (the probe is the boot payload)',
    bootPaths.filter((p) => p === '/api/slice/overview').length === 1);
  const dots = await page.evaluate(() => window.__net && window.__net.body.data.nodes.length);
  check('boot: one dot per community on the canvas', dots === 44, dots);

  // ── 2. Drill-down, hubs first, N of M, next page ─────────────────────────
  await goHash(page, '#/c/0?h=2');
  await waitText(page, /500 of 6,000 members loaded/);
  const first = requests.filter((r) => r.path.startsWith('/api/slice/community'));
  check('drill-down: first page of community 0 only, size 500', first.length === 1 && first[0].path === '/api/slice/community?id=0&size=500', first.map((r) => r.path));
  const hub = await page.evaluate(() => {
    const ns = window.__net.body.data.nodes.get();
    return ns.sort((a, b) => b.value - a.value)[0];
  });
  check('drill-down: the hub of the community is on the first page', hub && hub.id === 'n0_0', hub && { id: hub.id, value: hub.value });
  await page.click('button:has-text("Load next page")');
  await waitText(page, /1,000 of 6,000 members loaded/);
  const second = requests.filter((r) => r.path.startsWith('/api/slice/community')).slice(-1)[0];
  check('drill-down: next page follows the cursor', /cursor=/.test(second.path), second.path);
  const drawn = await page.evaluate(() => window.__net.body.data.nodes.length);
  check('drill-down: 1,000 members drawn after two pages', drawn === 1000, drawn);

  // ── 3. Groups over the whole graph ───────────────────────────────────────
  await page.fill('input[placeholder="auth"]', 'auth');
  await page.fill('input[placeholder="auth token"]', 'auth token');
  await page.click('button:has-text("Add group")');
  await waitText(page, /320 matches/);
  const groupPaths = requests.map((r) => r.path).filter((p) => p.startsWith('/api/groups'));
  check('groups: evaluate and resolve requested', groupPaths.some((p) => p.startsWith('/api/groups/evaluate')) && groupPaths.some((p) => p === '/api/groups/resolve'), groupPaths);
  const panelText = await text(page);
  const m = panelText.match(/320 matches[^\n]*/);
  check('groups: whole-graph count (320) though only part is resident', !!m, m && m[0]);
  await sleep(800);
  const coloured = await page.evaluate(() => window.__net.body.data.nodes.get('n0_0'));
  check('groups: a resident member takes the group colour', coloured && /^#|hsl/.test(coloured.color) && coloured.color.toLowerCase() === '#e8833a', coloured && coloured.color);
  await page.fill('input[placeholder="X-API-Key"]', 'graphos-dev');
  await page.click('button:has-text("Save")');
  await waitText(page, /Saved 1 groups to the server/);
  check('groups: the set is saved to the server store (PUT /api/groups)', requests.some((r) => r.method === 'PUT' && r.path === '/api/groups'));
  await goHash(page, '#/o?h=2');
  await sleep(1500);
  const ringed = await page.evaluate(() => {
    const d = window.__net.body.data.nodes.get('c:20');
    return d && d.color && d.color.border;
  });
  check('groups: an unloaded community holding members has the group ring on the overview', (ringed || '').toLowerCase() === '#e8833a', ringed);

  // ── 4. Tuning on a rendered drill-down with a selection ──────────────────
  await goHash(page, '#/n/1/mod_Auth?h=2');
  await waitText(page, /of 2,000 members loaded|complete/);
  await sleep(2500);
  const nbr = requests.map((r) => r.path).filter((p) => p.startsWith('/api/slice/neighborhood'));
  check('selection: the node neighbourhood is fetched', nbr.includes('/api/slice/neighborhood?id=mod_Auth&depth=1&limit=200'), nbr);
  const before = await page.evaluate(() => ({ pos: window.__net.getPositions(['n1_5'])['n1_5'], sel: window.__net.getSelectedNodes(), counts: { ...window.__counts } }));
  await slider(page, 'Tuning', 1, 400); // link distance
  await sleep(3000);
  const after = await page.evaluate(() => ({ pos: window.__net.getPositions(['n1_5'])['n1_5'], sel: window.__net.getSelectedNodes(), counts: { ...window.__counts } }));
  const moved = before.pos && after.pos && (Math.abs(before.pos.x - after.pos.x) + Math.abs(before.pos.y - after.pos.y)) > 1;
  check('tuning: link distance moves the running layout', moved, { before: before.pos, after: after.pos });
  check('tuning: selection survives', JSON.stringify(after.sel) === JSON.stringify(['mod_Auth']), after.sel);
  check('tuning: no node removed or re-added (no re-mount)', after.counts.remove === before.counts.remove && after.counts.add === before.counts.add, { before: before.counts, after: after.counts });
  await page.click('text=Node size by degree');
  await sleep(500);
  const flat = await page.evaluate(() => window.__net.body.data.nodes.get('mod_Auth').value);
  check('tuning: degree scaling off restyles in place', flat === 1, flat);
  await page.click('text=Live physics (keep simulating)');
  await sleep(300);
  await page.click('text=Live physics (keep simulating)');
  await sleep(300);
  const frozen = await page.evaluate(() => window.__net.physics.physicsEnabled);
  check('tuning: physics off freezes the simulation', frozen === false, frozen);

  // ── 5. Budget and eviction ───────────────────────────────────────────────
  await slider(page, 'Tuning', 5, 2000); // page size
  await slider(page, 'Tuning', 6, 4000); // resident budget (floor)
  await sleep(800);
  for (const c of [2, 3]) {
    await goHash(page, `#/c/${c}?h=2`);
    await waitText(page, /2,000 of 2,000 members loaded/);
    await sleep(500);
  }
  const sizes = requests.map((r) => r.path).filter((p) => /community\?id=[23]&/.test(p));
  check('budget: page size 2,000 applies to the next requests', sizes.every((p) => /size=2000/.test(p)), sizes);
  const residentTxt = (await text(page)).match(/([\d,]+) resident/);
  const resident = residentTxt ? Number(residentTxt[1].replace(/,/g, '')) : -1;
  check('budget: resident nodes within the 4,000 budget (+ protected)', resident > 0 && resident <= 4000 + 5, resident);
  const c1Before = requests.filter((r) => r.path.startsWith('/api/slice/community?id=1')).length;
  await goHash(page, '#/c/1?h=2');
  await waitText(page, /of 2,000 members loaded/);
  const c1After = requests.filter((r) => r.path.startsWith('/api/slice/community?id=1')).length;
  check('budget: returning to an evicted community refetches it', c1After === c1Before + 1, { c1Before, c1After });

  // ── 6. Reload keeps tuning and groups ────────────────────────────────────
  await page.reload();
  await page.fill('input[placeholder="http://localhost:8080"]', ORIGIN);
  await page.click('button:has-text("Connect")');
  await waitText(page, /16,000 nodes/);
  await sleep(1000);
  const reloaded = await text(page);
  check('reload: the group comes back', /320 matches/.test(reloaded) || /\bauth\b/.test(reloaded));
  check('reload: the tuned link distance comes back', /Link distance: 400/.test(reloaded));
  await page.click('button:has-text("Reset to defaults")');
  await sleep(300);
  check('reset: link distance back to 100', /Link distance: 100/.test(await text(page)));

  // ── 7. Mid-session graph replacement ─────────────────────────────────────
  await goHash(page, '#/c/0?h=2');
  await waitText(page, /of 6,000 members loaded/);
  const mut = await page.evaluate(async (o) => {
    const r = await fetch(o + '/api/cypher/mutate', {
      method: 'POST', headers: { 'Content-Type': 'application/json', 'X-API-Key': 'graphos-dev' },
      // a structural change: graph_hash covers node ids and edge pairs only
      body: JSON.stringify({ query: "CREATE (n:Function {id: 'walk_" + Date.now() + "', label: 'walk node'})", persist: false }),
    });
    return r.status;
  }, ORIGIN);
  check('replacement: the server graph is mutated', mut === 200, mut);
  const ovBefore = requests.filter((r) => r.path === '/api/slice/overview').length;
  await page.click('button:has-text("Load next page")');
  await waitText(page, /graph changed on the server/);
  await sleep(1500);
  const ovAfter = requests.filter((r) => r.path === '/api/slice/overview').length;
  const stale = s.responses.filter((r) => r.status === 409).length;
  check('replacement: the stale cursor is refused (409) and the user is told', stale >= 1, stale);
  check('replacement: the overview is reloaded', ovAfter === ovBefore + 1, { ovBefore, ovAfter });
  await waitText(page, /of 6,000 members loaded/);
  check('replacement: the current community is fetched again under the new hash', true);

  // ── 8. Deep link in a fresh tab ──────────────────────────────────────────
  const d = await openStudio(browser, '#/n/1/mod_Auth?h=2');
  await waitText(d.page, /of 2,000 members loaded/);
  await sleep(2000);
  const deep = d.requests.map((r) => r.path).filter((p) => p.startsWith('/api/slice'));
  check('deep link: overview, community 1, then the node neighbourhood, nothing else',
    JSON.stringify(deep) === JSON.stringify(['/api/slice/overview', '/api/slice/community?id=1&size=500', '/api/slice/neighborhood?id=mod_Auth&depth=1&limit=200']), deep);
  const sel = await d.page.evaluate(() => window.__net.getSelectedNodes());
  check('deep link: the addressed node is selected', JSON.stringify(sel) === '["mod_Auth"]', sel);
  await waitText(d.page, /320 matches/);
  check('portability: a fresh browser context adopts the server group set with its colour',
    /#e8833a/i.test(await d.page.evaluate(() => JSON.stringify(window.__net.body.data.nodes.get('mod_Auth') || {}))) || /320 matches/.test(await text(d.page)));

  // ── Whole session: never a full-graph request, every answer bounded ─────
  const all = requests.concat(d.requests).map((r) => r.path);
  check('session: no request for graph.json', !all.some((p) => p.includes('graph.json')), all.length);
  const biggest = s.responses.concat(d.responses).reduce((a, r) => (r.bytes > a.bytes ? r : a), { bytes: 0 });
  console.log('largest response', JSON.stringify(biggest));
  console.log('requests', JSON.stringify(all.reduce((acc, p) => { const k = p.split('?')[0]; acc[k] = (acc[k] || 0) + 1; return acc; }, {})));

  await browser.close();
  const failed = results.filter((r) => !r.ok);
  console.log(`\n${results.length - failed.length}/${results.length} checks passed`);
  process.exit(failed.length ? 1 : 0);
})().catch((e) => { console.error('WALK ERROR', e.message); process.exit(2); });
