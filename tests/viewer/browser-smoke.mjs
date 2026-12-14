// Browser smoke check of the viewer navigation in a real headless Chromium,
// driven over the DevTools protocol (Node >= 22: global WebSocket, no
// dependency). Not part of `node --test`: it needs a browser and a graph.html.
//
//   CHROME=/path/to/chromium node tests/viewer/browser-smoke.mjs <graph.html URL>
//
// The URL is a `file://` path to a graph.html with viewer.js, viewer.css and
// vendor/vis-network.min.js beside it, or a `graphos serve` address
// (http://127.0.0.1:8080/graph.html). The graph needs at least one edge
// between two communities. Exit status 0 when every step passes.

import { spawn } from 'node:child_process';
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';

const url = process.argv[2];
const chrome = process.env.CHROME || 'chromium';
if (!url) { console.error('usage: browser-smoke.mjs <graph.html URL>'); process.exit(2); }

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'viewer-smoke-'));
const proc = spawn(chrome, ['--headless=new', '--no-sandbox', '--disable-gpu', '--remote-debugging-port=0',
  '--user-data-dir=' + profile, '--window-size=1280,800', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
const cleanup = () => { try { proc.kill('SIGKILL'); } catch (e) { /* gone */ } fs.rmSync(profile, { recursive: true, force: true }); };

const wsBrowser = await new Promise((resolve, reject) => {
  let buf = '';
  proc.stderr.on('data', (d) => {
    buf += d;
    const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
    if (m) resolve(m[1]);
  });
  proc.on('exit', () => reject(new Error('browser exited: ' + buf)));
  setTimeout(() => reject(new Error('no DevTools endpoint')), 20000);
});
const port = new URL(wsBrowser).port;
const targets = await (await fetch(`http://127.0.0.1:${port}/json/list`)).json();
const page = targets.find((t) => t.type === 'page');
const ws = new WebSocket(page.webSocketDebuggerUrl);
await new Promise((r) => ws.addEventListener('open', r, { once: true }));

let seq = 0;
const pending = new Map();
const exceptions = [];
const requests = [];
ws.addEventListener('message', (ev) => {
  const msg = JSON.parse(ev.data);
  if (msg.id && pending.has(msg.id)) { pending.get(msg.id)(msg); pending.delete(msg.id); return; }
  if (msg.method === 'Runtime.exceptionThrown') exceptions.push(msg.params.exceptionDetails);
  if (msg.method === 'Network.requestWillBeSent') requests.push(msg.params.request.url);
});
const send = (method, params = {}) => new Promise((resolve, reject) => {
  const id = ++seq;
  pending.set(id, (msg) => (msg.error ? reject(new Error(method + ': ' + msg.error.message)) : resolve(msg.result)));
  ws.send(JSON.stringify({ id, method, params }));
});
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const evaluate = async (expr) => {
  const r = await send('Runtime.evaluate', { expression: expr, returnByValue: true, awaitPromise: true });
  if (r.exceptionDetails) throw new Error('eval failed: ' + expr + ' :: ' + JSON.stringify(r.exceptionDetails));
  return r.result.value;
};
const key = async (k, code, vk, text) => {
  await send('Input.dispatchKeyEvent', { type: 'keyDown', key: k, code, windowsVirtualKeyCode: vk, text });
  await send('Input.dispatchKeyEvent', { type: 'keyUp', key: k, code, windowsVirtualKeyCode: vk });
  await sleep(150);
};
/** Wait until the viewer has booted after a page load: bootPromise exists
    from DOMContentLoaded on and settles once the graph is indexed (remote mode
    fetches it first). A boot that ends in a message fails the step. */
const booted = async () => {
  for (let i = 0; i < 150; i++) {
    const ready = await send('Runtime.evaluate', {
      expression: "document.readyState === 'complete' && typeof bootPromise !== 'undefined' && bootPromise !== null",
      returnByValue: true }).catch(() => null);
    if (ready && ready.result && ready.result.value === true) {
      const ok = await send('Runtime.evaluate', { expression: 'bootPromise', awaitPromise: true, returnByValue: true });
      if (!ok.result || ok.result.value !== true) {
        throw new Error('viewer did not boot: ' + (await evaluate("document.getElementById('loading').textContent")));
      }
      await sleep(500);
      return;
    }
    await sleep(200);
  }
  throw new Error('viewer did not boot');
};
const ESC = ['Escape', 'Escape', 27, undefined];
const snapshot = () => evaluate(`JSON.stringify({
  nav: navSubset(viewerState),
  hash: location.hash,
  panel: document.getElementById('selectedInfo').style.display,
  crumbs: Array.from(document.querySelectorAll('#breadcrumb > button, #breadcrumb > span:not(.breadcrumb-sep)')).map(e => e.tagName + ':' + e.textContent),
  back: document.getElementById('navHistoryBack').disabled,
  fwd: document.getElementById('navHistoryForward').disabled,
  help: !document.getElementById('helpOverlay').hidden,
  active: document.activeElement && document.activeElement.id,
  search: document.getElementById('searchInput').value,
  path: document.getElementById('pathPanel').textContent
})`).then(JSON.parse);

let failures = 0;
const check = (name, ok, detail) => {
  console.log((ok ? 'ok   ' : 'FAIL ') + name + (ok ? '' : '  ' + JSON.stringify(detail)));
  if (!ok) failures += 1;
};

try {
  await send('Page.enable');
  await send('Runtime.enable');
  await send('Network.enable');

  // Pick a cross-community edge from the loaded page itself.
  await send('Page.navigate', { url });
  await booted();
  const pick = JSON.parse(await evaluate(`JSON.stringify((function(){
    for (const e of allEdges) {
      const a = nodeCommMap[e.from], b = nodeCommMap[e.to];
      if (a !== undefined && b !== undefined && a !== b && communityExists(a) && communityExists(b)) return { a: e.from, b: e.to, ca: a, cb: b };
    }
    return null; })())`));
  if (!pick) throw new Error('the graph has no edge between two communities');

  // 1. Deep link restores position (fresh load of the hash).
  const deep = `#d=community&c=${pick.ca}&n=${encodeURIComponent(pick.a)}&h=2`;
  await send('Page.navigate', { url: 'about:blank' });
  await sleep(300);
  requests.length = 0;
  const t0 = Date.now();
  await send('Page.navigate', { url: url + deep });
  await booted();
  await send('HeapProfiler.collectGarbage').catch(() => null);
  const heap = await evaluate('performance.memory ? performance.memory.usedJSHeapSize : null');
  const nodes = await evaluate('allNodes.length');
  console.log(`info boot ${Date.now() - t0} ms (incl. 500 ms settle), ${nodes} nodes, JS heap ${heap === null ? '?' : Math.round(heap / 1048576) + ' MiB'} after GC`);
  let s = await snapshot();
  check('deep link restores community + node + open panel',
        s.nav.depth === 'Community' && s.nav.selection === pick.ca && s.nav.node === pick.a && s.panel === 'block', s);
  check('breadcrumb shows three segments after restore',
        s.crumbs.length === 3 && s.crumbs[0] === 'BUTTON:Overview' && s.crumbs[1].startsWith('BUTTON:') && s.crumbs[2].startsWith('SPAN:'), s.crumbs);
  check('back control disabled on a fresh load', s.back === true, s);
  if (url.startsWith('file:')) {
    const remote = requests.filter((r) => !r.startsWith('file:') && !r.startsWith('data:'));
    check('file://: no network request', remote.length === 0, remote);
  }

  // 2. Breadcrumb ancestor click, Back, Forward.
  await evaluate(`document.querySelector('#breadcrumb .breadcrumb-link[data-crumb="1"]').click()`);
  await sleep(300);
  s = await snapshot();
  check('community segment closes the panel', s.nav.node === null && s.nav.selection === pick.ca && s.panel === 'none', s);
  check('back control enabled after a navigation', s.back === false, s);
  await evaluate('history.back()');
  await sleep(500);
  s = await snapshot();
  check('browser Back returns to the node', s.nav.node === pick.a && s.panel === 'block', s);
  await evaluate('history.forward()');
  await sleep(500);
  s = await snapshot();
  check('browser Forward replays the step', s.nav.node === null && s.nav.selection === pick.ca, s);

  // 3. Facet toggles replace the current entry.
  const histBefore = await evaluate('history.length');
  await evaluate(`dispatch('TOGGLE_FACET', 'ft:0'); dispatch('TOGGLE_FACET', 'ft:1'); dispatch('SET_HOPS', 3); dispatch('TOGGLE_FACET', 'ft:1')`);
  await sleep(300);
  check('facet toggles add no history entry', (await evaluate('history.length')) === histBefore, histBefore);
  check('facets are in the address', (await snapshot()).hash.includes('f=ft:0'), await snapshot());

  // 4. Keyboard: '/' focuses search without typing, bound keys type in the field, Escape walks up.
  await evaluate(`document.activeElement && document.activeElement.blur && document.activeElement.blur()`);
  await key('/', 'Slash', 191, '/');
  s = await snapshot();
  check('/ focuses the search input, nothing typed', s.active === 'searchInput' && s.search === '', s);
  const navTyping = JSON.stringify(s.nav);
  await key('f', 'KeyF', 70, 'f');
  await key('?', 'Slash', 191, '?');
  s = await snapshot();
  check('bound keys are typed in the search field', s.search === 'f?' && !s.help && JSON.stringify(s.nav) === navTyping, s);
  await key(...ESC);
  s = await snapshot();
  check('Escape clears the field first', s.search === '' && JSON.stringify(s.nav) === navTyping, s);
  await evaluate(`document.activeElement.blur()`);
  await evaluate(`dispatch('SET_NODE', ${JSON.stringify(pick.a)})`);
  await sleep(300);
  await key(...ESC);
  s = await snapshot();
  check('Escape closes the panel', s.nav.node === null && s.nav.depth === 'Community' && s.panel === 'none', s);
  await key(...ESC);
  s = await snapshot();
  check('second Escape goes to the Overview', s.nav.depth === 'Overview', s);
  await key('?', 'Slash', 191, '?');
  s = await snapshot();
  check('? opens the help overlay', s.help === true, s);
  const kbds = await evaluate(`document.querySelectorAll('#helpOverlay kbd').length === SHORTCUTS.length`);
  check('overlay lists every shortcut', kbds === true, kbds);
  await key(...ESC);
  s = await snapshot();
  check('Escape closes only the overlay', s.help === false && s.nav.depth === 'Overview', s);

  // 5. On-screen back button.
  await evaluate(`document.getElementById('navHistoryBack').click()`);
  await sleep(500);
  s = await snapshot();
  check('on-screen back steps back', s.nav.depth === 'Community', s);

  // 6. Path across communities.
  await evaluate(`navigateTo({ depth: 'Community', selection: ${pick.ca}, node: ${JSON.stringify(pick.a)} })`);
  await sleep(800);
  const navBefore = JSON.stringify((await snapshot()).nav);
  await evaluate(`document.querySelector('#pathPanel .path-btn[data-path="from"]').click()`);
  await evaluate(`dispatch('SET_NODE', ${JSON.stringify(pick.b)})`);
  await sleep(800);
  await evaluate(`document.querySelector('#pathPanel .path-btn[data-path="to"]').click()`);
  await sleep(500);
  s = await snapshot();
  check('path found across communities (1 hop)', /1 hop:/.test(s.path), s.path);
  await evaluate(`history.back()`);
  await sleep(800);
  check('Back after the path lands on the start node', (await snapshot()).nav.node === pick.a, await snapshot());
  await evaluate(`document.querySelector('#pathPanel .path-clear').click()`);
  await sleep(300);
  s = await snapshot();
  check('clear path restores the position', JSON.stringify(s.nav) === navBefore && !/hops?:/.test(s.path), s);

  // 7. Reload keeps the position (hash wins).
  await send('Page.reload');
  await sleep(300);
  await booted();
  s = await snapshot();
  check('reload restores the position', JSON.stringify(s.nav) === navBefore, s);

  check('no uncaught exception', exceptions.length === 0, exceptions.map((e) => e.exception && e.exception.description));
} catch (e) {
  console.error('FAIL', e.message);
  failures += 1;
} finally {
  ws.close();
  cleanup();
}
process.exit(failures ? 1 : 0);
