// viewer-boot-retry: a remote boot retries a busy /api/payload (503 +
// Retry-After) a bounded number of times, and graphosViewer.ready() reports
// the real boot outcome whatever the order of the scripts and of their
// DOMContentLoaded listeners.

import test from 'node:test';
import assert from 'node:assert/strict';
import { loadViewer, fixturePayload } from './harness.mjs';

const tick = () => new Promise((r) => setImmediate(r));

const REMOTE_METAS = {
  'graphos-data-mode': 'remote',
  'graphos-payload-api': 'api/payload'
};

const BUSY_BODY = { error: 'another graph payload is being built; retry shortly' };

/** A response as fetch resolves it; `headers` is a name -> value map. */
function response(status, body, headers = {}) {
  const lower = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]));
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: { get: (name) => (name.toLowerCase() in lower ? lower[name.toLowerCase()] : null) },
    json: () => (body === undefined ? Promise.reject(new SyntaxError('not JSON')) : Promise.resolve(body))
  };
}

/** A fetch answering /api/payload with `answers` in turn (the last repeats),
    and the view catalog for the selector. */
function scripted(answers, { views = [] } = {}) {
  let i = 0;
  return (url) => {
    if (/api\/payload$/.test(url)) {
      const a = answers[Math.min(i, answers.length - 1)];
      i += 1;
      return typeof a === 'function' ? a() : Promise.resolve(a);
    }
    if (url === 'api/views') return Promise.resolve(response(200, { views }));
    return Promise.resolve(response(404, { error: 'Not found' }));
  };
}

/** A timer that records each wait and the loading message shown meanwhile,
    then fires on the next turn instead of after the delay. */
function fakeTimer(page) {
  const waits = [];
  const timer = (fn, ms) => {
    waits.push({ ms, message: page.v ? page.v.el('loading').textContent : null });
    setImmediate(fn);
    return 0;
  };
  return { timer, waits };
}

function remote(answers, opts = {}) {
  const page = {};
  const { timer, waits } = fakeTimer(page);
  page.v = loadViewer(Object.assign({
    payload: null, protocol: 'http:', metas: REMOTE_METAS, fetch: scripted(answers, opts), setTimeout: timer
  }, opts.loadOptions || {}));
  return { v: page.v, waits };
}

test('a busy payload (503) is retried after its Retry-After, then the graph boots', async () => {
  const { v, waits } = remote([response(503, BUSY_BODY, { 'Retry-After': '1' }), response(200, fixturePayload())]);
  assert.equal(await v.booted(), true);
  assert.deepEqual(v.fetchCalls, ['http://127.0.0.1:8080/api/payload', 'http://127.0.0.1:8080/api/payload']);
  assert.equal(waits.length, 1);
  assert.equal(waits[0].ms, 1000, 'Retry-After is honoured');
  assert.match(waits[0].message, /building another graph payload/);
  assert.match(waits[0].message, /retrying in 1 s \(retry 1 of 3\)/);
  assert.equal(v.g.allNodes.length, 7);
  assert.equal(v.el('loading').style.display, 'none');
  assert.ok(!v.el('loading').classList.contains('boot-error'));
});

test('a payload still busy after three retries shows the server message', async () => {
  const { v, waits } = remote([response(503, BUSY_BODY, { 'Retry-After': '5' })]);
  assert.equal(await v.booted(), false);
  assert.equal(v.fetchCalls.length, 4, 'the first request and three retries');
  assert.deepEqual(waits.map((w) => w.ms), [5000, 5000, 5000]);
  assert.deepEqual(waits.map((w) => /retry (\d) of 3/.exec(w.message)[1]), ['1', '2', '3']);
  const msg = v.el('loading').textContent;
  assert.equal(msg, 'Could not load the graph from graphos serve: another graph payload is being built; retry shortly.');
  assert.ok(v.el('loading').classList.contains('boot-error'));
  assert.equal(v.network(), null, 'nothing drawn');
});

test('a retry that cannot reach the server says so', async () => {
  const { v } = remote([response(503, BUSY_BODY, { 'Retry-After': '0' }), () => Promise.reject(new TypeError('Failed to fetch'))]);
  assert.equal(await v.booted(), false);
  assert.equal(v.fetchCalls.length, 2);
  assert.match(v.el('loading').textContent, /Could not reach graphos serve/);
});

