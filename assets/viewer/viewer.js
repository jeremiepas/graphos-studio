/* Graphos HTML viewer. Data inline via _payloadData (embedded mode), or fetched
   once from graphos serve when the document carries none (remote mode, see Boot).
   Depth: Overview | Community | Full | Custom (N-hop BFS).
   Facets: file_type, kind, community_id, is_bridge, edge relation, free-text.
   State persisted in sessionStorage under 4096 bytes; stale refs fall back to Overview.
   Navigation (openspec change `viewer-navigation`): the position is encoded in
   the URL hash (deep links on graphos serve and file://), browser Back/Forward
   traverse positions, a breadcrumb shows where you are, a keyboard map drives
   the viewer, and a client-side shortest path joins two marked nodes. See the
   "Viewer navigation" section near the end of this file.
*/
'use strict';

/** @typedef {{ depth: 'Overview'|'Community'|'Full'|'Custom', selection: number|null, node: string|null, hops: number, facets: object, searchResults: Array }} ViewerState
    `selection` is the drilled-into community id; `node` is the selected node
    (its detail panel is open). Custom depth centres its N-hop expansion on `node`. */

// ---------------------------------------------------------------------------
// Payload loading (json-graph-web-view)
// The expansion of the interned payload and every index built from it live in
// expandPayload, so a view chosen in the view selector (view-selector.js) can
// replace the embedded payload without reloading the page. A payload without
// community aggregates renders flat: no Overview/Community depth.
// ---------------------------------------------------------------------------

/** All nodes expanded from the current payload. */
var allNodes = [];
/** All edges expanded from the current payload. */
var allEdges = [];
/** Community aggregates (immutable source; never sort in place). */
var communityAggregates = [];
/** nodeId -> communityId */
var nodeCommMap = Object.create(null);
/** communityId -> [node, ...] */
var commToNodes = Object.create(null);
/** nodeId -> [nodeId, ...] (adjacency for BFS) */
var adjMap = Object.create(null);
/** communityId -> label (from aggregates) */
var commLabel = Object.create(null);
/** communityId -> color */
var commColor = Object.create(null);
/** communityId -> composition record (null on legacy graphs) */
var commComposition = Object.create(null);
/** nodeId -> node (O(1) existence checks for restore and path search) */
var nodeById = Object.create(null);
/** Id of the view file shown (json-graph-web-view), null for the embedded
    pipeline graph. Encoded in the URL hash as `v=<id>`. */
var currentView = null;
/** A `v=` the page was opened with, waiting for the view selector to load it
    ({id, hash}); null once loaded or dropped. */
var pendingBootView = null;
/** True while the rendered payload is not the embedded pipeline payload. */
var externalPayloadActive = false;
/** The pipeline graph's payload: the inline one, or the one fetched from
    graphos serve in remote mode. Kept so the view selector and Back can return
    to the pipeline graph from a view without fetching it again. */
var pipelinePayload = null;

/**
 * Expand an interned payload and build every index from it. All work is done
 * in locals and swapped in at the end, so a payload that fails to expand
 * leaves the current graph untouched. Indexes keyed by node or community id
 * have no prototype, so ids such as "constructor" or "__proto__" are plain keys.
 */
function expandPayload(payload) {
  var p = payload || {};
  var nodeIdStrings = p.strings || [];
  var fileStrings = p.files || [];
  var kindStrings = p.kinds || [];
  var relationStrings = p.relations || [];
  var edgeLabels = p.edge_labels || [];

  var nodes = (p.nodes || []).map(function(n, i) {
    return {
      id:           nodeIdStrings[i],
      label:        n.label,
      source_file:  fileStrings[n.file_idx],
      source:       n.source,
      line:         n.line,
      community_id: n.community_id,
      degree:       n.degree,
      is_bridge:    n.is_bridge,
      kind:         kindStrings[n.kind_idx],
      file_type:    n.file_type,
      view_title:   typeof n.title === 'string' ? n.title : undefined,
      display_id:   typeof n.display_id === 'string' ? n.display_id : undefined
    };
  });

  var edges = (p.edges || []).map(function(e, i) {
    var edge = {
      from:     nodeIdStrings[e[0]],
      to:       nodeIdStrings[e[1]],
      relation: relationStrings[e[2]]
    };
    if (typeof edgeLabels[i] === 'string') edge.label = edgeLabels[i];
    return edge;
  });

  var aggregates = p.aggregates || [];
  if (!Array.isArray(aggregates)) throw new TypeError('payload aggregates must be an array');

  var commMap = Object.create(null);
  var byComm = Object.create(null);
  nodes.forEach(function(n) {
    var known = n.community_id !== undefined && n.community_id !== null;
    if (known) commMap[n.id] = n.community_id;
    var cid = known ? n.community_id : -1;
    if (!byComm[cid]) byComm[cid] = [];
    byComm[cid].push(n);
  });

  var adj = Object.create(null);
  edges.forEach(function(e) {
    if (!adj[e.from]) adj[e.from] = [];
    if (!adj[e.to])   adj[e.to]   = [];
    adj[e.from].push(e.to);
    adj[e.to].push(e.from);
  });

  var labels = Object.create(null);
  var colors = Object.create(null);
  var compositions = Object.create(null);
  aggregates.forEach(function(c) {
    labels[c.id] = c.label;
    colors[c.id] = c.color;
    compositions[c.id] = c.composition || null;
  });

  var byId = Object.create(null);
  nodes.forEach(function(n) { byId[n.id] = n; });

  allNodes = nodes;
  allEdges = edges;
  communityAggregates = aggregates;
  nodeCommMap = commMap;
  commToNodes = byComm;
  adjMap = adj;
  commLabel = labels;
  commColor = colors;
  commComposition = compositions;
  nodeById = byId;
}

/** Whether the current payload has communities to aggregate. */
function hasAggregates() {
  return communityAggregates.length > 0;
}

/** Depth to use when the payload cannot show the requested one. */
function supportedDepth(depth) {
  if (!hasAggregates() && (depth === 'Overview' || depth === 'Community')) return 'Full';
  return depth;
}

// The payload is expanded at boot (startViewer): inline at DOMContentLoaded,
// or once fetched from graphos serve in remote mode.

// ---------------------------------------------------------------------------
// Relation-keyed edge styling (defined once, applied per renderer call)
// ---------------------------------------------------------------------------
var RELATION_STYLES = {
  'Contains':   { color: { color: '#4a4a6a', opacity: 0.4 }, dashes: false, width: 1 },
  'contains':   { color: { color: '#4a4a6a', opacity: 0.4 }, dashes: false, width: 1 },
  'Imports':    { color: { color: '#7dd3fc', opacity: 0.6 }, dashes: false, width: 1.5 },
  'imports':    { color: { color: '#7dd3fc', opacity: 0.6 }, dashes: false, width: 1.5 },
  'DependsOn':  { color: { color: '#a78bfa', opacity: 0.7 }, dashes: false, width: 2 },
  'depends_on': { color: { color: '#a78bfa', opacity: 0.7 }, dashes: false, width: 2 },
  'Calls':      { color: { color: '#4ade80', opacity: 0.6 }, dashes: false, width: 1.5 },
  'calls':      { color: { color: '#4ade80', opacity: 0.6 }, dashes: false, width: 1.5 },
  'Inferred':   { color: { color: '#888888', opacity: 0.3 }, dashes: true,  width: 1 },
  'inferred':   { color: { color: '#888888', opacity: 0.3 }, dashes: true,  width: 1 }
};
var DEFAULT_EDGE_STYLE = { color: { color: '#3a3a5e', opacity: 0.3 }, dashes: false, width: 1 };

function edgeStyle(relation) {
  // Own keys only: a relation named toString or constructor is not a style.
  return Object.prototype.hasOwnProperty.call(RELATION_STYLES, relation) ? RELATION_STYLES[relation] : DEFAULT_EDGE_STYLE;
}

// ---------------------------------------------------------------------------
// View state + sessionStorage persistence
// ---------------------------------------------------------------------------

/** @type {ViewerState} */
var viewerState = null;
var network = null;
var overviewNodesDataset = null;
var overviewEdgesDataset = null;
var drilldownNodesDataset = null;
var drilldownEdgesDataset = null;
/** Datasets of whatever the network currently shows (any depth). */
var activeNodesDataset = null;
var activeEdgesDataset = null;
var currentHighlightedNodes = null;

function initialState() {
  return { depth: supportedDepth('Overview'), selection: null, node: null, hops: 2, facets: {}, searchResults: [], view: currentView };
}

/* Navigation constants, declared before the first loadState() call below. */
var DEPTHS = ['Overview', 'Community', 'Full', 'Custom'];
/** Same budget as the sessionStorage guard: past it the facets leave the URL. */
var HASH_MAX_LENGTH = 4096;
/** The facet vocabulary renderFacets produces; anything else in a URL is dropped. */
var FACET_KEY_PATTERN = /^(ft|kind|comm|rel|bridge):./;

function saveState(state) {
  // A view loaded through the view selector is transient: its position must
  // not overwrite the pipeline graph's saved position (json-graph-web-view).
  if (externalPayloadActive) return;
  try {
    var s = JSON.stringify(state);
    if (s.length < 4096) {
      sessionStorage.setItem('graphos_viewer_state', s);
    }
  } catch (e) { /* quota or private mode */ }
}

function loadSessionState() {
  try {
    var saved = sessionStorage.getItem('graphos_viewer_state');
    if (saved) return JSON.parse(saved);
  } catch (e) { /* ignore */ }
  return null;
}

/** Load order: URL hash -> sessionStorage -> initialState(), both sources
    through the same stale-reference check (see restoreState). */
function loadState() {
  var hash = '';
  try { hash = window.location.hash || ''; } catch (e) { /* no location */ }
  var decoded = decodeHash(hash);
  if (decoded && decoded.view && decoded.view !== currentView) {
    // A view's address: the view selector loads it once its catalog is in.
    // Meanwhile the pipeline graph shows its own saved (or default) position,
    // never the view's (a view's Full depth would render the whole pipeline).
    pendingBootView = { id: decoded.view, hash: hash };
    return restoreState('', loadSessionState());
  }
  return restoreState(hash, loadSessionState());
}

// Loaded from the URL / sessionStorage once the pipeline payload is expanded
// (startViewer); until then nothing renders.
viewerState = initialState();

// ---------------------------------------------------------------------------
// One-dispatcher pattern
// ---------------------------------------------------------------------------

/**
 * The single mutation path. `historyMode` says how the URL follows the new
 * state: 'push' (a new position: one history entry), 'replace' (view tuning:
 * rewrite the current entry in place) or 'none' (the state came from the URL).
 */
function applyState(newState, historyMode) {
  var oldDepth = viewerState.depth;
  var newDepth = newState.depth;
  viewerState = newState;
  saveState(viewerState);

  if (network && oldDepth !== newDepth) {
    network.destroy();
    network = null;
  }

  writeHash(viewerState, historyMode || 'replace');
  render();
}

