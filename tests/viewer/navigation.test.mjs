// viewer-navigation checks for assets/viewer/viewer.js (node --test).
// Each block names the spec scenario (Graphos repo,
// openspec/changes/viewer-navigation/specs/viewer-navigation/spec.md) or the
// Lean theorem (openspec/changes/viewer-navigation/lean/) it mirrors.

import test from 'node:test';
import assert from 'node:assert/strict';
import { loadViewer, plain, rendered, viewerSource, viewerCss, fixtureEdges } from './harness.mjs';

const navOf = (g, s) => plain(g.navSubset(s));

// ---------------------------------------------------------------------------
// 1. Hash codec + restore precedence
// ---------------------------------------------------------------------------

test('codec: decode(encode(s)) round-trips every position shape (Codec.decode_encode)', () => {
  const { g } = loadViewer();
  const states = [
    { depth: 'Overview', selection: null, node: null, hops: 2, facets: {} },
    { depth: 'Community', selection: 483, node: null, hops: 2, facets: {} },
    { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 2, facets: {} },
    { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 3, facets: { 'ft:1': true, 'kind:Module': true } },
    { depth: 'Overview', selection: null, node: null, hops: 2, facets: { 'rel:calls': true, 'bridge:yes': true } },
    { depth: 'Full', selection: null, node: 'doc_readme', hops: 2, facets: { 'comm:7': true } },
    { depth: 'Custom', selection: null, node: 'fn_verify', hops: 6, facets: {} },
    { depth: 'Community', selection: -1, node: 'a/b c&d=e,f#g:h%i?jé\u{1F600}', hops: 1, facets: { 'kind:Weird, kind&name': true } }
  ];
  for (const s of states) {
    const hash = g.encodeHash(s);
    assert.ok(!hash.includes('#'), 'no raw # inside the fragment');
    const back = g.decodeHash('#' + hash);
    assert.ok(back, 'decodes: ' + hash);
    assert.deepEqual(navOf(g, back), navOf(g, s), hash);
  }
});

test('codec: searchResults is never encoded', () => {
  const { g } = loadViewer();
  const hash = g.encodeHash({ depth: 'Overview', selection: null, node: null, hops: 2, facets: {},
                              searchResults: [{ id: 'mod_Auth' }] });
  assert.equal(hash, 'd=overview&h=2');
});

test('codec: malformed hashes decode to null and never throw', () => {
  const { g } = loadViewer();
  const bad = ['', '#', '#garbage', '#=x', '#d=nope', '#d=community&c=abc', '#d=community&c=1.5',
               '#d=overview&h=x', '#d=overview&h=-1', '#d=overview&d=full', '#d=overview&f=evil',
               '#d=overview&f=__proto__:x', '#d=community&c=1&n=%E0%A4%A', '#d=full&n=', '#c=483',
               '#d=overview&f=ft:1,%ZZ'];
  for (const h of bad) assert.equal(g.decodeHash(h), null, h);
  for (const v of [null, undefined, 42, {}, []]) assert.equal(g.decodeHash(v), null, String(v));
});

test('codec: unknown keys are ignored (forward compatible)', () => {
  const { g } = loadViewer();
  assert.deepEqual(navOf(g, g.decodeHash('#d=community&c=483&view=other&h=2')),
                   { depth: 'Community', selection: 483, node: null, hops: 2, facets: [] });
});

test('codec: an oversized facet set leaves the URL, depth and selection stay', () => {
  const { g } = loadViewer();
  const facets = {};
  for (let i = 0; i < 400; i++) facets['kind:' + 'K'.repeat(20) + i] = true;
  const s = { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 4, facets };
  const hash = g.encodeHash(s);
  assert.ok(hash.length <= g.HASH_MAX_LENGTH);
  assert.ok(!hash.includes('f='));
  assert.deepEqual(navOf(g, g.decodeHash(hash)),
                   { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 4, facets: [] });
});

test('restore precedence: hash -> sessionStorage -> initial (Codec.restore_*)', () => {
  const { g } = loadViewer();
  const session = { depth: 'Community', selection: 7, node: null, hops: 2, facets: {} };
  // URL state wins over session state
  assert.deepEqual(navOf(g, g.restoreState('#d=community&c=483&n=mod_Auth&h=2', session)).selection, 483);
  // session is the fallback when the hash is empty or malformed
  assert.equal(navOf(g, g.restoreState('', session)).selection, 7);
  assert.equal(navOf(g, g.restoreState('#d=bogus', session)).selection, 7);
  // neither: initial state
  assert.deepEqual(navOf(g, g.restoreState('', null)),
                   { depth: 'Overview', selection: null, node: null, hops: 2, facets: [] });
});

