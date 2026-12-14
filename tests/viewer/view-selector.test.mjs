// View selector (json-graph-web-view) and the viewer's payload replacement,
// on the viewer-navigation harness. Run with .scripts/viewer-check.sh
// (node --test tests/viewer/*.test.mjs).

import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
import { loadViewer, plain } from './harness.mjs';

const require = createRequire(import.meta.url);
const __dirname = path.dirname(fileURLToPath(import.meta.url));
const sel = require('../../assets/viewer/view-selector.js');

const view = {
  id: 'auth',
  title: 'Auth',
  nodes: [
    { id: 'Login', label: 'Login form', group: 'ui', source_file: 'src/login.ts' },
    { id: 'Session', label: 'Session' },
    { id: 'Store', label: 'Store', kind: 'Module' }
  ],
  edges: [
    { from: 'Login', to: 'Session', relation: 'creates' },
    { from: 'Session', to: 'Store', relation: 'related' }
  ]
};

const pipeline = {
  strings: ['a', 'b'], files: ['f'], kinds: ['k'], relations: ['calls'],
  nodes: [
    { label: 'a', file_idx: 0, line: 1, community_id: 0, degree: 1, is_bridge: false, kind_idx: 0, file_type: 0 },
    { label: 'b', file_idx: 0, line: 2, community_id: 0, degree: 1, is_bridge: false, kind_idx: 0, file_type: 0 }
  ],
  edges: [[0, 1, 0]],
  aggregates: [{ id: 0, label: 'C0', color: '#ffffff', member_count: 2, cohesion: 1 }]
};

const ids = (g) => plain(g.allNodes.map((n) => n.id));

test('viewToPayload interns ids, files, kinds and relations', () => {
  const p = sel.viewToPayload(view);
  assert.deepEqual(p.strings, ['Login', 'Session', 'Store']);
  assert.deepEqual(p.aggregates, []);
  assert.deepEqual(p.relations, ['creates', 'related']);
  assert.deepEqual(p.edges, [[0, 1, 0], [1, 2, 1]]);
  assert.equal(p.nodes[0].label, 'Login form');
  assert.equal(p.files[p.nodes[0].file_idx], 'src/login.ts');
  assert.equal(p.files[p.nodes[1].file_idx], '');
  // group is shown as kind; kind is used when there is no group
  assert.equal(p.kinds[p.nodes[0].kind_idx], 'ui');
  assert.equal(p.kinds[p.nodes[2].kind_idx], 'Module');
  assert.deepEqual(p.nodes.map(n => n.degree), [1, 2, 1]);
});

test('catalog entries: pipeline first, invalid entries disabled, text kept literal', () => {
  const entries = sel.selectorEntries({
    views: [
      { id: 'a', title: 'Alpha', nodes: 3, edges: 2, valid: true, source: 'views/a.json' },
      { id: 'broken', title: 'broken', valid: false, error: 'the file is not valid JSON' },
      { id: 'x', title: '<img src=x onerror=alert(1)>', nodes: 1, edges: 0, valid: true }
    ]
  });
  assert.equal(entries[0].value, '');
  assert.equal(entries[1].text, 'Alpha (3 nodes, 2 edges)');
  assert.equal(entries[2].disabled, true);
  assert.equal(entries[2].title, 'the file is not valid JSON');
  assert.equal(entries[3].text, '<img src=x onerror=alert(1)> (1 nodes, 0 edges)');
});

test('catalog entries without counts carry no counts', () => {
  const entries = sel.selectorEntries({ views: [{ id: 'a', title: 'Alpha', valid: true }] });
  assert.equal(entries[1].text, 'Alpha');
});

test('selector is inert on file:// and on a non-catalog body', () => {
  assert.equal(sel.canQueryCatalog({ protocol: 'file:' }), false);
  assert.equal(sel.canQueryCatalog({ protocol: 'http:' }), true);
  assert.equal(sel.canQueryCatalog({ protocol: 'https:' }), true);
  assert.equal(sel.isCatalog(null), false);
  assert.equal(sel.isCatalog({ error: 'Not found' }), false);
  assert.equal(sel.isCatalog({ views: [] }), true);
});

test('viewToPayload expands back to the view through the viewer expansion', () => {
  const { g } = loadViewer({ payload: sel.viewToPayload(view) });
  assert.deepEqual(ids(g), ['Login', 'Session', 'Store']);
  assert.deepEqual(plain(g.allEdges.map((e) => [e.from, e.to, e.relation])),
    [['Login', 'Session', 'creates'], ['Session', 'Store', 'related']]);
});

