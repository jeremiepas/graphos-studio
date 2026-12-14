// Headless harness for assets/viewer/viewer.js.
//
// Runs the real viewer script in a node `vm` context against a minimal fake
// DOM, a fake browser history (entries, index, popstate/hashchange), a
// sessionStorage map and a vis-network stub. It exercises the viewer's own
// logic (state codec, dispatcher, history integration, keyboard map, path
// search); layout and drawing are vis-network's and are not simulated.

import fs from 'node:fs';
import path from 'node:path';
import vm from 'node:vm';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
export const viewerDir = path.resolve(here, '../../assets/viewer');
export const viewerSource = fs.readFileSync(path.join(viewerDir, 'viewer.js'), 'utf8');
export const viewerCss = fs.readFileSync(path.join(viewerDir, 'viewer.css'), 'utf8');

// ---------------------------------------------------------------------------
// Fixture graph — the Lean model's fixture (Scenarios.lean): a 3-hop chain
// mod_Auth - fn_verify - mod_Config - doc_readme across communities 483 and 7,
// an isolated node, and a `Logging` community for the breadcrumb scenario.
// ---------------------------------------------------------------------------

export const fixtureNodes = [
  { id: 'mod_Auth',             label: 'mod_Auth',             file: 'src/Auth.hs',    comm: 483, kind: 'Module',   ft: 0 },
  { id: 'fn_verify',            label: 'fn_verify',            file: 'src/Auth.hs',    comm: 483, kind: 'Function', ft: 0 },
  { id: 'mod_Config',           label: 'mod_Config',           file: 'src/Config.hs',  comm: 7,   kind: 'Module',   ft: 0 },
  { id: 'doc_readme',           label: 'README',               file: 'docs/README.md', comm: 7,   kind: 'Document', ft: 1 },
  { id: 'zz_isolated',          label: 'isolated',             file: 'src/Iso.hs',     comm: 483, kind: 'Function', ft: 0 },
  { id: 'resolveLoggingConfig', label: 'resolveLoggingConfig', file: 'src/Log.hs',     comm: 12,  kind: 'Function', ft: 0 },
  { id: 'mod_Log',              label: 'mod_Log',              file: 'src/Log.hs',     comm: 12,  kind: 'Module',   ft: 0 }
];

export const fixtureEdges = [
  ['mod_Auth', 'fn_verify', 'calls'],
  ['fn_verify', 'mod_Config', 'imports'],
  ['mod_Config', 'doc_readme', 'references'],
  ['mod_Log', 'resolveLoggingConfig', 'contains']
];

export const fixtureAggregates = [
  { id: 483, label: 'Auth', color: '#7dd3fc', member_count: 3, cohesion: 0.5,
    composition: { code: 3, doc: 0, other: 0, dominant_kind: 'Function', mixed_ratio: 0, code_doc_edges: 0 } },
  { id: 7,   label: '',     color: '#a78bfa', member_count: 2, cohesion: 0.5, composition: null },
  { id: 12,  label: 'Logging', color: '#4ade80', member_count: 2, cohesion: 1.0, composition: null }
];

/** The interned payload graphos emits (HTML.hs computePayload shape). */
export function fixturePayload() {
  const ids = fixtureNodes.map((n) => n.id).sort();
  const byId = Object.fromEntries(fixtureNodes.map((n) => [n.id, n]));
  const files = [...new Set(fixtureNodes.map((n) => n.file))].sort();
  const kinds = [...new Set(fixtureNodes.map((n) => n.kind))].sort();
  const relations = [...new Set(fixtureEdges.map((e) => e[2]))].sort();
  return {
    strings: ids,
    files,
    kinds,
    relations,
    nodes: ids.map((id) => {
      const n = byId[id];
      return { label: n.label, file_idx: files.indexOf(n.file), line: 1, community_id: n.comm,
               degree: 1, is_bridge: false, kind_idx: kinds.indexOf(n.kind), file_type: n.ft, source: null };
    }),
    edges: fixtureEdges.map(([a, b, r]) => [ids.indexOf(a), ids.indexOf(b), relations.indexOf(r)]),
    aggregates: fixtureAggregates
  };
}

