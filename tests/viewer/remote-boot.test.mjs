// viewer-remote-boot: a remote-mode graph.html (no inline payload; Graphos
// writes the marker `null` and names the payload endpoint in
// <meta name="graphos-payload-api">) boots from graphos serve, and says what
// to do instead of throwing when it cannot.

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { loadViewer, fixturePayload, plain } from './harness.mjs';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const sel = require('../../assets/viewer/view-selector.js');
const view = {
  id: 'auth', title: 'Auth',
  nodes: [{ id: 'Login', label: 'Login form' }, { id: 'Session', label: 'Session' }],
  edges: [{ from: 'Login', to: 'Session', relation: 'creates' }]
};
const viewPayload = () => sel.viewToPayload(view);
const viewMeta = { viewId: 'auth', external: true, title: 'Auth', stats: '2 nodes, 1 edge (view auth)' };
const tick = () => new Promise((r) => setImmediate(r));
const ids = (g) => plain(g.allNodes.map((n) => n.id));

const REMOTE_METAS = {
  'graphos-data-mode': 'remote',
  'graphos-slice-api': 'api/slice/overview',
  'graphos-payload-api': 'api/payload'
};

/** A fetch that answers `body` with `status`, counting json() parses. */
function answering(body, status = 200) {
  const calls = { json: 0, init: [] };
  const impl = (url, init) => {
    calls.init.push(init);
    return Promise.resolve({
      ok: status >= 200 && status < 300,
      status,
      json: () => { calls.json += 1; return body === undefined ? Promise.reject(new SyntaxError('not JSON')) : Promise.resolve(body); }
    });
  };
  return { impl, calls };
}

const remote = (opts = {}) => loadViewer(Object.assign({ payload: null, protocol: 'http:', metas: REMOTE_METAS }, opts));

test('remote mode boots from the payload the document names, fetched and parsed once', async () => {
  const { impl, calls } = answering(fixturePayload());
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), true);
  assert.deepEqual(v.fetchCalls, ['http://127.0.0.1:8080/api/payload']);
  assert.equal(calls.json, 1);
  assert.equal(calls.init[0].credentials, 'same-origin');
  assert.equal(v.g.allNodes.length, 7);
  assert.equal(v.nav().depth, 'Overview');
  assert.ok(v.network(), 'the overview is drawn');
  assert.equal(v.el('loading').style.display, 'none');
  // navigation works as in embedded mode
  v.g.navigateTo({ depth: 'Community', selection: 483, node: 'mod_Auth' });
  assert.equal(v.el('selectedLabel').textContent, 'mod_Auth');
  assert.deepEqual(plain(v.g.shortestPath('mod_Auth', 'doc_readme')).length, 4);
});

test('remote mode restores a deep link once the data has arrived', async () => {
  const { impl } = answering(fixturePayload());
  const v = remote({ fetch: impl, hash: '#d=community&c=483&n=mod_Auth&h=2&f=ft:0' });
  assert.equal(await v.booted(), true);
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 2, facets: ['ft:0'] });
  assert.equal(v.el('selectedInfo').style.display, 'block');
  assert.match(v.el('breadcrumb').innerHTML, /mod_Auth/);
  assert.equal(v.window.location.hash, '#d=community&c=483&n=mod_Auth&h=2&f=ft:0');
});

test('the payload URL comes from the meta, api/payload without one', async () => {
  const a = answering(fixturePayload());
  const named = remote({ fetch: a.impl, metas: { 'graphos-payload-api': 'graphs/x/api/payload' } });
  await named.booted();
  assert.deepEqual(named.fetchCalls, ['http://127.0.0.1:8080/graphs/x/api/payload']);
  const b = answering(fixturePayload());
  const unnamed = remote({ fetch: b.impl, metas: {} });
  await unnamed.booted();
  assert.deepEqual(unnamed.fetchCalls, ['http://127.0.0.1:8080/api/payload']);
});

test('file:// in remote mode: a clear message, no request, no exception', async () => {
  const v = remote({ protocol: 'file:', fetch: () => { throw new Error('must not fetch'); } });
  assert.equal(await v.booted(), false);
  assert.deepEqual(v.fetchCalls, []);
  const msg = v.el('loading').textContent;
  assert.match(msg, /graphos serve/);
  assert.match(msg, /cannot be opened as a file/);
  assert.ok(v.el('loading').classList.contains('boot-error'));
  assert.equal(v.network(), null, 'nothing drawn');
  assert.equal(v.window.entries.length, 1, 'the address is left alone');
});

