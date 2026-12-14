// Unit tests of the view selector and of the viewer's flat degradation
// (json-graph-web-view). Run with: node --test tests/viewer/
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