/** Pure reducer: the next state for an action (no rendering, no URL). */
function reduceState(state, action, payload) {
  var s = Object.assign({}, state);
  switch (action) {
    case 'SET_DEPTH':
      s.depth = payload;
      if (payload === 'Overview') {
        s.selection = null; s.node = null;
      } else if (payload === 'Community') {
        if (s.selection === null || s.selection === undefined) {
          // The selected node's community, else the largest one: the
          // Community depth always shows a community, never an empty canvas.
          if (s.node && communityExists(nodeCommMap[s.node])) {
            s.selection = nodeCommMap[s.node];
          } else {
            s.selection = largestCommunityId();
            s.node = null;
            if (s.selection === null) s.depth = 'Overview';
          }
        }
      } else {
        s.selection = null;
      }
      break;
    case 'SET_SELECTION': s.selection = payload; s.node = null; break;
    case 'SET_NODE': {
      s.node = payload || null;
      var cid = s.node ? nodeCommMap[s.node] : undefined;
      if (s.node && s.depth === 'Overview') {
        // Selecting a node from the Overview (search result) drills into its community.
        if (communityExists(cid)) { s.depth = 'Community'; s.selection = cid; }
        else { s.depth = 'Full'; s.selection = null; }
      } else if (s.node && s.depth === 'Community' && cid !== s.selection && communityExists(cid)) {
        // Following a neighbour into another community moves the drill-down with it.
        s.selection = cid;
      }
      break;
    }
    case 'NAVIGATE':
      s = sanitizeState(Object.assign({}, state, payload));
      s.searchResults = state.searchResults;
      break;
    case 'SET_HOPS':      s.hops = clampHops(payload); break;
    case 'SET_FACETS':    s.facets = payload; break;
    case 'SET_SEARCH':    s.searchResults = payload; break;
    case 'TOGGLE_FACET': {
      var f = Object.assign({}, state.facets);
      if (f[payload]) { delete f[payload]; } else { f[payload] = true; }
      s.facets = f;
      break;
    }
  }
  return s;
}

function dispatch(action, payload) {
  applyState(reduceState(viewerState, action, payload), historyModeFor(action));
}

// ---------------------------------------------------------------------------
// Facet filtering
// ---------------------------------------------------------------------------

/**
 * Build a list of file-type display names (0=Code,1=Doc,2=Paper,3=Image,4=Video,5=Audio,6=Office)
 */
var FILE_TYPE_NAMES = ['code', 'doc', 'paper', 'image', 'video', 'audio', 'office'];

function fileTypeName(ft) {
  return (typeof ft === 'number' && FILE_TYPE_NAMES[ft]) || ('type' + ft);
}

/**
 * Return filtered nodes and edges given current facets and free-text filter.
 * Returns { nodes, edges } (new arrays, allNodes/allEdges not mutated).
 */
function applyFacets(nodes, edges) {
  var facets = viewerState.facets;
  var textFilter = '';
  var textEl = document.getElementById('facetText');
  if (textEl) textFilter = textEl.value.trim().toLowerCase();

  // Active filters
  var activeFileTypes = [];
  var activeKinds = [];
  var activeCommunities = [];
  var activeBridge = null;
  var activeRelations = [];

  Object.keys(facets).forEach(function(key) {
    if (!facets[key]) return;
    if (key.startsWith('ft:'))   activeFileTypes.push(parseInt(key.slice(3), 10));
    if (key.startsWith('kind:')) activeKinds.push(key.slice(5));
    if (key.startsWith('comm:')) activeCommunities.push(parseInt(key.slice(5), 10));
    if (key === 'bridge:yes')    activeBridge = true;
    if (key === 'bridge:no')     activeBridge = false;
    if (key.startsWith('rel:'))  activeRelations.push(key.slice(4));
  });

  var filteredNodes = nodes.filter(function(n) {
    if (activeFileTypes.length > 0 && activeFileTypes.indexOf(n.file_type) === -1) return false;
    if (activeKinds.length > 0 && activeKinds.indexOf(n.kind) === -1) return false;
    if (activeCommunities.length > 0 && activeCommunities.indexOf(n.community_id) === -1) return false;
    if (activeBridge !== null && n.is_bridge !== activeBridge) return false;
    if (textFilter) {
      var lbl = (n.label || '').toLowerCase();
      var sf = (n.source_file || '').toLowerCase();
      if (lbl.indexOf(textFilter) === -1 && sf.indexOf(textFilter) === -1) return false;
    }
    return true;
  });

  var nodeIdSet = Object.create(null);
  filteredNodes.forEach(function(n) { nodeIdSet[n.id] = true; });

  var filteredEdges = edges.filter(function(e) {
    if (activeRelations.length > 0 && activeRelations.indexOf(e.relation) === -1) return false;
    // keep edge only if both endpoints are visible
    return nodeIdSet[e.from] && nodeIdSet[e.to];
  });

  return { nodes: filteredNodes, edges: filteredEdges };
}

/**
 * Compute per-facet match counts over the current node/edge set.
 * Returns { fileTypes: {ft: count}, kinds: {kind: count}, communities: {cid: count},
 *           bridgeYes: n, bridgeNo: n, relations: {rel: count} }
 */
function facetCounts(nodes, edges) {
  var fileTypes = Object.create(null), kinds = Object.create(null), communities = Object.create(null), relations = Object.create(null);
  var bridgeYes = 0, bridgeNo = 0;
  nodes.forEach(function(n) {
    var ft = fileTypeName(n.file_type);
    fileTypes[ft] = (fileTypes[ft] || 0) + 1;
    if (n.kind) kinds[n.kind] = (kinds[n.kind] || 0) + 1;
    if (n.community_id !== undefined && n.community_id !== null) {
      communities[n.community_id] = (communities[n.community_id] || 0) + 1;
    }
    if (n.is_bridge) bridgeYes++; else bridgeNo++;
  });
  edges.forEach(function(e) {
    if (e.relation) relations[e.relation] = (relations[e.relation] || 0) + 1;
  });
  return { fileTypes: fileTypes, kinds: kinds, communities: communities,
           bridgeYes: bridgeYes, bridgeNo: bridgeNo, relations: relations };
}

function renderFacets(nodes, edges) {
  var counts = facetCounts(nodes, edges);
  var facets = viewerState.facets;

  function makeSection(containerId, title, items) {
    var el = document.getElementById(containerId);
    if (!el) return;
    var html = '<div class="facet-title">' + escHtml(title) + '</div>';
    items.forEach(function(item) {
      var checked = facets[item.key] ? 'checked' : '';
      html += '<label class="facet-option">'
        + '<input type="checkbox" class="facet-check" data-facet="' + escHtml(item.key) + '" ' + checked + '>'
        + '<span class="facet-label">' + escHtml(item.label) + '</span>'
        + '<span class="facet-count">' + item.count + '</span>'
        + '</label>';
    });
    el.innerHTML = html;
    el.querySelectorAll('.facet-check').forEach(function(cb) {
      cb.addEventListener('change', function() {
        dispatch('TOGGLE_FACET', this.getAttribute('data-facet'));
      });
    });
  }

  // File type facet
  var ftItems = Object.keys(counts.fileTypes).sort().map(function(ft) {
    return { key: 'ft:' + FILE_TYPE_NAMES.indexOf(ft), label: ft, count: counts.fileTypes[ft] };
  }).filter(function(x) { return x.key !== 'ft:-1'; });
  makeSection('facetFileType', 'File Type', ftItems);

  // Kind facet
  var kindItems = Object.keys(counts.kinds).sort().map(function(k) {
    return { key: 'kind:' + k, label: k, count: counts.kinds[k] };
  });
  makeSection('facetKind', 'Node Kind', kindItems);

  // Relation facet
  var relItems = Object.keys(counts.relations).sort().map(function(r) {
    return { key: 'rel:' + r, label: r, count: counts.relations[r] };
  });
  makeSection('facetRelation', 'Edge Relation', relItems);

  // Bridge facet
  var bridgeEl = document.getElementById('facetBridge');
  if (bridgeEl) {
    var bHtml = '<div class="facet-title">Bridge</div>';
    bHtml += '<label class="facet-option"><input type="checkbox" class="facet-check" data-facet="bridge:yes" '
      + (facets['bridge:yes'] ? 'checked' : '') + '>'
      + '<span class="facet-label">Is bridge</span><span class="facet-count">' + counts.bridgeYes + '</span></label>';
    bridgeEl.innerHTML = bHtml;
    bridgeEl.querySelectorAll('.facet-check').forEach(function(cb) {
      cb.addEventListener('change', function() {
        dispatch('TOGGLE_FACET', this.getAttribute('data-facet'));
      });
    });
  }

  // Community facet (top 10 by count)
  var commItems = Object.keys(counts.communities)
    .map(function(cid) {
      return { key: 'comm:' + cid, label: commLabel[cid] || ('Community ' + cid), count: counts.communities[cid] };
    })
    .sort(function(a, b) { return b.count - a.count; })
    .slice(0, 10);
  makeSection('facetCommunity', 'Community', commItems);
}

// ---------------------------------------------------------------------------
// Renderer options — BASE_OPTIONS (defined once, cloned per render call)
// ---------------------------------------------------------------------------

var BASE_OPTIONS = {
  nodes: {
    shape: 'dot',
    size: 10,
    font: { size: 0 },
    borderWidth: 1,
    shadow: { enabled: false }
  },
  edges: {
    arrows: {},
    color: { color: '#3a3a5e', opacity: 0.3 },
    shadow: { enabled: false },
    smooth: false,
    dashes: false,
    width: 1
  },
  physics: {
    enabled: true,
    stabilization: { enabled: true, iterations: 300, fit: true },
    forceAtlas2Based: {
      gravitationalConstant: -50,
      centralGravity: 0.01,
      springLength: 100,
      springConstant: 0.001,
      damping: 0.4
    },
    maxVelocity: 50,
    solver: 'forceAtlas2Based'
  },
  interaction: {
      hover: true, tooltipDelay: 200, navigationButtons: false, keyboard: true,
      zoomView: true, dragView: true,
      hideEdgesOnDrag: true, hideEdgesOnZoom: true
    }
};

function getNetworkOptions() {
  return JSON.parse(JSON.stringify(BASE_OPTIONS));
}

// ---------------------------------------------------------------------------
// BFS neighbourhood
// ---------------------------------------------------------------------------

/**
 * Compute N-hop neighbourhood around startId.
 * @param {string} startId
 * @param {number} hops
 * @returns {{ nodes: Array, edges: Array }}
 */
function neighborhoodNodeIds(startId, hops) {
  var visited = Object.create(null);
  visited[startId] = 0;
  var queue = [{ id: startId, dist: 0 }];

  while (queue.length > 0) {
    var item = queue.shift();
    var id = item.id;
    var dist = item.dist;
    if (dist >= hops) continue;
    var neighbors = adjMap[id] || [];
    for (var i = 0; i < neighbors.length; i++) {
      var nb = neighbors[i];
      if (!(nb in visited)) {
        visited[nb] = dist + 1;
        queue.push({ id: nb, dist: dist + 1 });
      }
    }
  }

  var nodeIdsSet = visited;
  var nodes = allNodes.filter(function(n) { return n.id in nodeIdsSet; });
  var edges = allEdges.filter(function(e) { return (e.from in nodeIdsSet) && (e.to in nodeIdsSet); });
  return { nodes: nodes, edges: edges };
}

// ---------------------------------------------------------------------------
// Graph render dispatcher
// ---------------------------------------------------------------------------

/**
 * Apply vis-network edge styling based on relation.
 * @param {Array} edges
 * @returns {Array}
 */
function styledEdges(edges) {
  return edges.map(function(e) {
    var st = edgeStyle(e.relation);
    return Object.assign({}, e, {
      title: e.label ? e.relation + ': ' + e.label : e.relation,
      color: st.color,
      dashes: st.dashes,
      width: st.width
    });
  });
}

/**
 * Apply vis-network node styling (color from community palette).
 * @param {Array} nodes
 * @returns {Array}
 */
function styledNodes(nodes) {
  return nodes.map(function(n) {
    var bg = commColor[n.community_id] || '#888';
    return Object.assign({}, n, {
      color: { background: bg, border: '#1a1a2e', highlight: bg, hover: bg },
      title: n.view_title !== undefined
        ? n.view_title
        : (n.source_file || '') + (n.line ? ':' + n.line : '') + ' — ' + (commLabel[n.community_id] || ('Community ' + n.community_id))
    });
  });
}