test('viewToPayload keeps node titles and edge labels', () => {
  const p = sel.viewToPayload({ id: 'v', nodes: [{ id: 'a', title: 'tip' }, { id: 'b' }],
                                edges: [{ from: 'a', to: 'b', relation: 'r', label: 'lbl' }] });
  assert.equal(p.nodes[0].title, 'tip');
  assert.deepEqual(p.edge_labels, ['lbl']);
  const { g } = loadViewer({ payload: p });
  assert.equal(g.allEdges[0].label, 'lbl');
  assert.equal(g.allNodes[0].view_title, 'tip');
});

test('ids named like Object.prototype members are plain keys', () => {
  const v = { id: 'p', nodes: [{ id: 'constructor' }, { id: '__proto__' }, { id: 'toString' }],
              edges: [{ from: 'constructor', to: '__proto__' }, { from: '__proto__', to: 'toString' }] };
  const p = sel.viewToPayload(v);
  assert.deepEqual(p.strings, ['constructor', '__proto__', 'toString']);
  assert.deepEqual(p.edges.map((e) => [e[0], e[1]]), [[0, 1], [1, 2]]);
  assert.deepEqual(p.nodes.map((n) => n.degree), [1, 2, 1]);
  const { g } = loadViewer({ payload: p });
  assert.deepEqual(plain(g.adjMap['__proto__']), ['constructor', 'toString']);
  assert.deepEqual(plain(g.adjMap['constructor']), ['__proto__']);
  assert.ok(g.nodeById['__proto__']);
});

test('a payload without aggregates starts at Full depth, Overview/Community disabled', () => {
  const v = loadViewer({ payload: sel.viewToPayload(view) });
  assert.equal(v.g.viewerState.depth, 'Full');
  assert.equal(v.g.window.graphosViewer.hasAggregates(), false);
  assert.equal(v.g.window.graphosViewer.supportedDepth('Overview'), 'Full');
  assert.equal(v.g.window.graphosViewer.supportedDepth('Custom'), 'Custom');
});

test('a saved or linked Overview/Community position is downgraded on a flat payload', () => {
  const saved = loadViewer({ payload: sel.viewToPayload(view),
                             session: { depth: 'Overview', selection: null, hops: 2, facets: {} } });
  assert.equal(saved.g.viewerState.depth, 'Full');
  const linked = loadViewer({ payload: sel.viewToPayload(view), hash: '#d=community&n=Login' });
  assert.equal(linked.g.viewerState.depth, 'Full');
  assert.equal(linked.g.viewerState.selection, null);
});

test('the pipeline payload keeps the Overview default', () => {
  const { g } = loadViewer({ payload: pipeline });
  assert.equal(g.viewerState.depth, 'Overview');
  assert.equal(g.window.graphosViewer.hasAggregates(), true);
  assert.equal(g.window.graphosViewer.embeddedPayload(), pipeline);
});

test('pipeline -> view -> pipeline switching: graph, depth, session state and history', () => {
  const v = loadViewer({ payload: pipeline });
  const api = v.g.window.graphosViewer;
  v.g.dispatch('SET_DEPTH', 'Full');
  const savedPipeline = v.store.get('graphos_viewer_state');
  assert.ok(v.g.navIndex > 0, 'a navigation step exists before the switch');

  api.loadPayload(sel.viewToPayload(view), { external: true, title: 'Auth' });
  assert.deepEqual(ids(v.g), ['Login', 'Session', 'Store']);
  assert.equal(v.g.viewerState.depth, 'Full');
  assert.equal(v.g.externalPayloadActive, true);
  assert.equal(v.g.navIndex, 0, 'a new payload starts a new timeline');
  assert.equal(v.window.history.state.gvNav, 0);
  assert.equal(v.window.location.hash, '#' + v.g.encodeHash(v.g.viewerState));
  assert.equal(v.el('headerTitle').textContent, 'Auth');
  v.g.dispatch('SET_HOPS', 4);
  assert.equal(v.store.get('graphos_viewer_state'), savedPipeline, 'a view never overwrites the pipeline session state');

  api.loadPayload(api.embeddedPayload(), { external: false });
  assert.deepEqual(ids(v.g), ['a', 'b']);
  assert.equal(v.g.viewerState.depth, 'Overview');
  assert.equal(v.g.externalPayloadActive, false);
  assert.equal(api.hasAggregates(), true);
});