test('restore: stale references degrade to Overview, tuning kept (Codec.restore_valid)', () => {
  const { g } = loadViewer();
  const ghostNode = navOf(g, g.restoreState('#d=community&c=483&n=ghost&h=3&f=ft:1', null));
  assert.deepEqual(ghostNode, { depth: 'Overview', selection: null, node: null, hops: 3, facets: ['ft:1'] });
  const ghostComm = navOf(g, g.restoreState('#d=community&c=999&h=2', null));
  assert.equal(ghostComm.depth, 'Overview');
  // the stale check applies to the session source as well
  assert.equal(navOf(g, g.restoreState('', { depth: 'Community', selection: 999, hops: 2, facets: {} })).depth, 'Overview');
});

test('restore: the legacy session shape (node id held in selection) is migrated', () => {
  const { g } = loadViewer();
  assert.deepEqual(navOf(g, g.restoreState('', { depth: 'Custom', selection: 'fn_verify', hops: 3, facets: {} })),
                   { depth: 'Custom', selection: null, node: 'fn_verify', hops: 3, facets: [] });
});

test('scenario "Deep link restores position" + "Works on file://"', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2&f=ft:0', protocol: 'file:' });
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 2, facets: ['ft:0'] });
  // detail panel open on the node
  assert.equal(v.el('selectedInfo').style.display, 'block');
  assert.equal(v.el('selectedLabel').textContent, 'mod_Auth');
  // the drill-down of 483 with the facet applied: code members only, node selected
  const shown = v.network().data.nodes.getIds().sort();
  assert.deepEqual(shown, ['fn_verify', 'mod_Auth', 'zz_isolated']);
  assert.deepEqual(plain(v.network().selected), ['mod_Auth']);
  // no network request and no extra history entry (no reload)
  assert.equal(v.fetchCalls.length, 0);
  assert.equal(v.window.entries.length, 1);
});

test('scenario "Stale deep link degrades to Overview": no dialog, URL rewritten in place', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=ghost&h=2' });
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.el('selectedInfo').style.display, 'none');
  assert.equal(v.window.location.hash, '#d=overview&h=2');
  assert.equal(v.window.entries.length, 1);
});

test('scenario "URL reflects navigation": the hash reproduces the view in a new tab', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  v.g.dispatch('SET_NODE', 'mod_Auth');
  const hash = v.window.location.hash;
  assert.match(hash, /c=483/);
  assert.match(hash, /n=mod_Auth/);
  const other = loadViewer({ hash });
  assert.deepEqual(other.nav(), v.nav());
});

test('sessionStorage still records the state (fallback source)', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 7, node: null });
  assert.equal(JSON.parse(v.store.get('graphos_viewer_state')).selection, 7);
});

// ---------------------------------------------------------------------------
// 2. History integration
// ---------------------------------------------------------------------------

test('action classes: positions push, tuning replaces (State.Action.isPositionChange)', () => {
  const { g } = loadViewer();
  for (const a of ['SET_DEPTH', 'SET_SELECTION', 'SET_NODE', 'NAVIGATE']) assert.equal(g.historyModeFor(a), 'push', a);
  for (const a of ['SET_HOPS', 'SET_FACETS', 'TOGGLE_FACET']) assert.equal(g.historyModeFor(a), 'replace', a);
});

test('scenario "Back returns to previous position" + "Forward replays a step back"', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  v.g.dispatch('SET_NODE', 'mod_Auth');
  assert.equal(v.el('selectedInfo').style.display, 'block');

  v.window.history.back();
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: null, hops: 2, facets: [] });
  assert.equal(v.el('selectedInfo').style.display, 'none');

  v.window.history.back();
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.window.leftPage, false, 'the page is never unloaded');

  v.window.history.forward();
  v.window.history.forward();
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 2, facets: [] });
  assert.equal(v.el('selectedInfo').style.display, 'block');
  assert.equal(v.el('selectedLabel').textContent, 'mod_Auth');
});