/**
 * Create or update the single vis.Network instance.
 * All depth branches funnel through here, ensuring exactly one instantiation call exists.
 * @param {vis.DataSet} nodesDataset
 * @param {vis.DataSet} edgesDataset
 * @param {object} opts
 * @param {boolean} [listenStabilize]
 */
function mountNetwork(nodesDataset, edgesDataset, opts, listenStabilize) {
  var container = document.getElementById('graph');
  if (!container) return;
  activeNodesDataset = nodesDataset;
  activeEdgesDataset = edgesDataset;
  if (!network) {
    network = new vis.Network(container, { nodes: nodesDataset, edges: edgesDataset }, opts);
    if (listenStabilize) {
      network.once('stabilizationIterationsDone', function() {
        network.setOptions({ physics: { enabled: false } });
      });
    }
    network.on('click', onNetworkClick);
  } else {
    network.setData({ nodes: nodesDataset, edges: edgesDataset });
    network.setOptions(opts);
  }
}

function renderGraph() {
  var depth = viewerState.depth;

  if (depth === 'Overview') {
    var oData = buildOverviewData();
    var oNodes = new vis.DataSet(oData.nodes);
    var oEdges = new vis.DataSet(oData.edges);
    overviewNodesDataset = oNodes;
    overviewEdgesDataset = oEdges;
    var opts = getNetworkOptions();
    opts.physics.stabilization.iterations = 200;
    mountNetwork(oNodes, oEdges, opts, true);
    updatePhaseHint('Click a community dot to explore.');
    return;
  }

  if (depth === 'Community') {
    var cid = viewerState.selection;
    if (cid === null || cid === undefined) {
      updatePhaseHint('Select a community from the legend.');
      return;
    }
    var dData = buildDrilldownData(cid);
    var filtered = applyFacets(dData.nodes, dData.edges);
    drilldownNodesDataset = new vis.DataSet(styledNodes(filtered.nodes));
    drilldownEdgesDataset = new vis.DataSet(styledEdges(filtered.edges));
    mountNetwork(drilldownNodesDataset, drilldownEdgesDataset, getNetworkOptions(), true);
    var lbl = commLabel[cid] || ('Community ' + cid);
    updatePhaseHint('Exploring ' + lbl + ' — ' + dData.nodes.length + ' nodes', compositionBadgeHtml(cid));
    return;
  }

  if (depth === 'Full') {
    if (allNodes.length > 2000) {
      if (!confirm('Rendering all ' + allNodes.length + ' nodes may be slow. Continue?')) return false;
    }
    var fullFiltered = applyFacets(allNodes, allEdges);
    var fNodes = new vis.DataSet(styledNodes(fullFiltered.nodes));
    var fEdges = new vis.DataSet(styledEdges(fullFiltered.edges));
    var opts3 = getNetworkOptions();
    opts3.physics.stabilization.iterations = 100;
    mountNetwork(fNodes, fEdges, opts3, false);
    updatePhaseHint('Showing all nodes.');
    return;
  }

  if (depth === 'Custom') {
    var startNodeId = viewerState.node;
    if (!startNodeId) {
      updatePhaseHint('Select a node first, then choose Custom depth.');
      return;
    }
    var hops = viewerState.hops;
    var nbData = neighborhoodNodeIds(startNodeId, hops);
    if (nbData.nodes.length > 2000) {
      if (!confirm('This expansion covers ' + nbData.nodes.length + ' nodes. Continue?')) return false;
    }
    var nbFiltered = applyFacets(nbData.nodes, nbData.edges);
    var nbNodes = new vis.DataSet(styledNodes(nbFiltered.nodes));
    var nbEdges = new vis.DataSet(styledEdges(nbFiltered.edges));
    mountNetwork(nbNodes, nbEdges, getNetworkOptions(), false);
    var startNode = allNodes.find(function(n) { return n.id === startNodeId; });
    var startLabel = startNode ? startNode.label : startNodeId;
    updatePhaseHint(hops + '-hop neighbourhood of “' + startLabel + '” — ' + nbData.nodes.length + ' nodes');
    return;
  }
}

/** Phase hint: plain text, plus an optional trusted HTML suffix (badge). */
function updatePhaseHint(text, badgeHtml) {
  var el = document.getElementById('phaseHint');
  if (!el) return;
  el.textContent = text;
  if (badgeHtml) el.insertAdjacentHTML('beforeend', badgeHtml);
}

/** Composition badge (cluster-composition): code / doc counts and code-doc
    edges; empty on a legacy graph whose aggregates carry no composition. */
function compositionBadgeHtml(cid) {
  var c = commComposition[cid];
  if (!c) return '';
  return ' <span class="composition-badge" title="code nodes / doc nodes / code-doc edges">'
    + '\uD83D\uDD27 ' + badgeCount(c.code) + ' / \uD83D\uDCC4 ' + badgeCount(c.doc)
    + ' / \uD83C\uDF09 ' + badgeCount(c.code_doc_edges) + '</span>';
}

/** A payload count as a plain number (never markup). */
function badgeCount(v) {
  var n = Number(v);
  return isFinite(n) ? n : 0;
}

function onNetworkClick(params) {
  if (params.nodes.length > 0) {
    var nodeId = String(params.nodes[0]);
    if (nodeId.startsWith('comm_')) {
      // A community dot drills into that community (a new position).
      navigateTo({ depth: 'Community', selection: parseInt(nodeId.slice(5), 10), node: null });
    } else {
      dispatch('SET_NODE', nodeId);
    }
  }
}

// ---------------------------------------------------------------------------
// Main render dispatcher
// ---------------------------------------------------------------------------

/** The depth selector and hop input of the document shell (`depthSelector` /
    `neighborhoodHops`); the older ids are accepted for documents built before
    them. */
function depthSelectEl() {
  return document.getElementById('depthSelector') || document.getElementById('depthSelect');
}
function hopsInputEl() {
  return document.getElementById('neighborhoodHops') || document.getElementById('hopsInput');
}

/** What the canvas depends on. A state change that keeps this key (selecting a
    node inside the shown graph, toggling the help overlay) does not re-layout. */
var lastGraphKey = null;
function graphKey(state) {
  var textEl = document.getElementById('facetText');
  return JSON.stringify([
    state.depth,
    state.depth === 'Community' ? state.selection : null,
    state.depth === 'Custom' ? state.node : null,
    state.depth === 'Custom' ? state.hops : null,
    activeFacetKeys(state.facets),
    textEl ? textEl.value : ''
  ]);
}

function render() {
  // Sync depth selector UI
  var depthSelect = depthSelectEl();
  if (depthSelect) depthSelect.value = viewerState.depth.toLowerCase();
  syncDepthOptions();

  // Sync hops input visibility
  var hopsInput = hopsInputEl();
  if (hopsInput) {
    hopsInput.style.display = viewerState.depth === 'Custom' ? 'inline-block' : 'none';
    hopsInput.value = viewerState.hops;
  }

  var key = graphKey(viewerState);
  if (!network || key !== lastGraphKey) {
    // Render facets based on current base data
    var baseNodes = viewerState.depth === 'Community'
      ? (commToNodes[viewerState.selection] || [])
      : allNodes;
    var baseEdges = viewerState.depth === 'Community'
      ? allEdges.filter(function(e) {
          var s = viewerState.selection;
          return nodeCommMap[e.from] === s && nodeCommMap[e.to] === s;
        })
      : allEdges;
    renderFacets(baseNodes, baseEdges);

    // Render graph (a replaced dataset drops any path overlay drawn on the old one)
    var pathIds = detachPathOverlay();
    // A declined confirm() leaves the key unset, so the next render asks again.
    if (renderGraph() !== false) lastGraphKey = key;
    if (pathIds && viewerState.depth !== 'Overview') showPathOverlay(pathIds);
  }

  // Render legend
  renderLegend();

  // Navigation surfaces derived from the state
  renderNavigation();
}

// ---------------------------------------------------------------------------
// Overview data builders
// ---------------------------------------------------------------------------

function buildOverviewData() {
  var nodes = communityAggregates.map(function(c) {
    var size = Math.max(4, Math.min(20, Math.sqrt(c.member_count) * 2));
    return {
      id:          'comm_' + c.id,
      label:       '',
      title:       c.label + ' — ' + c.member_count + ' members, cohesion: ' + c.cohesion.toFixed(3),
      color:       { background: c.color, border: '#1a1a2e', highlight: c.color, hover: c.color },
      size:        size,
      shape:       'dot',
      font:        { size: 0 },
      borderWidth: 1,
      group:       c.id
    };
  });

  var edges = [];
  var seen = Object.create(null);
  allEdges.forEach(function(e) {
    var sc = nodeCommMap[e.from];
    var tc = nodeCommMap[e.to];
    if (sc !== undefined && tc !== undefined && sc !== tc) {
      var key = Math.min(sc, tc) + '-' + Math.max(sc, tc);
      if (!seen[key]) {
        seen[key] = true;
        edges.push({
          from:   'comm_' + Math.min(sc, tc),
          to:     'comm_' + Math.max(sc, tc),
          color:  { color: '#3a3a5e', opacity: 0.3 },
          width:  1,
          smooth: false,
          dashes: true
        });
      }
    }
  });

  return { nodes: nodes, edges: edges };
}

function buildDrilldownData(cid) {
  var members = commToNodes[cid] || [];
  var memberIds = Object.create(null);
  members.forEach(function(n) { memberIds[n.id] = true; });
  var edges = allEdges.filter(function(e) { return memberIds[e.from] && memberIds[e.to]; });
  return { nodes: members.slice(), edges: edges };
}

// ---------------------------------------------------------------------------
// Legend (non-mutating)
// ---------------------------------------------------------------------------

function renderLegend() {
  var container = document.getElementById('legendList');
  if (!container) return;

  // Sort a copy; do NOT mutate the source array
  var sorted = communityAggregates.slice()
    .sort(function(a, b) { return b.member_count - a.member_count; })
    .slice(0, 20);

  var html = '<div class="legend-divider">Communities</div>';
  sorted.forEach(function(c) {
    var active = (viewerState.facets['comm:' + c.id]) ? ' active' : '';
    html += '<div class="legend-item' + active + '" data-comm="' + c.id + '">'
      + '<div class="legend-dot" style="background:' + c.color + '"></div>'
      + '<span class="legend-label">' + escHtml(c.label) + '</span>'
      + '<span class="legend-count">' + c.member_count + '</span>'
      + compositionBadgeHtml(c.id)
      + '</div>';
  });

  // Relation key
  html += '<div class="legend-divider">Edge Relations</div>';
  var shownRels = Object.create(null);
  allEdges.forEach(function(e) { if (e.relation) shownRels[e.relation] = true; });
  Object.keys(shownRels).sort().forEach(function(rel) {
    var st = edgeStyle(rel);
    var lineColor = st.color.color || '#888';
    var dash = st.dashes ? 'stroke-dasharray="4 2"' : '';
    html += '<div class="legend-item">'
      + '<svg class="legend-line" height="10" viewBox="0 0 20 10"><line x1="0" y1="5" x2="20" y2="5" stroke="' + lineColor + '" stroke-width="2" ' + dash + '/></svg>'
      + '<span class="legend-label">' + escHtml(rel) + '</span>'
      + '</div>';
  });

  container.innerHTML = html;
  container.querySelectorAll('.legend-item[data-comm]').forEach(function(item) {
    item.addEventListener('click', function() {
      dispatch('TOGGLE_FACET', 'comm:' + this.getAttribute('data-comm'));
    });
  });
}

// ---------------------------------------------------------------------------
// Node detail panel
// ---------------------------------------------------------------------------