test('a payload that fails to expand keeps the previous graph', () => {
  const v = loadViewer({ payload: pipeline });
  assert.throws(() => v.g.window.graphosViewer.loadPayload({ strings: [], nodes: 'not an array' }, { external: true }));
  assert.deepEqual(ids(v.g), ['a', 'b']);
  assert.equal(v.g.window.graphosViewer.hasAggregates(), true);
  assert.equal(v.g.externalPayloadActive, false);
});

// Minimal DOM for the selector's browser wiring.
function fakeDom() {
  const els = {};
  function el(id) {
    const e = { id, hidden: true, textContent: '', value: '', children: [], listeners: {},
      appendChild(c) { this.children.push(c); }, removeChild(c) { this.children.splice(this.children.indexOf(c), 1); },
      get firstChild() { return this.children[0] || null; },
      addEventListener(t, f) { this.listeners[t] = f; } };
    els[id] = e;
    return e;
  }
  el('viewSelector'); el('viewSelect'); el('viewSelectError'); el('headerTitle').textContent = 'Graphos Knowledge Graph';
  const stats = { textContent: '2 nodes' };
  return {
    els,
    document: {
      readyState: 'complete',
      getElementById: id => els[id] || null,
      querySelector: q => (q === 'header .stats' ? stats : null),
      createElement: () => ({ value: '', textContent: '', disabled: false, title: '' }),
      addEventListener() {}
    }
  };
}

function response(status, body) {
  return Promise.resolve({ ok: status >= 200 && status < 300, status, json: () => Promise.resolve(body) });
}

const flush = () => new Promise(r => setImmediate(r));

async function selectorContext(routes) {
  const dom = fakeDom();
  const loads = [];
  const ctx = {
    document: dom.document,
    location: { protocol: 'http:' },
    fetch: url => routes(url),
    graphosViewer: {
      loadPayload: (p, m) => loads.push({ p, m }),
      embeddedPayload: () => pipeline
    },
    setImmediate
  };
  ctx.window = ctx;
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(path.join(__dirname, '../../assets/viewer/view-selector.js'), 'utf8'), ctx);
  await flush(); await flush();
  return { dom, loads, ctx };
}

test('selector lists views, renders one, and goes back to the pipeline graph', async () => {
  const { dom, loads } = await selectorContext(url => {
    if (url === 'api/views') return response(200, { views: [{ id: 'auth', title: 'Auth', nodes: 3, edges: 2, valid: true }] });
    if (url === 'api/view?id=auth') return response(200, view);
    return response(404, { error: 'Not found' });
  });
  const select = dom.els.viewSelect;
  assert.equal(dom.els.viewSelector.hidden, false);
  assert.deepEqual(select.children.map(o => o.textContent), ['Pipeline graph (graph.json)', 'Auth (3 nodes, 2 edges)']);
  select.value = 'auth';
  select.listeners.change();
  await flush(); await flush(); await flush();
  assert.equal(loads.length, 1);
  assert.equal(loads[0].m.title, 'Auth');
  assert.equal(loads[0].m.external, true);
  assert.deepEqual([...loads[0].p.strings], ['Login', 'Session', 'Store']);
  select.value = '';
  select.listeners.change();
  assert.equal(loads.length, 2);
  assert.equal(loads[1].p, pipeline);
  assert.equal(loads[1].m.title, 'Graphos Knowledge Graph');
  assert.equal(loads[1].m.external, false);
});

test('a failed view fetch shows the error and reverts the selection', async () => {
  const { dom, loads } = await selectorContext(url => {
    if (url === 'api/views') return response(200, { views: [{ id: 'bad', title: 'bad', nodes: 1, edges: 0, valid: true }] });
    return response(422, { error: 'edges[0].to names the unknown node "ghost"', id: 'bad' });
  });
  const select = dom.els.viewSelect;
  select.value = 'bad';
  select.listeners.change();
  await flush(); await flush(); await flush();
  assert.equal(loads.length, 0);
  assert.equal(select.value, '');
  assert.match(dom.els.viewSelectError.textContent, /unknown node "ghost"/);
});

test('selector stays hidden without views or without the API', async () => {
  for (const routes of [() => response(200, { views: [] }), () => response(404, 'Not found'), () => Promise.reject(new Error('down'))]) {
    const { dom } = await selectorContext(routes);
    assert.equal(dom.els.viewSelector.hidden, true);
  }
});