// ---------------------------------------------------------------------------
// Fake DOM
// ---------------------------------------------------------------------------

class FakeClassList {
  constructor() { this.set = new Set(); }
  add(c) { this.set.add(c); }
  remove(c) { this.set.delete(c); }
  contains(c) { return this.set.has(c); }
}

class FakeElement {
  constructor(doc, id, tagName, props = {}) {
    this.ownerDocument = doc;
    this.id = id;
    this.tagName = tagName;
    this.type = props.type || '';
    this.value = '';
    this.textContent = '';
    this._html = '';
    this._kids = null;
    this.style = {};
    this.hidden = false;
    this.disabled = false;
    this.isContentEditable = false;
    this.classList = new FakeClassList();
    this.listeners = {};
    Object.assign(this, props);
  }
  // Assigning innerHTML replaces the children, as in a browser (even with the same markup).
  get innerHTML() { return this._html; }
  set innerHTML(v) { this._html = String(v); this._kids = null; }
  addEventListener(type, fn) { (this.listeners[type] ||= []).push(fn); }
  /** Elements parsed out of innerHTML, stable until the next assignment (so
      the listeners the viewer attaches are the ones a test clicks). */
  parsedChildren() {
    if (!this._kids) this._kids = parseElements(this.ownerDocument, this._html);
    return this._kids;
  }
  querySelectorAll(selector) { return this.parsedChildren().filter((el) => matchesSelector(el, selector)); }
  querySelector(selector) { return this.querySelectorAll(selector)[0] || null; }
  insertAdjacentHTML(_pos, html) { this.innerHTML += html; }
  // Element children appended by script (the view selector's <option>s).
  appendChild(el) { (this.childList ||= []).push(el); return el; }
  removeChild(el) { const i = (this.childList || []).indexOf(el); if (i >= 0) this.childList.splice(i, 1); return el; }
  get firstChild() { return (this.childList && this.childList[0]) || null; }
  getAttribute(name) { return this.attrs && name in this.attrs ? this.attrs[name] : null; }
  focus() { this.ownerDocument.activeElement = this; }
  blur() { if (this.ownerDocument.activeElement === this) this.ownerDocument.activeElement = this.ownerDocument.body; }
  select() {}
  fire(type) { (this.listeners[type] || []).forEach((fn) => fn.call(this, { target: this })); }
  click() { this.fire('click'); }
}

const decodeEntities = (v) => v.replace(/&quot;/g, '"').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&');

/** Opening tags of an HTML fragment as fake elements (attributes in double
    quotes or bare, as viewer.js writes them). */