test('scenario "Facet toggles do not pollute history" (History.steps_nonpos_back)', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  const entries = v.window.entries.length;
  ['ft:0', 'kind:Module', 'kind:Function', 'ft:0'].forEach((f) => v.g.dispatch('TOGGLE_FACET', f));
  v.g.dispatch('SET_HOPS', 4);
  assert.equal(v.window.entries.length, entries, 'tuning added no entry');
  assert.deepEqual(v.nav().facets, ['kind:Function', 'kind:Module']);
  assert.match(v.window.location.hash, /f=kind:Function,kind:Module/, 'current entry rewritten in place');
  v.window.history.back();
  assert.equal(v.nav().depth, 'Overview');
});

test('scenario "On-screen controls mirror history"', () => {
  const v = loadViewer();
  assert.equal(v.el('navHistoryBack').disabled, true, 'back disabled on fresh load');
  assert.equal(v.el('navHistoryForward').disabled, true);
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  assert.equal(v.el('navHistoryBack').disabled, false, 'enabled after the first drill-down');
  v.el('navHistoryBack').click();
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.el('navHistoryBack').disabled, true);
  assert.equal(v.el('navHistoryForward').disabled, false);
  v.el('navHistoryForward').click();
  assert.equal(v.nav().selection, 483);
  assert.equal(v.el('navHistoryForward').disabled, true);
});

test('history: a hand-typed hash is applied through the restore path and counted', () => {
  const v = loadViewer();
  v.window.typeHash('#d=community&c=7&h=2');
  assert.equal(v.nav().selection, 7);
  assert.equal(v.el('navHistoryBack').disabled, false);
  v.window.typeHash('#d=community&c=999');  // stale: Overview, URL rewritten in place
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.window.location.hash, '#d=overview&h=2');
  v.window.history.back();
  assert.equal(v.nav().selection, 7);
});

test('history: re-selecting the current position adds no entry', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  const n = v.window.entries.length;
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  assert.equal(v.window.entries.length, n);
});

test('history: a reload restores the index so the controls stay right', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  v.g.navigateTo({ depth: 'Community', selection: 7, node: null });
  v.window.history.back();
  // simulate a reload of the current entry: same hash and history.state, same sessionStorage
  v.g.initHistory();
  assert.equal(v.g.canGoBack(), true);
  assert.equal(v.g.canGoForward(), true);
});

// ---------------------------------------------------------------------------
// 3. Breadcrumb
// ---------------------------------------------------------------------------

test('scenario "Trail reflects drill-down"', () => {
  const { g } = loadViewer();
  const segs = plain(g.breadcrumbSegments({ depth: 'Community', selection: 12, node: 'resolveLoggingConfig', hops: 2, facets: {} }));
  assert.deepEqual(segs.map((s) => s.label), ['Overview', 'Logging', 'resolveLoggingConfig']);
  assert.ok(segs[0].target && segs[1].target, 'first two segments are links');
  assert.equal(segs[2].target, null, 'current segment is not a link');
  // community label falls back to its id
  assert.deepEqual(plain(g.breadcrumbSegments({ depth: 'Community', selection: 7, node: null, hops: 2, facets: {} })).map((s) => s.label),
                   ['Overview', '7']);
  assert.equal(g.breadcrumbSegments(g.initialState()).length, 1);
});

test('breadcrumb: at most three segments, starts at Overview, parent = Escape (Breadcrumb.breadcrumb_escape)', () => {
  const { g } = loadViewer();
  const shapes = [
    { depth: 'Overview', selection: null, node: null },
    { depth: 'Community', selection: 483, node: null },
    { depth: 'Community', selection: 483, node: 'mod_Auth' },
    { depth: 'Full', selection: null, node: null },
    { depth: 'Full', selection: null, node: 'doc_readme' },
    { depth: 'Custom', selection: null, node: 'fn_verify' }
  ].map((p) => Object.assign({ hops: 2, facets: {} }, p));
  for (const s of shapes) {
    const segs = plain(g.breadcrumbSegments(s));
    assert.ok(segs.length >= 1 && segs.length <= 3);
    assert.equal(segs[0].label, 'Overview');
    const up = g.escapeState(s);
    if (segs.length === 1) {
      assert.equal(up, null);
    } else {
      // the parent segment's position (recomputed before the last link is cleared)
      const parent = plain(g.breadcrumbSegments(s))[segs.length - 2].target;
      assert.deepEqual(parent, plain(up), JSON.stringify(s));
    }
  }
});