function showNodeDetail(nodeId) {
  var node = allNodes.find(function(n) { return n.id === nodeId; });
  if (!node) return;

  var info = document.getElementById('selectedInfo');
  if (!info) return;
  info.style.display = 'block';

  document.getElementById('selectedLabel').textContent = node.label;

  var kindEl = document.getElementById('selectedKind');
  if (kindEl) kindEl.textContent = node.kind || '';

  var fileEl = document.getElementById('selectedFile');
  if (fileEl) fileEl.textContent = (node.source_file || '') + (node.line ? ':' + node.line : '');

  var commEl = document.getElementById('selectedCommunity');
  if (commEl) {
    var lbl = commLabel[node.community_id] || ('Community ' + node.community_id);
    commEl.innerHTML = escHtml(lbl) + compositionBadgeHtml(node.community_id);
  }

  var detailEl = document.getElementById('selectedDetail');
  if (detailEl) {
    detailEl.innerHTML =
      '<div class="detail-row"><span class="detail-key">Degree</span><span class="detail-value">' + (node.degree || 0) + '</span></div>'
      + '<div class="detail-row"><span class="detail-key">Bridge</span><span class="detail-value">' + (node.is_bridge ? 'yes' : 'no') + '</span></div>'
      + '<div class="detail-row"><span class="detail-key">Kind</span><span class="detail-value">' + escHtml(node.kind || '') + '</span></div>'
      + (node.display_id !== undefined
          ? '<div class="detail-row"><span class="detail-key">Id</span><span class="detail-value">' + escHtml(node.display_id) + '</span></div>'
          : '')
      + '<div class="detail-row"><span class="detail-key">Type</span><span class="detail-value">' + fileTypeName(node.file_type) + '</span></div>';
  }

  // Neighbours grouped by relation
  renderNeighbours(nodeId);

  // Signature: fetch from /api/explain if served, omit on file://
  fetchSignature(nodeId);
}

var MAX_NEIGHBOURS_PER_GROUP = 8;

function renderNeighbours(nodeId) {
  var el = document.getElementById('selectedNeighbors');
  if (!el) return;

  var inByRel = Object.create(null), outByRel = Object.create(null);
  allEdges.forEach(function(e) {
    if (e.to === nodeId) {
      if (!inByRel[e.relation]) inByRel[e.relation] = [];
      inByRel[e.relation].push(e.from);
    }
    if (e.from === nodeId) {
      if (!outByRel[e.relation]) outByRel[e.relation] = [];
      outByRel[e.relation].push(e.to);
    }
  });

  function chipHtml(nid, dir) {
    var n = allNodes.find(function(x) { return x.id === nid; });
    var lbl = n ? n.label : nid;
    return '<span class="neighbor-chip" data-nodeid="' + escAttr(nid) + '">'
      + '<span class="dir">' + dir + '</span> '
      + escHtml(lbl)
      + '</span>';
  }

  function groupHtml(byRel, arrow) {
    var html = '';
    Object.keys(byRel).sort().forEach(function(rel) {
      var ids = byRel[rel];
      html += '<div class="neighbor-group">'
        + '<div class="neighbor-group-title">' + arrow + ' ' + escHtml(rel) + '</div>';
      var shown = ids.slice(0, MAX_NEIGHBOURS_PER_GROUP);
      shown.forEach(function(nid) { html += chipHtml(nid, arrow); });
      var more = ids.length - shown.length;
      if (more > 0) html += '<div class="neighbor-more">and ' + more + ' more</div>';
      html += '</div>';
    });
    return html;
  }

  el.innerHTML = groupHtml(inByRel, '←') + groupHtml(outByRel, '→');

  el.querySelectorAll('.neighbor-chip[data-nodeid]').forEach(function(chip) {
    chip.addEventListener('click', function() {
      focusNode(this.getAttribute('data-nodeid'));
    });
  });
}

function fetchSignature(nodeId) {
  var sigEl = document.getElementById('selectedSignature');
  if (!sigEl) return;
  sigEl.style.display = 'none';
  sigEl.innerHTML = '';

  // Detect if served (not file://)
  if (typeof window !== 'undefined' && window.location && window.location.protocol === 'file:') {
    return; // Degrade silently on file://
  }
  if (externalPayloadActive) return; // /api/explain knows the pipeline graph only

  // Try /api/explain
  try {
    var url = '/api/explain?id=' + encodeURIComponent(nodeId);
    fetch(url).then(function(r) {
      if (!r.ok) return null;
      return r.json();
    }).then(function(data) {
      if (!data || !data.signature) return;
      sigEl.style.display = 'block';
      sigEl.innerHTML = '<div class="signature-label">Signature</div>'
        + '<div class="signature">' + escHtml(data.signature) + '</div>';
    }).catch(function() { /* ignore */ });
  } catch (e) { /* ignore */ }
}

// ---------------------------------------------------------------------------
// Search (debounced /api/query with client-side fallback)
// ---------------------------------------------------------------------------

function debounce(fn, ms) {
  var timer = null;
  return function() {
    var args = arguments;
    var ctx = this;
    clearTimeout(timer);
    timer = setTimeout(function() { fn.apply(ctx, args); }, ms);
  };
}

function showSearchResults(query) {
  var el = document.getElementById('searchResults');
  var list = document.getElementById('resultsList');
  var countEl = document.getElementById('searchCount');

  if (!query || query.length < 2) {
    el.classList.remove('active');
    list.innerHTML = '';
    if (countEl) countEl.textContent = '';
    resetHighlight();
    return;
  }

  // Try API if served, fall back to substring
  var isFileUrl = typeof window !== 'undefined' && window.location && window.location.protocol === 'file:';
  if (!isFileUrl && !externalPayloadActive) {
    tryApiSearch(query, el, list, countEl);
  } else {
    renderSubstringResults(query, el, list, countEl);
  }
}

function tryApiSearch(query, el, list, countEl) {
  var url = '/api/query?q=' + encodeURIComponent(query);
  fetch(url).then(function(r) {
    if (!r.ok) throw new Error('API error');
    return r.json();
  }).then(function(data) {
    renderApiResults(data, el, list, countEl);
  }).catch(function() {
    renderSubstringResults(query, el, list, countEl);
  });
}

function renderApiResults(data, el, list, countEl) {
  if (!data) return;
  el.classList.add('active');

  var html = '';
  if (data.verdict) {
    html += '<div class="search-verdict">' + escHtml(data.verdict)
      + (data.best_score !== undefined ? ' (score: ' + data.best_score.toFixed(2) + ')' : '')
      + '</div>';
  }
  if (data.suggestions && data.suggestions.length > 0) {
    html += '<div class="search-suggestions">Suggestions: '
      + data.suggestions.map(function(s) { return '<a>' + escHtml(s) + '</a>'; }).join(' ')
      + '</div>';
  }
  list.innerHTML = html;

  var results = data.results || data.nodes || [];
  if (countEl) countEl.textContent = results.length + ' found';

  results.forEach(function(r) {
    var nid = r.id || r.hash || '';
    var isFiltered = !allNodes.some(function(n) { return n.id === nid; });
    var div = document.createElement('div');
    div.className = 'result-item scored' + (isFiltered ? ' filtered' : '');
    div.setAttribute('data-nodeid', nid);
    div.innerHTML = '<div class="rlabel">' + escHtml(r.label || r.name || nid) + '</div>'
      + (r.source_file ? '<div class="rfile">' + escHtml(shortPath(r.source_file)) + '</div>' : '')
      + (isFiltered ? '<div class="filtered-note">filtered out</div>' : '');
    div.addEventListener('click', function() { focusNode(nid); });
    list.appendChild(div);
  });
}

function renderSubstringResults(query, el, list, countEl) {
  var q = query.toLowerCase();
  var facets = viewerState.facets;
  var hasFacets = Object.keys(facets).length > 0;

  var matches = allNodes.filter(function(n) {
    return (n.label || '').toLowerCase().indexOf(q) !== -1
      || ((n.source_file || '').toLowerCase().indexOf(q) !== -1);
  });

  if (countEl) countEl.textContent = matches.length + ' found';

  if (matches.length === 0) {
    el.classList.add('active');
    list.innerHTML = '<div class="no-results">No nodes found for "' + escHtml(query) + '"</div>';
    return;
  }

  matches.sort(function(a, b) { return a.label.localeCompare(b.label); });
  var shown = matches.slice(0, 50);

  // Check which are filtered by facets
  var visibleIds = Object.create(null);
  if (hasFacets) {
    var activeSet = applyFacets(allNodes, allEdges);
    activeSet.nodes.forEach(function(n) { visibleIds[n.id] = true; });
  }

  list.innerHTML = '';
  shown.forEach(function(n) {
    var isFiltered = hasFacets && !visibleIds[n.id];
    var div = document.createElement('div');
    div.className = 'result-item' + (isFiltered ? ' filtered' : '');
    div.setAttribute('data-nodeid', n.id);
    div.innerHTML = '<div class="rlabel">' + escHtml(n.label) + '</div>'
      + '<div class="rfile">' + escHtml(shortPath(n.source_file)) + '</div>'
      + '<div class="rcommunity">' + escHtml(commLabel[n.community_id] || ('Community ' + n.community_id)) + '</div>'
      + (isFiltered ? '<div class="filtered-note">filtered out</div>' : '');
    div.addEventListener('click', function() { focusNode(n.id); });
    list.appendChild(div);
  });

  el.classList.add('active');
  highlightSubgraph(shown.map(function(n) { return n.id; }));
}

// ---------------------------------------------------------------------------
// Highlight / reset
// ---------------------------------------------------------------------------

function highlightSubgraph(nodeIds) {
  // One highlight at a time: undo the previous one so its colours are not saved as originals.
  resetHighlight();
  var idSet = Object.create(null);
  nodeIds.forEach(function(id) { idSet[id] = true; });
  var activeDataset = activeNodesDataset || overviewNodesDataset;
  if (!activeDataset) return;
  var nodes = activeDataset.get();
  var saved = Object.create(null);
  nodes.forEach(function(n) { saved[n.id] = { color: n.color, size: n.size, borderWidth: n.borderWidth }; });
  var updated = nodes.map(function(n) {
    if (idSet[n.id]) {
      return Object.assign({}, n, { color: { background: '#fbbf24', opacity: 1 }, size: (n.size || 10) * 1.5, borderWidth: 3 });
    } else {
      var bg = (n.color && n.color.background) || '#888';
      return Object.assign({}, n, { color: { background: bg, opacity: 0.2 }, borderWidth: 1 });
    }
  });
  activeDataset.update(updated);
  currentHighlightedNodes = { dataset: activeDataset, saved: saved, ids: nodeIds };
}

/** Undo the highlight exactly: every node gets back its own colour, size and
    border. An option the node never set is passed as null, which vis-network
    reads as "back to the default" (an undefined value would be ignored). */
function resetHighlight() {
  if (!currentHighlightedNodes) return;
  var dataset = currentHighlightedNodes.dataset;
  var saved = currentHighlightedNodes.saved;
  var restored = [];
  dataset.get().forEach(function(n) {
    var o = saved[n.id];
    if (o) restored.push(Object.assign({}, n, { color: unsetAsNull(o.color), size: unsetAsNull(o.size), borderWidth: unsetAsNull(o.borderWidth) }));
  });
  dataset.update(restored);
  currentHighlightedNodes = null;
}

function unsetAsNull(v) { return v === undefined ? null : v; }

function focusNode(nodeId) {
  dispatch('SET_NODE', nodeId);
  if (network && activeNodesDataset && activeNodesDataset.get(nodeId)) {
    network.focus(nodeId, { scale: 1.5, animation: false });
  }
}

// ---------------------------------------------------------------------------
// Utility helpers
// ---------------------------------------------------------------------------

function escHtml(s) {
  if (!s && s !== 0) return '';
  return String(s).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
}

function escAttr(s) {
  return escHtml(s);
}

function shortPath(filePath) {
  if (!filePath) return '';
  var parts = filePath.split('/');
  return parts.slice(-2).join('/');
}

