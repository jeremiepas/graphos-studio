// Embedded mode (a dropped graph.json): no request, every member drawn.
const { chromium } = require(process.env.PLAYWRIGHT_CORE || 'playwright-core');
const FIX = process.env.FIXTURE || require('path').resolve(__dirname, '../../../../tests/fixtures/graph.json');
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROMIUM });
  const page = await b.newPage();
  const reqs = [];
  page.on('request', (r) => { const u = new URL(r.url()); if (u.pathname.startsWith('/api/') || u.pathname.endsWith('.json')) reqs.push(u.pathname); });
  await page.goto((process.env.STUDIO_ORIGIN || 'http://127.0.0.1:8099') + '/');
  await page.evaluate(() => { const N = vis.Network; vis.Network = function (c, d, o) { const n = new N(c, d, o); window.__net = n; return n; }; });
  const [chooser] = await Promise.all([page.waitForEvent('filechooser'), page.click('button:has-text("Choose a file")')]);
  await chooser.setFiles(FIX);
  await page.waitForSelector('text=/file mode/');
  const fx = require(FIX);
  const expected = fx.nodes.filter((n) => n.community_id === 483).length;
  await page.evaluate(() => { window.location.hash = '#/c/483?h=2'; });
  await new Promise((r) => setTimeout(r, 2500));
  const drawn = await page.evaluate(() => window.__net.body.data.nodes.length);
  const slicePanel = await page.evaluate(() => /community slice/i.test(document.body.innerText));
  const tuningPanel = await page.evaluate(() => /\btuning\b/i.test(document.body.innerText));
  const ok = reqs.length === 0 && drawn === expected && !slicePanel && tuningPanel;
  console.log(JSON.stringify({ requests: reqs, drawn, expected, slicePanel, tuningPanel }));
  console.log(ok ? 'PASS embedded: no request, every member drawn, no slice panel' : 'FAIL embedded');
  await b.close(); process.exit(ok ? 0 : 1);
})().catch((e) => { console.error(e.message); process.exit(2); });