test('scenario "Clicking an ancestor navigates" and is Back-able', () => {
  const v = loadViewer();
  v.g.navigateTo({ depth: 'Community', selection: 12, node: null });
  v.g.dispatch('SET_NODE', 'resolveLoggingConfig');
  assert.match(v.el('breadcrumb').innerHTML, /Logging/);
  const segs = v.g.breadcrumbSegments(v.g.viewerState);
  v.g.navigateTo(segs[1].target);
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 12, node: null, hops: 2, facets: [] });
  v.window.history.back();
  assert.equal(v.nav().node, 'resolveLoggingConfig');
});

test('scenario "Trail present after deep-link restore"', () => {
  const v = loadViewer({ hash: '#d=community&c=12&n=resolveLoggingConfig&h=2' });
  const html = v.el('breadcrumb').innerHTML;
  assert.equal((html.match(/breadcrumb-link/g) || []).length, 2);
  assert.equal((html.match(/breadcrumb-current/g) || []).length, 1);
  assert.match(html, /Overview[\s\S]*Logging[\s\S]*resolveLoggingConfig/);
});

test('breadcrumb: labels are HTML-escaped', () => {
  const v = loadViewer();
  v.g.commLabel[483] = '<img src=x onerror=1>';
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  assert.ok(!v.el('breadcrumb').innerHTML.includes('<img'));
});

// ---------------------------------------------------------------------------
// 4. Keyboard map + help overlay
// ---------------------------------------------------------------------------

test('scenario "Focus search from anywhere": focus moves, the key is not typed', () => {
  const v = loadViewer();
  const ev = v.key('/');
  assert.equal(ev.defaultPrevented, true, 'default prevented, so "/" is not inserted');
  assert.equal(v.document.activeElement, v.el('searchInput'));
  assert.equal(v.el('searchInput').value, '');
});

test('scenario "Escape walks up the hierarchy" (Breadcrumb.escape_escape)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.key('Escape');
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: null, hops: 2, facets: [] });
  assert.equal(v.el('selectedInfo').style.display, 'none');
  v.key('Escape');
  assert.equal(v.nav().depth, 'Overview');
  // at the Overview Escape changes no position (clears the search highlight)
  const n = v.window.entries.length;
  v.key('Escape');
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.window.entries.length, n);
});

test('scenario "Shortcuts inert while typing" (Keyboard.handleKey_inert_while_typing)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&h=2' });
  const input = v.el('searchInput');
  input.focus();
  const before = v.nav();
  for (const k of ['/', 'f', '?']) {
    const ev = v.key(k, { target: input });
    assert.equal(ev.defaultPrevented, false, k + ' is typed normally');
  }
  assert.equal(v.g.isHelpOpen(), false);
  assert.equal(v.network().fitCalls, 0);
  assert.deepEqual(v.nav(), before);
  // the facet filter and the hop field are text fields too; checkboxes are not
  assert.equal(v.g.isTypingTarget(v.el('facetText')), true);
  assert.equal(v.g.isTypingTarget(v.el('neighborhoodHops')), true);
  assert.equal(v.g.isTypingTarget({ tagName: 'INPUT', type: 'checkbox' }), false);
  assert.equal(v.g.isTypingTarget({ tagName: 'DIV', isContentEditable: true }), true);
});

test('Escape in a field with text clears it first, then walks the hierarchy (Keyboard.escape_clears_input_first)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&h=2' });
  const input = v.el('searchInput');
  input.focus();
  input.value = 'auth';
  const ev = v.key('Escape', { target: input });
  assert.equal(ev.defaultPrevented, true, 'Escape stays active while typing');
  assert.equal(input.value, '');
  assert.equal(v.nav().selection, 483, 'position unchanged');
  v.key('Escape', { target: input });
  assert.equal(v.nav().depth, 'Overview');
});

test('modified keys are left to the browser', () => {
  const v = loadViewer();
  assert.equal(v.key('f', { ctrlKey: true }).defaultPrevented, false);
  assert.equal(v.key('/', { metaKey: true }).defaultPrevented, false);
});

test('fit shortcut fits the graph', () => {
  const v = loadViewer();
  v.key('f');
  assert.equal(v.network().fitCalls, 1);
});