// ===========================================================================
// Viewer navigation (openspec change `viewer-navigation`)
//
// URL hash codec + restore precedence, browser-history integration, on-screen
// back/forward, breadcrumb, keyboard map + help overlay, and a client-side
// shortest path. The semantics mirror the Lean model in the Graphos repo
// (openspec/changes/viewer-navigation/lean/): positions are Overview,
// Community c, and Community c + node n; Full and Custom depths follow the same
// rules with "All nodes" / the N-hop neighbourhood as their middle level.
// ===========================================================================

// ---------------------------------------------------------------------------
// State <-> URL hash codec
//   #d=community&c=483&n=mod_Auth&h=2&f=ft:1,kind:Module
//   d depth, c community id, n node id, h hop radius, f active facets.
//   searchResults is derived and never encoded. Unknown keys are ignored.
// ---------------------------------------------------------------------------

function clampHops(n) {
  var v = parseInt(n, 10);
  if (isNaN(v)) return 2;
  return Math.max(1, Math.min(6, v));
}

function activeFacetKeys(facets) {
  return Object.keys(facets || {}).filter(function(k) { return facets[k]; }).sort();
}

/** Percent-encode one hash value; ':' stays readable (it is no delimiter here). */
function hashPart(s) {
  return encodeURIComponent(String(s)).replace(/%3A/gi, ':');
}

/** The navigable subset of a state, in a canonical comparable shape. */
function navSubset(state) {
  return {
    depth: state.depth,
    selection: (state.selection === undefined || state.selection === null) ? null : state.selection,
    node: state.node || null,
    hops: state.hops,
    facets: activeFacetKeys(state.facets)
  };
}

/** Encode the navigable state (without '#'). Past HASH_MAX_LENGTH the facets
    are dropped and depth + selection + node + hops are kept. */
function encodeHash(state) {
  var head = state.view ? ['v=' + hashPart(state.view), 'd=' + String(state.depth).toLowerCase()]
                        : ['d=' + String(state.depth).toLowerCase()];
  if (state.selection !== null && state.selection !== undefined) head.push('c=' + state.selection);
  if (state.node) head.push('n=' + hashPart(state.node));
  head.push('h=' + clampHops(state.hops));
  var base = head.join('&');
  var keys = activeFacetKeys(state.facets);
  if (keys.length === 0) return base;
  var full = base + '&f=' + keys.map(hashPart).join(',');
  return full.length <= HASH_MAX_LENGTH ? full : base;
}

/** Decode a hash ('#...' or bare). Returns a state, or null for an empty or
    malformed hash. Never throws. */
function decodeHash(hash) {
  try {
    if (typeof hash !== 'string') return null;
    var raw = hash.charAt(0) === '#' ? hash.slice(1) : hash;
    if (!raw) return null;
    var fields = Object.create(null);
    var parts = raw.split('&');
    for (var i = 0; i < parts.length; i++) {
      if (!parts[i]) continue;
      var eq = parts[i].indexOf('=');
      if (eq <= 0) return null;
      var k = parts[i].slice(0, eq);
      if (k in fields) return null;
      fields[k] = parts[i].slice(eq + 1);
    }
    var depth = null;
    DEPTHS.forEach(function(d) { if (d.toLowerCase() === fields.d) depth = d; });
    if (!depth) return null;
    var state = initialState();
    state.depth = depth;
    if (fields.c !== undefined) {
      if (!/^-?\d+$/.test(fields.c)) return null;
      state.selection = parseInt(fields.c, 10);
    }
    if (fields.n !== undefined) {
      var node = decodeURIComponent(fields.n);
      if (!node) return null;
      state.node = node;
    }
    if (fields.h !== undefined) {
      if (!/^\d+$/.test(fields.h)) return null;
      state.hops = clampHops(fields.h);
    }
    state.view = null;
    if (fields.v !== undefined) {
      var v = decodeURIComponent(fields.v);
      if (!v) return null;
      state.view = v;
    }
    if (fields.f !== undefined && fields.f !== '') {
      var items = fields.f.split(',');
      for (var j = 0; j < items.length; j++) {
        var key = decodeURIComponent(items[j]);
        if (!FACET_KEY_PATTERN.test(key)) return null;
        state.facets[key] = true;
      }
    }
    return state;
  } catch (e) {
    return null;
  }
}

function communityExists(cid) {
  if (cid === null || cid === undefined) return false;
  return Object.prototype.hasOwnProperty.call(commToNodes, cid)
      || Object.prototype.hasOwnProperty.call(commLabel, cid);
}

/** The largest community (most members), or null when there is none. */
function largestCommunityId() {
  var best = null;
  communityAggregates.forEach(function(c) {
    if (best === null || c.member_count > best.member_count) best = c;
  });
  return best ? best.id : null;
}

/** Facet values present in the loaded graph: a facet naming anything else
    (a link from another graph) is dropped, like a stale node. Built on first
    use: the first loadState() runs before this part of the file. */
var knownFacetKeys = null;
function isKnownFacet(key) {
  if (!knownFacetKeys) {
    knownFacetKeys = Object.create(null);
    knownFacetKeys['bridge:yes'] = true;
    knownFacetKeys['bridge:no'] = true;
    allNodes.forEach(function(n) {
      knownFacetKeys['ft:' + n.file_type] = true;
      if (n.kind) knownFacetKeys['kind:' + n.kind] = true;
      if (n.community_id !== undefined && n.community_id !== null) knownFacetKeys['comm:' + n.community_id] = true;
    });
    allEdges.forEach(function(e) { if (e.relation) knownFacetKeys['rel:' + e.relation] = true; });
  }
  return knownFacetKeys[key] === true;
}

/**
 * Normalise a state from any source (hash, sessionStorage, NAVIGATE payload):
 * the stale-reference check (unknown community or node -> Overview, tuning
 * kept, no error), the legacy session shape (node id held in `selection`),
 * and the shape each depth expects.
 */
function sanitizeState(s) {
  var out = initialState();
  out.depth = DEPTHS.indexOf(s.depth) !== -1 ? s.depth : 'Overview';
  out.hops = clampHops(s.hops);
  activeFacetKeys(s.facets).forEach(function(k) {
    if (FACET_KEY_PATTERN.test(k) && isKnownFacet(k)) out.facets[k] = true;
  });
  var sel = (s.selection === undefined) ? null : s.selection;
  var node = s.node || null;
  if (typeof sel === 'string') {
    if (/^-?\d+$/.test(sel)) { sel = parseInt(sel, 10); }
    else { if (!node) node = sel; sel = null; }
  }
  var stale = (sel !== null && !communityExists(sel)) || (node !== null && !nodeById[node]);
  if (stale) { out.depth = supportedDepth('Overview'); return out; }  // default position, tuning kept
  if (out.depth === 'Overview') { sel = null; node = null; }
  else if (out.depth === 'Community' && sel === null) {
    if (node && communityExists(nodeCommMap[node])) sel = nodeCommMap[node];
    else { out.depth = 'Overview'; node = null; }
  } else if (out.depth === 'Full' || out.depth === 'Custom') {
    sel = null;
  }
  out.selection = sel;
  out.node = node;
  // A payload without aggregates (a view) has no Overview/Community depth.
  if (supportedDepth(out.depth) !== out.depth) {
    out.depth = supportedDepth(out.depth);
    out.selection = null;
  }
  return out;
}

/** Restore precedence: URL hash -> sessionStorage -> initial state. */
function restoreState(hash, session) {
  var fromHash = decodeHash(hash);
  if (fromHash) return sanitizeState(fromHash);
  if (session && typeof session === 'object' && typeof session.depth === 'string') {
    return sanitizeState(session);
  }
  return initialState();
}

// ---------------------------------------------------------------------------
// History integration
//   Position actions push one entry; tuning actions replace the current one.
//   Each entry carries only its index ({gvNav: i}) so the on-screen controls
//   know whether a step back/forward exists; the hash is the state.
// ---------------------------------------------------------------------------

var NAV_ACTION_MODES = {
  SET_DEPTH: 'push', SET_SELECTION: 'push', SET_NODE: 'push', NAVIGATE: 'push',
  SET_HOPS: 'replace', SET_FACETS: 'replace', TOGGLE_FACET: 'replace',
  SET_SEARCH: 'none'
};

function historyModeFor(action) {
  return NAV_ACTION_MODES[action] || 'replace';
}

/** The hash this viewer just wrote through `location` (History API refused):
    the hashchange it fires is our own write, not an external navigation. */
var ownLocationWrite = null;

var navIndex = 0;   // index of the current entry among this viewer's entries
var navMax = 0;     // index of the newest entry (forward exists while navIndex < navMax)

function persistNavMax() {
  try { sessionStorage.setItem('graphos_viewer_nav_max', String(navMax)); } catch (e) { /* ignore */ }
}

function writeHash(state, mode) {
  if (mode === 'none' || typeof window === 'undefined' || !window.location) return;
  var target = '#' + encodeHash(state);
  if (window.location.hash === target) return;
  if (mode === 'push') { navIndex += 1; navMax = navIndex; persistNavMax(); }
  try {
    if (mode === 'push') window.history.pushState({ gvNav: navIndex }, '', target);
    else window.history.replaceState({ gvNav: navIndex }, '', target);
  } catch (e) {
    // History API refused (some file:// setups): a fragment-only change is
    // still a same-document navigation, never a reload.
    try {
      ownLocationWrite = target;
      if (mode === 'push') window.location.hash = target;
      else window.location.replace(target);
    } catch (e2) { ownLocationWrite = null; /* address bar stays as it was */ }
  }
  renderNavControls();
}

/** Back/Forward, a hand-edited hash, or a pasted link: the URL is the source,
    applied through the same restore path as page load. */
function onExternalNavigation() {
  var st = window.history.state;
  var hash = window.location.hash || '';
  if (ownLocationWrite !== null) {
    // Our own fallback write (a fragment change fires popstate and then
    // hashchange): already counted in writeHash, nothing to apply. The mark
    // stays until another address shows up.
    if (ownLocationWrite === hash) { renderNavControls(); return; }
    ownLocationWrite = null;
  }
  if (st && typeof st.gvNav === 'number') {
    navIndex = st.gvNav;
  } else {
    // An entry this viewer did not create (typed URL): it is the newest one.
    navIndex += 1;
    navMax = navIndex;
    persistNavMax();
    try { window.history.replaceState({ gvNav: navIndex }, '', hash || '#'); } catch (e) { /* ignore */ }
  }
  if (hash === '#' + encodeHash(viewerState)) { renderNavControls(); return; }
  var decoded = decodeHash(hash);
  if (decoded && decoded.view !== currentView) { switchPayloadFor(hash, decoded.view); return; }
  var target = restoreState(hash, null);
  target.searchResults = viewerState.searchResults;
  applyState(target, 'none');
  // A stale or malformed link is rewritten in place to the position shown.
  writeHash(target, 'replace');
}

function initHistory() {
  var st = null;
  try { st = window.history.state; } catch (e) { /* ignore */ }
  if (st && typeof st.gvNav === 'number') {
    navIndex = st.gvNav;
    var stored = NaN;
    try { stored = parseInt(sessionStorage.getItem('graphos_viewer_nav_max'), 10); } catch (e) { /* ignore */ }
    navMax = isNaN(stored) ? navIndex : Math.max(stored, navIndex);
  } else {
    navIndex = 0;
    navMax = 0;
    persistNavMax();
  }
  // Stamp the landing entry with its index and the canonical hash (a view's
  // address waiting for the selector keeps its hash until it is resolved).
  var target = pendingBootView ? pendingBootView.hash : '#' + encodeHash(viewerState);
  try { window.history.replaceState({ gvNav: navIndex }, '', target); }
  catch (e) {
    if (window.location.hash !== target) {
      ownLocationWrite = target;
      try { window.location.replace(target); } catch (e2) { ownLocationWrite = null; }
    }
  }
  window.addEventListener('popstate', onExternalNavigation);
  window.addEventListener('hashchange', onExternalNavigation);
}