test('other refusals are not retried', async () => {
  for (const status of [404, 413, 500, 502]) {
    const { v, waits } = remote([response(status, { error: 'refused' }, { 'Retry-After': '1' })]);
    assert.equal(await v.booted(), false, String(status));
    assert.equal(v.fetchCalls.length, 1, String(status));
    assert.equal(waits.length, 0, String(status));
  }
});

test('Retry-After: seconds, HTTP date, absent or unreadable, capped', () => {
  const { g } = loadViewer();
  const after = (value) => g.retryAfterSeconds(response(503, null, value === undefined ? {} : { 'Retry-After': value }));
  assert.equal(after('0'), 0);
  assert.equal(after('7'), 7);
  assert.equal(after(' 2 '), 2);
  assert.equal(after(undefined), 5, 'graphos serve default when absent');
  assert.equal(after('soon'), 5, 'unreadable');
  assert.equal(after('-3'), 5, 'not a delay');
  assert.equal(after('3600'), 30, 'capped');
  assert.equal(after(new Date(Date.now() + 10_000).toUTCString()), 10);
  assert.equal(after(new Date(Date.now() - 60_000).toUTCString()), 0, 'a past date retries at once');
  assert.equal(after(new Date(Date.now() + 3_600_000).toUTCString()), 30, 'a far date is capped');
  assert.equal(g.retryAfterSeconds({ status: 503 }), 5, 'no headers at all');
});

test('ready() is one deferred promise from script load, settled by the boot', async () => {
  let release;
  const gate = new Promise((r) => { release = r; });
  const v = loadViewer({ payload: null, protocol: 'http:', metas: REMOTE_METAS, domContentLoaded: false,
                         fetch: scripted([() => gate.then(() => response(200, fixturePayload()))]) });
  const api = v.window.graphosViewer;
  const early = api.ready();
  assert.equal(early, api.ready(), 'the same promise before and after the boot starts');
  let settled = null;
  early.then((ok) => { settled = ok; });
  await tick();
  assert.equal(settled, null, 'pending before DOMContentLoaded, not false');
  assert.deepEqual(v.fetchCalls, [], 'nothing fetched before DOMContentLoaded');
  v.fireDomContentLoaded();
  assert.equal(api.ready(), early);
  await tick();
  assert.equal(settled, null, 'pending while the payload is in flight');
  release();
  assert.equal(await early, true);
  assert.equal(settled, true);
});

test('ready() settles false when the boot fails', async () => {
  const v = loadViewer({ payload: null, protocol: 'file:', metas: REMOTE_METAS });
  assert.equal(await v.window.graphosViewer.ready(), false);
});

const CATALOG = [{ id: 'auth', title: 'Auth', nodes: 2, edges: 1, valid: true }];

async function settle(v) {
  await v.booted();
  for (let i = 0; i < 6; i++) await tick();
}

test('view selector loaded before viewer.js still becomes active after the boot', async () => {
  // Both scripts listen for DOMContentLoaded; the selector's listener runs first
  // and asks ready() before viewer.js has started its boot.
  const { v } = remote([response(200, fixturePayload())],
    { views: CATALOG, loadOptions: { scriptsBefore: ['view-selector.js'] } });
  await settle(v);
  assert.equal(await v.booted(), true);
  assert.ok(v.fetchCalls.includes('api/views'), 'the selector asked for the catalog');
  assert.equal(v.el('viewSelector').hidden, false);
  assert.deepEqual(v.el('viewSelect').childList.map((o) => o.value), ['', 'auth']);
});

test('view selector started before viewer.js was injected becomes active once it runs', async () => {
  // Both scripts run after DOMContentLoaded (injected): the selector finds no
  // graphosViewer yet and queues its start; viewer.js boots at once and runs it.
  const { v } = remote([response(200, fixturePayload())],
    { views: CATALOG, loadOptions: { scriptsBefore: ['view-selector.js'], readyState: 'complete', domContentLoaded: false } });
  await settle(v);
  assert.equal(await v.booted(), true);
  assert.ok(v.network(), 'viewer.js booted without a DOMContentLoaded event');
  assert.ok(v.fetchCalls.includes('api/views'));
  assert.equal(v.el('viewSelector').hidden, false);
});

test('view selector loaded before a viewer whose boot fails stays inert', async () => {
  const { v } = remote([response(404, undefined)],
    { views: CATALOG, loadOptions: { scriptsBefore: ['view-selector.js'] } });
  await settle(v);
  assert.equal(await v.booted(), false);
  assert.ok(!v.fetchCalls.includes('api/views'));
  assert.equal(v.el('viewSelector').hidden, true);
});