test('scenario "Help overlay lists bindings" (Keyboard.overlay_complete, escape_closes_overlay_first)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.key('?');
  assert.equal(v.g.isHelpOpen(), true);
  const html = v.el('helpOverlay').innerHTML;
  const table = plain(v.g.SHORTCUTS);
  assert.equal((html.match(/<kbd/g) || []).length, table.length);
  for (const sc of table) assert.ok(html.includes(sc.description), sc.description);
  const before = v.nav();
  v.key('Escape');
  assert.equal(v.g.isHelpOpen(), false, 'Escape closes the overlay');
  assert.deepEqual(v.nav(), before, '... and only the overlay');
  // the toolbar button toggles it too
  v.el('navHelp').click();
  assert.equal(v.g.isHelpOpen(), true);
  v.el('navHelp').click();
  assert.equal(v.g.isHelpOpen(), false);
});

test('keyboard: exactly one shortcut table and one document-level keydown handler', () => {
  assert.equal((viewerSource.match(/var SHORTCUTS = \[/g) || []).length, 1);
  assert.equal((viewerSource.match(/addEventListener\('keydown'/g) || []).length, 1);
  assert.match(viewerSource, /document\.addEventListener\('keydown', onDocumentKeydown\)/);
});

// ---------------------------------------------------------------------------
// 5. Shortest path
// ---------------------------------------------------------------------------

const isWalk = (ids) => ids.every((id, i) => i === 0 || fixtureEdges.some(([a, b]) =>
  (a === ids[i - 1] && b === id) || (b === ids[i - 1] && a === id)));

test('path: known 3-hop path, disconnected pair, trivial path (Path.findPath_sound + fixtures)', () => {
  const { g } = loadViewer();
  const p = plain(g.shortestPath('mod_Auth', 'doc_readme'));
  assert.deepEqual(p, ['mod_Auth', 'fn_verify', 'mod_Config', 'doc_readme']);
  assert.ok(isWalk(p));
  // undirected, like `graphos path`
  assert.deepEqual(plain(g.shortestPath('doc_readme', 'mod_Auth')), p.slice().reverse());
  assert.equal(g.shortestPath('mod_Auth', 'zz_isolated'), null);
  assert.deepEqual(plain(g.shortestPath('fn_verify', 'fn_verify')), ['fn_verify']);
  assert.equal(g.shortestPath('mod_Auth', 'ghost'), null);
});

test('scenario "Path found and highlighted" + "Cross-community path is visible"', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.g.setPathEndpoint('from', 'mod_Auth');
  // mark the end in the other community's drill-down
  v.g.navigateTo({ depth: 'Community', selection: 7, node: 'doc_readme' });
  v.g.setPathEndpoint('to', 'doc_readme');
  const ids = v.network().data.nodes.getIds();
  for (const id of ['mod_Auth', 'fn_verify']) assert.ok(ids.includes(id), id + ' from community 483 is drawn');
  const pathEdges = v.network().data.edges.getIds().filter((id) => String(id).startsWith('gv_path_edge_'));
  assert.equal(pathEdges.length, 3);
  assert.match(v.el('pathPanel').innerHTML, /3 hops: mod_Auth → fn_verify → mod_Config → README/);
  // the rest is dimmed: path members highlighted
  const hl = plain(v.g.currentHighlightedNodes.ids);
  assert.deepEqual(hl, ['mod_Auth', 'fn_verify', 'mod_Config', 'doc_readme']);
});

test('path members bypass facet filtering', () => {
  const v = loadViewer({ hash: '#d=community&c=7&n=doc_readme&h=2&f=ft:1' });
  assert.deepEqual(v.network().data.nodes.getIds(), ['doc_readme']);
  v.g.setPathEndpoint('from', 'doc_readme');
  v.g.setPathEndpoint('to', 'mod_Config');
  assert.ok(v.network().data.nodes.getIds().includes('mod_Config'));
});

test('scenario "No path exists": explicit message, highlighting untouched (Path.requestPath_nopath)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.g.highlightSubgraph(['fn_verify']);
  const before = v.g.currentHighlightedNodes;
  const nodesBefore = plain(v.network().data.nodes.get());
  v.g.setPathEndpoint('from', 'mod_Auth');
  v.g.setPathEndpoint('to', 'zz_isolated');
  assert.match(v.el('pathPanel').innerHTML, /No path between/);
  assert.equal(v.g.currentHighlightedNodes, before);
  assert.deepEqual(plain(v.network().data.nodes.get()), nodesBefore);
});