function canGoBack() { return navIndex > 0; }
function canGoForward() { return navIndex < navMax; }

/** Jump to a position (breadcrumb, community dot, Escape): one history entry. */
function navigateTo(position) {
  applyState(reduceState(viewerState, 'NAVIGATE', position), 'push');
}

function renderNavControls() {
  var back = document.getElementById('navHistoryBack');
  var fwd = document.getElementById('navHistoryForward');
  if (back) back.disabled = !canGoBack();
  if (fwd) fwd.disabled = !canGoForward();
}

// ---------------------------------------------------------------------------
// Breadcrumb: a pure derivation of the state (no state of its own)
// ---------------------------------------------------------------------------

function communityLabelOf(cid) {
  return commLabel[cid] || String(cid);
}

/** Segments from Overview to the current level. Each ancestor carries the
    position it navigates to; the current (last) segment has none. */
function breadcrumbSegments(state) {
  var segs = [{ label: 'Overview', title: 'Overview',
                target: { depth: 'Overview', selection: null, node: null } }];
  var n = state.node ? nodeById[state.node] : null;
  var nodeLabel = state.node ? ((n && n.label) || state.node) : null;
  if (state.depth === 'Community' && state.selection !== null && state.selection !== undefined) {
    var cl = communityLabelOf(state.selection);
    segs.push({ label: cl, title: cl,
                target: { depth: 'Community', selection: state.selection, node: null } });
  } else if (state.depth === 'Full') {
    segs.push({ label: 'All nodes', title: 'All nodes',
                target: { depth: 'Full', selection: null, node: null } });
  } else if (state.depth === 'Custom') {
    var hl = state.hops + '-hop neighbourhood' + (nodeLabel ? ' of ' + nodeLabel : '');
    segs.push({ label: hl, title: hl, target: null });
    nodeLabel = null;  // the neighbourhood segment already names its centre
  }
  if (nodeLabel && state.depth !== 'Overview') {
    segs.push({ label: nodeLabel, title: nodeLabel, target: null });
  }
  segs[segs.length - 1].target = null;
  return segs;
}

/** Escape's position step: close the panel, else up one level. Always equal to
    the parent breadcrumb segment. null at the Overview (nothing above it). */
function escapeState(state) {
  if (state.depth === 'Overview') return null;
  if (state.node && (state.depth === 'Community' || state.depth === 'Full')) {
    return { depth: state.depth, selection: state.selection, node: null };
  }
  return { depth: 'Overview', selection: null, node: null };
}

function renderBreadcrumb() {
  var el = document.getElementById('breadcrumb');
  if (!el) return;
  var segs = breadcrumbSegments(viewerState);
  var html = '';
  segs.forEach(function(seg, i) {
    if (i > 0) html += '<span class="breadcrumb-sep" aria-hidden="true">▸</span>';
    if (seg.target) {
      html += '<button type="button" class="breadcrumb-link" data-crumb="' + i + '" title="' + escAttr(seg.title) + '">'
        + escHtml(seg.label) + '</button>';
    } else {
      html += '<span class="breadcrumb-current" aria-current="location" title="' + escAttr(seg.title) + '">'
        + escHtml(seg.label) + '</span>';
    }
  });
  el.innerHTML = html;
  el.querySelectorAll('.breadcrumb-link[data-crumb]').forEach(function(btn) {
    btn.addEventListener('click', function() {
      var seg = segs[parseInt(this.getAttribute('data-crumb'), 10)];
      if (seg && seg.target) navigateTo(seg.target);
    });
  });
}

// ---------------------------------------------------------------------------
// Detail panel + network selection follow the state
// ---------------------------------------------------------------------------

var lastPanelNode = null;

function renderDetailPanel() {
  var info = document.getElementById('selectedInfo');
  var node = viewerState.node;
  if (!node) {
    if (info) info.style.display = 'none';
    lastPanelNode = null;
    return;
  }
  if (node !== lastPanelNode || (info && info.style.display === 'none')) {
    showNodeDetail(node);
    lastPanelNode = node;
  }
}

function syncNetworkSelection() {
  if (!network || !activeNodesDataset) return;
  var node = viewerState.node;
  try {
    if (node && activeNodesDataset.get(node)) network.selectNodes([node]);
    else network.unselectAll();
  } catch (e) { /* network not ready */ }
}

function renderNavigation() {
  syncNetworkSelection();
  renderDetailPanel();
  renderBreadcrumb();
  renderNavControls();
  renderPathPanel();
}

// ---------------------------------------------------------------------------
// Keyboard map: one declarative table drives the handler AND the help overlay.
// vis-network keeps its own keyboard pan/zoom (arrows, +/-, page up/down);
// the table only claims keys vis does not use.
// ---------------------------------------------------------------------------

var SHORTCUTS = [
  { key: '/',      label: '/',   whileTyping: false, action: 'focusSearch',
    description: 'Focus the search input' },
  { key: 'Escape', label: 'Esc', whileTyping: true,  action: 'escape',
    description: 'Close this overlay, clear the text field, close the detail panel, go up one level, then clear the search highlight' },
  { key: 'f',      label: 'f',   whileTyping: false, action: 'fit',
    description: 'Fit the graph to the viewport' },
  { key: '?',      label: '?',   whileTyping: false, action: 'help',
    description: 'Show or hide this list of shortcuts' }
];

var SHORTCUT_ACTIONS = {
  focusSearch: function() {
    var input = document.getElementById('searchInput');
    if (input) { input.focus(); if (input.select) input.select(); }
  },
  escape: function(e) { escapeAction(e && e.target); },
  fit: function() { if (network) network.fit(); },
  help: function() { if (isHelpOpen()) closeHelp(); else openHelp(); }
};

function shortcutFor(key) {
  for (var i = 0; i < SHORTCUTS.length; i++) {
    if (SHORTCUTS[i].key === key) return SHORTCUTS[i];
  }
  return null;
}

/** Focus inside a text field: every shortcut but Escape is inert there. */
function isTypingTarget(el) {
  if (!el) return false;
  if (el.isContentEditable) return true;
  var tag = String(el.tagName || '').toUpperCase();
  if (tag === 'TEXTAREA' || tag === 'SELECT') return true;
  if (tag !== 'INPUT') return false;
  var type = String(el.type || 'text').toLowerCase();
  return ['checkbox', 'radio', 'button', 'submit', 'reset', 'range', 'color', 'file', 'image'].indexOf(type) === -1;
}

function onDocumentKeydown(e) {
  if (e.defaultPrevented || e.ctrlKey || e.metaKey || e.altKey || e.isComposing) return;
  var sc = shortcutFor(e.key);
  if (!sc) return;
  if (!sc.whileTyping && isTypingTarget(e.target)) return;  // the key types normally
  e.preventDefault();
  SHORTCUT_ACTIONS[sc.action](e);
}

/** Hierarchical dismissal: overlay -> text in the focused field -> detail
    panel -> one level up -> search highlight. */
function escapeAction(target) {
  if (isHelpOpen()) { closeHelp(); return; }
  var tag = target ? String(target.tagName || '').toUpperCase() : '';
  if ((tag === 'INPUT' || tag === 'TEXTAREA') && isTypingTarget(target) && target.value) {
    target.value = '';
    if (target.id === 'searchInput') clearSearch();
    else render();
    return;
  }
  var up = escapeState(viewerState);
  if (up) { navigateTo(up); return; }
  clearSearch();
}

function clearSearch() {
  var input = document.getElementById('searchInput');
  if (input) input.value = '';
  showSearchResults('');
  var btnReset = document.getElementById('btnReset');
  if (btnReset) btnReset.style.display = 'none';
  var countEl = document.getElementById('searchCount');
  if (countEl) countEl.textContent = '';
  resetHighlight();
}

function helpOverlayEl() { return document.getElementById('helpOverlay'); }

function isHelpOpen() {
  var el = helpOverlayEl();
  return !!(el && !el.hidden);
}

/** The overlay is generated from SHORTCUTS, so it cannot drift from the handler. */
function renderHelpOverlay() {
  var el = helpOverlayEl();
  if (!el) return;
  var rows = SHORTCUTS.map(function(sc) {
    return '<dt><kbd class="help-key">' + escHtml(sc.label) + '</kbd></dt>'
      + '<dd class="help-desc">' + escHtml(sc.description) + '</dd>';
  }).join('');
  el.innerHTML = '<div class="help-dialog" role="dialog" aria-modal="true" aria-labelledby="helpTitle" tabindex="-1">'
    + '<h2 class="help-title" id="helpTitle">Keyboard shortcuts</h2>'
    + '<dl class="help-list">' + rows + '</dl>'
    + '<p class="help-note">Shortcuts other than Esc do nothing while you type in a text field. '
    + 'Browser Back and Forward step through viewer positions.</p>'
    + '</div>';
}

var helpReturnFocus = null;

function openHelp() {
  var el = helpOverlayEl();
  if (!el) return;
  renderHelpOverlay();
  el.hidden = false;
  // Focus moves into the dialog and comes back where it was on close.
  helpReturnFocus = document.activeElement || null;
  var dialog = el.querySelector ? el.querySelector('.help-dialog') : null;
  if (dialog && dialog.focus) dialog.focus();
}

function closeHelp() {
  var el = helpOverlayEl();
  if (!el || el.hidden) return;
  el.hidden = true;
  var back = helpReturnFocus;
  helpReturnFocus = null;
  if (back && back.focus) back.focus();
}

// ---------------------------------------------------------------------------
// Shortest path between two marked nodes (client-side, undirected, hop count
// as in CLI `graphos path`). The highlight is an overlay on the current view:
// depth, selection and facets are never touched by it.
// ---------------------------------------------------------------------------

var pathState = { from: null, to: null, ids: null, message: '', overlay: null };

/** BFS over the undirected adjacency built at load. Returns the node ids of
    one shortest path (both endpoints included), [id] when from === to, or
    null when either endpoint is unknown or no path exists. */
function shortestPath(fromId, toId) {
  if (!nodeById[fromId] || !nodeById[toId]) return null;
  if (fromId === toId) return [fromId];
  var parent = Object.create(null);
  parent[fromId] = null;
  var queue = [fromId];
  for (var head = 0; head < queue.length; head++) {
    var cur = queue[head];
    var nbs = Object.prototype.hasOwnProperty.call(adjMap, cur) ? adjMap[cur] : [];
    for (var i = 0; i < nbs.length; i++) {
      var nb = nbs[i];
      if (nb in parent) continue;
      parent[nb] = cur;
      if (nb === toId) {
        var path = [];
        for (var x = toId; x !== null; x = parent[x]) path.push(x);
        return path.reverse();
      }
      queue.push(nb);
    }
  }
  return null;
}

/** Relation of the hop a-b (either direction), for the path summary. */
function hopRelations(ids) {
  var wanted = Object.create(null);
  for (var i = 0; i + 1 < ids.length; i++) {
    wanted[ids[i] + '\u0000' + ids[i + 1]] = i;
    wanted[ids[i + 1] + '\u0000' + ids[i]] = i;
  }
  var rels = [];
  allEdges.forEach(function(e) {
    var k = e.from + '\u0000' + e.to;
    if (k in wanted && rels[wanted[k]] === undefined) rels[wanted[k]] = e.relation;
  });
  return rels;
}

function nodeLabelOf(id) {
  var n = nodeById[id];
  return (n && n.label) || id;
}

function setPathEndpoint(which, nodeId) {
  pathState[which] = nodeId;
  pathState.message = '';
  if (pathState.from && pathState.to) requestPath();
  renderPathPanel();
}

