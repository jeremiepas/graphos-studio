// viewer-remote-boot: a remote-mode graph.html (no inline payload; Graphos
// writes the marker `null` and names the payload endpoint in
// <meta name="graphos-payload-api">) boots from graphos serve, and says what
// to do instead of throwing when it cannot.

import test from 'node:test';
import assert from 'node:assert/strict';
import { loadViewer, fixturePayload, plain } from './harness.mjs';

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
  assert.deepEqual(v.fetchCalls, ['api/payload']);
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
  assert.deepEqual(named.fetchCalls, ['graphs/x/api/payload']);
  const b = answering(fixturePayload());
  const unnamed = remote({ fetch: b.impl, metas: {} });
  await unnamed.booted();
  assert.deepEqual(unnamed.fetchCalls, ['api/payload']);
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

test('remote mode: an error without a JSON body names the status', async () => {
  const { impl } = answering(undefined, 404);
  const v = remote({ fetch: impl });
  assert.equal(await v.booted(), false);
  assert.match(v.el('loading').textContent, /HTTP 404/);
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

test('no viewer global keeps the fetched payload or its arrays after boot', async () => {
  const payload = fixturePayload();
  const { impl } = answering(payload);
  const v = remote({ fetch: impl });
  await v.booted();
  const held = new Set([payload, payload.nodes, payload.edges]);
  const leaks = Object.keys(v.g).filter((k) => held.has(v.g[k]));
  assert.deepEqual(leaks, []);
  // the expanded nodes share the payload's id strings rather than copying them
  assert.equal(v.g.allNodes.length, payload.strings.length);
});