test('scenario "Clearing the path restores the view" (Path.clearPath_setPath)', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2&f=ft:0' });
  const navBefore = v.nav();
  const nodesBefore = rendered(v.network().data.nodes.get());
  const edgesBefore = v.network().data.edges.getIds().length;
  v.g.setPathEndpoint('from', 'mod_Auth');
  v.g.setPathEndpoint('to', 'doc_readme');
  assert.ok(v.network().data.nodes.getIds().length > nodesBefore.length);
  v.g.clearPath();
  assert.deepEqual(v.nav(), navBefore, 'same depth, selection, facets');
  assert.deepEqual(rendered(v.network().data.nodes.get()), nodesBefore, 'same nodes, same colours and sizes');
  assert.equal(v.network().data.edges.getIds().length, edgesBefore);
  assert.equal(v.g.currentHighlightedNodes, null);
  assert.ok(!/hops?:/.test(v.el('pathPanel').innerHTML));
});

test('path: requesting a path changes no history entry and makes no request', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  const n = v.window.entries.length;
  v.g.setPathEndpoint('from', 'mod_Auth');
  v.g.setPathEndpoint('to', 'doc_readme');
  assert.equal(v.window.entries.length, n);
  assert.equal(v.fetchCalls.length, 0);
});

// ---------------------------------------------------------------------------
// Dispatcher details the navigation relies on
// ---------------------------------------------------------------------------

test('selecting a node from the Overview drills into its community', () => {
  const v = loadViewer();
  v.g.focusNode('mod_Config');
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 7, node: 'mod_Config', hops: 2, facets: [] });
});

test('selecting a node inside the shown graph does not re-layout it', () => {
  const v = loadViewer({ hash: '#d=community&c=483&h=2' });
  const net = v.network();
  const data = net.data;
  v.g.dispatch('SET_NODE', 'fn_verify');
  assert.equal(v.network(), net);
  assert.equal(v.network().data, data, 'same datasets');
  assert.deepEqual(plain(net.selected), ['fn_verify']);
});

test('hops are clamped to [1, 6] (State.applyAction_hops_range)', () => {
  const { g } = loadViewer();
  for (const [inp, out] of [[0, 1], [7, 6], [3, 3], ['x', 2]]) {
    assert.equal(g.reduceState(g.initialState(), 'SET_HOPS', inp).hops, out);
  }
});

test('tuning actions never move the position (State.applyAction_nonpos_pos)', () => {
  const { g } = loadViewer();
  const s = { depth: 'Community', selection: 483, node: 'mod_Auth', hops: 2, facets: {}, searchResults: [] };
  for (const [a, p] of [['SET_HOPS', 5], ['TOGGLE_FACET', 'ft:0'], ['SET_FACETS', { 'kind:Module': true }]]) {
    const n = g.reduceState(s, a, p);
    assert.deepEqual([n.depth, n.selection, n.node], [s.depth, s.selection, s.node], a);
  }
});

test('composition badge renders for communities that carry a composition', () => {
  const { g } = loadViewer();
  assert.match(g.compositionBadgeHtml(483), /composition-badge/);
  assert.equal(g.compositionBadgeHtml(7), '');
});

// ---------------------------------------------------------------------------
// Stylesheet coverage: every class viewer.js emits is styled in viewer.css
// ---------------------------------------------------------------------------

test('every class used by viewer.js is covered by viewer.css', () => {
  const classes = new Set();
  const grab = (s) => s.split(/\s+/).filter((t) => /^[a-z][a-z0-9-]*$/.test(t)).forEach((t) => classes.add(t));
  for (const m of viewerSource.matchAll(/class="([^"]*)"/g)) grab(m[1].split("'")[0]);
  for (const m of viewerSource.matchAll(/className = '([^']*)'/g)) grab(m[1]);
  // classes styled only through their parent selector (.selected-info .label ...)
  const viaParent = new Set(['label', 'kind', 'file', 'dir', 'rlabel', 'rfile', 'rcommunity', 'filtered-note', 'scored', 'filtered', 'active']);
  const missing = [...classes].filter((c) => !viaParent.has(c) && !new RegExp('\\.' + c + '(?![a-z0-9-])').test(viewerCss));
  assert.deepEqual(missing, []);
  for (const c of ['nav-bar', 'nav-history-btn', 'nav-help-btn', 'breadcrumb', 'help-overlay', 'path-panel']) {
    assert.match(viewerCss, new RegExp('\\.' + c + '(?![a-z0-9-])'), 'mount-point class ' + c);
  }
});