test('remote mode: graphos serve unreachable', async () => {
  const v = remote({ fetch: () => Promise.reject(new TypeError('Failed to fetch')) });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /Could not reach graphos serve/);
  assert.match(v.el('loading').textContent, /--no-api/);
});

test('remote mode: a refusal explains itself (413 above the serve cap)', async () => {
  const { impl } = answering({ error: 'graph too large for the static viewer', estimated_bytes: 9e8, cap_bytes: 268435456,
                               hint: 'open this graph in graphos-studio, which loads it slice by slice' }, 413);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  const msg = v.el('loading').textContent;
  assert.match(msg, /graph too large for the static viewer/);
  assert.match(msg, /graphos-studio/);
});

test('remote mode: 404 names the missing endpoint and the --no-api hint', async () => {
  const { impl } = answering(undefined, 404);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /HTTP 404/);
  assert.match(v.el('loading').textContent, /--no-api/);
});

test('remote mode: another error without a JSON body names the status', async () => {
  const { impl } = answering(undefined, 502);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /HTTP 502/);
});

test('remote mode: a body that is not JSON gives a readable message', async () => {
  const { impl } = answering(undefined, 200);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /not JSON/);
  assert.doesNotMatch(v.el('loading').textContent, /SyntaxError/);
});

test('remote mode: a payload URL on another origin is refused without a request', async () => {
  const v = remote({ fetch: () => { throw new Error('must not fetch'); },
                     metas: { 'graphos-payload-api': 'https://evil.example/api/payload' } });
  assert.equal(await v.booted(), false);
  assert.deepEqual(v.fetchCalls, []);
  assert.match(v.el('loading').textContent, /another origin/);
});

test('a payload that makes the first render throw shows a message instead of an unhandled rejection', async () => {
  const bad = JSON.parse(JSON.stringify(fixturePayload()));   // fixtures share objects
  bad.aggregates[0].cohesion = 'not a number';   // the Overview calls cohesion.toFixed
  const { impl } = answering(bad);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /could not be displayed/);
  assert.ok(v.el('loading').classList.contains('boot-error'));
  // an embedded document that fails the same way says so too
  const e = loadViewer({ payload: bad, protocol: 'http:' });
  assert.equal(await e.booted(), false);
  assert.match(e.el('loading').textContent, /could not be displayed/);
});

test('remote mode: an answer that is not a payload is refused', async () => {
  for (const body of [{ nodes: [] }, { strings: ['a'], nodes: [], edges: [], files: [], kinds: [], relations: [] }, [], null]) {
    const { impl } = answering(body);
    const v = remote({ fetch: impl });
    assert.equal(await v.booted(), false, JSON.stringify(body));
    assert.match(v.el('loading').textContent, /not a graph payload/);
  }
});

test('embedded mode boots at once and makes no request', async () => {
  const v = loadViewer({ protocol: 'http:', fetch: () => { throw new Error('must not fetch'); } });
  assert.ok(v.network(), 'drawn synchronously at DOMContentLoaded');
  assert.equal(await v.booted(), true);
  assert.deepEqual(v.fetchCalls, []);
});

test('the fetched payload is kept once, as the pipeline payload, and nothing else holds it', async () => {
  // Trade-off (design.md D2): a view can be left for the pipeline graph without
  // refetching it, so the fetched payload stays alive exactly like an inline
  // one does in embedded mode; it is parsed once and referenced once.
  const payload = fixturePayload();
  const { impl, calls } = answering(payload);
  const v = remote({ fetch: impl });
  await v.booted();
  assert.equal(calls.json, 1);
  const held = new Set([payload, payload.nodes, payload.edges]);
  const holders = Object.keys(v.g).filter((k) => held.has(v.g[k]));
  assert.deepEqual(holders, ['pipelinePayload']);
  assert.equal(v.g.graphosViewer ? v.g.graphosViewer.embeddedPayload() : v.g.window.graphosViewer.embeddedPayload(), payload);
});