function requestPath() {
  var ids = shortestPath(pathState.from, pathState.to);
  if (!ids) {
    // No path: say so, leave the current highlighting untouched.
    pathState.message = 'No path between “' + nodeLabelOf(pathState.from)
      + '” and “' + nodeLabelOf(pathState.to) + '”.';
    return;
  }
  detachPathOverlay(true);
  pathState.ids = ids;
  showPathOverlay(ids);
}

/** Draw the path on the current dataset: path members missing from the view
    (other community, filtered out by a facet) are added beside their
    predecessor, the path edges are drawn on top, the rest is dimmed. */
function showPathOverlay(ids) {
  pathState.ids = ids;
  if (!network || !activeNodesDataset || !activeEdgesDataset) return;
  var present = Object.create(null);
  activeNodesDataset.getIds().forEach(function(id) { present[id] = true; });
  var positions = Object.create(null);
  try { positions = network.getPositions(ids.filter(function(id) { return present[id]; })); } catch (e) { /* ignore */ }
  var added = [];
  var last = null;
  ids.forEach(function(id) {
    if (present[id]) { last = positions[id] || last; return; }
    var base = last || { x: 0, y: 0 };
    var pos = { x: base.x + 90, y: base.y + 45 };
    added.push(Object.assign(styledNodes([nodeById[id]])[0], { x: pos.x, y: pos.y }));
    last = pos;
  });
  if (added.length) activeNodesDataset.add(added);
  var rels = hopRelations(ids);
  var edges = [];
  for (var i = 0; i + 1 < ids.length; i++) {
    edges.push({ id: 'gv_path_edge_' + i, from: ids[i], to: ids[i + 1], title: rels[i] || '',
                 color: { color: '#fbbf24', opacity: 1 }, width: 4, dashes: false, smooth: false });
  }
  if (edges.length) activeEdgesDataset.add(edges);
  highlightSubgraph(ids);
  pathState.overlay = {
    nodesDataset: activeNodesDataset, edgesDataset: activeEdgesDataset,
    addedNodeIds: added.map(function(n) { return n.id; }),
    addedEdgeIds: edges.map(function(e) { return e.id; })
  };
  try { network.fit({ nodes: ids, animation: false }); } catch (e) { /* ignore */ }
}

/** Remove the drawn overlay. Returns the path ids so a re-render can redraw
    them on the new dataset; `forget` also drops the ids. */
function detachPathOverlay(forget) {
  var ov = pathState.overlay;
  var ids = pathState.ids;
  if (ov && ov.nodesDataset === activeNodesDataset) {
    resetHighlight();
    if (ov.addedEdgeIds.length) ov.edgesDataset.remove(ov.addedEdgeIds);
    if (ov.addedNodeIds.length) ov.nodesDataset.remove(ov.addedNodeIds);
  }
  pathState.overlay = null;
  if (forget) pathState.ids = null;
  return ids;
}

/** The single clear action: back to the view as it was before the path. */
function clearPath() {
  detachPathOverlay(true);
  pathState.from = null;
  pathState.to = null;
  pathState.message = '';
  renderPathPanel();
}

function renderPathPanel() {
  var el = document.getElementById('pathPanel');
  if (!el) return;
  var node = viewerState.node;
  var html = '';
  if (node) {
    html += '<div class="path-actions">'
      + '<button type="button" class="path-btn" data-path="from">Path from here</button>'
      + '<button type="button" class="path-btn" data-path="to">Path to here</button>'
      + '</div>';
  }
  if (pathState.from || pathState.to) {
    html += '<div class="path-endpoints">'
      + '<span class="path-endpoint">From: ' + escHtml(pathState.from ? nodeLabelOf(pathState.from) : '—') + '</span>'
      + '<span class="path-endpoint">To: ' + escHtml(pathState.to ? nodeLabelOf(pathState.to) : '—') + '</span>'
      + '</div>';
  }
  if (pathState.message) {
    html += '<div class="path-message">' + escHtml(pathState.message) + '</div>';
  }
  if (pathState.ids) {
    // After a no-path answer the earlier path stays drawn: say which one it is.
    var hops = pathState.ids.length - 1;
    var drawn = pathState.ids;
    html += '<div class="path-summary">'
      + (pathState.message
          ? 'Still shown: the path from ' + escHtml(nodeLabelOf(drawn[0])) + ' to '
            + escHtml(nodeLabelOf(drawn[drawn.length - 1])) + ', '
          : '')
      + hops + (hops === 1 ? ' hop: ' : ' hops: ')
      + drawn.map(function(id) { return escHtml(nodeLabelOf(id)); }).join(' → ')
      + '</div>';
  }
  if (pathState.from || pathState.to) {
    html += '<button type="button" class="path-btn path-clear" data-path="clear">Clear path</button>';
  }
  el.innerHTML = html;
  el.hidden = !html;
  el.style.display = html ? 'block' : 'none';
  el.querySelectorAll('.path-btn[data-path]').forEach(function(btn) {
    btn.addEventListener('click', function() {
      var what = this.getAttribute('data-path');
      if (what === 'clear') clearPath();
      else if (viewerState.node) setPathEndpoint(what, viewerState.node);
    });
  });
}

// ---------------------------------------------------------------------------
// Bootstrap
// ---------------------------------------------------------------------------

function initNavigation() {
  // The shell emits the bar hidden so a viewer without navigation shows nothing.
  var bar = document.getElementById('navBar');
  if (bar) bar.hidden = false;
  initHistory();
  var back = document.getElementById('navHistoryBack');
  if (back) back.addEventListener('click', function() { if (canGoBack()) window.history.back(); });
  var fwd = document.getElementById('navHistoryForward');
  if (fwd) fwd.addEventListener('click', function() { if (canGoForward()) window.history.forward(); });
  var helpBtn = document.getElementById('navHelp');
  if (helpBtn) helpBtn.addEventListener('click', function() { if (isHelpOpen()) closeHelp(); else openHelp(); });
  document.addEventListener('keydown', onDocumentKeydown);
  var overlay = helpOverlayEl();
  if (overlay) {
    overlay.addEventListener('click', function(e) { if (e.target === overlay) closeHelp(); });
  }
}

/** Expand the pipeline payload, restore the position (a pending `v=` is
    recorded here, after the data, for the view selector) and wire the page. */
function startViewer(payload) {
  pipelinePayload = payload;
  expandPayload(payload);
  knownFacetKeys = null;
  viewerState = loadState();

  // Depth selector (select element)
  var depthSelect = depthSelectEl();
  if (depthSelect) {
    depthSelect.addEventListener('change', function() {
      var depth = this.value.charAt(0).toUpperCase() + this.value.slice(1);
      dispatch('SET_DEPTH', depth);
    });
  }

  // Hops input
  var hopsInput = hopsInputEl();
  if (hopsInput) {
    hopsInput.addEventListener('change', function() {
      dispatch('SET_HOPS', parseInt(this.value, 10));
    });
  }

  // Facet free-text filter
  var facetText = document.getElementById('facetText');
  if (facetText) {
    facetText.addEventListener('input', debounce(function() { render(); }, 200));
  }

  // Search input (Escape in the field is handled by the keyboard map)
  var input = document.getElementById('searchInput');
  var btnReset = document.getElementById('btnReset');
  if (input) {
    var doSearch = debounce(function() {
      var q = input.value.trim();
      showSearchResults(q);
      if (btnReset) btnReset.style.display = q.length >= 2 ? 'inline-block' : 'none';
    }, 200);
    input.addEventListener('input', doSearch);
  }
  if (btnReset) {
    btnReset.addEventListener('click', clearSearch);
  }

  initNavigation();

  // Initial render
  render();
  var loading = document.getElementById('loading');
  if (loading) loading.style.display = 'none';
}

// ---------------------------------------------------------------------------
// Payload replacement hook for the view selector (json-graph-web-view)
// ---------------------------------------------------------------------------

/** Enable Overview/Community only when the payload has aggregates. */
function syncDepthOptions() {
  ['depthSelect', 'depthSelector'].forEach(function(id) {
    var sel = document.getElementById(id);
    if (!sel || !sel.options) return;
    for (var i = 0; i < sel.options.length; i++) {
      var v = sel.options[i].value;
      if (v === 'overview' || v === 'community') sel.options[i].disabled = !hasAggregates();
    }
    sel.value = viewerState.depth.toLowerCase();
  });
}

/** The tables expandPayload owns, to put back when a load fails. */
function snapshotPayloadTables() {
  return { allNodes: allNodes, allEdges: allEdges, communityAggregates: communityAggregates,
           nodeCommMap: nodeCommMap, commToNodes: commToNodes, adjMap: adjMap,
           commLabel: commLabel, commColor: commColor, commComposition: commComposition,
           nodeById: nodeById };
}

function restorePayloadTables(t) {
  allNodes = t.allNodes; allEdges = t.allEdges; communityAggregates = t.communityAggregates;
  nodeCommMap = t.nodeCommMap; commToNodes = t.commToNodes; adjMap = t.adjMap;
  commLabel = t.commLabel; commColor = t.commColor; commComposition = t.commComposition;
  nodeById = t.nodeById;
  knownFacetKeys = null;
}

function dropNetwork() {
  if (network) { try { network.destroy(); } catch (e) { /* ignore */ } network = null; }
  overviewNodesDataset = overviewEdgesDataset = null;
  drilldownNodesDataset = drilldownEdgesDataset = null;
  activeNodesDataset = activeEdgesDataset = null;
  currentHighlightedNodes = null;
}

/** Header text of the pipeline graph, kept while a view replaces it. */
var pipelineHeader = null;

function headerEls() {
  return {
    title: document.getElementById('headerTitle'),
    stats: typeof document.querySelector === 'function' ? document.querySelector('header .stats') : null
  };
}

function setHeader(title, stats) {
  var h = headerEls();
  if (h.title && typeof title === 'string') h.title.textContent = title;
  if (h.stats && typeof stats === 'string') h.stats.textContent = stats;
}

/** Listeners told which view is shown after every payload change. */
var payloadListeners = [];

/**
 * Render another interned payload on the same canvas.
 * meta: { viewId, external, title, stats, history, hash }
 *   viewId   the view file shown (null/absent: the embedded pipeline graph)
 *   history  'push' (default: a new entry), 'replace' or 'none'
 *   hash     restore this address's position (sanitized against the payload)
 * The payload is expanded and rendered before anything is committed: a
 * failure restores the previous payload, position and canvas, and rethrows.
 */
function loadPayload(payload, meta) {
  var m = meta || {};
  var before = snapshotPayloadTables();
  var prev = { view: currentView, external: externalPayloadActive, state: viewerState };
  expandPayload(payload);   // throws before changing anything
  knownFacetKeys = null;
  var nextView = m.viewId ? String(m.viewId) : null;
  if (currentView === null && nextView !== null) {
    var h = headerEls();
    pipelineHeader = { title: h.title ? h.title.textContent : undefined, stats: h.stats ? h.stats.textContent : undefined };
  }
  try {
    currentView = nextView;
    externalPayloadActive = !!m.external;
    pendingBootView = null;
    var target = m.hash ? restoreState(m.hash, null) : initialState();
    target.view = currentView;
    viewerState = target;
    dropNetwork();
    pathState.from = pathState.to = pathState.ids = pathState.overlay = null;
    pathState.message = '';
    lastPanelNode = null;

    var input = document.getElementById('searchInput');
    if (input) input.value = '';
    var results = document.getElementById('searchResults');
    if (results) results.classList.remove('active');
    var list = document.getElementById('resultsList');
    if (list) list.innerHTML = '';
    var info = document.getElementById('selectedInfo');
    if (info) info.style.display = 'none';
    if (nextView === null && pipelineHeader) setHeader(pipelineHeader.title, pipelineHeader.stats);
    setHeader(m.title, m.stats);

    saveState(viewerState);
    render();
  } catch (e) {
    restorePayloadTables(before);
    currentView = prev.view;
    externalPayloadActive = prev.external;
    viewerState = prev.state;
    dropNetwork();
    try { render(); } catch (e2) { /* keep the first error */ }
    throw e;
  }
  writeHash(viewerState, m.history || 'push');
  payloadListeners.forEach(function(fn) { try { fn(currentView); } catch (e) { /* ignore */ } });
}