// ---------------------------------------------------------------------------
// Review follow-ups (graphos-studio#41)
// ---------------------------------------------------------------------------

test('no path after a drawn path: the earlier path stays drawn and the panel names it', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.g.setPathEndpoint('from', 'mod_Auth');
  v.g.setPathEndpoint('to', 'doc_readme');
  const edges = v.network().data.edges.getIds().filter((id) => String(id).startsWith('gv_path_edge_'));
  const highlighted = plain(v.g.currentHighlightedNodes.ids);
  v.g.setPathEndpoint('to', 'zz_isolated');
  const html = v.el('pathPanel').innerHTML;
  assert.match(html, /No path between/);
  assert.match(html, /Still shown: the path from mod_Auth to README, 3 hops/);
  assert.match(html, /To: isolated/);
  // the canvas shows exactly what the panel says
  assert.deepEqual(v.network().data.edges.getIds().filter((id) => String(id).startsWith('gv_path_edge_')), edges);
  assert.deepEqual(plain(v.g.currentHighlightedNodes.ids), highlighted);
  // and a found path replaces it, without the "still shown" label
  v.g.setPathEndpoint('to', 'mod_Config');
  assert.doesNotMatch(v.el('pathPanel').innerHTML, /No path|Still shown/);
  assert.match(v.el('pathPanel').innerHTML, /2 hops: mod_Auth/);
});

test('click wiring: breadcrumb links', () => {
  const v = loadViewer({ hash: '#d=community&c=12&n=resolveLoggingConfig&h=2' });
  const links = v.find('breadcrumb', '.breadcrumb-link[data-crumb]');
  assert.equal(links.length, 2);
  links[1].click();
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 12, node: null, hops: 2, facets: [] });
  v.find('breadcrumb', '.breadcrumb-link[data-crumb]')[0].click();
  assert.equal(v.nav().depth, 'Overview');
  v.window.history.back();
  assert.equal(v.nav().selection, 12);
});

test('click wiring: path buttons and clear', () => {
  const v = loadViewer({ hash: '#d=community&c=483&n=mod_Auth&h=2' });
  v.find('pathPanel', '.path-btn[data-path="from"]')[0].click();
  v.g.focusNode('doc_readme');
  v.find('pathPanel', '.path-btn[data-path="to"]')[0].click();
  assert.match(v.el('pathPanel').innerHTML, /3 hops/);
  v.find('pathPanel', '.path-btn[data-path="clear"]')[0].click();
  assert.doesNotMatch(v.el('pathPanel').innerHTML, /hops?:|Clear path/);
});

test('click wiring: facet checkboxes, legend and neighbour chips', () => {
  const v = loadViewer({ hash: '#d=community&c=483&h=2' });
  const n = v.window.entries.length;
  const kind = v.find('facetKind', '.facet-check[data-facet="kind:Module"]');
  assert.equal(kind.length, 1);
  kind[0].fire('change');
  assert.deepEqual(v.nav().facets, ['kind:Module']);
  assert.equal(v.window.entries.length, n, 'a facet toggle replaces the entry');
  v.find('legendList', '.legend-item[data-comm="7"]')[0].click();
  assert.deepEqual(v.nav().facets, ['comm:7', 'kind:Module']);
  v.g.dispatch('SET_FACETS', {});
  v.g.dispatch('SET_NODE', 'fn_verify');
  const chips = v.find('selectedNeighbors', '.neighbor-chip[data-nodeid="mod_Config"]');
  assert.equal(chips.length, 1);
  chips[0].click();
  assert.deepEqual([v.nav().selection, v.nav().node], [7, 'mod_Config'], 'the neighbour moves the drill-down');
});

test('history fallback: History API refused, location writes are not counted twice', () => {
  const v = loadViewer({ historyApi: false });
  assert.equal(v.g.navIndex, 0);
  v.g.navigateTo({ depth: 'Community', selection: 483, node: null });
  assert.equal(v.g.navIndex, 1, 'one push, one count');
  assert.equal(v.window.entries.length, 2);
  assert.equal(v.el('navHistoryBack').disabled, false);
  // a tuning change goes through location.replace, whose hashchange is ours
  v.g.dispatch('TOGGLE_FACET', 'ft:0');
  assert.equal(v.g.navIndex, 1);
  assert.equal(v.window.entries.length, 2);
  assert.match(v.window.location.hash, /f=ft:0/);
  assert.deepEqual(v.nav().facets, ['ft:0']);
  v.g.dispatch('SET_NODE', 'mod_Auth');
  assert.equal(v.g.navIndex, 2);
  v.window.history.back();
  assert.deepEqual([v.nav().selection, v.nav().node], [483, null]);
  // a stale hash typed by hand is rewritten through location.replace
  v.window.typeHash('#d=community&c=999&h=2');
  assert.equal(v.nav().depth, 'Overview');
  assert.equal(v.window.location.hash, '#d=overview&h=2');
});