test('remote boot, open a view, Back: the pipeline graph comes back without a second fetch', async () => {
  const { impl, calls } = answering(fixturePayload());
  const v = remote({ fetch: impl });
  await v.booted();
  const api = v.g.window.graphosViewer;
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  const pipelineHash = v.window.location.hash;
  api.loadPayload(viewPayload(), viewMeta);
  assert.equal(api.currentView(), 'auth');
  assert.deepEqual(ids(v.g), ['v0', 'v1']);
  v.window.history.back();
  assert.equal(api.currentView(), null);
  assert.equal(v.window.location.hash, pipelineHash);
  assert.equal(v.g.allNodes.length, 7, 'the pipeline graph is back');
  assert.equal(v.nav().selection, 483, 'at its position');
  // the selector's "Pipeline graph" entry goes through embeddedPayload()
  api.loadPayload(viewPayload(), viewMeta);
  api.loadPayload(api.embeddedPayload(), { viewId: null, external: false });
  assert.equal(v.g.allNodes.length, 7);
  assert.equal(v.fetchCalls.length, 1);
  assert.equal(calls.json, 1);
});

test('a v= deep link in remote mode waits for the boot, then the view replaces the pipeline graph', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const v = remote({
    hash: '#v=auth&d=full&n=v1&h=3',
    fetch: () => gate.then(() => ({ ok: true, status: 200, json: () => Promise.resolve(fixturePayload()) }))
  });
  const api = v.g.window.graphosViewer;
  let ready = null;
  api.ready().then((ok) => { ready = ok; });
  await tick();
  assert.equal(ready, null, 'not booted while the payload is in flight');
  assert.equal(api.pendingView(), null, 'no pending view is known before the boot');
  release();
  assert.equal(await api.ready(), true);
  assert.equal(api.pendingView(), 'auth', 'the v= address is recorded at boot');
  assert.equal(v.g.allNodes.length, 7, 'the pipeline graph is shown meanwhile');
  assert.equal(v.window.location.hash, '#v=auth&d=full&n=v1&h=3', 'the address is kept while pending');
  api.resolvePendingView({ payload: viewPayload(), meta: viewMeta });
  assert.equal(api.currentView(), 'auth');
  assert.deepEqual([v.g.viewerState.depth, v.g.viewerState.node, v.g.viewerState.hops], ['Full', 'v1', 3]);
  await tick();
  assert.equal(api.currentView(), 'auth', 'nothing from the boot overwrites the view afterwards');
});

// The selector, wired to a viewer whose boot is still running.
async function gatedSelector(bootResult, routes) {
  let release;
  const ready = new Promise((r) => { release = () => r(bootResult); });
  const requests = [];
  const resolved = [];
  const select = { value: '', children: [], listeners: {}, appendChild(c) { this.children.push(c); },
                   removeChild(c) { this.children.splice(this.children.indexOf(c), 1); },
                   get firstChild() { return this.children[0] || null; },
                   addEventListener(t, f) { this.listeners[t] = f; } };
  const els = { viewSelector: { hidden: true }, viewSelect: select, viewSelectError: { textContent: '' } };
  const ctx = {
    document: { readyState: 'complete', getElementById: (id) => els[id] || null, querySelector: () => null,
                createElement: () => ({ value: '', textContent: '', disabled: false, title: '' }), addEventListener() {} },
    location: { protocol: 'http:' },
    fetch: (url) => { requests.push(url); return routes(url); },
    graphosViewer: {
      ready: () => ready,
      pendingView: () => 'auth',
      resolvePendingView: (r) => resolved.push(r),
      loadPayload() {}, embeddedPayload: () => null, currentView: () => null,
      setViewLoader() {}, onPayloadChange() {}
    },
    setImmediate
  };
  ctx.window = ctx;
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '../../assets/viewer/view-selector.js'), 'utf8'), ctx);
  return { release, requests, resolved, els };
}

const okResponse = (body) => Promise.resolve({ ok: true, status: 200, json: () => Promise.resolve(body) });

test('the view selector touches nothing before the boot, then loads the pending view', async () => {
  const s = await gatedSelector(true, (url) => url === 'api/views'
    ? okResponse({ views: [{ id: 'auth', title: 'Auth', nodes: 2, edges: 1, valid: true }] })
    : okResponse(view));
  await tick(); await tick();
  assert.deepEqual(s.requests, [], 'no catalog request before the pipeline graph has booted');
  s.release();
  for (let i = 0; i < 6; i++) await tick();
  assert.deepEqual(s.requests, ['api/views', 'api/view?id=auth']);
  assert.equal(s.resolved.length, 1);
  assert.equal(s.els.viewSelector.hidden, false);
});

test('the view selector stays inert when the boot failed', async () => {
  const s = await gatedSelector(false, () => okResponse({ views: [] }));
  s.release();
  for (let i = 0; i < 4; i++) await tick();
  assert.deepEqual(s.requests, []);
  assert.equal(s.els.viewSelector.hidden, true);
});