/** Loads a view by id for Back/Forward and reloads: set by the view selector,
    returns a promise of {payload, meta}. */
var viewLoader = null;

/** The view load started by Back/Forward, shared by the popstate and
    hashchange of one step and by consecutive steps into the same view. */
var viewSwitch = null;

/** Back/Forward (or an edited address) crossed into another payload. */
function switchPayloadFor(hash, view) {
  if (view === null) {
    viewSwitch = null;
    loadPayload(pipelinePayload, { viewId: null, external: false, history: 'none', hash: hash });
    return;
  }
  var fallback = function() {
    if (currentView !== null) loadPayload(pipelinePayload, { viewId: null, external: false, history: 'replace' });
    else writeHash(viewerState, 'replace');
  };
  if (typeof viewLoader !== 'function') { fallback(); return; }
  if (viewSwitch && viewSwitch.view === view) return;   // already on its way
  var job = { view: view };
  viewSwitch = job;
  Promise.resolve().then(function() { return viewLoader(view); }).then(function(r) {
    if (viewSwitch !== job) return;   // superseded
    viewSwitch = null;
    // Apply the address shown now: further steps may have happened meanwhile.
    var now = window.location.hash || '';
    var d = decodeHash(now);
    if (!d || d.view !== view) return;
    loadPayload(r.payload, Object.assign({}, r.meta, { viewId: view, external: true, history: 'none', hash: now }));
  }).catch(function() {
    if (viewSwitch !== job) return;
    viewSwitch = null;
    var d = decodeHash(window.location.hash || '');
    if (d && d.view === view) fallback();
  });
}

/** The view a page was opened with (`v=` in its address), or null. */
function pendingView() {
  return pendingBootView ? pendingBootView.id : null;
}

/** Load the pending view (selector found it) or drop it: the address then
    shows the pipeline graph's position. */
function resolvePendingView(result) {
  var pending = pendingBootView;
  if (!pending) return;
  if (result && result.payload) {
    loadPayload(result.payload, Object.assign({}, result.meta,
      { viewId: pending.id, external: true, history: 'replace', hash: pending.hash }));
  } else {
    pendingBootView = null;
    writeHash(viewerState, 'replace');
  }
}

if (typeof window !== 'undefined') {
  window.graphosViewer = {
    loadPayload: loadPayload,
    embeddedPayload: function() { return pipelinePayload; },
    /** Settles once the pipeline graph has booted (true) or the page shows
        why it cannot (false); the view selector waits for it. */
    ready: function() { return bootPromise; },
    hasAggregates: hasAggregates,
    supportedDepth: supportedDepth,
    currentView: function() { return currentView; },
    pendingView: pendingView,
    resolvePendingView: resolvePendingView,
    setViewLoader: function(fn) { viewLoader = fn; },
    onPayloadChange: function(fn) { payloadListeners.push(fn); }
  };
}

// ---------------------------------------------------------------------------
// Boot (openspec change `viewer-remote-boot`)
//   Embedded mode: the document inlines the payload (_payloadData).
//   Remote mode: the payload marker is null and the document names the
//   endpoint (<meta name="graphos-payload-api">, default api/payload, same
//   origin only); graphos serve answers the same interned payload there. It
//   is fetched once and parsed once; like an inline payload it stays as the
//   pipeline payload, so a view can be left without refetching it.
//   On file:// nothing is fetched and the page says how to open the graph.
// ---------------------------------------------------------------------------

var DEFAULT_PAYLOAD_API = 'api/payload';

var FILE_PROTOCOL_MESSAGE =
  'This graph is too large to be embedded in graph.html, so it cannot be opened as a file. '
  + 'Serve it with graphos serve (graphos serve --dir <output-dir>) and open the served graph.html, '
  + 'or open it in graphos-studio.';

var NO_API_HINT = 'Check that graphos serve is running with its API enabled (not --no-api), then reload.';

/** Settles once the viewer has booted (true) or shown why it cannot (false).
    Created when this script loads, so a caller of graphosViewer.ready() gets
    the real outcome whatever the order of scripts and DOMContentLoaded
    listeners (viewer-boot-retry); bootViewer settles it, once. */
var settleBoot = null;
var bootPromise = new Promise(function(resolve) { settleBoot = resolve; });
var bootStarted = false;

/** 503 from /api/payload: graphos serve builds one payload at a time and asks
    the others to come back after Retry-After. A remote boot retries that many
    times before it shows the server's message. */
var PAYLOAD_BUSY_RETRIES = 3;
var PAYLOAD_BUSY_DEFAULT_SECONDS = 5;   // graphos serve's own Retry-After
var PAYLOAD_BUSY_MAX_SECONDS = 30;

/** Seconds to wait before retrying a busy answer: its Retry-After (delay in
    seconds or an HTTP date), capped; the default when absent or unreadable. */
function retryAfterSeconds(response) {
  var raw = response && response.headers && typeof response.headers.get === 'function'
    ? response.headers.get('Retry-After') : null;
  if (raw === null || raw === undefined) return PAYLOAD_BUSY_DEFAULT_SECONDS;
  raw = String(raw).trim();
  var seconds;
  if (/^\d+$/.test(raw)) {
    seconds = parseInt(raw, 10);
  } else {
    // An HTTP date names its day and month; Date.parse alone also reads "-3".
    var when = /[a-z]/i.test(raw) ? Date.parse(raw) : NaN;
    if (isNaN(when)) return PAYLOAD_BUSY_DEFAULT_SECONDS;
    seconds = Math.max(0, Math.ceil((when - Date.now()) / 1000));
  }
  return Math.min(seconds, PAYLOAD_BUSY_MAX_SECONDS);
}

function embeddedPayload() {
  return (typeof _payloadData !== 'undefined' && _payloadData !== null) ? _payloadData : null;
}

function metaContent(name) {
  var el = typeof document.querySelector === 'function' ? document.querySelector('meta[name="' + name + '"]') : null;
  return el && el.getAttribute ? el.getAttribute('content') : null;
}

function showBootMessage(text, isError) {
  var el = document.getElementById('loading');
  if (!el) return;
  el.textContent = text;
  el.style.display = 'block';
  if (el.classList) {
    if (isError) el.classList.add('boot-error'); else el.classList.remove('boot-error');
  }
}

function isPayloadShape(p) {
  return !!p && Array.isArray(p.strings) && Array.isArray(p.nodes) && Array.isArray(p.edges)
    && Array.isArray(p.files) && Array.isArray(p.kinds) && Array.isArray(p.relations)
    && p.nodes.length === p.strings.length;
}

/** The payload URL the document names, resolved against it; null when it
    points to another origin (the payload is only taken from the server that
    served the page). */
function payloadUrl() {
  var raw = metaContent('graphos-payload-api') || DEFAULT_PAYLOAD_API;
  try {
    var u = new URL(raw, window.location.href);
    return u.origin === window.location.origin ? u.href : null;
  } catch (e) {
    return null;
  }
}

var LOADING_REMOTE_MESSAGE = 'Loading the graph from graphos serve\u2026';

/** Fetch the payload a remote-mode document names. Rejects with an Error
    whose message is meant for the reader. A 503 (another payload is being
    built) is retried after its Retry-After, up to PAYLOAD_BUSY_RETRIES times,
    with a message while waiting; after that the server's own reason shows. */
function loadRemotePayload() {
  var protocol = (window.location && window.location.protocol) || '';
  if (protocol === 'file:') return Promise.reject(new Error(FILE_PROTOCOL_MESSAGE));
  var url = payloadUrl();
  if (!url) return Promise.reject(new Error('This page names a graph payload on another origin; it is only loaded from the server that served the page.'));
  showBootMessage(LOADING_REMOTE_MESSAGE, false);
  return requestPayload(url, 0)
    .then(function(payload) {
      if (!isPayloadShape(payload)) throw new Error('graphos serve answered something that is not a graph payload.');
      return payload;
    });
}

/** One request for the payload; `retries` busy answers have been retried. */
function requestPayload(url, retries) {
  return fetch(url, { credentials: 'same-origin', headers: { Accept: 'application/json' } })
    .then(function(r) {
      if (r.ok) {
        return r.json().catch(function() {
          throw new Error('graphos serve answered the graph payload request with something that is not JSON (cut short or not a payload). Reload to try again.');
        });
      }
      if (r.status === 404) {
        throw new Error('graphos serve has no graph payload endpoint here (HTTP 404). ' + NO_API_HINT);
      }
      if (r.status === 503 && retries < PAYLOAD_BUSY_RETRIES) {
        var wait = retryAfterSeconds(r);
        showBootMessage('graphos serve is building another graph payload; retrying in ' + wait + ' s (retry '
          + (retries + 1) + ' of ' + PAYLOAD_BUSY_RETRIES + ')\u2026', false);
        return new Promise(function(resolve) { setTimeout(resolve, wait * 1000); })
          .then(function() {
            showBootMessage(LOADING_REMOTE_MESSAGE, false);
            return requestPayload(url, retries + 1);
          });
      }
      // Other refusals explain themselves (413: too large for this viewer;
      // 503 once the retries are spent: another payload is being built).
      return r.json().catch(function() { return null; }).then(function(body) {
        var reason = body && body.error ? body.error : ('HTTP ' + r.status);
        var hint = body && body.hint ? ' \u2014 ' + body.hint : '';
        throw new Error('Could not load the graph from graphos serve: ' + reason + hint + '.');
      });
    }, function() {
      throw new Error('Could not reach graphos serve to load the graph. ' + NO_API_HINT);
    });
}

function bootFailed(err) {
  showBootMessage(err && err.message ? err.message : String(err), true);
  return false;
}

function bootViewer() {
  var embedded = embeddedPayload();
  if (embedded) {
    try {
      startViewer(embedded);
      return Promise.resolve(true);
    } catch (e) {
      return Promise.resolve(bootFailed(new Error('The graph could not be displayed: ' + (e && e.message ? e.message : String(e)))));
    }
  }
  return loadRemotePayload()
    .then(function(payload) {
      try {
        startViewer(payload);
      } catch (e) {
        throw new Error('The graph could not be displayed: ' + (e && e.message ? e.message : String(e)));
      }
      return true;
    })
    .catch(bootFailed);
}

/** Boot once and settle bootPromise with the outcome. */
function startBoot() {
  if (bootStarted) return;
  bootStarted = true;
  var outcome;
  try {
    outcome = bootViewer();
  } catch (e) {
    outcome = Promise.resolve(bootFailed(e));
  }
  Promise.resolve(outcome).then(settleBoot, function(e) { settleBoot(bootFailed(e)); });
}

// Injected after DOMContentLoaded, the event will not come again: boot now.
if (document.readyState && document.readyState !== 'loading') {
  startBoot();
} else {
  document.addEventListener('DOMContentLoaded', startBoot);
}

// A script that found no graphosViewer (view-selector.js run before this file,
// or injected while it was pending) queued its start: run it now that the API
// and bootPromise exist.
if (typeof window !== 'undefined' && Array.isArray(window.graphosViewerQueue)) {
  var queuedStarts = window.graphosViewerQueue;
  window.graphosViewerQueue = [];
  queuedStarts.forEach(function(fn) {
    try { fn(window.graphosViewer); } catch (e) { /* one caller's failure is its own */ }
  });
}