function parseElements(doc, html) {
  const out = [];
  const tagRe = /<([a-zA-Z][a-zA-Z0-9]*)((?:\s+[^\s=>\/]+(?:="[^"]*")?)*)\s*\/?>/g;
  const attrRe = /([^\s=>\/]+)(?:="([^"]*)")?/g;
  for (const m of html.matchAll(tagRe)) {
    const attrs = {};
    for (const a of (m[2] || '').matchAll(attrRe)) attrs[a[1]] = a[2] === undefined ? '' : decodeEntities(a[2]);
    const el = new FakeElement(doc, attrs.id || '', m[1].toUpperCase(), { type: attrs.type || '' });
    el.attrs = attrs;
    (attrs.class || '').split(/\s+/).filter(Boolean).forEach((c) => el.classList.add(c));
    if ('checked' in attrs) el.checked = true;
    out.push(el);
  }
  return out;
}

/** The last compound of a selector: `.cls`, `[attr]`, `[attr="v"]`, combined. */
function matchesSelector(el, selector) {
  const compound = selector.trim().split(/\s+/).pop();
  for (const m of compound.matchAll(/\.([a-zA-Z0-9_-]+)|\[([^\]=]+)(?:="([^"]*)")?\]/g)) {
    if (m[1] && !el.classList.contains(m[1])) return false;
    if (m[2]) {
      const v = el.getAttribute(m[2]);
      if (v === null) return false;
      if (m[3] !== undefined && v !== m[3]) return false;
    }
  }
  return true;
}

const ELEMENTS = [
  ['graph', 'DIV'], ['loading', 'DIV', { textContent: 'Loading graph...' }],
  ['searchInput', 'INPUT', { type: 'text' }], ['searchCount', 'SPAN'], ['btnReset', 'BUTTON'],
  ['depthSelector', 'SELECT'], ['neighborhoodHops', 'INPUT', { type: 'number' }],
  ['searchResults', 'DIV'], ['resultsList', 'DIV'],
  ['facetText', 'INPUT', { type: 'text' }],
  ['facetFileType', 'DIV'], ['facetKind', 'DIV'], ['facetRelation', 'DIV'], ['facetBridge', 'DIV'], ['facetCommunity', 'DIV'],
  ['selectedInfo', 'DIV'], ['selectedLabel', 'DIV'], ['selectedKind', 'DIV'], ['selectedFile', 'DIV'],
  ['selectedCommunity', 'DIV'], ['selectedDetail', 'DIV'], ['selectedSignature', 'DIV'], ['selectedNeighbors', 'DIV'],
  ['phaseHint', 'P'], ['legendList', 'DIV'],
  // viewer-navigation mount points (HTML.hs viewerNavBar / viewerPathPanel / viewerHelpOverlay)
  ['navHistoryBack', 'BUTTON', { disabled: true }], ['navHistoryForward', 'BUTTON', { disabled: true }],
  ['navBar', 'NAV', { hidden: true }], ['breadcrumb', 'DIV'], ['navHelp', 'BUTTON'],
  ['pathPanel', 'DIV', { hidden: true }], ['helpOverlay', 'DIV', { hidden: true }],
  // json-graph-web-view: header title and the view-selector mount
  ['headerTitle', 'H1'], ['viewSelector', 'DIV', { hidden: true }], ['viewSelect', 'SELECT'], ['viewSelectError', 'SPAN']
];

function makeDocument(metas = {}) {
  const doc = { listeners: {}, elements: {} };
  // <meta name=...> elements of the document head (remote mode names its payload API there)
  doc.querySelector = (selector) => {
    const m = selector.match(/^meta\[name="([^"]+)"\]$/);
    if (!m || !(m[1] in metas)) return null;
    return { getAttribute: (a) => (a === 'content' ? metas[m[1]] : null) };
  };
  doc.body = new FakeElement(doc, 'body', 'BODY');
  doc.activeElement = doc.body;
  for (const [id, tag, props] of ELEMENTS) doc.elements[id] = new FakeElement(doc, id, tag, props);
  doc.getElementById = (id) => doc.elements[id] || null;
  doc.createElement = (tag) => new FakeElement(doc, '', String(tag).toUpperCase());
  doc.addEventListener = (type, fn) => { (doc.listeners[type] ||= []).push(fn); };
  doc.fire = (type, event) => { (doc.listeners[type] || []).forEach((fn) => fn(event)); };
  return doc;
}

// ---------------------------------------------------------------------------
// Fake browser history + location (same-document fragment navigation)
// ---------------------------------------------------------------------------

function normHash(h) {
  if (!h || h === '#') return '';
  return h.charAt(0) === '#' ? h : '#' + h;
}

function makeWindow(initialHash, protocol, historyApi) {
  const win = { listeners: {}, leftPage: false, reloads: 0 };
  const entries = [{ state: null, hash: normHash(initialHash) }];
  let index = 0;
  const fire = (type, event) => { (win.listeners[type] || []).forEach((fn) => fn(event)); };
  const clone = (s) => (s === null || s === undefined ? null : JSON.parse(JSON.stringify(s)));
  const traverse = (delta) => {
    const next = index + delta;
    if (next < 0) { win.leftPage = true; return; }
    if (next >= entries.length) return;
    const oldHash = entries[index].hash;
    index = next;
    fire('popstate', { state: entries[index].state });
    if (entries[index].hash !== oldHash) fire('hashchange', {});
  };
  const origin = protocol === 'file:' ? 'null' : protocol + '//127.0.0.1:8080';
  const location = {
    protocol,
    origin,
    get href() { return (protocol === 'file:' ? 'file:///tmp/out' : origin) + '/graph.html' + entries[index].hash; },
    get hash() { return entries[index].hash; },
    set hash(h) {
      // A typed or assigned fragment: a new entry with no state.
      const hash = normHash(h);
      if (hash === entries[index].hash) return;
      entries.splice(index + 1);
      entries.push({ state: null, hash });
      index += 1;
      fire('popstate', { state: null });
      fire('hashchange', {});
    },
    replace(url) {
      // Same-document fragment replace: no new entry, but hashchange fires.
      const hash = normHash(url);
      const old = entries[index].hash;
      entries[index] = { state: entries[index].state, hash };
      if (hash !== old) fire('hashchange', {});
    }
  };
  const history = {
    get state() { return entries[index].state; },
    get length() { return entries.length; },
    pushState(state, _t, url) {
      if (!historyApi) throw new Error('SecurityError: pushState refused');
      entries.splice(index + 1);
      entries.push({ state: clone(state), hash: normHash(url) });
      index += 1;
    },
    replaceState(state, _t, url) {
      if (!historyApi) throw new Error('SecurityError: replaceState refused');
      entries[index] = { state: clone(state), hash: url === undefined ? entries[index].hash : normHash(url) };
    },
    back() { traverse(-1); },
    forward() { traverse(1); },
    go(d) { traverse(d); }
  };
  win.location = location;
  win.history = history;
  win.addEventListener = (type, fn) => { (win.listeners[type] ||= []).push(fn); };
  win.entries = entries;
  Object.defineProperty(win, 'index', { get: () => index });
  /** Simulate typing a URL fragment into the address bar. */
  win.typeHash = (h) => { location.hash = h; };
  return win;
}

// ---------------------------------------------------------------------------
// vis-network stub
// ---------------------------------------------------------------------------

function makeVis() {
  let auto = 0;
  class DataSet {
    constructor(items = []) { this.map = new Map(); this.add(items); }
    add(items) {
      for (const it of [].concat(items)) {
        const id = it.id === undefined ? 'auto_' + (auto++) : it.id;
        this.map.set(id, Object.assign({}, it, { id }));
      }
    }
    get(id) { return id === undefined ? [...this.map.values()] : (this.map.get(id) || null); }
    getIds() { return [...this.map.keys()]; }
    update(items) { for (const it of [].concat(items)) this.map.set(it.id, Object.assign({}, this.map.get(it.id), it)); }
    remove(ids) { for (const id of [].concat(ids)) this.map.delete(id); }
  }
  class Network {
    constructor(container, data) {
      this.data = data; this.selected = []; this.fitCalls = 0; this.destroyed = false;
      Network.instances.push(this);
    }
    on() {}
    once() {}
    setData(d) { this.data = d; }
    setOptions() {}
    destroy() { this.destroyed = true; }
    fit() { this.fitCalls += 1; }
    focus() {}
    selectNodes(ids) { this.selected = ids.slice(); }
    unselectAll() { this.selected = []; }
    getPositions(ids) { return Object.fromEntries(ids.map((i) => [i, { x: 0, y: 0 }])); }
  }
  Network.instances = [];
  return { DataSet, Network };
}

// ---------------------------------------------------------------------------
// Boot
// ---------------------------------------------------------------------------

/**
 * Load the viewer as a browser would: payload, then viewer.js, then
 * DOMContentLoaded. Options: hash (initial URL fragment), session (an object
 * stored under graphos_viewer_state), protocol ('file:' by default, so the
 * search and signature code paths make no request), historyApi (false: the
 * History API throws, as some file:// setups do, and the viewer falls back to
 * `location`), metas (head <meta> name -> content) and fetch (the fetch
 * implementation; default: every request fails). A remote-mode document is
 * `payload: null`; await `v.g.bootPromise` before looking at it.
 * viewer-boot-retry: setTimeout (the timer the viewer waits with; default
 * node's), scriptsBefore (files of assets/viewer/ run in the same page before
 * viewer.js, e.g. view-selector.js), readyState (document.readyState while the
 * scripts run; default 'loading') and domContentLoaded (false: the event is
 * not fired; call v.fireDomContentLoaded()).
 */
export function loadViewer({ hash = '', session = null, protocol = 'file:', payload = fixturePayload(), historyApi = true,
                             metas = {}, fetch: fetchImpl = null, setTimeout: timer = setTimeout,
                             scriptsBefore = [], readyState = 'loading', domContentLoaded = true } = {}) {
  const document = makeDocument(metas);
  document.readyState = readyState;
  const window = makeWindow(hash, protocol, historyApi);
  const store = new Map();
  if (session) store.set('graphos_viewer_state', JSON.stringify(session));
  const sessionStorage = {
    getItem: (k) => (store.has(k) ? store.get(k) : null),
    setItem: (k, v) => { store.set(k, String(v)); },
    removeItem: (k) => { store.delete(k); }
  };
  const fetchCalls = [];
  const fetchFn = (url, init) => {
    fetchCalls.push(url);
    return fetchImpl ? fetchImpl(url, init) : Promise.reject(new Error('offline'));
  };
  // The view selector reaches the page through `window`.
  window.document = document;
  window.fetch = fetchFn;
  const vis = makeVis();
  const context = vm.createContext({
    _payloadData: payload,
    document,
    window,
    sessionStorage,
    vis,
    fetch: fetchFn,
    confirm: () => true,
    setTimeout: timer, clearTimeout, console, URL
  });
  for (const file of scriptsBefore) {
    vm.runInContext(fs.readFileSync(path.join(viewerDir, file), 'utf8'), context, { filename: file });
  }
  vm.runInContext(viewerSource, context, { filename: 'viewer.js' });
  const fireDomContentLoaded = () => { document.readyState = 'interactive'; document.fire('DOMContentLoaded', {}); };
  if (domContentLoaded) fireDomContentLoaded();
  const g = context;
  return {
    g, document, window, vis, fetchCalls, store, fireDomContentLoaded,
    el: (id) => document.getElementById(id),
    /** Canonical, realm-free view of the navigable state. */
    nav: () => JSON.parse(JSON.stringify(g.navSubset(g.viewerState))),
    /** Dispatch a keydown at `target` (default: the page body). */
    key(key, { target = document.body, ctrlKey = false, metaKey = false, altKey = false } = {}) {
      const ev = { key, target, ctrlKey, metaKey, altKey, isComposing: false, defaultPrevented: false,
                   preventDefault() { this.defaultPrevented = true; } };
      document.fire('keydown', ev);
      return ev;
    },
    network: () => g.network,
    /** Settles when the viewer has booted (true) or shown why it cannot (false). */
    booted: () => g.bootPromise,
    /** Elements the viewer rendered into a mount point, by selector. */
    find: (id, selector) => document.getElementById(id).querySelectorAll(selector)
  };
}

/** A realm-free copy (vm objects have their own prototypes). */
export const plain = (v) => JSON.parse(JSON.stringify(v));

/** Node items as vis-network renders them: a null option means "unset"
    (vis-network's allowDeletion), so null and absent compare equal. */
export const rendered = (items) => JSON.parse(JSON.stringify(items, (_k, v) => (v === null ? undefined : v)));