test('history fallback: a stale deep link is rewritten at load without a count', () => {
  const v = loadViewer({ historyApi: false, hash: '#d=community&c=999&h=2' });
  assert.equal(v.window.location.hash, '#d=overview&h=2');
  assert.equal(v.g.navIndex, 0);
  assert.equal(v.el('navHistoryBack').disabled, true);
});

test('breadcrumb titles are the full labels', () => {
  const { g } = loadViewer();
  const segs = plain(g.breadcrumbSegments({ depth: 'Community', selection: 7, node: 'doc_readme', hops: 2, facets: {} }));
  assert.deepEqual(segs.map((s) => s.title), segs.map((s) => s.label));
  assert.equal(segs[2].title, 'README');
});

test('Community depth with nothing selected opens the largest community', () => {
  const v = loadViewer();
  v.g.dispatch('SET_DEPTH', 'Community');
  assert.deepEqual(v.nav(), { depth: 'Community', selection: 483, node: null, hops: 2, facets: [] });
  // with a node selected (Full depth), its own community
  v.g.dispatch('SET_DEPTH', 'Full');
  v.g.dispatch('SET_NODE', 'doc_readme');
  v.g.dispatch('SET_DEPTH', 'Community');
  assert.deepEqual([v.nav().selection, v.nav().node], [7, 'doc_readme']);
});

test('restore: facets naming values the graph does not have are dropped', () => {
  const { g } = loadViewer();
  assert.deepEqual(navOf(g, g.restoreState('#d=overview&h=2&f=kind:Nope,ft:1,comm:999,rel:calls', null)).facets,
                   ['ft:1', 'rel:calls']);
  assert.deepEqual(navOf(g, g.restoreState('', { depth: 'Overview', hops: 2, facets: { 'kind:Gone': true } })).facets, []);
});

test('a declined confirm() leaves the graph key unset, so the next render asks again', () => {
  const v = loadViewer();
  const g = v.g;
  for (let i = 0; i < 2001; i++) {
    g.allNodes.push({ id: 'bulk' + i, label: 'b', community_id: 483, file_type: 0, kind: 'Function', is_bridge: false });
  }
  let asked = 0;
  g.confirm = () => { asked += 1; return false; };
  const before = g.lastGraphKey;
  g.dispatch('SET_DEPTH', 'Full');
  assert.equal(asked, 1);
  assert.equal(g.lastGraphKey, before);
  assert.equal(v.network(), null);
  g.confirm = () => { asked += 1; return true; };
  g.render();
  assert.equal(asked, 2);
  assert.notEqual(g.lastGraphKey, before);
  assert.ok(v.network());
});

test('composition badge numbers are numbers', () => {
  const { g } = loadViewer();
  g.commComposition[7] = { code: '<b>1</b>', doc: '3', code_doc_edges: null };
  const html = g.compositionBadgeHtml(7);
  assert.ok(!html.includes('<b>'));
  assert.match(html, / 0 \/ .* 3 \/ .* 0</);
});

test('help overlay takes focus and gives it back', () => {
  const v = loadViewer();
  const input = v.el('searchInput');
  input.focus();
  v.el('navHelp').click();
  assert.ok(v.document.activeElement.classList.contains('help-dialog'));
  v.key('Escape', { target: v.document.activeElement });
  assert.equal(v.g.isHelpOpen(), false);
  assert.equal(v.document.activeElement, input);
});

test('the shell mount points start hidden and the viewer reveals them', () => {
  const v = loadViewer();
  assert.equal(v.el('navBar').hidden, false);
  assert.equal(v.el('pathPanel').hidden, true, 'empty path panel stays hidden');
  v.g.navigateTo({ depth: 'Community', selection: 483, node: 'mod_Auth' });
  assert.equal(v.el('pathPanel').hidden, false);
});
