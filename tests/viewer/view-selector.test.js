// Unit tests of the view selector and of the viewer's flat degradation
// (json-graph-web-view). Run with: node --test tests/viewer/*.test.js
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const sel = require('../../assets/viewer/view-selector.js');
const VIEWER = path.join(__dirname, '../../assets/viewer/viewer.js');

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

test('viewToPayload expands back to the view through the viewer expansion', () => {
  const ctx = viewerContext(sel.viewToPayload(view));
  assert.deepEqual(ctx.allNodes.map(n => n.id), ['Login', 'Session', 'Store']);
  assert.deepEqual(ctx.allEdges.map(e => [e.from, e.to, e.relation]),
    [['Login', 'Session', 'creates'], ['Session', 'Store', 'related']]);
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

test('viewToPayload keeps node titles and edge labels', () => {
  const p = sel.viewToPayload({ id: 'v', nodes: [{ id: 'a', title: 'tip' }, { id: 'b' }],
                                edges: [{ from: 'a', to: 'b', relation: 'r', label: 'lbl' }] });
  assert.equal(p.nodes[0].title, 'tip');
  assert.deepEqual(p.edge_labels, ['lbl']);
  const ctx = viewerContext(p);
  assert.equal(ctx.allEdges[0].label, 'lbl');
});

test('ids named like Object.prototype members are plain keys', () => {
  const v = { id: 'p', nodes: [{ id: 'constructor' }, { id: '__proto__' }, { id: 'toString' }],
              edges: [{ from: 'constructor', to: '__proto__' }, { from: '__proto__', to: 'toString' }] };
  const p = sel.viewToPayload(v);
  assert.deepEqual(p.strings, ['constructor', '__proto__', 'toString']);
  assert.deepEqual(p.edges.map(e => [e[0], e[1]]), [[0, 1], [1, 2]]);
  assert.deepEqual(p.nodes.map(n => n.degree), [1, 2, 1]);
  const ctx = viewerContext(p);
  vm.runInContext('this.adj = adjMap;', ctx);
  assert.deepEqual(Array.from(ctx.adj['__proto__']), ['constructor', 'toString']);
  assert.deepEqual(Array.from(ctx.adj['constructor']), ['__proto__']);
});

test('selector is inert on file:// and on a non-catalog body', () => {
  assert.equal(sel.canQueryCatalog({ protocol: 'file:' }), false);
  assert.equal(sel.canQueryCatalog({ protocol: 'http:' }), true);
  assert.equal(sel.canQueryCatalog({ protocol: 'https:' }), true);
  assert.equal(sel.isCatalog(null), false);
  assert.equal(sel.isCatalog({ error: 'Not found' }), false);
  assert.equal(sel.isCatalog({ views: [] }), true);
});

// Load viewer.js in a sandbox with a given embedded payload.
function viewerContext(payload, saved) {
  const store = saved ? { graphos_viewer_state: JSON.stringify(saved) } : {};
  const ctx = {
    _payloadData: payload,
    sessionStorage: { getItem: k => store[k] || null, setItem: (k, v) => { store[k] = v; } },
    document: { addEventListener() {}, getElementById() { return null; }, querySelector() { return null; } },
    window: {},
    console
  };
  vm.createContext(ctx);
  vm.runInContext(fs.readFileSync(VIEWER, 'utf8'), ctx, { filename: 'viewer.js' });
  // const/let/function declarations are script-scoped; expose what we test
  vm.runInContext('this.allNodes = allNodes; this.allEdges = allEdges; this.state = viewerState;', ctx);
  return ctx;
}

const pipeline = {
  strings: ['a', 'b'], files: ['f'], kinds: ['k'], relations: ['calls'],
  nodes: [
    { label: 'a', file_idx: 0, line: 1, community_id: 0, degree: 1, is_bridge: false, kind_idx: 0, file_type: 0 },
    { label: 'b', file_idx: 0, line: 2, community_id: 0, degree: 1, is_bridge: false, kind_idx: 0, file_type: 0 }
  ],
  edges: [[0, 1, 0]],
  aggregates: [{ id: 0, label: 'C0', color: '#fff', member_count: 2, cohesion: 1 }]
};

test('a payload without aggregates starts at Full depth', () => {
  const ctx = viewerContext(sel.viewToPayload(view));
  assert.equal(ctx.state.depth, 'Full');
  assert.equal(ctx.window.graphosViewer.hasAggregates(), false);
  assert.equal(ctx.window.graphosViewer.supportedDepth('Overview'), 'Full');
  assert.equal(ctx.window.graphosViewer.supportedDepth('Custom'), 'Custom');
});

test('a saved Overview state is downgraded when the payload has no aggregates', () => {
  const ctx = viewerContext(sel.viewToPayload(view), { depth: 'Overview', selection: null, hops: 2, facets: {} });
  assert.equal(ctx.state.depth, 'Full');
});

test('the pipeline payload keeps the Overview default', () => {
  const ctx = viewerContext(pipeline);
  assert.equal(ctx.state.depth, 'Overview');
  assert.equal(ctx.window.graphosViewer.hasAggregates(), true);
  assert.equal(ctx.window.graphosViewer.embeddedPayload(), pipeline);
});

// loadPayload with rendering stubbed out: state and indexes only.
function viewerWithStubRender(payload, store) {
  const ctx = viewerContext(payload);
  if (store) ctx.sessionStorage = store;
  vm.runInContext('var __renders = 0; render = function () { __renders++; };', ctx);
  vm.runInContext('this.peek = function () { return { depth: viewerState.depth, nodes: allNodes.map(function (n) { return n.id; }), agg: hasAggregates(), ext: externalPayloadActive, renders: __renders }; };', ctx);
  return ctx;
}

test('pipeline -> view -> pipeline switching restores the pipeline graph', () => {
  const ctx = viewerWithStubRender(pipeline);
  vm.runInContext('sessionStorage = { getItem: function () { return null; }, setItem: function (k, v) { this.w.push(v); }, w: [] };', ctx);
  const api = ctx.window.graphosViewer;
  api.loadPayload(sel.viewToPayload(view), { external: true, title: 'Auth' });
  let st = ctx.peek();
  assert.deepEqual(st.nodes, ['Login', 'Session', 'Store']);
  assert.equal(st.depth, 'Full');
  assert.equal(st.ext, true);
  assert.equal(vm.runInContext('sessionStorage.w.length', ctx), 0, 'view state is not saved');
  api.loadPayload(api.embeddedPayload(), { external: false });
  st = ctx.peek();
  assert.deepEqual(st.nodes, ['a', 'b']);
  assert.equal(st.depth, 'Overview');
  assert.equal(st.agg, true);
  assert.equal(st.ext, false);
  assert.equal(st.renders, 2);
});

test('a payload that fails to expand keeps the previous graph', () => {
  const ctx = viewerWithStubRender(pipeline);
  assert.throws(() => ctx.window.graphosViewer.loadPayload({ strings: [], nodes: 'not an array' }, { external: true }));
  const st = ctx.peek();
  assert.deepEqual(st.nodes, ['a', 'b']);
  assert.equal(st.agg, true);
  assert.equal(st.ext, false);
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
